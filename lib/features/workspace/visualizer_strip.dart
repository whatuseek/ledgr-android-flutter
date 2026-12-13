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
    final drColor = isDark ? LedgRColors.emeraldDark : LedgRColors.emerald;
    final crColor = isDark ? LedgRColors.crimsonDark : LedgRColors.crimson;
    final balColor = statement.closingSide == BalanceSide.Dr ? drColor : crColor;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          _KpiTile(
            label: 'Closing Balance',
            value: AccountingEngine.formatSignedBalance(statement.closingBalance, baseCurrency),
            accent: balColor,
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
            value: AccountingEngine.formatSignedBalance(statement.openingBalance, baseCurrency),
            accent: LedgRColors.cobalt,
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

  const _KpiTile({
    required this.label,
    required this.value,
    required this.accent,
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
          Text(
            value,
            style: LedgRTheme.monoStyle(
              context,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
