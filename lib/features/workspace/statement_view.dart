import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';

class StatementView extends StatelessWidget {
  final LedgerStatementResult statement;
  final CurrencyCode baseCurrency;
  final String sortOrder;
  final VoidCallback onToggleSort;
  final ValueChanged<Voucher> onTapVoucher;

  const StatementView({
    super.key,
    required this.statement,
    required this.baseCurrency,
    required this.sortOrder,
    required this.onToggleSort,
    required this.onTapVoucher,
  });

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 768;
    final serialByVoucherId = <String, int>{
      for (var i = 0; i < statement.rows.length; i++) statement.rows[i].voucher.id: i + 1,
    };
    final rows = sortOrder == 'desc' ? statement.rows.reversed.toList() : statement.rows;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final drColor = isDark ? LedgRColors.crimsonDark : LedgRColors.crimson;
    final crColor = isDark ? LedgRColors.emeraldDark : LedgRColors.emerald;
    final neutralBalColor = isDark ? LedgRColors.darkText : LedgRColors.lightText;

    if (isWide) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 48),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: LedgRGlassCard(
            padding: const EdgeInsets.all(10),
            child: DataTable(
              columnSpacing: 18,
              headingRowHeight: 40,
              dataRowMinHeight: 42,
              dataRowMaxHeight: 52,
              columns: [
                const DataColumn(label: Text('S.No')),
                DataColumn(
                  label: InkWell(
                    onTap: onToggleSort,
                    child: Row(
                      children: [
                        const Text('Date'),
                        const SizedBox(width: 4),
                        Icon(
                          sortOrder == 'desc'
                              ? Icons.arrow_downward_rounded
                              : Icons.arrow_upward_rounded,
                          size: 14,
                        ),
                      ],
                    ),
                  ),
                ),
                const DataColumn(label: Text('Voucher No')),
                const DataColumn(label: Text('Type')),
                const DataColumn(label: Text('Account')),
                const DataColumn(label: Text('Narration')),
                const DataColumn(label: Text('Curr')),
                const DataColumn(label: Text('Debit'), numeric: true),
                const DataColumn(label: Text('Credit'), numeric: true),
                const DataColumn(label: Text('Running Bal'), numeric: true),
              ],
              rows: [
                if (sortOrder == 'asc') _bfDesktopRow(context, drColor, crColor, neutralBalColor),
                ...rows.map((r) {
                  final v = r.voucher;
                  final serialNo = serialByVoucherId[v.id] ?? 0;
                  final sideColor = r.runningSide == BalanceSide.Dr ? drColor : crColor;
                  return DataRow(
                    onSelectChanged: (_) => onTapVoucher(v),
                    cells: [
                      DataCell(
                        Text(
                          '#$serialNo',
                          style: LedgRTheme.monoStyle(
                            context,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: LedgRColors.cobalt,
                          ),
                        ),
                      ),
                      DataCell(Text(v.date, style: LedgRTheme.monoStyle(context, fontSize: 12))),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(v.voucherNo, style: LedgRTheme.monoStyle(context, fontSize: 12)),
                            if (v.status != VoucherStatus.Active) ...[
                              const SizedBox(width: 4),
                              _StatusBadge(status: v.status),
                            ],
                          ],
                        ),
                      ),
                      DataCell(Text(v.type.name)),
                      DataCell(Text('${r.accountCode} · ${r.accountName}')),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text(v.narration, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      DataCell(Text(v.currency.name)),
                      DataCell(
                        Text(
                          v.baseDebit > 0 ? AccountingEngine.formatNumber(v.baseDebit) : '—',
                          style: LedgRTheme.monoStyle(context, fontSize: 12, color: drColor),
                        ),
                      ),
                      DataCell(
                        Text(
                          v.baseCredit > 0 ? AccountingEngine.formatNumber(v.baseCredit) : '—',
                          style: LedgRTheme.monoStyle(context, fontSize: 12, color: crColor),
                        ),
                      ),
                      DataCell(
                        _SignedBalanceText(
                          signedValue: r.runningBalance,
                          currency: baseCurrency,
                          neutralColor: neutralBalColor,
                          sideColor: sideColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  );
                }),
                if (sortOrder == 'desc') _bfDesktopRow(context, drColor, crColor, neutralBalColor),
              ],
            ),
          ),
        ),
      );
    }

    // Mobile-First Month-Grouped Voucher Cards
    final grouped = <String, List<LedgerStatementRow>>{};
    for (final r in rows) {
      final ym = r.voucher.date.length >= 7 ? r.voucher.date.substring(0, 7) : 'Other';
      grouped.putIfAbsent(ym, () => <LedgerStatementRow>[]).add(r);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 90),
      children: [
        // B/F Summary + Sort Toggle
        LedgRGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded, size: 16, color: LedgRColors.cobalt),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Brought Forward (B/F)',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                    _SignedBalanceText(
                      signedValue: statement.openingBalance,
                      currency: baseCurrency,
                      neutralColor: neutralBalColor,
                      sideColor: statement.openingSide == BalanceSide.Dr ? drColor : crColor,
                      fontSize: 13,
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: onToggleSort,
                icon: Icon(
                  sortOrder == 'desc' ? Icons.south_rounded : Icons.north_rounded,
                  size: 14,
                ),
                label: Text(
                  sortOrder == 'desc' ? 'Newest' : 'Oldest',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(
              child: Text('No entries recorded for current filter.'),
            ),
          )
        else
          for (final entry in grouped.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 6, left: 4),
              child: Text(
                entry.key,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
              ),
            ),
            ...entry.value.map((r) {
              final v = r.voucher;
              final serialNo = serialByVoucherId[v.id] ?? 0;
              final isDr = v.baseDebit > 0;
              final isReversed = v.status == VoucherStatus.Reversed;
              final amtColor = isDr ? drColor : crColor;
              final runColor = r.runningSide == BalanceSide.Dr ? drColor : crColor;

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: LedgRGlassCard(
                  padding: const EdgeInsets.all(12),
                  onTap: () => onTapVoucher(v),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: (isDark ? Colors.white : Colors.black)
                                        .withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    '#$serialNo',
                                    style: LedgRTheme.monoStyle(
                                      context,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: LedgRColors.cobalt.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    v.voucherNo,
                                    style: LedgRTheme.monoStyle(
                                      context,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: LedgRColors.cobalt,
                                    ).copyWith(
                                      decoration: isReversed ? TextDecoration.lineThrough : null,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${v.date} · ${v.type.name}',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                                ),
                                if (v.status != VoucherStatus.Active) _StatusBadge(status: v.status),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 0,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: amtColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    isDr ? 'Dr' : 'Cr',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: amtColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  AccountingEngine.formatCurrency(
                                    isDr ? v.baseDebit : v.baseCredit,
                                    baseCurrency,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: LedgRTheme.monoStyle(
                                    context,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: amtColor,
                                  ).copyWith(
                                    decoration: isReversed ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${r.accountCode} · ${r.accountName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                decoration: isReversed ? TextDecoration.lineThrough : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 0,
                            child: _SignedBalanceText(
                              prefix: 'Bal ',
                              signedValue: r.runningBalance,
                              currency: baseCurrency,
                              neutralColor: neutralBalColor,
                              sideColor: runColor,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      if (v.status == VoucherStatus.Reversed) ...[
                        const SizedBox(height: 4),
                        Text(
                          (v.reversedByVoucherNo ?? '').isNotEmpty
                              ? 'Reversed by ${v.reversedByVoucherNo}'
                              : 'Reversed voucher',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark ? LedgRColors.amberDark : LedgRColors.amber,
                          ),
                        ),
                      ] else if (v.status == VoucherStatus.Reversal &&
                          (v.reversalOfVoucherNo ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'SAP FB08 Reversal of ${v.reversalOfVoucherNo}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: LedgRColors.cobalt,
                          ),
                        ),
                      ],
                      if (v.narration.isNotEmpty || v.currency != baseCurrency) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                v.narration.isEmpty ? '—' : v.narration,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                              ),
                            ),
                            if (v.currency != baseCurrency) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                flex: 0,
                                child: Text(
                                  '${v.currency.name} ${AccountingEngine.formatNumber(isDr ? v.debit : v.credit)} @ ${v.exchangeRate}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: LedgRTheme.monoStyle(context, fontSize: 10),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
      ],
    );
  }

  DataRow _bfDesktopRow(
    BuildContext context,
    Color drColor,
    Color crColor,
    Color neutralBalColor,
  ) {
    final balColor = statement.openingSide == BalanceSide.Dr ? drColor : crColor;
    return DataRow(
      cells: [
        const DataCell(Text('—')),
        const DataCell(Text('B/F', style: TextStyle(fontWeight: FontWeight.w800))),
        const DataCell(Text('—')),
        const DataCell(Text('Opening')),
        const DataCell(Text('Brought Forward Balance')),
        const DataCell(Text('')),
        DataCell(Text(baseCurrency.name)),
        const DataCell(Text('—')),
        const DataCell(Text('—')),
        DataCell(
          _SignedBalanceText(
            signedValue: statement.openingBalance,
            currency: baseCurrency,
            neutralColor: neutralBalColor,
            sideColor: balColor,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _SignedBalanceText extends StatelessWidget {
  final String? prefix;
  final double signedValue;
  final CurrencyCode currency;
  final Color neutralColor;
  final Color sideColor;
  final double fontSize;

  const _SignedBalanceText({
    this.prefix,
    required this.signedValue,
    required this.currency,
    required this.neutralColor,
    required this.sideColor,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final rounded = AccountingEngine.round2(signedValue);
    final side = rounded >= 0 ? 'Dr' : 'Cr';
    final amountText = AccountingEngine.formatCurrency(rounded.abs(), currency);
    return Text.rich(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      TextSpan(
        style: LedgRTheme.monoStyle(
          context,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: neutralColor,
        ),
        children: [
          if (prefix != null) TextSpan(text: prefix),
          TextSpan(text: '$amountText '),
          TextSpan(
            text: side,
            style: TextStyle(color: sideColor, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final VoucherStatus status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = status == VoucherStatus.Reversed ? LedgRColors.amber : LedgRColors.cobalt;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        status.name,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}
