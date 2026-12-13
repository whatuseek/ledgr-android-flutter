import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../data/repositories/erp_repository.dart';

class RecycleBinSheet extends ConsumerWidget {
  const RecycleBinSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(erpControllerProvider);
    final deleted = appState.db.vouchers.where((v) => v.isDeleted).toList()
      ..sort((a, b) => (b.deletedAt ?? '').compareTo(a.deletedAt ?? ''));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recycle Bin (${deleted.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: deleted.isEmpty
                  ? const Center(child: Text('Recycle Bin is empty.'))
                  : ListView.separated(
                      itemCount: deleted.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final v = deleted[i];
                        return LedgRGlassCard(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${v.voucherNo} · ${v.ledgerId} · ${v.date}',
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                    ),
                                    Text(
                                      '${v.type.name} · ${AccountingEngine.formatCurrency(v.baseDebit > 0 ? v.baseDebit : v.baseCredit, appState.db.settings.baseCurrency)}',
                                      style: LedgRTheme.monoStyle(context, fontSize: 12),
                                    ),
                                    if (v.narration.isNotEmpty)
                                      Text(
                                        v.narration,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                              if (appState.isAdmin) ...[
                                IconButton(
                                  tooltip: 'Restore',
                                  onPressed: () => ref
                                      .read(erpControllerProvider.notifier)
                                      .restoreVoucher(v.id),
                                  icon: const Icon(Icons.restore_rounded, color: LedgRColors.emerald),
                                ),
                                IconButton(
                                  tooltip: 'Purge Forever',
                                  onPressed: () => ref
                                      .read(erpControllerProvider.notifier)
                                      .purgeVoucherPermanently(v.id),
                                  icon: const Icon(
                                    Icons.delete_forever_rounded,
                                    color: LedgRColors.crimson,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
