import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';

class SyncMergeStats {
  final int ledgersAdded;
  final int ledgersUpdated;
  final int ledgersDeleted;
  final int accountsAdded;
  final int accountsUpdated;
  final int accountsDeleted;
  final int vouchersAdded;
  final int vouchersUpdated;
  final int vouchersDeleted;
  final int vouchersPurged;
  final int vouchersRenumbered;
  final int duplicateWarnings;
  final int settingsUpdated;
  final int totalChanges;

  const SyncMergeStats({
    this.ledgersAdded = 0,
    this.ledgersUpdated = 0,
    this.ledgersDeleted = 0,
    this.accountsAdded = 0,
    this.accountsUpdated = 0,
    this.accountsDeleted = 0,
    this.vouchersAdded = 0,
    this.vouchersUpdated = 0,
    this.vouchersDeleted = 0,
    this.vouchersPurged = 0,
    this.vouchersRenumbered = 0,
    this.duplicateWarnings = 0,
    this.settingsUpdated = 0,
    this.totalChanges = 0,
  });
}

class SyncMergeResult {
  final ErpDatabaseState mergedState;
  final SyncMergeStats stats;
  final List<SyncDuplicateGroup> duplicateGroups;

  const SyncMergeResult({
    required this.mergedState,
    required this.stats,
    required this.duplicateGroups,
  });
}

class ReconcileResult {
  final List<Voucher> vouchers;
  final int renumberedCount;

  const ReconcileResult({
    required this.vouchers,
    required this.renumberedCount,
  });
}

/// Exact port of ledgr_desktop/src/services/sync/gmailSyncMerge.ts:
/// - 120-day syncTombstones + epochAt reset guard
/// - Collision auto-re-ID on concurrent new ledgers
/// - 2-pass deterministic voucher number reconciliation
/// - Duplicate voucher content detection
class SyncMerger {
  SyncMerger._();

  static const int tombstoneRetentionDays = 120;

  static String _ledgerRevisionTs(Ledger l) => l.updatedAt.isNotEmpty ? l.updatedAt : l.createdAt;

  static String _accountRevisionTs(Account a) =>
      (a.updatedAt != null && a.updatedAt!.isNotEmpty) ? a.updatedAt! : a.createdAt;

  static String _voucherRevisionTs(Voucher v) {
    final upd = v.updatedAt.isNotEmpty ? v.updatedAt : v.createdAt;
    if (v.deletedAt != null && v.deletedAt!.isNotEmpty && v.deletedAt!.compareTo(upd) > 0) {
      return v.deletedAt!;
    }
    return upd;
  }

  static int _parseLedgerSeq(String id) {
    final match = RegExp(r'^LED-(\d+)$', caseSensitive: false).firstMatch(id.trim());
    return match != null ? (int.tryParse(match.group(1)!) ?? 0) : 0;
  }

  static Map<String, String> _mergeTombstoneRecord(
    Map<String, String>? localRec,
    Map<String, String>? remoteRec,
    String cutoffIso,
  ) {
    final merged = <String, String>{};
    for (final src in [localRec, remoteRec]) {
      if (src == null) continue;
      for (final e in src.entries) {
        if (e.value.isEmpty || e.value.compareTo(cutoffIso) < 0) continue;
        final existing = merged[e.key];
        if (existing == null || e.value.compareTo(existing) > 0) {
          merged[e.key] = e.value;
        }
      }
    }
    return merged;
  }

  static ({String prefix, int seq})? _parseVoucherPrefixAndSeq(String voucherNo) {
    final match = RegExp(r'^([A-Z]+)-(\d+)$').firstMatch(voucherNo.trim());
    if (match == null) return null;
    final seq = int.tryParse(match.group(2)!) ?? 0;
    return (prefix: match.group(1)!, seq: seq);
  }

  static String _inferPrefix(Voucher v) {
    if (v.status == VoucherStatus.Reversal || (v.reversalOfVoucherId?.isNotEmpty ?? false)) {
      return 'REV';
    }
    return AccountingEngine.voucherPrefix(v.type);
  }

