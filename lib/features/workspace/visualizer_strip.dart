import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';

class VisualizerStrip extends StatelessWidget {
  final LedgerStatementResult statement;
  final CurrencyCode baseCurrency;

  const VisualizerStrip({
    super.key,
    required this.statement,
    required this.baseCurrency,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final drColor = isDark ? LedgRColors.crimsonDark : LedgRColors.crimson;
    final crColor = isDark ? LedgRColors.emeraldDark : LedgRColors.emerald;
    final neutralColor = isDark ? LedgRColors.darkText : LedgRColors.lightText;
    final balSideColor = statement.closingSide == BalanceSide.Dr ? drColor : crColor;
    final openSideColor = statement.openingSide == BalanceSide.Dr ? drColor : crColor;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          _KpiTile(
            label: 'Closing Balance',
            value: AccountingEngine.formatCurrency(statement.closingBalance.abs(), baseCurrency),
            accent: neutralColor,
            sideTag: statement.closingSide.name,
            sideColor: balSideColor,
          ),
          const SizedBox(width: 8),
          _KpiTile(
            label: 'Period Debit',
            value: AccountingEngine.formatCurrency(statement.periodBaseDebit, baseCurrency),
            accent: drColor,
          ),
          const SizedBox(width: 8),
          _KpiTile(
            label: 'Period Credit',
            value: AccountingEngine.formatCurrency(statement.periodBaseCredit, baseCurrency),
            accent: crColor,
          ),
          const SizedBox(width: 8),
          _KpiTile(
            label: 'Opening (B/F)',
            value: AccountingEngine.formatCurrency(statement.openingBalance.abs(), baseCurrency),
            accent: neutralColor,
            sideTag: statement.openingSide.name,
            sideColor: openSideColor,
          ),
          if (statement.currencyExposure.isNotEmpty) ...[
            const SizedBox(width: 8),
            _KpiTile(
              label: 'Currencies',
              value: statement.currencyExposure
                  .take(3)
                  .map((e) => '${e.currency.name} ${e.sharePct.toStringAsFixed(0)}%')
                  .join(' · '),
              accent: LedgRColors.amber,
            ),
          ],
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  final String? sideTag;
  final Color? sideColor;

  const _KpiTile({
    required this.label,
    required this.value,
    required this.accent,
    this.sideTag,
    this.sideColor,
  });

  @override
  Widget build(BuildContext context) {
    return LedgRGlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 3),
          Text.rich(
            TextSpan(
              style: LedgRTheme.monoStyle(
                context,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
              children: [
                TextSpan(text: value),
                if (sideTag != null) ...[
                  const TextSpan(text: ' '),
                  TextSpan(
                    text: sideTag,
                    style: TextStyle(color: sideColor ?? accent, fontWeight: FontWeight.w800),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
