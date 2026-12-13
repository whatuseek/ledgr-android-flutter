import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../../core/data/default_seed.dart';
import '../../core/models/erp_models.dart';

class SyncQueueItem {
  final String queueId;
  final String opType; // UPSERT | DELETE | MERGE_PUSH | SETTINGS
  final String entityType;
  final String entityId;
  final String payloadJson;
  final String createdAt;
  final int retryCount;
  final String? lastError;
  final String status; // pending | syncing | failed

  const SyncQueueItem({
    required this.queueId,
    required this.opType,
    required this.entityType,
    required this.entityId,
    required this.payloadJson,
    required this.createdAt,
    required this.retryCount,
    this.lastError,
    required this.status,
  });

  factory SyncQueueItem.fromRow(Map<String, Object?> r) => SyncQueueItem(
        queueId: (r['queue_id'] ?? '').toString(),
        opType: (r['op_type'] ?? 'UPSERT').toString(),
        entityType: (r['entity_type'] ?? 'System').toString(),
        entityId: (r['entity_id'] ?? '').toString(),
        payloadJson: (r['payload_json'] ?? '{}').toString(),
        createdAt: (r['created_at'] ?? '').toString(),
        retryCount: (r['retry_count'] as int?) ?? 0,
        lastError: r['last_error']?.toString(),
        status: (r['status'] ?? 'pending').toString(),
      );
}

class UndoSnapshotRecord {
  final String undoId;
  final String label;
  final ErpDatabaseState beforeState;
  final String? relatedQueueId;
  final String createdAt;
  final String expiresAt;

  const UndoSnapshotRecord({
    required this.undoId,
    required this.label,
    required this.beforeState,
    this.relatedQueueId,
    required this.createdAt,
    required this.expiresAt,
  });
}

class AppDatabase {
  static const String dbFileName = 'ledgr_erp.db';
  static const int dbVersion = 1;
  static const int maxRollingBackups = 25;

  final String? customDbPath;
  final String? customBackupsDir;
  Database? _db;
  bool _closing = false;
  Future<void>? _activeOp;

  AppDatabase({this.customDbPath, this.customBackupsDir});

  static bool _ffiInitialized = false;