  static ReconcileResult reconcileVoucherNumbers(List<Voucher> vouchers) {
    if (vouchers.length <= 1) {
      return ReconcileResult(vouchers: vouchers, renumberedCount: 0);
    }

    final sorted = [...vouchers]..sort((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        if (c != 0) return c;
        return a.id.compareTo(b.id);
      });

    final usedByLedger = <String, Set<String>>{};
    final maxSeqByLedgerPrefix = <String, int>{};

    Set<String> getUsedSet(String ledgerId) =>
        usedByLedger.putIfAbsent(ledgerId, () => <String>{});

    for (final v in sorted) {
      final parsed = _parseVoucherPrefixAndSeq(v.voucherNo);
      if (parsed != null) {
        final key = '${v.ledgerId}::${parsed.prefix}';
        final cur = maxSeqByLedgerPrefix[key] ?? 0;
        if (parsed.seq > cur) maxSeqByLedgerPrefix[key] = parsed.seq;
      }
    }

    final collidingIds = <String>{};
    final resolvedNoById = <String, String>{};

    // Pass 1: First occurrence owns the voucherNo
    for (final v in sorted) {
      final used = getUsedSet(v.ledgerId);
      final norm = v.voucherNo.trim();
      if (!used.contains(norm)) {
        used.add(norm);
        resolvedNoById[v.id] = norm;
      } else {
        collidingIds.add(v.id);
      }
    }

    if (collidingIds.isEmpty) {
      return ReconcileResult(vouchers: vouchers, renumberedCount: 0);
    }

    var renumberedCount = 0;

    // Pass 2: Assign deterministic next sequence to collisions
    for (final v in sorted) {
      if (!collidingIds.contains(v.id)) continue;
      final used = getUsedSet(v.ledgerId);
      final parsed = _parseVoucherPrefixAndSeq(v.voucherNo);
      final prefix = parsed?.prefix ?? _inferPrefix(v);
      final seqKey = '${v.ledgerId}::$prefix';
      var nextSeq = (maxSeqByLedgerPrefix[seqKey] ?? 0) + 1;
      var candidate = '$prefix-${nextSeq.toString().padLeft(4, '0')}';
      while (used.contains(candidate)) {
        nextSeq += 1;
        candidate = '$prefix-${nextSeq.toString().padLeft(4, '0')}';
      }
      maxSeqByLedgerPrefix[seqKey] = nextSeq;
      used.add(candidate);
      resolvedNoById[v.id] = candidate;
      renumberedCount += 1;
    }

    final updated = vouchers.map((v) {
      final nextNo = resolvedNoById[v.id] ?? v.voucherNo;
      final nextRevBy = v.reversedByVoucherId != null
          ? (resolvedNoById[v.reversedByVoucherId!] ?? v.reversedByVoucherNo)
          : v.reversedByVoucherNo;
      final nextRevOf = v.reversalOfVoucherId != null
          ? (resolvedNoById[v.reversalOfVoucherId!] ?? v.reversalOfVoucherNo)
          : v.reversalOfVoucherNo;

      if (nextNo == v.voucherNo &&
          nextRevBy == v.reversedByVoucherNo &&
          nextRevOf == v.reversalOfVoucherNo) {
        return v;
      }
      return v.copyWith(
        voucherNo: nextNo,
        reversedByVoucherNo: nextRevBy,
        reversalOfVoucherNo: nextRevOf,
      );
    }).toList();

    return ReconcileResult(vouchers: updated, renumberedCount: renumberedCount);
  }

  static String buildVoucherContentFingerprint(Voucher v) {
    final normNarration = v.narration.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return [
      v.ledgerId,
      v.date,
      v.type.name,
      v.accountId,
      v.currency.name,
      v.debit.toStringAsFixed(2),
      v.credit.toStringAsFixed(2),
      normNarration,
    ].join('::');
  }

