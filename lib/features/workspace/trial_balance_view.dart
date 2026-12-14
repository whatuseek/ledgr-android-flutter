import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';

class TrialBalanceView extends StatelessWidget {
  final TrialBalanceResult result;
  final CurrencyCode baseCurrency;

  const TrialBalanceView({
    super.key,
    required this.result,
    required this.baseCurrency,
  });

  @override
  Widget build(BuildContext context) {
    if (result.rows.isEmpty) {
      return const Center(child: Text('No accounts match current filter.'));
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final drColor = isDark ? LedgRColors.crimsonDark : LedgRColors.crimson;
    final crColor = isDark ? LedgRColors.emeraldDark : LedgRColors.emerald;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LedgRGlassCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: _SumCell(
                    label: 'Closing Dr (${baseCurrency.name})',
                    value: AccountingEngine.formatNumber(result.totals.closingDr),
                    color: drColor,
                  ),
                ),
                Expanded(
                  child: _SumCell(
                    label: 'Closing Cr (${baseCurrency.name})',
                    value: AccountingEngine.formatNumber(result.totals.closingCr),
                    color: crColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: LedgRGlassCard(
              padding: const EdgeInsets.all(8),
              child: DataTable(
                columnSpacing: 18,
                headingRowHeight: 40,
                dataRowMinHeight: 42,
                dataRowMaxHeight: 48,
                columns: const [
                  DataColumn(label: Text('Code')),
                  DataColumn(label: Text('Account')),
                  DataColumn(label: Text('Group')),
                  DataColumn(label: Text('Open Dr'), numeric: true),
                  DataColumn(label: Text('Open Cr'), numeric: true),
                  DataColumn(label: Text('Period Dr'), numeric: true),
                  DataColumn(label: Text('Period Cr'), numeric: true),
                  DataColumn(label: Text('Close Dr'), numeric: true),
                  DataColumn(label: Text('Close Cr'), numeric: true),
                ],
                rows: [
                  ...result.rows.map(
                    (r) => DataRow(
                      cells: [
                        DataCell(Text(r.account.code, style: LedgRTheme.monoStyle(context, fontSize: 12))),
                        DataCell(Text(r.account.name)),
                        DataCell(Text(r.account.group.name)),
                        DataCell(Text(AccountingEngine.formatNumber(r.openingDr), style: LedgRTheme.monoStyle(context, fontSize: 12))),
                        DataCell(Text(AccountingEngine.formatNumber(r.openingCr), style: LedgRTheme.monoStyle(context, fontSize: 12))),
                        DataCell(Text(AccountingEngine.formatNumber(r.periodDr), style: LedgRTheme.monoStyle(context, fontSize: 12, color: drColor))),
                        DataCell(Text(AccountingEngine.formatNumber(r.periodCr), style: LedgRTheme.monoStyle(context, fontSize: 12, color: crColor))),
                        DataCell(Text(AccountingEngine.formatNumber(r.closingDr), style: LedgRTheme.monoStyle(context, fontSize: 12, color: drColor))),
                        DataCell(Text(AccountingEngine.formatNumber(r.closingCr), style: LedgRTheme.monoStyle(context, fontSize: 12, color: crColor))),
                      ],
                    ),
                  ),
                  DataRow(
                    cells: [
                      const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.w800))),
                      const DataCell(Text('')),
                      const DataCell(Text('')),
                      DataCell(Text(AccountingEngine.formatNumber(result.totals.openingDr), style: LedgRTheme.monoStyle(context, fontWeight: FontWeight.w800))),
                      DataCell(Text(AccountingEngine.formatNumber(result.totals.openingCr), style: LedgRTheme.monoStyle(context, fontWeight: FontWeight.w800))),
                      DataCell(Text(AccountingEngine.formatNumber(result.totals.periodDr), style: LedgRTheme.monoStyle(context, fontWeight: FontWeight.w800, color: drColor))),
                      DataCell(Text(AccountingEngine.formatNumber(result.totals.periodCr), style: LedgRTheme.monoStyle(context, fontWeight: FontWeight.w800, color: crColor))),
                      DataCell(Text(AccountingEngine.formatNumber(result.totals.closingDr), style: LedgRTheme.monoStyle(context, fontWeight: FontWeight.w800, color: drColor))),
                      DataCell(Text(AccountingEngine.formatNumber(result.totals.closingCr), style: LedgRTheme.monoStyle(context, fontWeight: FontWeight.w800, color: crColor))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SumCell extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SumCell({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: LedgRTheme.monoStyle(context, fontSize: 15, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }
}
