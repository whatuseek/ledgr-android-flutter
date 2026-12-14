import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/crypto/qr_pairing.dart';
import '../../core/data/default_seed.dart';
import '../../core/models/erp_models.dart';
import '../db/app_database.dart';
import '../db/legacy_importer.dart';
import '../sync/cloud_bridge_client.dart';

enum SyncStatusPhase { idle, syncing, synced, offlineRetry }

class UndoToastState {
  final String undoId;
  final String label;
  final int secondsRemaining;

  const UndoToastState({
    required this.undoId,
    required this.label,
    required this.secondsRemaining,
  });
}

class ErpAppState {
  final bool loading;
  final ErpDatabaseState db;
  final UserAccount? currentUser;
  final String activeLedgerId;
  final WorkspaceView activeView;
  final FilterState filters;
  final String sortOrder; // 'asc' | 'desc'
  final int pendingQueueCount;
  final SyncStatusPhase syncPhase;
  final String? lastSyncMessage;
  final bool preLoginPendingFromPeer;
  final UndoToastState? activeUndo;
  final List<SyncDuplicateGroup> duplicateGroups;

  const ErpAppState({
    required this.loading,
    required this.db,
    required this.currentUser,
    required this.activeLedgerId,
    required this.activeView,
    required this.filters,
    required this.sortOrder,
    required this.pendingQueueCount,
    required this.syncPhase,
    this.lastSyncMessage,
    this.preLoginPendingFromPeer = false,
    this.activeUndo,
    this.duplicateGroups = const [],
  });

  bool get isAdmin => currentUser?.role == UserRole.admin;

  Ledger get activeLedger {
    for (final l in db.ledgers) {
      if (l.id == activeLedgerId) return l;
    }
    return db.ledgers.first;
  }

  ErpAppState copyWith({
    bool? loading,
    ErpDatabaseState? db,
    UserAccount? currentUser,
    bool clearCurrentUser = false,
    String? activeLedgerId,
    WorkspaceView? activeView,
    FilterState? filters,
    String? sortOrder,
    int? pendingQueueCount,
    SyncStatusPhase? syncPhase,
    String? lastSyncMessage,
    bool? preLoginPendingFromPeer,
    UndoToastState? activeUndo,
    bool clearActiveUndo = false,
    List<SyncDuplicateGroup>? duplicateGroups,
  }) {
    return ErpAppState(
      loading: loading ?? this.loading,
      db: db ?? this.db,
      currentUser: clearCurrentUser ? null : (currentUser ?? this.currentUser),
      activeLedgerId: activeLedgerId ?? this.activeLedgerId,
      activeView: activeView ?? this.activeView,
      filters: filters ?? this.filters,
      sortOrder: sortOrder ?? this.sortOrder,
      pendingQueueCount: pendingQueueCount ?? this.pendingQueueCount,
      syncPhase: syncPhase ?? this.syncPhase,
      lastSyncMessage: lastSyncMessage ?? this.lastSyncMessage,
      preLoginPendingFromPeer: preLoginPendingFromPeer ?? this.preLoginPendingFromPeer,
      activeUndo: clearActiveUndo ? null : (activeUndo ?? this.activeUndo),
      duplicateGroups: duplicateGroups ?? this.duplicateGroups,
    );
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) => AppDatabase());

final erpControllerProvider =
    StateNotifierProvider<ErpController, ErpAppState>((ref) {
  return ErpController(ref.watch(appDatabaseProvider));
});

