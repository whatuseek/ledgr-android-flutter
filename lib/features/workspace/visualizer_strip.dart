import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';

class VisualizerStrip extends StatefulWidget {
  final LedgerStatementResult statement;
  final CurrencyCode baseCurrency;

  const VisualizerStrip({
    super.key,
    required this.statement,
    required this.baseCurrency,
  });

  @override
  State<VisualizerStrip> createState() => _VisualizerStripState();
}

class _VisualizerStripState extends State<VisualizerStrip> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final drColor = isDark ? LedgRColors.crimsonDark : LedgRColors.crimson;
    final crColor = isDark ? LedgRColors.emeraldDark : LedgRColors.emerald;
    final neutralColor = isDark ? LedgRColors.darkText : LedgRColors.lightText;
    final balSideColor = widget.statement.closingSide == BalanceSide.Dr ? drColor : crColor;
    final openSideColor = widget.statement.openingSide == BalanceSide.Dr ? drColor : crColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: LedgRGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                Text(
                  'Closing Balance',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    TextSpan(
                      style: LedgRTheme.monoStyle(
                        context,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: neutralColor,
                      ),
                      children: [
                        TextSpan(
                          text:
                              '${AccountingEngine.formatCurrency(widget.statement.closingBalance.abs(), widget.baseCurrency)} ',
                        ),
                        TextSpan(
                          text: widget.statement.closingSide.name,
                          style: TextStyle(color: balSideColor, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 20,
                  color: LedgRColors.cobalt,
                ),
              ],
            ),
          ),
        ),
        if (_expanded) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                _KpiTile(
                  label: 'Period Debit',
                  value: AccountingEngine.formatCurrency(
                    widget.statement.periodBaseDebit,
                    widget.baseCurrency,
                  ),
                  accent: drColor,
                ),
                const SizedBox(width: 8),
                _KpiTile(
                  label: 'Period Credit',
                  value: AccountingEngine.formatCurrency(
                    widget.statement.periodBaseCredit,
                    widget.baseCurrency,
                  ),
                  accent: crColor,
                ),
                const SizedBox(width: 8),
                _KpiTile(
                  label: 'Opening (B/F)',
                  value: AccountingEngine.formatCurrency(
                    widget.statement.openingBalance.abs(),
                    widget.baseCurrency,
                  ),
                  accent: neutralColor,
                  sideTag: widget.statement.openingSide.name,
                  sideColor: openSideColor,
                ),
                if (widget.statement.currencyExposure.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _KpiTile(
                    label: 'Currencies',
                    value: widget.statement.currencyExposure
                        .take(3)
                        .map((e) => '${e.currency.name} ${e.sharePct.toStringAsFixed(0)}%')
                        .join(' · '),
                    accent: LedgRColors.amber,
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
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
