import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';

class DayBookView extends StatelessWidget {
  final DayBookSummary summary;
  final CurrencyCode baseCurrency;
  final ValueChanged<Voucher> onTapVoucher;

  const DayBookView({
    super.key,
    required this.summary,
    required this.baseCurrency,
    required this.onTapVoucher,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final drColor = isDark ? LedgRColors.crimsonDark : LedgRColors.crimson;
    final crColor = isDark ? LedgRColors.emeraldDark : LedgRColors.emerald;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
      children: [
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width >= 768 ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.9,
          children: VoucherType.values.map((t) {
            final bucket = summary.byType[t] ?? const DayBookTypeBucket();
            return LedgRGlassCard(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Text(
                        t.name,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      Text(
                        '${bucket.count}',
                        style: LedgRTheme.monoStyle(context, fontSize: 12, color: LedgRColors.cobalt),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Dr ${AccountingEngine.formatNumber(bucket.baseDebit)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LedgRTheme.monoStyle(context, fontSize: 11, color: drColor),
                  ),
                  Text(
                    'Cr ${AccountingEngine.formatNumber(bucket.baseCredit)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: LedgRTheme.monoStyle(context, fontSize: 11, color: crColor),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        if (summary.rows.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('No entries recorded in Day Book for this scope.')),
          )
        else
          ...List.generate(summary.rows.length, (idx) {
            final r = summary.rows[idx];
            final serialNo = summary.rows.length - idx;
            final v = r.voucher;
            final isDebit = v.baseDebit >= v.baseCredit;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LedgRGlassCard(
                padding: const EdgeInsets.all(12),
                onTap: () => onTapVoucher(v),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#$serialNo · ${v.voucherNo} · ${v.date} · ${v.type.name}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${r.accountCode} · ${r.accountName}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          if (v.narration.isNotEmpty)
                            Text(
                              v.narration,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          AccountingEngine.formatCurrency(
                            isDebit ? v.baseDebit : v.baseCredit,
                            baseCurrency,
                          ),
                          style: LedgRTheme.monoStyle(
                            context,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: isDebit ? drColor : crColor,
                          ),
                        ),
                        Text(
                          isDebit ? 'Dr' : 'Cr',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: isDebit ? drColor : crColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