class ErpController extends StateNotifier<ErpAppState>
    with WidgetsBindingObserver {
  static const Uuid _uuid = Uuid();
  final AppDatabase _database;
  Timer? _undoTicker;
  Timer? _syncPollTimer;
  bool _lifecycleObserverAttached = false;
  bool _isForeground = true;
  bool _disposed = false;
  bool _pingInFlight = false;
  String? _lastKnownVaultUpdatedAt;
  bool _syncInFlight = false;
  bool _syncRequestedWhileBusy = false;
  Completer<void>? _syncCompleter;

  ErpController(this._database)
      : super(
          ErpAppState(
            loading: true,
            db: DefaultSeedData.createInitial(),
            currentUser: null,
            activeLedgerId: 'LED-01',
            activeView: WorkspaceView.ledger,
            filters: const FilterState(),
            sortOrder: 'desc',
            pendingQueueCount: 0,
            syncPhase: SyncStatusPhase.idle,
          ),
        ) {
    try {
      WidgetsBinding.instance.addObserver(this);
      _lifecycleObserverAttached = true;
    } on Object catch (_) {
      // Plain Dart unit tests run without WidgetsFlutterBinding.
    }
    _bootstrap();
  }

  @override
  void dispose() {
    _disposed = true;
    _undoTicker?.cancel();
    _syncPollTimer?.cancel();
    if (_lifecycleObserverAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } on Object catch (_) {}
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState appState) {
    if (_disposed) return;
    if (appState == AppLifecycleState.resumed) {
      _isForeground = true;
      _ensureForegroundSyncTimer();
      unawaited(_foregroundPingAndAutoPull(forcePullOnVaultChange: true));
    } else if (appState == AppLifecycleState.paused ||
        appState == AppLifecycleState.inactive ||
        appState == AppLifecycleState.hidden ||
        appState == AppLifecycleState.detached) {
      _isForeground = false;
    }
  }

  void _ensureForegroundSyncTimer() {
    if (_disposed) return;
    final cfg = state.db.settings.gmailSync;
    if (cfg == null || !cfg.enabled || !cfg.autoSync || cfg.webAppUrl.trim().isEmpty) {
      _syncPollTimer?.cancel();
      _syncPollTimer = null;
      return;
    }
    if (_syncPollTimer != null && _syncPollTimer!.isActive) return;
    _syncPollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_disposed || !_isForeground) return;
      unawaited(_foregroundPingAndAutoPull());
    });
  }

  Future<void> _foregroundPingAndAutoPull({bool forcePullOnVaultChange = false}) async {
    if (_disposed || !_isForeground || _pingInFlight || _syncInFlight) return;
    final cfg = state.db.settings.gmailSync;
    if (cfg == null || !cfg.enabled || !cfg.autoSync || cfg.webAppUrl.trim().isEmpty) {
      return;
    }
    _pingInFlight = true;
    try {
      final res = await CloudBridgeClient.ping(cfg);
      if (_disposed) return;
      if (!res.ok) return;

      final knownRef = _lastKnownVaultUpdatedAt ?? cfg.lastSyncedAt;
      final vaultChanged = res.vaultUpdatedAt != null &&
          res.vaultUpdatedAt!.isNotEmpty &&
          (knownRef == null || res.vaultUpdatedAt!.compareTo(knownRef) > 0);

      if (res.pendingFromPeer != state.preLoginPendingFromPeer) {
        state = state.copyWith(preLoginPendingFromPeer: res.pendingFromPeer);
      }

      if (res.pendingFromPeer ||
          state.pendingQueueCount > 0 ||
          (forcePullOnVaultChange && vaultChanged) ||
          vaultChanged) {
        if (res.vaultUpdatedAt != null) {
          _lastKnownVaultUpdatedAt = res.vaultUpdatedAt;
        }
        await drainSyncQueue(pullVault: vaultChanged);
      }
    } finally {
      _pingInFlight = false;
    }
  }

  Future<void> _bootstrap() async {
    try {
      final loaded = await _database.loadFullState();
      final pending = await _database.getPendingQueueCount();
      final primaryId = loaded.ledgers.isNotEmpty
          ? (loaded.ledgers
              .firstWhere((l) => l.isPrimary, orElse: () => loaded.ledgers.first)
              .id)
          : 'LED-01';

      if (_disposed) return;
      _lastKnownVaultUpdatedAt = loaded.settings.gmailSync?.lastSyncedAt;
      state = state.copyWith(
        loading: false,
        db: loaded,
        activeLedgerId: primaryId,
        pendingQueueCount: pending,
        syncPhase: pending > 0 ? SyncStatusPhase.offlineRetry : SyncStatusPhase.idle,
      );

      if (loaded.settings.gmailSync?.enabled == true) {
        _ensureForegroundSyncTimer();
        unawaited(_foregroundPingAndAutoPull(forcePullOnVaultChange: true));
      }
      if (pending > 0 && loaded.settings.gmailSync?.enabled == true) {
        unawaited(drainSyncQueue());
      }
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(loading: false);
      }
    }
  }

  String _nowIso() => DateTime.now().toUtc().toIso8601String();

  AuditLogEntry _buildAudit({
    required String action,
    required String entityType,
    required String entityId,
    String? ledgerId,
    required String summary,
    Map<String, dynamic>? before,
    Map<String, dynamic>? after,
  }) {
    final user = state.currentUser;
    return AuditLogEntry(
      id: 'aud-${_uuid.v4().substring(0, 8)}',
      timestamp: _nowIso(),
      username: user?.username ?? 'system',
      role: user?.role ?? UserRole.admin,
      action: action,
      entityType: entityType,
      entityId: entityId,
      ledgerId: ledgerId,
      summary: summary,
      before: before,
      after: after,
    );
  }

  /// 0-ms Optimistic Commit:
  /// 1. Updates in-memory UI state synchronously in < 16ms
  /// 2. Optionally starts an 8-second 1-Tap UNDO toast timer
  /// 3. Persists atomically to SQLite + appends persistent `sync_queue` item
  /// 4. Triggers background Cloud Bridge sync worker if Cloud Sync is enabled
  Future<void> _commitOptimisticMutation({
    required ErpDatabaseState nextDb,
    required String opType,
    required String entityType,
    required String entityId,
    String? undoLabel,
    bool allowUndo = false,
  }) async {
    final beforeDb = state.db;
    final nowIso = _nowIso();
    final queueId = 'q-${DateTime.now().microsecondsSinceEpoch}-${_uuid.v4().substring(0, 6)}';
    final queueItem = SyncQueueItem(
      queueId: queueId,
      opType: opType,
      entityType: entityType,
      entityId: entityId,
      payloadJson: jsonEncode({'entityId': entityId, 'at': nowIso}),
      createdAt: nowIso,
      retryCount: 0,
      status: 'pending',
    );

    UndoSnapshotRecord? undoRecord;
    if (allowUndo && undoLabel != null) {
      final undoId = 'undo-${DateTime.now().microsecondsSinceEpoch}';
      final expires = DateTime.now().toUtc().add(const Duration(seconds: 8)).toIso8601String();
      undoRecord = UndoSnapshotRecord(
        undoId: undoId,
        label: undoLabel,
        beforeState: beforeDb,
        relatedQueueId: queueId,
        createdAt: nowIso,
        expiresAt: expires,
      );
      _startUndoTimer(undoId, undoLabel);
    }

    // Immediate optimistic state emit (< 16ms UI feedback)
    state = state.copyWith(
      db: nextDb,
      pendingQueueCount: state.pendingQueueCount + 1,
      syncPhase: nextDb.settings.gmailSync?.enabled == true
          ? SyncStatusPhase.syncing
          : SyncStatusPhase.idle,
    );

    await _database.replaceFullState(
      nextDb,
      enqueueItem: queueItem,
      undoRecord: undoRecord,
    );

    if (nextDb.settings.gmailSync?.enabled == true) {
      unawaited(drainSyncQueue());
    }
  }

  void _startUndoTimer(String undoId, String label) {
    _undoTicker?.cancel();
    state = state.copyWith(
      activeUndo: UndoToastState(
        undoId: undoId,
        label: label,
        secondsRemaining: 8,
      ),
    );
    _undoTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final cur = state.activeUndo;
      if (cur == null || cur.undoId != undoId) {
        timer.cancel();
        return;
      }
      final nextSec = cur.secondsRemaining - 1;
      if (nextSec <= 0) {
        timer.cancel();
        state = state.copyWith(clearActiveUndo: true);
      } else {
        state = state.copyWith(
          activeUndo: UndoToastState(
            undoId: undoId,
            label: label,
            secondsRemaining: nextSec,
          ),
        );
      }
    });
  }

  void dismissUndoToast() {
    _undoTicker?.cancel();
    state = state.copyWith(clearActiveUndo: true);
  }

  /// Reverts the most recent optimistic mutation inside the 8-second window.
  Future<void> triggerUndo() async {
    final curUndo = state.activeUndo;
    if (curUndo == null) return;
    _undoTicker?.cancel();
    state = state.copyWith(clearActiveUndo: true);

    final cancelledInQueue = await _database.applyUndoSnapshot(curUndo.undoId);
    final restoredDb = await _database.loadFullState();
    final pending = await _database.getPendingQueueCount();

    state = state.copyWith(
      db: restoredDb,
      pendingQueueCount: pending,
      syncPhase: cancelledInQueue && pending == 0
          ? SyncStatusPhase.synced
          : (pending > 0 ? SyncStatusPhase.syncing : SyncStatusPhase.idle),
      lastSyncMessage: 'Reverted: ${curUndo.label}',
    );

    if (!cancelledInQueue && restoredDb.settings.gmailSync?.enabled == true) {
      unawaited(drainSyncQueue());
    }
  }

  // ==================== AUTH & NAVIGATION ====================

  bool loginWithPin(UserRole role, String pin) {
    final user = state.db.users.firstWhere(
      (u) => u.role == role,
      orElse: () => state.db.users.first,
    );
    if (user.pin != pin.trim()) return false;

    final nextLogs = [
      _buildAudit(
        action: 'LOGIN',
        entityType: 'Auth',
        entityId: user.username,
        summary: '${user.displayName} signed in (${user.role.name})',
      ).copyWithUser(user),
      ...state.db.auditLogs,
    ].take(500).toList();

    final nextDb = state.db.copyWith(auditLogs: nextLogs);
    state = state.copyWith(
      currentUser: user,
      db: nextDb,
    );
    unawaited(_database.replaceFullState(nextDb));
    return true;
  }

  void logout() {
    final u = state.currentUser;
    if (u != null) {
      final nextLogs = [
        _buildAudit(
          action: 'LOGOUT',
          entityType: 'Auth',
          entityId: u.username,
          summary: '${u.displayName} locked session',
        ),
        ...state.db.auditLogs,
      ].take(500).toList();
      final nextDb = state.db.copyWith(auditLogs: nextLogs);
      state = state.copyWith(db: nextDb, clearCurrentUser: true);
      unawaited(_database.replaceFullState(nextDb));
    } else {
      state = state.copyWith(clearCurrentUser: true);
    }
  }

  void selectLedger(String ledgerId) {
    state = state.copyWith(
      activeLedgerId: ledgerId,
      filters: const FilterState(),
    );
  }

  void setWorkspaceView(WorkspaceView view) => state = state.copyWith(activeView: view);
  void updateFilters(FilterState filters) => state = state.copyWith(filters: filters);
  void toggleSortOrder() =>
      state = state.copyWith(sortOrder: state.sortOrder == 'desc' ? 'asc' : 'desc');

  Future<void> toggleTheme() async {
    final nextTheme = state.db.settings.isDark ? 'light' : 'dark';
    final nextDb = state.db.copyWith(
      settings: state.db.settings.copyWith(theme: nextTheme),
    );
    state = state.copyWith(db: nextDb);
    await _database.replaceFullState(nextDb);
  }

  // ==================== LEDGER CRUD ====================

  Future<String?> createLedger({
    required String name,
    required String description,
    required CurrencyCode baseCurrency,
  }) async {
    if (!state.isAdmin) return 'Viewer role cannot create ledgers.';
    final clean = name.trim();
    if (clean.isEmpty) return 'Ledger name is required.';

    var maxIdx = 0;
    for (final l in state.db.ledgers) {
      if (l.index > maxIdx) maxIdx = l.index;
      final m = RegExp(r'^LED-(\d+)$').firstMatch(l.id);
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > maxIdx) maxIdx = n;
      }
    }
    final nextIdx = maxIdx + 1;
    final newId = 'LED-${nextIdx.toString().padLeft(2, '0')}';
    final now = _nowIso();

    final ledger = Ledger(
      id: newId,
      index: nextIdx,
      name: clean,
      description: description.trim(),
      baseCurrency: baseCurrency,
      isPrimary: false,
      createdAt: now,
      updatedAt: now,
    );

    final defaultBank = Account(
      id: 'acc-${newId.toLowerCase()}-bank',
      ledgerId: newId,
      code: '1010',
      name: 'Operating Bank (${baseCurrency.name})',
      group: AccountGroup.Bank,
      currency: baseCurrency,
      openingBalance: 0,
      openingType: BalanceSide.Dr,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    );

    final nextLogs = [
      _buildAudit(
        action: 'LEDGER_CREATE',
        entityType: 'Ledger',
        entityId: newId,
        ledgerId: newId,
        summary: 'Created ledger $newId · $clean (${baseCurrency.name})',
        after: ledger.toJson(),
      ),
      ...state.db.auditLogs,
    ].take(500).toList();

    final nextDb = state.db.copyWith(
      ledgers: [...state.db.ledgers, ledger],
      accounts: [...state.db.accounts, defaultBank],
      auditLogs: nextLogs,
    );

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'UPSERT',
      entityType: 'Ledger',
      entityId: newId,
      undoLabel: 'Created $newId',
      allowUndo: true,
    );
    return null;
  }

  Future<String?> renameLedger(String ledgerId, String newName, String description) async {
    if (!state.isAdmin) return 'Viewer role cannot rename ledgers.';
    final clean = newName.trim();
    if (clean.isEmpty) return 'Ledger name cannot be empty.';
    final now = _nowIso();

    final updatedLedgers = state.db.ledgers
        .map((l) => l.id == ledgerId
            ? l.copyWith(name: clean, description: description.trim(), updatedAt: now)
            : l)
        .toList();

    final nextDb = state.db.copyWith(
      ledgers: updatedLedgers,
      auditLogs: [
        _buildAudit(
          action: 'LEDGER_RENAME',
          entityType: 'Ledger',
          entityId: ledgerId,
          ledgerId: ledgerId,
          summary: 'Updated ledger $ledgerId -> $clean',
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );
    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'UPSERT',
      entityType: 'Ledger',
      entityId: ledgerId,
    );
    return null;
  }

  Future<String?> deleteLedger(String ledgerId) async {
    if (!state.isAdmin) return 'Viewer role cannot delete ledgers.';
    if (ledgerId == 'LED-01') return 'Primary ledger LED-01 cannot be deleted.';
    final target = state.db.ledgers.where((l) => l.id == ledgerId).firstOrNull;
    if (target == null || target.isPrimary) {
      return 'Primary ledger cannot be deleted.';
    }

    final now = _nowIso();
    final curTombs = state.db.syncTombstones ?? const SyncTombstones();
    final nextLedTombs = {...curTombs.ledgers, ledgerId: now};

    final nextDb = state.db.copyWith(
      ledgers: state.db.ledgers.where((l) => l.id != ledgerId).toList(),
      accounts: state.db.accounts.where((a) => a.ledgerId != ledgerId).toList(),
      vouchers: state.db.vouchers.where((v) => v.ledgerId != ledgerId).toList(),
      syncTombstones: curTombs.copyWith(ledgers: nextLedTombs),
      auditLogs: [
        _buildAudit(
          action: 'LEDGER_DELETE',
          entityType: 'Ledger',
          entityId: ledgerId,
          summary: 'Deleted ledger $ledgerId (${target.name})',
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );

    if (state.activeLedgerId == ledgerId) {
      state = state.copyWith(activeLedgerId: 'LED-01');
    }

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'DELETE',
      entityType: 'Ledger',
      entityId: ledgerId,
      undoLabel: 'Deleted $ledgerId',
      allowUndo: true,
    );
    return null;
  }

  // ==================== ACCOUNT (CoA) CRUD ====================

  Future<String?> upsertAccount({
    String? existingId,
    required String ledgerId,
    required String code,
    required String name,
    required AccountGroup group,
    required CurrencyCode currency,
    required double openingBalance,
    required BalanceSide openingType,
    bool isActive = true,
  }) async {
    if (!state.isAdmin) return 'Viewer role cannot modify Chart of Accounts.';
    final cleanCode = code.trim();
    final cleanName = name.trim();
    if (cleanCode.isEmpty || cleanName.isEmpty) {
      return 'Account code and name are required.';
    }
    final now = _nowIso();
    final id = existingId ?? 'acc-${_uuid.v4().substring(0, 8)}';
    final existing = state.db.accounts.where((a) => a.id == id).firstOrNull;

    final acc = Account(
      id: id,
      ledgerId: ledgerId,
      code: cleanCode,
      name: cleanName,
      group: group,
      currency: currency,
      openingBalance: AccountingEngine.round2(openingBalance.abs()),
      openingType: openingType,
      isActive: isActive,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final nextAccounts = existing != null
        ? state.db.accounts.map((a) => a.id == id ? acc : a).toList()
        : [...state.db.accounts, acc];

    final nextDb = state.db.copyWith(
      accounts: nextAccounts,
      auditLogs: [
        _buildAudit(
          action: existing != null ? 'ACCOUNT_UPDATE' : 'ACCOUNT_CREATE',
          entityType: 'Account',
          entityId: id,
          ledgerId: ledgerId,
          summary: '${existing != null ? "Updated" : "Created"} account $cleanCode · $cleanName',
          before: existing?.toJson(),
          after: acc.toJson(),
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'UPSERT',
      entityType: 'Account',
      entityId: id,
      undoLabel: 'Account $cleanCode saved',
      allowUndo: true,
    );
    return null;
  }

  Future<String?> deleteAccount(String accountId) async {
    if (!state.isAdmin) return 'Viewer role cannot delete accounts.';
    final inUse = state.db.vouchers.any((v) => v.accountId == accountId && !v.isDeleted);
    if (inUse) {
      return 'Account has active vouchers. Mark inactive instead or purge its vouchers.';
    }
    final now = _nowIso();
    final target = state.db.accounts.where((a) => a.id == accountId).firstOrNull;
    if (target == null) return 'Account not found.';
    final curTombs = state.db.syncTombstones ?? const SyncTombstones();

    final nextDb = state.db.copyWith(
      accounts: state.db.accounts.where((a) => a.id != accountId).toList(),
      syncTombstones: curTombs.copyWith(
        accounts: {...curTombs.accounts, accountId: now},
      ),
      auditLogs: [
        _buildAudit(
          action: 'ACCOUNT_DELETE',
          entityType: 'Account',
          entityId: accountId,
          ledgerId: target.ledgerId,
          summary: 'Deleted account ${target.code} · ${target.name}',
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'DELETE',
      entityType: 'Account',
      entityId: accountId,
      undoLabel: 'Deleted ${target.code}',
      allowUndo: true,
    );
    return null;
  }

  // ==================== VOUCHER CRUD + SAP FB08 REVERSAL ====================

  Future<String?> createOrUpdateVoucher({
    String? existingId,
    required String ledgerId,
    required String date,
    required VoucherType type,
    required String accountId,
    required String narration,
    required CurrencyCode currency,
    required double exchangeRate,
    required double debit,
    required double credit,
    String? attachmentUrl,
  }) async {
    if (!state.isAdmin) return 'Viewer role cannot create or edit vouchers.';
    if (AccountingEngine.isDateLocked(date, state.db.settings.periodLockDate)) {
      return 'Period locked up to ${state.db.settings.periodLockDate}.';
    }
    final cleanDr = AccountingEngine.round2(debit.abs());
    final cleanCr = AccountingEngine.round2(credit.abs());
    if (cleanDr <= 0 && cleanCr <= 0) {
      return 'Enter a Debit or Credit amount greater than 0.';
    }
    if (exchangeRate <= 0) return 'Exchange rate must be greater than 0.';

    final baseDebit = AccountingEngine.round2(cleanDr * exchangeRate);
    final baseCredit = AccountingEngine.round2(cleanCr * exchangeRate);
    final now = _nowIso();

    final existing = existingId != null
        ? state.db.vouchers.where((v) => v.id == existingId).firstOrNull
        : null;

    if (existing != null && existing.status != VoucherStatus.Active) {
      return 'Reversed/Reversal vouchers are immutable audit records.';
    }

    final voucherNo = existing?.voucherNo ??
        AccountingEngine.generateNextVoucherNo(ledgerId, type, state.db.vouchers);
    final id = existing?.id ?? 'v-${_uuid.v4().substring(0, 8)}';

    final voucher = Voucher(
      id: id,
      ledgerId: ledgerId,
      voucherNo: voucherNo,
      date: date,
      type: type,
      accountId: accountId,
      narration: narration.trim(),
      currency: currency,
      exchangeRate: exchangeRate,
      debit: cleanDr,
      credit: cleanCr,
      baseDebit: baseDebit,
      baseCredit: baseCredit,
      attachmentUrl: AccountingEngine.sanitizeSafeUrl(attachmentUrl),
      status: VoucherStatus.Active,
      createdBy: existing?.createdBy ?? (state.currentUser?.username ?? 'admin'),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final nextVouchers = existing != null
        ? state.db.vouchers.map((v) => v.id == id ? voucher : v).toList()
        : [...state.db.vouchers, voucher];

    final nextDb = state.db.copyWith(
      vouchers: nextVouchers,
      auditLogs: [
        _buildAudit(
          action: existing != null ? 'VOUCHER_UPDATE' : 'VOUCHER_CREATE',
          entityType: 'Voucher',
          entityId: id,
          ledgerId: ledgerId,
          summary:
              '${existing != null ? "Updated" : "Posted"} $voucherNo (${type.name}) ${currency.name} ${AccountingEngine.formatNumber(cleanDr > 0 ? cleanDr : cleanCr)}',
          before: existing?.toJson(),
          after: voucher.toJson(),
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'UPSERT',
      entityType: 'Voucher',
      entityId: id,
      undoLabel: '${existing != null ? "Updated" : "Posted"} $voucherNo',
      allowUndo: true,
    );
    return null;
  }

  /// SAP FB08 Reversal
  Future<String?> reverseVoucher(String voucherId, String reversalDate) async {
    if (!state.isAdmin) return 'Viewer role cannot reverse vouchers.';
    if (AccountingEngine.isDateLocked(reversalDate, state.db.settings.periodLockDate)) {
      return 'Reversal date falls within locked period (${state.db.settings.periodLockDate}).';
    }
    final original = state.db.vouchers.where((v) => v.id == voucherId).firstOrNull;
    if (original == null) return 'Voucher not found.';
    if (original.status != VoucherStatus.Active) {
      return 'Only Active vouchers can be reversed.';
    }

    final revNo = AccountingEngine.generateNextVoucherNo(
      original.ledgerId,
      original.type,
      state.db.vouchers,
      isReversal: true,
    );
    final revId = 'v-${_uuid.v4().substring(0, 8)}';
    final now = _nowIso();

    final revVoucher = Voucher(
      id: revId,
      ledgerId: original.ledgerId,
      voucherNo: revNo,
      date: reversalDate,
      type: original.type,
      accountId: original.accountId,
      narration: 'Reversal of ${original.voucherNo}: ${original.narration}'.trim(),
      currency: original.currency,
      exchangeRate: original.exchangeRate,
      debit: original.credit,
      credit: original.debit,
      baseDebit: original.baseCredit,
      baseCredit: original.baseDebit,
      status: VoucherStatus.Reversal,
      reversalOfVoucherId: original.id,
      reversalOfVoucherNo: original.voucherNo,
      createdBy: state.currentUser?.username ?? 'admin',
      createdAt: now,
      updatedAt: now,
    );

    final updatedOrig = original.copyWith(
      status: VoucherStatus.Reversed,
      reversedByVoucherId: revId,
      reversedByVoucherNo: revNo,
      updatedAt: now,
    );

    final nextVouchers = [
      for (final v in state.db.vouchers) v.id == original.id ? updatedOrig : v,
      revVoucher,
    ];

    final nextDb = state.db.copyWith(
      vouchers: nextVouchers,
      auditLogs: [
        _buildAudit(
          action: 'VOUCHER_REVERSE',
          entityType: 'Voucher',
          entityId: revId,
          ledgerId: original.ledgerId,
          summary: 'SAP FB08 Reversed ${original.voucherNo} via $revNo',
          before: original.toJson(),
          after: revVoucher.toJson(),
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'UPSERT',
      entityType: 'Voucher',
      entityId: revId,
      undoLabel: 'Reversed ${original.voucherNo}',
      allowUndo: true,
    );
    return null;
  }

  Future<String?> softDeleteVoucher(String voucherId) async {
    if (!state.isAdmin) return 'Viewer role cannot delete vouchers.';
    final target = state.db.vouchers.where((v) => v.id == voucherId).firstOrNull;
    if (target == null) return 'Voucher not found.';
    if (AccountingEngine.isDateLocked(target.date, state.db.settings.periodLockDate)) {
      return 'Voucher belongs to locked period (${state.db.settings.periodLockDate}).';
    }
    final now = _nowIso();

    final nextDb = state.db.copyWith(
      vouchers: state.db.vouchers
          .map(
            (v) => v.id == voucherId
                ? v.copyWith(
                    deletedAt: now,
                    deletedBy: state.currentUser?.username ?? 'admin',
                    updatedAt: now,
                  )
                : v,
          )
          .toList(),
      auditLogs: [
        _buildAudit(
          action: 'VOUCHER_DELETE',
          entityType: 'Voucher',
          entityId: voucherId,
          ledgerId: target.ledgerId,
          summary: 'Moved ${target.voucherNo} to Recycle Bin',
          before: target.toJson(),
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'DELETE',
      entityType: 'Voucher',
      entityId: voucherId,
      undoLabel: 'Deleted ${target.voucherNo}',
      allowUndo: true,
    );
    return null;
  }

  Future<void> restoreVoucher(String voucherId) async {
    if (!state.isAdmin) return;
    final target = state.db.vouchers.where((v) => v.id == voucherId).firstOrNull;
    if (target == null) return;
    final now = _nowIso();

    final nextDb = state.db.copyWith(
      vouchers: state.db.vouchers
          .map(
            (v) => v.id == voucherId
                ? v.copyWith(clearDeletedAt: true, clearDeletedBy: true, updatedAt: now)
                : v,
          )
          .toList(),
      auditLogs: [
        _buildAudit(
          action: 'VOUCHER_RESTORE',
          entityType: 'Voucher',
          entityId: voucherId,
          ledgerId: target.ledgerId,
          summary: 'Restored ${target.voucherNo} from Recycle Bin',
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );
    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'UPSERT',
      entityType: 'Voucher',
      entityId: voucherId,
      undoLabel: 'Restored ${target.voucherNo}',
      allowUndo: true,
    );
  }

  Future<void> purgeVoucherPermanently(String voucherId) async {
    if (!state.isAdmin) return;
    final target = state.db.vouchers.where((v) => v.id == voucherId).firstOrNull;
    if (target == null) return;
    final now = _nowIso();
    final curTombs = state.db.syncTombstones ?? const SyncTombstones();

    final nextDb = state.db.copyWith(
      vouchers: state.db.vouchers.where((v) => v.id != voucherId).toList(),
      syncTombstones: curTombs.copyWith(
        vouchers: {...curTombs.vouchers, voucherId: now},
      ),
      auditLogs: [
        _buildAudit(
          action: 'VOUCHER_PURGE',
          entityType: 'Voucher',
          entityId: voucherId,
          ledgerId: target.ledgerId,
          summary: 'Permanently purged ${target.voucherNo}',
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );
    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'DELETE',
      entityType: 'Voucher',
      entityId: voucherId,
    );
  }

  // ==================== SETTINGS, IMPORT, CLEAR & BACKUP ====================

  Future<void> updateSettings({
    String? companyName,
    CurrencyCode? baseCurrency,
    Map<CurrencyCode, double>? defaultRates,
    String? periodLockDate,
    List<String>? customNarrationPresets,
  }) async {
    if (!state.isAdmin) return;
    final now = _nowIso();
    final nextSettings = state.db.settings.copyWith(
      companyName: companyName ?? state.db.settings.companyName,
      baseCurrency: baseCurrency ?? state.db.settings.baseCurrency,
      defaultRates: defaultRates ?? state.db.settings.defaultRates,
      periodLockDate: periodLockDate ?? state.db.settings.periodLockDate,
      customNarrationPresets:
          customNarrationPresets ?? state.db.settings.customNarrationPresets,
      settingsUpdatedAt: now,
    );
    final nextDb = state.db.copyWith(
      settings: nextSettings,
      auditLogs: [
        _buildAudit(
          action: 'SETTINGS_UPDATE',
          entityType: 'Settings',
          entityId: 'global',
          summary: 'Updated ERP Settings (${nextSettings.companyName})',
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );

    await _commitOptimisticMutation(
      nextDb: nextDb,
      opType: 'SETTINGS',
      entityType: 'Settings',
      entityId: 'global',
      undoLabel: 'Settings updated',
      allowUndo: true,
    );
  }

  Future<String?> changeUserPin(UserRole role, String newPin) async {
    if (!state.isAdmin) return 'Only Admin can change PINs.';
    final clean = newPin.trim();
    if (clean.length < 4) return 'PIN must be at least 4 characters.';
    final nextUsers = state.db.users
        .map((u) => u.role == role ? u.copyWith(pin: clean) : u)
        .toList();
    final nextDb = state.db.copyWith(
      users: nextUsers,
      auditLogs: [
        _buildAudit(
          action: 'PIN_CHANGE',
          entityType: 'Auth',
          entityId: role.name,
          summary: 'Changed ${role.name} PIN',
        ),
        ...state.db.auditLogs,
      ].take(500).toList(),
    );
    state = state.copyWith(db: nextDb);
    await _database.replaceFullState(nextDb);
    return null;
  }

  Future<void> configureCloudSync({
    required String webAppUrl,
    String secretKey = '',
    bool enabled = true,
    bool autoSync = true,
    bool autoShred = true,
  }) async {
    final prev = state.db.settings.gmailSync;
    final cleanUrl = webAppUrl.trim();
    final urlChanged = (prev?.webAppUrl.trim() ?? '') != cleanUrl;
    if (urlChanged) {
      _lastKnownVaultUpdatedAt = null;
    }
    final defaultRole = Platform.isAndroid ? SyncDeviceRole.android : SyncDeviceRole.desktop;
    final cfg = GmailSyncConfig(
      enabled: enabled,
      webAppUrl: cleanUrl,
      secretKey: secretKey.trim(),
      deviceRole: defaultRole,
      deviceId: prev?.deviceId ?? 'dev-${_uuid.v4().substring(0, 8)}',
      autoSync: autoSync,
      autoShred: autoShred,
      lastSyncedAt: urlChanged ? null : prev?.lastSyncedAt,
      lastSyncSummary: urlChanged ? null : prev?.lastSyncSummary,
    );
    final nextDb = state.db.copyWith(
      settings: state.db.settings.copyWith(gmailSync: cfg),
    );
    state = state.copyWith(db: nextDb);
    await _database.replaceFullState(nextDb);
    _ensureForegroundSyncTimer();
  }

  Future<PairingQrPayload?> applyScannedPairingQr(String rawQr) async {
    final decoded = QrPairingCodec.decode(rawQr);
    if (decoded == null) return null;
    await configureCloudSync(
      webAppUrl: decoded.webAppUrl,
      secretKey: decoded.secretKey ?? '',
      enabled: true,
    );
    await syncNowManual(pullVaultOnly: true);
    return decoded;
  }

  Future<void> importLegacyJson(String jsonText) async {
    await _database.writeRollingBackup(state.db, 'pre-import');
    final imported = LegacyJsonImporter.parseAndMigrateJson(jsonText);
    final now = _nowIso();
    final nextDb = imported.copyWith(
      settings: imported.settings.copyWith(
        theme: state.db.settings.theme,
        gmailSync: state.db.settings.gmailSync ?? imported.settings.gmailSync,
      ),
      syncTombstones: (imported.syncTombstones ?? const SyncTombstones()).copyWith(
        epochAt: now,
      ),
    );
    final primaryId = nextDb.ledgers.isNotEmpty ? nextDb.ledgers.first.id : 'LED-01';
    state = state.copyWith(
      db: nextDb,
      activeLedgerId: primaryId,
      filters: const FilterState(),
      lastSyncMessage: 'Imported backup JSON (${nextDb.vouchers.length} vouchers)',
    );
    await _database.replaceFullState(nextDb);
  }

  Future<void> clearAllBooksBlank() async {
    if (!state.isAdmin) return;
    await _database.writeRollingBackup(state.db, 'pre-blank');
    final now = _nowIso();
    final baseCurr = state.db.settings.baseCurrency;
    final cleanDb = ErpDatabaseState(
      schemaVersion: ErpDatabaseState.currentSchemaVersion,
      users: state.db.users,
      settings: state.db.settings.copyWith(
        periodLockDate: '',
        settingsUpdatedAt: now,
      ),
      ledgers: [
        Ledger(
          id: 'LED-01',
          index: 1,
          name: 'Primary Operating Ledger',
          description: 'Clean primary books ($baseCurr)',
          baseCurrency: baseCurr,
          isPrimary: true,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      accounts: [
        Account(
          id: 'acc-01-bank',
          ledgerId: 'LED-01',
          code: '1010',
          name: 'Operating Bank (${baseCurr.name})',
          group: AccountGroup.Bank,
          currency: baseCurr,
          openingBalance: 0,
          openingType: BalanceSide.Dr,
          isActive: true,
          createdAt: now,
          updatedAt: now,
        ),
        Account(
          id: 'acc-01-cash',
          ledgerId: 'LED-01',
          code: '1001',
          name: 'Cash on Hand (${baseCurr.name})',
          group: AccountGroup.Cash,
          currency: baseCurr,
          openingBalance: 0,
          openingType: BalanceSide.Dr,
          isActive: true,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      vouchers: const [],
      auditLogs: [
        _buildAudit(
          action: 'DATA_CLEAR_BLANK',
          entityType: 'System',
          entityId: 'reset',
          summary: 'Started fresh blank books',
        ),
      ],
      syncTombstones: SyncTombstones(epochAt: now),
    );
    state = state.copyWith(
      db: cleanDb,
      activeLedgerId: 'LED-01',
      filters: const FilterState(),
    );
    await _commitOptimisticMutation(
      nextDb: cleanDb,
      opType: 'MERGE_PUSH',
      entityType: 'System',
      entityId: 'reset',
    );
  }

  // ==================== CLOUD BRIDGE SYNC & QUEUE WORKER ====================

  Future<CloudPingResult> pingCloudBridge({bool silent = false}) async {
    final cfg = state.db.settings.gmailSync;
    if (cfg == null || cfg.webAppUrl.trim().isEmpty) {
      return const CloudPingResult(ok: false, message: 'No Cloud Bridge URL configured.');
    }
    final res = await CloudBridgeClient.ping(cfg);
    state = state.copyWith(preLoginPendingFromPeer: res.pendingFromPeer);
    if (!silent) {
      state = state.copyWith(lastSyncMessage: res.message);
    }
    return res;
  }

  Future<void> drainSyncQueue({bool pullVault = false}) async {
    if (_syncInFlight) {
      _syncRequestedWhileBusy = true;
      await _syncCompleter?.future;
      return;
    }
    final rawCfg = state.db.settings.gmailSync;
    if (rawCfg == null || !rawCfg.enabled || rawCfg.webAppUrl.trim().isEmpty) return;
    final expectedRole = Platform.isAndroid ? SyncDeviceRole.android : SyncDeviceRole.desktop;
    final cfg = rawCfg.deviceRole == expectedRole
        ? rawCfg
        : rawCfg.copyWith(deviceRole: expectedRole);

    _syncInFlight = true;
    _syncCompleter = Completer<void>();
    state = state.copyWith(syncPhase: SyncStatusPhase.syncing);

    try {
      do {
        _syncRequestedWhileBusy = false;
        final queueItems = await _database.getPendingSyncQueue();
        if (queueItems.isNotEmpty) {
          await _database.markQueueItemSyncing(queueItems.first.queueId);
        }

        var workingDb = state.db;
        var workingCfg = cfg;
        var pulledVaultFirst = false;

        // First-time sync safety: always pull Central Vault BEFORE pushing starter seed data.
        if ((workingCfg.lastSyncedAt ?? '').trim().isEmpty) {
          final vaultRes = await CloudBridgeClient.pullCentralVault(
            config: workingCfg,
            localDb: workingDb,
          );
          if (vaultRes.ok && vaultRes.mergedState != null) {
            workingDb = vaultRes.mergedState!;
            workingCfg = workingCfg.copyWith(
              lastSyncedAt: vaultRes.syncedAt,
              lastSyncSummary: vaultRes.message,
            );
            _lastKnownVaultUpdatedAt = vaultRes.vaultUpdatedAt ?? vaultRes.syncedAt;
            pulledVaultFirst = true;
          }
        }

        var outcome = (pulledVaultFirst && queueItems.isEmpty && !state.isAdmin)
            ? CloudSyncOutcome(
                ok: true,
                message: workingCfg.lastSyncSummary ?? 'Restored from Drive Central Vault.',
                syncedAt: workingCfg.lastSyncedAt ?? _nowIso(),
                pulledEnvelope: true,
                vaultUpdatedAt: _lastKnownVaultUpdatedAt,
                mergedState: workingDb,
              )
            : await CloudBridgeClient.syncTwoWay(
                config: workingCfg,
                localDb: workingDb,
                canPush: state.isAdmin || queueItems.isNotEmpty,
                pullOnly: !state.isAdmin && queueItems.isEmpty,
              );

        // If ping detected a newer Central Vault timestamp and syncTwoWay didn't receive a peer envelope,
        // pull Central Vault directly so Desktop -> Android updates never get missed.
        if (outcome.ok && pullVault && !outcome.pulledEnvelope) {
          final vaultRes = await CloudBridgeClient.pullCentralVault(
            config: workingCfg,
            localDb: outcome.mergedState ?? workingDb,
          );
          if (vaultRes.ok && vaultRes.mergedState != null) {
            outcome = vaultRes;
          }
        }

        if (outcome.ok) {
          await _database.clearAllQueueItems();
          final merged = outcome.mergedState ?? workingDb;
          final updatedCfg = workingCfg.copyWith(
            lastSyncedAt: outcome.syncedAt,
            lastSyncSummary: outcome.message,
          );
          _lastKnownVaultUpdatedAt = outcome.vaultUpdatedAt ?? outcome.syncedAt;
          final finalDb = merged.copyWith(
            settings: merged.settings.copyWith(gmailSync: updatedCfg),
          );
          await _database.replaceFullState(finalDb);
          final activeExists = finalDb.ledgers.any((l) => l.id == state.activeLedgerId);
          state = state.copyWith(
            db: finalDb,
            activeLedgerId: activeExists
                ? state.activeLedgerId
                : (finalDb.ledgers.isNotEmpty ? finalDb.ledgers.first.id : 'LED-01'),
            pendingQueueCount: 0,
            syncPhase: SyncStatusPhase.synced,
            lastSyncMessage: outcome.message,
            preLoginPendingFromPeer: false,
            duplicateGroups: outcome.duplicateGroups,
          );
        } else {
          for (final item in queueItems) {
            await _database.markQueueItemFailed(item.queueId, outcome.message);
          }
          final remaining = await _database.getPendingQueueCount();
          state = state.copyWith(
            pendingQueueCount: remaining,
            syncPhase: SyncStatusPhase.offlineRetry,
            lastSyncMessage: outcome.message,
          );
          break;
        }
      } while (_syncRequestedWhileBusy);
    } finally {
      _syncInFlight = false;
      final c = _syncCompleter;
      _syncCompleter = null;
      if (c != null && !c.isCompleted) c.complete();
    }
  }

  Future<CloudSyncOutcome> syncNowManual({bool pullVaultOnly = false}) async {
    while (_syncInFlight && _syncCompleter != null) {
      await _syncCompleter!.future;
    }

    final rawCfg = state.db.settings.gmailSync;
    if (rawCfg == null || rawCfg.webAppUrl.trim().isEmpty) {
      return CloudSyncOutcome(
        ok: false,
        message: 'Configure or scan Cloud Bridge QR first.',
        syncedAt: _nowIso(),
      );
    }
    final expectedRole = Platform.isAndroid ? SyncDeviceRole.android : SyncDeviceRole.desktop;
    final cfg = rawCfg.deviceRole == expectedRole
        ? rawCfg
        : rawCfg.copyWith(deviceRole: expectedRole);

    _syncInFlight = true;
    _syncCompleter = Completer<void>();
    state = state.copyWith(syncPhase: SyncStatusPhase.syncing);
    try {
      var workingDb = state.db;
      var workingCfg = cfg;
      CloudSyncOutcome? initialVaultOutcome;

      if (!pullVaultOnly && (workingCfg.lastSyncedAt ?? '').trim().isEmpty) {
        final vaultRes = await CloudBridgeClient.pullCentralVault(
          config: workingCfg,
          localDb: workingDb,
        );
        if (vaultRes.ok && vaultRes.mergedState != null) {
          workingDb = vaultRes.mergedState!;
          workingCfg = workingCfg.copyWith(
            enabled: true,
            lastSyncedAt: vaultRes.syncedAt,
            lastSyncSummary: vaultRes.message,
          );
          _lastKnownVaultUpdatedAt = vaultRes.vaultUpdatedAt ?? vaultRes.syncedAt;
          initialVaultOutcome = vaultRes;
        }
      }

      final outcome = pullVaultOnly
          ? await CloudBridgeClient.pullCentralVault(config: workingCfg, localDb: workingDb)
          : await CloudBridgeClient.syncTwoWay(
              config: workingCfg,
              localDb: workingDb,
              canPush: state.isAdmin,
              pullOnly: !state.isAdmin,
            );

      if (outcome.ok) {
        await _database.clearAllQueueItems();
        final merged = outcome.mergedState ?? workingDb;
        final updatedCfg = workingCfg.copyWith(
          enabled: true,
          lastSyncedAt: outcome.syncedAt,
          lastSyncSummary: initialVaultOutcome != null && !outcome.pulledEnvelope
              ? initialVaultOutcome.message
              : outcome.message,
        );
        _lastKnownVaultUpdatedAt = outcome.vaultUpdatedAt ?? outcome.syncedAt;
        final nextDb = merged.copyWith(
          settings: merged.settings.copyWith(gmailSync: updatedCfg),
        );
        await _database.replaceFullState(nextDb);
        _ensureForegroundSyncTimer();
        final activeExists = nextDb.ledgers.any((l) => l.id == state.activeLedgerId);
        state = state.copyWith(
          db: nextDb,
          activeLedgerId: activeExists
              ? state.activeLedgerId
              : (nextDb.ledgers.isNotEmpty ? nextDb.ledgers.first.id : 'LED-01'),
          pendingQueueCount: 0,
          syncPhase: SyncStatusPhase.synced,
          lastSyncMessage: updatedCfg.lastSyncSummary,
          preLoginPendingFromPeer: false,
          duplicateGroups: outcome.duplicateGroups,
        );
      } else {
        final remaining = await _database.getPendingQueueCount();
        state = state.copyWith(
          pendingQueueCount: remaining,
          syncPhase: SyncStatusPhase.offlineRetry,
          lastSyncMessage: outcome.message,
        );
      }
      return outcome;
    } finally {
      _syncInFlight = false;
      final c = _syncCompleter;
      _syncCompleter = null;
      if (c != null && !c.isCompleted) c.complete();
    }
  }

  void dismissDuplicateGroups() {
    state = state.copyWith(duplicateGroups: const []);
  }
}

extension _AuditCopyHelper on AuditLogEntry {
  AuditLogEntry copyWithUser(UserAccount user) => AuditLogEntry(
        id: id,
        timestamp: timestamp,
        username: user.username,
        role: user.role,
        action: action,
        entityType: entityType,
        entityId: entityId,
        ledgerId: ledgerId,
        summary: summary,
        before: before,
        after: after,
      );
}
