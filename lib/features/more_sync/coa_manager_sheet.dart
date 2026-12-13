import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';

class CoaManagerSheet extends ConsumerWidget {
  const CoaManagerSheet({super.key});

  Future<void> _showAccountEditor(
    BuildContext context,
    WidgetRef ref,
    String ledgerId, {
    Account? existing,
  }) async {
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final openCtrl =
        TextEditingController(text: existing != null ? existing.openingBalance.toString() : '0');
    var group = existing?.group ?? AccountGroup.Bank;
    var currency = existing?.currency ?? ref.read(erpControllerProvider).activeLedger.baseCurrency;
    var side = existing?.openingType ?? BalanceSide.Dr;
    var active = existing?.isActive ?? true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'New Account' : 'Edit ${existing.code}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(labelText: 'Account Code (e.g., 1030)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Account Name'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<AccountGroup>(
                  value: group,
                  decoration: const InputDecoration(labelText: 'Account Group'),
                  items: AccountGroup.values
                      .map((g) => DropdownMenuItem(value: g, child: Text(g.name)))
                      .toList(),
                  onChanged: (v) => setS(() => group = v ?? group),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<CurrencyCode>(
                        value: currency,
                        decoration: const InputDecoration(labelText: 'Currency'),
                        items: CurrencyCode.values
                            .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                            .toList(),
                        onChanged: (v) => setS(() => currency = v ?? currency),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<BalanceSide>(
                        value: side,
                        decoration: const InputDecoration(labelText: 'Side'),
                        items: BalanceSide.values
                            .map((s) => DropdownMenuItem(value: s, child: Text(s.name)))
                            .toList(),
                        onChanged: (v) => setS(() => side = v ?? side),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: openCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Opening Balance (Base Currency)'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: active,
                  onChanged: (v) => setS(() => active = v),
                  title: const Text('Active in Quick Entry'),
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  final err =
                      await ref.read(erpControllerProvider.notifier).deleteAccount(existing.id);
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                  }
                },
                child: const Text('Delete', style: TextStyle(color: LedgRColors.crimson)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final err = await ref.read(erpControllerProvider.notifier).upsertAccount(
                      existingId: existing?.id,
                      ledgerId: ledgerId,
                      code: codeCtrl.text,
                      name: nameCtrl.text,
                      group: group,
                      currency: currency,
                      openingBalance: double.tryParse(openCtrl.text.trim()) ?? 0.0,
                      openingType: side,
                      isActive: active,
                    );
                if (err != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(erpControllerProvider);
    final accounts = appState.db.accounts
        .where((a) => a.ledgerId == appState.activeLedgerId)
        .toList()
      ..sort((a, b) => a.code.compareTo(b.code));

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Chart of Accounts · ${appState.activeLedgerId}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                if (appState.isAdmin)
                  FilledButton.icon(
                    onPressed: () =>
                        _showAccountEditor(context, ref, appState.activeLedgerId),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add'),
                  ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: accounts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final a = accounts[i];
                  return LedgRGlassCard(
                    padding: const EdgeInsets.all(12),
                    onTap: appState.isAdmin
                        ? () => _showAccountEditor(
                              context,
                              ref,
                              appState.activeLedgerId,
                              existing: a,
                            )
                        : null,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: LedgRColors.cobalt.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            a.code,
                            style: LedgRTheme.monoStyle(
                              context,
                              fontSize: 12,
                              color: LedgRColors.cobalt,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                '${a.group.name} · ${a.currency.name}${a.isActive ? "" : " · Inactive"}',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${AccountingEngine.formatNumber(a.openingBalance)} ${a.openingType.name}',
                          style: LedgRTheme.monoStyle(context, fontSize: 12),
                        ),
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