  static List<SyncDuplicateGroup> findDuplicateVoucherGroups(
    ErpDatabaseState state, {
    Set<String>? touchedIds,
  }) {
    final ledgerNameById = {for (final l in state.ledgers) l.id: l.name};
    final accountById = {for (final a in state.accounts) a.id: a};
    final byFingerprint = <String, List<Voucher>>{};

    for (final v in state.vouchers) {
      if (v.isDeleted || v.status != VoucherStatus.Active) continue;
      final fp = buildVoucherContentFingerprint(v);
      byFingerprint.putIfAbsent(fp, () => <Voucher>[]).add(v);
    }

    final groups = <SyncDuplicateGroup>[];
    for (final entry in byFingerprint.entries) {
      final list = entry.value;
      if (list.length < 2) continue;
      if (touchedIds != null && !list.any((v) => touchedIds.contains(v.id))) {
        continue;
      }

      final sorted = [...list]..sort((a, b) {
          final c = a.createdAt.compareTo(b.createdAt);
          if (c != 0) return c;
          return a.id.compareTo(b.id);
        });
      final first = sorted.first;
      final acc = accountById[first.accountId];
      final pairKey = (sorted.map((v) => v.id).toList()..sort()).join('|');

      groups.add(
        SyncDuplicateGroup(
          pairKey: pairKey,
          fingerprint: entry.key,
          ledgerId: first.ledgerId,
          ledgerName: ledgerNameById[first.ledgerId] ?? first.ledgerId,
          accountId: first.accountId,
          accountLabel: acc != null ? '${acc.code} · ${acc.name}' : first.accountId,
          date: first.date,
          type: first.type,
          currency: first.currency,
          debit: first.debit,
          credit: first.credit,
          narration: first.narration,
          vouchers: sorted,
        ),
      );
    }

    groups.sort((a, b) => b.date.compareTo(a.date));
    return groups;
  }

  static ErpDatabaseState sanitizeForSyncTransfer(ErpDatabaseState state) {
    return state.copyWith(
      settings: state.settings.copyWith(clearGmailSync: true),
    );
  }