  static void _ensureDesktopFfi() {
    if ((Platform.isWindows || Platform.isLinux || Platform.isMacOS) && !_ffiInitialized) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      _ffiInitialized = true;
    }
  }

  /// Resolves the storage root strictly keeping Windows desktop data on D: (never C:).
  Future<Directory> resolveDataDirectory() async {
    if (customDbPath != null) {
      return Directory(p.dirname(customDbPath!));
    }

    if (Platform.isWindows) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      // If running from D:, place persistent SQLite & backups beside the app under ledgr_data.
      // Fallback safely to D:\LedgR\LedgR_Data so desktop files never touch C:.
      final base = exeDir.toUpperCase().startsWith('D:') &&
              !exeDir.toLowerCase().contains(r'\dev\flutter')
          ? p.join(exeDir, 'ledgr_data')
          : r'D:\LedgR\LedgR_Data';
      final dir = Directory(base);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }

    // Android & iOS store app-private files inside the device's internal sandbox
    final appDocDir = await getApplicationSupportDirectory();
    if (!await appDocDir.exists()) {
      await appDocDir.create(recursive: true);
    }
    return appDocDir;
  }

  Future<Directory> resolveBackupsDirectory() async {
    if (customBackupsDir != null) {
      final d = Directory(customBackupsDir!);
      if (!await d.exists()) await d.create(recursive: true);
      return d;
    }
    final dataDir = await resolveDataDirectory();
    final backups = Directory(p.join(dataDir.path, 'backups'));
    if (!await backups.exists()) {
      await backups.create(recursive: true);
    }
    return backups;
  }

  Future<Database> open() async {
    if (_db != null && _db!.isOpen) return _db!;
    _ensureDesktopFfi();

    final String path;
    if (customDbPath != null) {
      path = customDbPath!;
      if (path != inMemoryDatabasePath) {
        await Directory(p.dirname(path)).create(recursive: true);
      }
    } else if (Platform.isAndroid) {
      final dbDir = await getDatabasesPath();
      path = p.join(dbDir, dbFileName);
    } else {
      final dir = await resolveDataDirectory();
      path = p.join(dir.path, dbFileName);
    }

    _db = await openDatabase(
      path,
      version: dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        if (path != inMemoryDatabasePath) {
          await db.rawQuery('PRAGMA journal_mode = WAL');
        }
      },
      onCreate: _onCreateSchema,
    );

    await _ensureSeeded(_db!);
    return _db!;
  }

  Future<void> close() async {
    _closing = true;
    final op = _activeOp;
    if (op != null) {
      try {
        await op;
      } catch (_) {}
    }
    await _db?.close();
    _db = null;
  }

  Future<void> _onCreateSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE ledgers (
        id TEXT PRIMARY KEY,
        idx INTEGER NOT NULL,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        base_currency TEXT NOT NULL,
        is_primary INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        ledger_id TEXT NOT NULL,
        code TEXT NOT NULL,
        name TEXT NOT NULL,
        account_group TEXT NOT NULL,
        currency TEXT NOT NULL,
        opening_balance REAL NOT NULL DEFAULT 0,
        opening_type TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_accounts_ledger ON accounts(ledger_id)');

    await db.execute('''
      CREATE TABLE vouchers (
        id TEXT PRIMARY KEY,
        ledger_id TEXT NOT NULL,
        voucher_no TEXT NOT NULL,
        date TEXT NOT NULL,
        type TEXT NOT NULL,
        account_id TEXT NOT NULL,
        narration TEXT NOT NULL DEFAULT '',
        currency TEXT NOT NULL,
        exchange_rate REAL NOT NULL DEFAULT 1,
        debit REAL NOT NULL DEFAULT 0,
        credit REAL NOT NULL DEFAULT 0,
        base_debit REAL NOT NULL DEFAULT 0,
        base_credit REAL NOT NULL DEFAULT 0,
        attachment_url TEXT,
        status TEXT NOT NULL DEFAULT 'Active',
        reversed_by_voucher_id TEXT,
        reversed_by_voucher_no TEXT,
        reversal_of_voucher_id TEXT,
        reversal_of_voucher_no TEXT,
        created_by TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted_at TEXT,
        deleted_by TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_vouchers_ledger_date ON vouchers(ledger_id, deleted_at, date)',
    );
    await db.execute('CREATE INDEX idx_vouchers_account ON vouchers(account_id)');

    await db.execute('''
      CREATE TABLE users (
        username TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        role TEXT NOT NULL,
        pin TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE audit_logs (
        id TEXT PRIMARY KEY,
        timestamp TEXT NOT NULL,
        username TEXT NOT NULL,
        role TEXT NOT NULL,
        action TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        ledger_id TEXT,
        summary TEXT NOT NULL,
        before_json TEXT,
        after_json TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_audit_timestamp ON audit_logs(timestamp DESC)');

    await db.execute('''
      CREATE TABLE app_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        schema_version INTEGER NOT NULL,
        settings_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_tombstones (
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        deleted_at TEXT NOT NULL,
        PRIMARY KEY (entity_type, entity_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_queue (
        queue_id TEXT PRIMARY KEY,
        op_type TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        status TEXT NOT NULL DEFAULT 'pending'
      )
    ''');

    await db.execute('''
      CREATE TABLE undo_snapshots (
        undo_id TEXT PRIMARY KEY,
        label TEXT NOT NULL,
        before_state_json TEXT NOT NULL,
        related_queue_id TEXT,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _ensureSeeded(Database db) async {
    final rows = await db.query('app_settings', where: 'id = 1');
    if (rows.isNotEmpty) return;
    final initial = DefaultSeedData.createInitial();
    await replaceFullState(initial, dbOverride: db);
  }

  Future<ErpDatabaseState> loadFullState() async {
    final db = await open();
    final settingsRows = await db.query('app_settings', where: 'id = 1');
    final schemaVersion = settingsRows.isNotEmpty
        ? ((settingsRows.first['schema_version'] as int?) ??
            ErpDatabaseState.currentSchemaVersion)
        : ErpDatabaseState.currentSchemaVersion;
    final settings = settingsRows.isNotEmpty
        ? ErpSettings.fromJson(
            jsonDecode((settingsRows.first['settings_json'] ?? '{}').toString())
                as Map<String, dynamic>,
          )
        : DefaultSeedData.createInitial().settings;

    final userRows = await db.query('users');
    final users = userRows
        .map(
          (r) => UserAccount(
            username: (r['username'] ?? '').toString(),
            displayName: (r['display_name'] ?? '').toString(),
            role: (r['role'] ?? 'admin').toString().toUserRole(),
            pin: (r['pin'] ?? '1234').toString(),
          ),
        )
        .toList();

    final ledgerRows = await db.query('ledgers', orderBy: 'idx ASC');
    final ledgers = ledgerRows
        .map(
          (r) => Ledger(
            id: (r['id'] ?? '').toString(),
            index: (r['idx'] as int?) ?? 1,
            name: (r['name'] ?? '').toString(),
            description: (r['description'] ?? '').toString(),
            baseCurrency: (r['base_currency'] ?? 'THB').toString().toCurrencyCode(),
            isPrimary: (r['is_primary'] as int?) == 1,
            createdAt: (r['created_at'] ?? '').toString(),
            updatedAt: (r['updated_at'] ?? '').toString(),
          ),
        )
        .toList();

    final accRows = await db.query('accounts', orderBy: 'code ASC');
    final accounts = accRows
        .map(
          (r) => Account(
            id: (r['id'] ?? '').toString(),
            ledgerId: (r['ledger_id'] ?? '').toString(),
            code: (r['code'] ?? '').toString(),
            name: (r['name'] ?? '').toString(),
            group: (r['account_group'] ?? 'Asset').toString().toAccountGroup(),
            currency: (r['currency'] ?? 'THB').toString().toCurrencyCode(),
            openingBalance: ((r['opening_balance'] as num?) ?? 0).toDouble().abs(),
            openingType: (r['opening_type'] ?? 'Dr').toString().toBalanceSide(),
            isActive: (r['is_active'] as int?) != 0,
            createdAt: (r['created_at'] ?? '').toString(),
            updatedAt: r['updated_at']?.toString(),
          ),
        )
        .toList();

    final voucherRows = await db.query('vouchers');
    final vouchers = voucherRows
        .map(
          (r) => Voucher(
            id: (r['id'] ?? '').toString(),
            ledgerId: (r['ledger_id'] ?? '').toString(),
            voucherNo: (r['voucher_no'] ?? '').toString(),
            date: (r['date'] ?? '').toString(),
            type: (r['type'] ?? 'Payment').toString().toVoucherType(),
            accountId: (r['account_id'] ?? '').toString(),
            narration: (r['narration'] ?? '').toString(),
            currency: (r['currency'] ?? 'THB').toString().toCurrencyCode(),
            exchangeRate: ((r['exchange_rate'] as num?) ?? 1).toDouble(),
            debit: ((r['debit'] as num?) ?? 0).toDouble(),
            credit: ((r['credit'] as num?) ?? 0).toDouble(),
            baseDebit: ((r['base_debit'] as num?) ?? 0).toDouble(),
            baseCredit: ((r['base_credit'] as num?) ?? 0).toDouble(),
            attachmentUrl: r['attachment_url']?.toString(),
            status: (r['status'] ?? 'Active').toString().toVoucherStatus(),
            reversedByVoucherId: r['reversed_by_voucher_id']?.toString(),
            reversedByVoucherNo: r['reversed_by_voucher_no']?.toString(),
            reversalOfVoucherId: r['reversal_of_voucher_id']?.toString(),
            reversalOfVoucherNo: r['reversal_of_voucher_no']?.toString(),
            createdBy: (r['created_by'] ?? 'admin').toString(),
            createdAt: (r['created_at'] ?? '').toString(),
            updatedAt: (r['updated_at'] ?? '').toString(),
            deletedAt: r['deleted_at']?.toString(),
            deletedBy: r['deleted_by']?.toString(),
          ),
        )
        .toList();

    final auditRows = await db.query('audit_logs', orderBy: 'timestamp DESC', limit: 500);
    final auditLogs = auditRows
        .map(
          (r) => AuditLogEntry(
            id: (r['id'] ?? '').toString(),
            timestamp: (r['timestamp'] ?? '').toString(),
            username: (r['username'] ?? '').toString(),
            role: (r['role'] ?? 'admin').toString().toUserRole(),
            action: (r['action'] ?? 'SYSTEM').toString(),
            entityType: (r['entity_type'] ?? 'System').toString(),
            entityId: (r['entity_id'] ?? '').toString(),
            ledgerId: r['ledger_id']?.toString(),
            summary: (r['summary'] ?? '').toString(),
            before: r['before_json'] != null
                ? Map<String, dynamic>.from(jsonDecode(r['before_json'].toString()) as Map)
                : null,
            after: r['after_json'] != null
                ? Map<String, dynamic>.from(jsonDecode(r['after_json'].toString()) as Map)
                : null,
          ),
        )
        .toList();

    final tombRows = await db.query('sync_tombstones');
    final ledgerTombs = <String, String>{};
    final accountTombs = <String, String>{};
    final voucherTombs = <String, String>{};
    String? epochAt;
    for (final r in tombRows) {
      final type = (r['entity_type'] ?? '').toString();
      final id = (r['entity_id'] ?? '').toString();
      final ts = (r['deleted_at'] ?? '').toString();
      if (type == 'ledgers') {
        ledgerTombs[id] = ts;
      } else if (type == 'accounts') {
        accountTombs[id] = ts;
      } else if (type == 'vouchers') {
        voucherTombs[id] = ts;
      } else if (type == '_epoch') {
        epochAt = ts;
      }
    }

    return ErpDatabaseState(
      schemaVersion: schemaVersion,
      users: users,
      settings: settings,
      ledgers: ledgers,
      accounts: accounts,
      vouchers: vouchers,
      auditLogs: auditLogs,
      syncTombstones: SyncTombstones(
        ledgers: ledgerTombs,
        accounts: accountTombs,
        vouchers: voucherTombs,
        epochAt: epochAt,
      ),
    );
  }

  /// Writes the entire normalized ErpDatabaseState inside an atomic SQLite transaction,
  /// optionally enqueuing a persistent sync_queue entry and saving a pre-change UNDO snapshot.
  Future<void> replaceFullState(
    ErpDatabaseState state, {
    Database? dbOverride,
    SyncQueueItem? enqueueItem,
    UndoSnapshotRecord? undoRecord,
  }) async {
    if (_closing && dbOverride == null) return;
    final db = dbOverride ?? await open();
    if (!db.isOpen) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final future = db.transaction((txn) async {
      await txn.delete('ledgers');
      await txn.delete('accounts');
      await txn.delete('vouchers');
      await txn.delete('users');
      await txn.delete('audit_logs');
      await txn.delete('sync_tombstones');

      final batch = txn.batch();

      batch.insert(
        'app_settings',
        {
          'id': 1,
          'schema_version': state.schemaVersion,
          'settings_json': jsonEncode(state.settings.toJson()),
          'updated_at': state.settings.settingsUpdatedAt ?? nowIso,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      for (final u in state.users) {
        batch.insert('users', {
          'username': u.username,
          'display_name': u.displayName,
          'role': u.role.name,
          'pin': u.pin,
        });
      }

      for (final l in state.ledgers) {
        batch.insert('ledgers', {
          'id': l.id,
          'idx': l.index,
          'name': l.name,
          'description': l.description,
          'base_currency': l.baseCurrency.name,
          'is_primary': l.isPrimary ? 1 : 0,
          'created_at': l.createdAt,
          'updated_at': l.updatedAt,
        });
      }

      for (final a in state.accounts) {
        batch.insert('accounts', {
          'id': a.id,
          'ledger_id': a.ledgerId,
          'code': a.code,
          'name': a.name,
          'account_group': a.group.name,
          'currency': a.currency.name,
          'opening_balance': a.openingBalance,
          'opening_type': a.openingType.name,
          'is_active': a.isActive ? 1 : 0,
          'created_at': a.createdAt,
          'updated_at': a.updatedAt,
        });
      }

      for (final v in state.vouchers) {
        batch.insert('vouchers', {
          'id': v.id,
          'ledger_id': v.ledgerId,
          'voucher_no': v.voucherNo,
          'date': v.date,
          'type': v.type.name,
          'account_id': v.accountId,
          'narration': v.narration,
          'currency': v.currency.name,
          'exchange_rate': v.exchangeRate,
          'debit': v.debit,
          'credit': v.credit,
          'base_debit': v.baseDebit,
          'base_credit': v.baseCredit,
          'attachment_url': v.attachmentUrl,
          'status': v.status.name,
          'reversed_by_voucher_id': v.reversedByVoucherId,
          'reversed_by_voucher_no': v.reversedByVoucherNo,
          'reversal_of_voucher_id': v.reversalOfVoucherId,
          'reversal_of_voucher_no': v.reversalOfVoucherNo,
          'created_by': v.createdBy,
          'created_at': v.createdAt,
          'updated_at': v.updatedAt,
          'deleted_at': v.deletedAt,
          'deleted_by': v.deletedBy,
        });
      }

      for (final a in state.auditLogs.take(500)) {
        batch.insert('audit_logs', {
          'id': a.id,
          'timestamp': a.timestamp,
          'username': a.username,
          'role': a.role.name,
          'action': a.action,
          'entity_type': a.entityType,
          'entity_id': a.entityId,
          'ledger_id': a.ledgerId,
          'summary': a.summary,
          'before_json': a.before != null ? jsonEncode(a.before) : null,
          'after_json': a.after != null ? jsonEncode(a.after) : null,
        });
      }

      final tombs = state.syncTombstones;
      if (tombs != null) {
        for (final e in tombs.ledgers.entries) {
          batch.insert('sync_tombstones', {
            'entity_type': 'ledgers',
            'entity_id': e.key,
            'deleted_at': e.value,
          });
        }
        for (final e in tombs.accounts.entries) {
          batch.insert('sync_tombstones', {
            'entity_type': 'accounts',
            'entity_id': e.key,
            'deleted_at': e.value,
          });
        }
        for (final e in tombs.vouchers.entries) {
          batch.insert('sync_tombstones', {
            'entity_type': 'vouchers',
            'entity_id': e.key,
            'deleted_at': e.value,
          });
        }
        if (tombs.epochAt != null && tombs.epochAt!.isNotEmpty) {
          batch.insert('sync_tombstones', {
            'entity_type': '_epoch',
            'entity_id': '_epoch',
            'deleted_at': tombs.epochAt!,
          });
        }
      }

      if (enqueueItem != null) {
        batch.insert(
          'sync_queue',
          {
            'queue_id': enqueueItem.queueId,
            'op_type': enqueueItem.opType,
            'entity_type': enqueueItem.entityType,
            'entity_id': enqueueItem.entityId,
            'payload_json': enqueueItem.payloadJson,
            'created_at': enqueueItem.createdAt,
            'retry_count': enqueueItem.retryCount,
            'last_error': enqueueItem.lastError,
            'status': enqueueItem.status,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (undoRecord != null) {
        batch.insert(
          'undo_snapshots',
          {
            'undo_id': undoRecord.undoId,
            'label': undoRecord.label,
            'before_state_json': jsonEncode(undoRecord.beforeState.toJson()),
            'related_queue_id': undoRecord.relatedQueueId,
            'created_at': undoRecord.createdAt,
            'expires_at': undoRecord.expiresAt,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await batch.commit(noResult: true);
    });
    _activeOp = future;
    try {
      await future;
    } finally {
      if (identical(_activeOp, future)) _activeOp = null;
    }
  }

  Future<List<SyncQueueItem>> getPendingSyncQueue() async {
    final db = await open();
    final rows = await db.query(
      'sync_queue',
      orderBy: 'created_at ASC',
    );
    return rows.map(SyncQueueItem.fromRow).toList();
  }

  Future<int> getPendingQueueCount() async {
    final db = await open();
    final res = await db.rawQuery('SELECT COUNT(*) as cnt FROM sync_queue');
    return (res.first['cnt'] as int?) ?? 0;
  }

  Future<void> markQueueItemSyncing(String queueId) async {
    final db = await open();
    await db.update(
      'sync_queue',
      {'status': 'syncing'},
      where: 'queue_id = ?',
      whereArgs: [queueId],
    );
  }

  Future<void> markQueueItemFailed(String queueId, String error) async {
    final db = await open();
    await db.rawUpdate(
      'UPDATE sync_queue SET status = ?, retry_count = retry_count + 1, last_error = ? WHERE queue_id = ?',
      ['failed', error, queueId],
    );
  }

  Future<void> deleteQueueItem(String queueId) async {
    final db = await open();
    await db.delete('sync_queue', where: 'queue_id = ?', whereArgs: [queueId]);
  }

  Future<void> clearAllQueueItems() async {
    final db = await open();
    await db.delete('sync_queue');
  }

  /// Restores an UNDO snapshot: replaces database with `beforeState` and cancels
  /// the associated `sync_queue` entry if it has not been pushed yet. Returns
  /// true if the queue entry was cancelled pre-push (meaning zero cloud push needed).
  Future<bool> applyUndoSnapshot(String undoId) async {
    final db = await open();
    final rows = await db.query(
      'undo_snapshots',
      where: 'undo_id = ?',
      whereArgs: [undoId],
      limit: 1,
    );
    if (rows.isEmpty) return true;

    final row = rows.first;
    final relatedQueueId = row['related_queue_id']?.toString();
    final beforeJson = (row['before_state_json'] ?? '{}').toString();
    final beforeState = ErpDatabaseState.fromJson(
      jsonDecode(beforeJson) as Map<String, dynamic>,
    );

    var cancelledInQueue = false;
    if (relatedQueueId != null && relatedQueueId.isNotEmpty) {
      final deleted = await db.delete(
        'sync_queue',
        where: 'queue_id = ? AND status != ?',
        whereArgs: [relatedQueueId, 'syncing'],
      );
      cancelledInQueue = deleted > 0;
    }

    await replaceFullState(
      beforeState,
      enqueueItem: cancelledInQueue
          ? null
          : SyncQueueItem(
              queueId: 'undo-${DateTime.now().microsecondsSinceEpoch}',
              opType: 'MERGE_PUSH',
              entityType: 'System',
              entityId: undoId,
              payloadJson: '{}',
              createdAt: DateTime.now().toUtc().toIso8601String(),
              retryCount: 0,
              status: 'pending',
            ),
    );
    await db.delete('undo_snapshots', where: 'undo_id = ?', whereArgs: [undoId]);
    return cancelledInQueue;
  }

  Future<void> writeRollingBackup(ErpDatabaseState state, String reason) async {
    final backupsDir = await resolveBackupsDirectory();
    final now = DateTime.now();
    String pad(int n) => n.toString().padLeft(2, '0');
    final stamp =
        '${now.year}-${pad(now.month)}-${pad(now.day)}_${pad(now.hour)}-${pad(now.minute)}-${pad(now.second)}';
    final safeReason = reason
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final label = safeReason.isEmpty ? 'auto' : safeReason.substring(0, safeReason.length.clamp(0, 24));
    final fileName = 'ledgr-$label-$stamp.json';
    final file = File(p.join(backupsDir.path, fileName));
    await file.writeAsString(state.toPrettyJson());

    final files = backupsDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    if (files.length > maxRollingBackups) {
      for (final stale in files.sublist(maxRollingBackups)) {
        try {
          await stale.delete();
        } catch (_) {}
      }
    }
  }

  Future<List<RollingBackupMeta>> listRollingBackups() async {
    final backupsDir = await resolveBackupsDirectory();
    final files = backupsDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    return files.map((f) {
      final stat = f.statSync();
      return RollingBackupMeta(
        fileName: p.basename(f.path),
        createdAt: stat.modified.toUtc().toIso8601String(),
        sizeBytes: stat.size,
        reason: 'snapshot',
      );
    }).toList();
  }
}
