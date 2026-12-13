import 'package:intl/intl.dart';
import '../models/erp_models.dart';

class AccountingEngine {
  AccountingEngine._();

  static final NumberFormat _numFmt = NumberFormat('#,##0.00', 'en_US');

  static double round2(num value) => ((value.toDouble()) * 100.0).roundToDouble() / 100.0;

  static String formatNumber(num value) => _numFmt.format(round2(value));

  static String formatCurrency(num value, CurrencyCode currency) =>
      '${currency.name} ${formatNumber(value)}';

  static String formatSignedBalance(num signedValue, CurrencyCode currency) {
    final rounded = round2(signedValue);
    final side = rounded >= 0 ? 'Dr' : 'Cr';
    return '${currency.name} ${formatNumber(rounded.abs())} $side';
  }

  static double getAccountOpeningSigned(Account account) {
    final mag = account.openingBalance.abs();
    return round2(account.openingType == BalanceSide.Dr ? mag : -mag);
  }

  static bool isDateLocked(String date, String periodLockDate) {
    if (periodLockDate.trim().isEmpty || date.trim().isEmpty) return false;
    return date.compareTo(periodLockDate) <= 0;
  }

  static String voucherPrefix(VoucherType type, {bool isReversal = false}) {
    if (isReversal) return 'REV';
    switch (type) {
      case VoucherType.Payment:
        return 'PAY';
      case VoucherType.Receipt:
        return 'REC';
      case VoucherType.Contra:
        return 'CON';
      case VoucherType.Journal:
        return 'JRN';
    }
  }

  static String generateNextVoucherNo(
    String ledgerId,
    VoucherType type,
    List<Voucher> vouchers, {
    bool isReversal = false,
  }) {
    final prefix = voucherPrefix(type, isReversal: isReversal);
    final pattern = RegExp('^$prefix-(\\d+)\$');
    var maxSeq = 0;

    for (final v in vouchers) {
      if (v.ledgerId != ledgerId) continue;
      final match = pattern.firstMatch(v.voucherNo);
      if (match != null) {
        final seq = int.tryParse(match.group(1)!) ?? 0;
        if (seq > maxSeq) maxSeq = seq;
      }
    }

    final next = maxSeq + 1;
    return '$prefix-${next.toString().padLeft(4, '0')}';
  }