  static SyncMergeResult mergeDatabaseStates(
    ErpDatabaseState local,
    ErpDatabaseState remote, {
    DateTime? now,
  }) {
    var ledgersAdded = 0;
    var ledgersUpdated = 0;
    var ledgersDeleted = 0;
    var accountsAdded = 0;
    var accountsUpdated = 0;
    var accountsDeleted = 0;
    var vouchersAdded = 0;
    var vouchersUpdated = 0;
    var vouchersDeleted = 0;
    var vouchersPurged = 0;
    var settingsUpdated = 0;

    final localEpoch = local.syncTombstones?.epochAt ?? '';
    final remoteEpoch = remote.syncTombstones?.epochAt ?? '';

    // Newer peer reset/restore epoch supersedes stale local records
    if (remoteEpoch.isNotEmpty &&
        (localEpoch.isEmpty || remoteEpoch.compareTo(localEpoch) > 0)) {
      final reconciledRemote = reconcileVoucherNumbers(remote.vouchers);
      final merged = ErpDatabaseState(
        schemaVersion: local.schemaVersion > remote.schemaVersion
            ? local.schemaVersion
            : remote.schemaVersion,
        users: local.users,
        settings: remote.settings.copyWith(
          theme: local.settings.theme,
          sync: local.settings.sync,
          gmailSync: local.settings.gmailSync,
          updateChannel: local.settings.updateChannel,
        ),
        ledgers: remote.ledgers,
        accounts: remote.accounts,
        vouchers: reconciledRemote.vouchers,
        auditLogs: remote.auditLogs,
        syncTombstones: remote.syncTombstones,
      );
      final changes = (remote.ledgers.length + remote.accounts.length + remote.vouchers.length)
          .clamp(1, 1 << 30);
      return SyncMergeResult(
        mergedState: merged,
        stats: SyncMergeStats(
          ledgersUpdated: remote.ledgers.length,
          accountsUpdated: remote.accounts.length,
          vouchersUpdated: remote.vouchers.length,
          vouchersRenumbered: reconciledRemote.renumberedCount,
          settingsUpdated: 1,
          totalChanges: changes,
        ),
        duplicateGroups: const [],
      );
    }

    if (localEpoch.isNotEmpty &&
        (remoteEpoch.isEmpty || localEpoch.compareTo(remoteEpoch) > 0)) {
      return SyncMergeResult(
        mergedState: local,
        stats: const SyncMergeStats(),
        duplicateGroups: const [],
      );
    }

    final refNow = now ?? DateTime.now().toUtc();
    final cutoffIso =
        refNow.subtract(const Duration(days: tombstoneRetentionDays)).toIso8601String();

    final ledgerTombs = _mergeTombstoneRecord(
      local.syncTombstones?.ledgers,
      remote.syncTombstones?.ledgers,
      cutoffIso,
    );
    final accountTombs = _mergeTombstoneRecord(
      local.syncTombstones?.accounts,
      remote.syncTombstones?.accounts,
      cutoffIso,
    );
    final voucherTombs = _mergeTombstoneRecord(
      local.syncTombstones?.vouchers,
      remote.syncTombstones?.vouchers,
      cutoffIso,
    );
    final mergedEpoch = localEpoch.isNotEmpty
        ? localEpoch
        : (remoteEpoch.isNotEmpty ? remoteEpoch : null);

    // 1. Merge Ledgers
    final ledgerMap = <String, Ledger>{};
    for (final l in local.ledgers) {
      final delTs = (!l.isPrimary && l.id != 'LED-01') ? ledgerTombs[l.id] : null;
      if (delTs != null && delTs.compareTo(_ledgerRevisionTs(l)) >= 0) {
        ledgersDeleted += 1;
        continue;
      }
      ledgerMap[l.id] = l;
    }

    var maxLedgerIdx = 1;
    for (final l in ledgerMap.values) {
      if (l.index > maxLedgerIdx) maxLedgerIdx = l.index;
      final seq = _parseLedgerSeq(l.id);
      if (seq > maxLedgerIdx) maxLedgerIdx = seq;
    }
    for (final id in ledgerTombs.keys) {
      final seq = _parseLedgerSeq(id);
      if (seq > maxLedgerIdx) maxLedgerIdx = seq;
    }

    final localLedgerIdRemap = <String, String>{};
    final remoteLedgerIdRemap = <String, String>{};

    for (final r in remote.ledgers) {
      final delTs = (!r.isPrimary && r.id != 'LED-01') ? ledgerTombs[r.id] : null;
      if (delTs != null && delTs.compareTo(_ledgerRevisionTs(r)) >= 0) {
        continue;
      }

      final existing = ledgerMap[r.id];
      if (existing == null) {
        ledgerMap[r.id] = r;
        if (r.index > maxLedgerIdx) maxLedgerIdx = r.index;
        final seq = _parseLedgerSeq(r.id);
        if (seq > maxLedgerIdx) maxLedgerIdx = seq;
        ledgersAdded += 1;
      } else if (!existing.isPrimary &&
          !r.isPrimary &&
          existing.id != 'LED-01' &&
          existing.createdAt.isNotEmpty &&
          r.createdAt.isNotEmpty &&
          existing.createdAt != r.createdAt) {
        final remoteIsEarlier = r.createdAt.compareTo(existing.createdAt) < 0 ||
            (r.createdAt == existing.createdAt && r.name.compareTo(existing.name) < 0);
        maxLedgerIdx += 1;
        final newId = 'LED-${maxLedgerIdx.toString().padLeft(2, '0')}';
        if (remoteIsEarlier) {
          ledgerMap[r.id] = r;
          ledgerMap[newId] = existing.copyWith(id: newId, index: maxLedgerIdx);
          localLedgerIdRemap[existing.id] = newId;
        } else {
          ledgerMap[newId] = r.copyWith(id: newId, index: maxLedgerIdx);
          remoteLedgerIdRemap[r.id] = newId;
        }
        ledgersAdded += 1;
      } else if (_ledgerRevisionTs(r).compareTo(_ledgerRevisionTs(existing)) > 0) {
        ledgerMap[r.id] = r.copyWith(isPrimary: existing.isPrimary || r.isPrimary);
        ledgersUpdated += 1;
      }
    }

    final mergedLedgers = ledgerMap.values.toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    final survivingLedgerIds = {for (final l in mergedLedgers) l.id};

    // 2. Merge Accounts
    final accountMap = <String, Account>{};
    for (final a in local.accounts) {
      final resolvedLed = localLedgerIdRemap[a.ledgerId] ?? a.ledgerId;
      final acc = resolvedLed != a.ledgerId ? a.copyWith(ledgerId: resolvedLed) : a;
      final delTs = accountTombs[acc.id];
      final ledDelTs = ledgerTombs[acc.ledgerId];
      final revTs = _accountRevisionTs(acc);
      if ((delTs != null && delTs.compareTo(revTs) >= 0) ||
          (ledDelTs != null && ledDelTs.compareTo(revTs) >= 0) ||
          !survivingLedgerIds.contains(acc.ledgerId)) {
        accountsDeleted += 1;
        continue;
      }
      accountMap[acc.id] = acc;
    }

    for (final rawAcc in remote.accounts) {
      final resolvedLed = remoteLedgerIdRemap[rawAcc.ledgerId] ?? rawAcc.ledgerId;
      final r = resolvedLed != rawAcc.ledgerId ? rawAcc.copyWith(ledgerId: resolvedLed) : rawAcc;
      final delTs = accountTombs[r.id];
      final ledDelTs = ledgerTombs[r.ledgerId];
      final revTs = _accountRevisionTs(r);
      if ((delTs != null && delTs.compareTo(revTs) >= 0) ||
          (ledDelTs != null && ledDelTs.compareTo(revTs) >= 0) ||
          !survivingLedgerIds.contains(r.ledgerId)) {
        continue;
      }
      final existing = accountMap[r.id];
      if (existing == null) {
        accountMap[r.id] = r;
        accountsAdded += 1;
      } else if (_accountRevisionTs(r).compareTo(_accountRevisionTs(existing)) > 0) {
        accountMap[r.id] = r;
        accountsUpdated += 1;
      }
    }
    final mergedAccounts = accountMap.values.toList();

    // 3. Merge Vouchers
    final voucherMap = <String, Voucher>{};
    for (final rawV in local.vouchers) {
      final resolvedLed = localLedgerIdRemap[rawV.ledgerId] ?? rawV.ledgerId;
      final v = resolvedLed != rawV.ledgerId ? rawV.copyWith(ledgerId: resolvedLed) : rawV;
      final purgeTs = voucherTombs[v.id];
      final ledDelTs = ledgerTombs[v.ledgerId];
      final revTs = _voucherRevisionTs(v);
      if ((purgeTs != null && purgeTs.compareTo(revTs) >= 0) ||
          (ledDelTs != null && ledDelTs.compareTo(revTs) >= 0) ||
          !survivingLedgerIds.contains(v.ledgerId)) {
        vouchersPurged += 1;
        continue;
      }
      voucherMap[v.id] = v;
    }

    final incomingRemoteIds = <String>{};
    for (final rawV in remote.vouchers) {
      final resolvedLed = remoteLedgerIdRemap[rawV.ledgerId] ?? rawV.ledgerId;
      final r = resolvedLed != rawV.ledgerId ? rawV.copyWith(ledgerId: resolvedLed) : rawV;
      final purgeTs = voucherTombs[r.id];
      final ledDelTs = ledgerTombs[r.ledgerId];
      final remoteTs = _voucherRevisionTs(r);
      if ((purgeTs != null && purgeTs.compareTo(remoteTs) >= 0) ||
          (ledDelTs != null && ledDelTs.compareTo(remoteTs) >= 0) ||
          !survivingLedgerIds.contains(r.ledgerId)) {
        continue;
      }

      final existing = voucherMap[r.id];
      if (existing == null) {
        voucherMap[r.id] = r;
        if (!r.isDeleted) {
          incomingRemoteIds.add(r.id);
          vouchersAdded += 1;
        } else {
          vouchersDeleted += 1;
        }
      } else {
        final localTs = _voucherRevisionTs(existing);
        if (remoteTs.compareTo(localTs) > 0) {
          voucherMap[r.id] = r;
          if (r.isDeleted && !existing.isDeleted) {
            vouchersDeleted += 1;
          } else {
            vouchersUpdated += 1;
          }
        }
      }
    }

    final reconciled = reconcileVoucherNumbers(voucherMap.values.toList());
    final mergedVouchers = reconciled.vouchers;

    // 4. Audit Logs union capped 500
    final auditMap = <String, AuditLogEntry>{};
    for (final a in local.auditLogs) {
      auditMap[a.id] = a;
    }
    for (final a in remote.auditLogs) {
      auditMap.putIfAbsent(a.id, () => a);
    }
    final mergedAudits = auditMap.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final cappedAudits = mergedAudits.take(500).toList();

    // 5. Settings merge by settingsUpdatedAt
    final localSettingsTs = local.settings.settingsUpdatedAt ?? '';
    final remoteSettingsTs = remote.settings.settingsUpdatedAt ?? '';
    final remoteNewer = remoteSettingsTs.isNotEmpty &&
        (localSettingsTs.isEmpty || remoteSettingsTs.compareTo(localSettingsTs) > 0);

    var nextCompany = local.settings.companyName;
    var nextBaseCurr = local.settings.baseCurrency;
    var nextPeriodLock = local.settings.periodLockDate;
    var nextRates = Map<CurrencyCode, double>.from(local.settings.defaultRates);
    var nextPresets = List<String>.from(local.settings.customNarrationPresets);
    String? nextSettingsTs = localSettingsTs.isNotEmpty
        ? localSettingsTs
        : (remoteSettingsTs.isNotEmpty ? remoteSettingsTs : null);

    if (remoteNewer) {
      nextCompany = remote.settings.companyName.isNotEmpty
          ? remote.settings.companyName
          : local.settings.companyName;
      nextBaseCurr = remote.settings.baseCurrency;
      nextPeriodLock = remote.settings.periodLockDate;
      nextRates = {
        ...local.settings.defaultRates,
        ...remote.settings.defaultRates,
      };
      nextPresets = List<String>.from(remote.settings.customNarrationPresets);
      nextSettingsTs = remoteSettingsTs;
      settingsUpdated = 1;
    } else if (localSettingsTs.isEmpty && remoteSettingsTs.isEmpty) {
      nextPresets = {
        ...local.settings.customNarrationPresets,
        ...remote.settings.customNarrationPresets,
      }.toList();
    }

    final mergedState = ErpDatabaseState(
      schemaVersion: local.schemaVersion > remote.schemaVersion
          ? local.schemaVersion
          : remote.schemaVersion,
      users: local.users,
      settings: local.settings.copyWith(
        companyName: nextCompany,
        baseCurrency: nextBaseCurr,
        periodLockDate: nextPeriodLock,
        defaultRates: nextRates,
        customNarrationPresets: nextPresets,
        settingsUpdatedAt: nextSettingsTs,
      ),
      ledgers: mergedLedgers,
      accounts: mergedAccounts,
      vouchers: mergedVouchers,
      auditLogs: cappedAudits,
      syncTombstones: (ledgerTombs.isNotEmpty ||
              accountTombs.isNotEmpty ||
              voucherTombs.isNotEmpty ||
              mergedEpoch != null)
          ? SyncTombstones(
              ledgers: ledgerTombs,
              accounts: accountTombs,
              vouchers: voucherTombs,
              epochAt: mergedEpoch,
            )
          : null,
    );

    final dupes = incomingRemoteIds.isNotEmpty
        ? findDuplicateVoucherGroups(mergedState, touchedIds: incomingRemoteIds)
        : const <SyncDuplicateGroup>[];

    final totalChanges = ledgersAdded +
        ledgersUpdated +
        ledgersDeleted +
        accountsAdded +
        accountsUpdated +
        accountsDeleted +
        vouchersAdded +
        vouchersUpdated +
        vouchersDeleted +
        vouchersPurged +
        settingsUpdated;

    return SyncMergeResult(
      mergedState: mergedState,
      stats: SyncMergeStats(
        ledgersAdded: ledgersAdded,
        ledgersUpdated: ledgersUpdated,
        ledgersDeleted: ledgersDeleted,
        accountsAdded: accountsAdded,
        accountsUpdated: accountsUpdated,
        accountsDeleted: accountsDeleted,
        vouchersAdded: vouchersAdded,
        vouchersUpdated: vouchersUpdated,
        vouchersDeleted: vouchersDeleted,
        vouchersPurged: vouchersPurged,
        vouchersRenumbered: reconciled.renumberedCount,
        duplicateWarnings: dupes.length,
        settingsUpdated: settingsUpdated,
        totalChanges: totalChanges,
      ),
      duplicateGroups: dupes,
    );
  }
}