  static String? sanitizeSafeUrl(String? url) {
    if (url == null) return null;
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      return trimmed;
    }
    return null;
  }

  static ({String fromDate, String toDate}) resolvePeriodPreset(
    PeriodPreset preset, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final today = DateTime(ref.year, ref.month, ref.day);
    switch (preset) {
      case PeriodPreset.today:
        final s = fmt(today);
        return (fromDate: s, toDate: s);
      case PeriodPreset.thisWeek:
        final start = today.subtract(Duration(days: today.weekday - 1));
        final end = start.add(const Duration(days: 6));
        return (fromDate: fmt(start), toDate: fmt(end));
      case PeriodPreset.thisMonth:
        final start = DateTime(today.year, today.month, 1);
        final end = DateTime(today.year, today.month + 1, 0);
        return (fromDate: fmt(start), toDate: fmt(end));
      case PeriodPreset.lastMonth:
        final start = DateTime(today.year, today.month - 1, 1);
        final end = DateTime(today.year, today.month, 0);
        return (fromDate: fmt(start), toDate: fmt(end));
      case PeriodPreset.fy:
        final start = DateTime(today.year, 1, 1);
        final end = DateTime(today.year, 12, 31);
        return (fromDate: fmt(start), toDate: fmt(end));
      case PeriodPreset.all:
        return (fromDate: '', toDate: '');
    }
  }

  static String todayIsoDate([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static LedgerSummary computeLedgerSummary(
    String ledgerId,
    List<Account> accounts,
    List<Voucher> vouchers,
  ) {
    var opening = 0.0;
    var accountCount = 0;
    for (final acc in accounts) {
      if (acc.ledgerId == ledgerId) {
        opening += getAccountOpeningSigned(acc);
        accountCount += 1;
      }
    }

    var totalBaseDebit = 0.0;
    var totalBaseCredit = 0.0;
    var entryCount = 0;

    for (final v in vouchers) {
      if (v.ledgerId != ledgerId || v.isDeleted) continue;
      totalBaseDebit += v.baseDebit;
      totalBaseCredit += v.baseCredit;
      entryCount += 1;
    }

    final closingBalance = round2(opening + totalBaseDebit - totalBaseCredit);
    return LedgerSummary(
      closingBalance: closingBalance,
      closingSide: closingBalance >= 0 ? BalanceSide.Dr : BalanceSide.Cr,
      entryCount: entryCount,
      accountCount: accountCount,
      totalBaseDebit: round2(totalBaseDebit),
      totalBaseCredit: round2(totalBaseCredit),
    );
  }

  static List<Voucher> sortVouchersChronologically(List<Voucher> vouchers) {
    final copy = [...vouchers];
    copy.sort((a, b) {
      final dateCmp = a.date.compareTo(b.date);
      if (dateCmp != 0) return dateCmp;
      final createdCmp = a.createdAt.compareTo(b.createdAt);
      if (createdCmp != 0) return createdCmp;
      return a.voucherNo.compareTo(b.voucherNo);
    });
    return copy;
  }

  static LedgerStatementResult computeLedgerStatement(
    String ledgerId,
    List<Account> accounts,
    List<Voucher> vouchers,
    FilterState filters,
  ) {
    final ledgerAccounts = accounts.where((a) => a.ledgerId == ledgerId).toList();
    final accountMap = {for (final a in ledgerAccounts) a.id: a};

    var openingBalance = 0.0;
    if (filters.accountId != 'ALL') {
      final selected = accountMap[filters.accountId];
      if (selected != null) {
        openingBalance = getAccountOpeningSigned(selected);
      }
    } else {
      for (final acc in ledgerAccounts) {
        openingBalance += getAccountOpeningSigned(acc);
      }
    }

    final ledgerVouchers = sortVouchersChronologically(
      vouchers.where((v) => v.ledgerId == ledgerId && !v.isDeleted).toList(),
    );

    if (filters.fromDate.isNotEmpty) {
      for (final v in ledgerVouchers) {
        if (filters.accountId != 'ALL' && v.accountId != filters.accountId) continue;
        if (v.date.compareTo(filters.fromDate) < 0) {
          openingBalance += v.baseDebit - v.baseCredit;
        }
      }
    }
    openingBalance = round2(openingBalance);

    final searchLower = filters.search.trim().toLowerCase();
    final rows = <LedgerStatementRow>[];
    var running = openingBalance;
    var periodBaseDebit = 0.0;
    var periodBaseCredit = 0.0;

    final currencyVolumeMap = <CurrencyCode, ({double baseVolume, int entryCount})>{};

    for (final v in ledgerVouchers) {
      if (filters.accountId != 'ALL' && v.accountId != filters.accountId) continue;
      if (filters.fromDate.isNotEmpty && v.date.compareTo(filters.fromDate) < 0) continue;
      if (filters.toDate.isNotEmpty && v.date.compareTo(filters.toDate) > 0) continue;
      if (filters.voucherType != 'ALL' && v.type.name != filters.voucherType) continue;

      final acc = accountMap[v.accountId];
      final accountName = acc?.name ?? 'Unknown Account';
      final accountCode = acc?.code ?? '----';
      final accountGroup = acc?.group ?? AccountGroup.Asset;

      if (searchLower.isNotEmpty) {
        final haystack =
            '${v.voucherNo} ${v.date} ${v.type.name} ${v.narration} $accountName $accountCode ${v.currency.name} ${v.debit} ${v.credit} ${v.status.name}'
                .toLowerCase();
        if (!haystack.contains(searchLower)) continue;
      }

      running = round2(running + v.baseDebit - v.baseCredit);
      periodBaseDebit = round2(periodBaseDebit + v.baseDebit);
      periodBaseCredit = round2(periodBaseCredit + v.baseCredit);

      final existing = currencyVolumeMap[v.currency] ?? (baseVolume: 0.0, entryCount: 0);
      currencyVolumeMap[v.currency] = (
        baseVolume: round2(existing.baseVolume + v.baseDebit + v.baseCredit),
        entryCount: existing.entryCount + 1,
      );

      rows.add(
        LedgerStatementRow(
          voucher: v,
          accountName: accountName,
          accountCode: accountCode,
          accountGroup: accountGroup,
          runningBalance: running,
          runningSide: running >= 0 ? BalanceSide.Dr : BalanceSide.Cr,
        ),
      );
    }

    final totalVolume =
        currencyVolumeMap.values.fold<double>(0.0, (sum, item) => sum + item.baseVolume);

    final exposure = currencyVolumeMap.entries
        .map(
          (e) => CurrencyExposureItem(
            currency: e.key,
            baseVolume: e.value.baseVolume,
            entryCount: e.value.entryCount,
            sharePct: totalVolume > 0 ? round2((e.value.baseVolume / totalVolume) * 100.0) : 0.0,
          ),
        )
        .toList()
      ..sort((a, b) => b.baseVolume.compareTo(a.baseVolume));

    return LedgerStatementResult(
      openingBalance: openingBalance,
      openingSide: openingBalance >= 0 ? BalanceSide.Dr : BalanceSide.Cr,
      rows: rows,
      periodBaseDebit: periodBaseDebit,
      periodBaseCredit: periodBaseCredit,
      closingBalance: running,
      closingSide: running >= 0 ? BalanceSide.Dr : BalanceSide.Cr,
      currencyExposure: exposure,
    );
  }

  static TrialBalanceResult computeTrialBalance(
    String ledgerId,
    List<Account> accounts,
    List<Voucher> vouchers,
    String fromDate,
    String toDate, {
    String search = '',
  }) {
    final ledgerAccounts = accounts.where((a) => a.ledgerId == ledgerId).toList()
      ..sort((a, b) => a.code.compareTo(b.code));
    final ledgerVouchers = vouchers.where((v) => v.ledgerId == ledgerId && !v.isDeleted).toList();
    final searchLower = search.trim().toLowerCase();

    final rows = <TrialBalanceRow>[];
    var sumOpenDr = 0.0;
    var sumOpenCr = 0.0;
    var sumPerDr = 0.0;
    var sumPerCr = 0.0;
    var sumCloseDr = 0.0;
    var sumCloseCr = 0.0;

    for (final acc in ledgerAccounts) {
      if (searchLower.isNotEmpty) {
        final text = '${acc.code} ${acc.name} ${acc.group.name} ${acc.currency.name}'.toLowerCase();
        if (!text.contains(searchLower)) continue;
      }

      var openingSigned = getAccountOpeningSigned(acc);
      var periodDr = 0.0;
      var periodCr = 0.0;
      var entryCount = 0;

      for (final v in ledgerVouchers) {
        if (v.accountId != acc.id) continue;
        if (fromDate.isNotEmpty && v.date.compareTo(fromDate) < 0) {
          openingSigned += v.baseDebit - v.baseCredit;
        } else if ((fromDate.isEmpty || v.date.compareTo(fromDate) >= 0) &&
            (toDate.isEmpty || v.date.compareTo(toDate) <= 0)) {
          periodDr += v.baseDebit;
          periodCr += v.baseCredit;
          entryCount += 1;
        }
      }

      openingSigned = round2(openingSigned);
      periodDr = round2(periodDr);
      periodCr = round2(periodCr);
      final closingSigned = round2(openingSigned + periodDr - periodCr);

      final openingDr = openingSigned >= 0 ? openingSigned : 0.0;
      final openingCr = openingSigned < 0 ? openingSigned.abs() : 0.0;
      final closingDr = closingSigned >= 0 ? closingSigned : 0.0;
      final closingCr = closingSigned < 0 ? closingSigned.abs() : 0.0;

      sumOpenDr = round2(sumOpenDr + openingDr);
      sumOpenCr = round2(sumOpenCr + openingCr);
      sumPerDr = round2(sumPerDr + periodDr);
      sumPerCr = round2(sumPerCr + periodCr);
      sumCloseDr = round2(sumCloseDr + closingDr);
      sumCloseCr = round2(sumCloseCr + closingCr);

      rows.add(
        TrialBalanceRow(
          account: acc,
          openingDr: openingDr,
          openingCr: openingCr,
          periodDr: periodDr,
          periodCr: periodCr,
          closingDr: closingDr,
          closingCr: closingCr,
          closingSigned: closingSigned,
          entryCount: entryCount,
        ),
      );
    }

    return TrialBalanceResult(
      rows: rows,
      totals: TrialBalanceTotals(
        openingDr: sumOpenDr,
        openingCr: sumOpenCr,
        periodDr: sumPerDr,
        periodCr: sumPerCr,
        closingDr: sumCloseDr,
        closingCr: sumCloseCr,
      ),
    );
  }

  static DayBookSummary computeDayBook(
    String ledgerId,
    List<Account> accounts,
    List<Voucher> vouchers,
    FilterState filters,
  ) {
    final accountMap = {
      for (final a in accounts)
        if (a.ledgerId == ledgerId) a.id: a,
    };

    final searchLower = filters.search.trim().toLowerCase();
    final sorted = sortVouchersChronologically(
      vouchers.where((v) => v.ledgerId == ledgerId && !v.isDeleted).toList(),
    );

    final byType = {
      VoucherType.Payment: const DayBookTypeBucket(),
      VoucherType.Receipt: const DayBookTypeBucket(),
      VoucherType.Contra: const DayBookTypeBucket(),
      VoucherType.Journal: const DayBookTypeBucket(),
    };

    final rows = <DayBookRow>[];
    var totalBaseDebit = 0.0;
    var totalBaseCredit = 0.0;

    for (final v in sorted) {
      if (filters.accountId != 'ALL' && v.accountId != filters.accountId) continue;
      if (filters.fromDate.isNotEmpty && v.date.compareTo(filters.fromDate) < 0) continue;
      if (filters.toDate.isNotEmpty && v.date.compareTo(filters.toDate) > 0) continue;

      final acc = accountMap[v.accountId];
      final accountName = acc?.name ?? 'Unknown Account';
      final accountCode = acc?.code ?? '----';

      if (searchLower.isNotEmpty) {
        final hay =
            '${v.voucherNo} ${v.date} ${v.type.name} ${v.narration} $accountName $accountCode ${v.currency.name}'
                .toLowerCase();
        if (!hay.contains(searchLower)) continue;
      }

      final cur = byType[v.type]!;
      byType[v.type] = DayBookTypeBucket(
        count: cur.count + 1,
        baseDebit: round2(cur.baseDebit + v.baseDebit),
        baseCredit: round2(cur.baseCredit + v.baseCredit),
      );

      if (filters.voucherType != 'ALL' && v.type.name != filters.voucherType) continue;

      totalBaseDebit = round2(totalBaseDebit + v.baseDebit);
      totalBaseCredit = round2(totalBaseCredit + v.baseCredit);

      rows.add(DayBookRow(voucher: v, accountName: accountName, accountCode: accountCode));
    }

    return DayBookSummary(
      rows: rows,
      byType: byType,
      totalBaseDebit: totalBaseDebit,
      totalBaseCredit: totalBaseCredit,
    );
  }
}
