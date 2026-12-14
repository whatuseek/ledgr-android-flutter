import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';
import 'ledger_arc_gauge.dart';

class HubTab extends ConsumerStatefulWidget {
  final VoidCallback onOpenLedgerWorkspace;

  const HubTab({
    super.key,
    required this.onOpenLedgerWorkspace,
  });

  @override
  ConsumerState<HubTab> createState() => _HubTabState();
}

class _HubTabState extends ConsumerState<HubTab> {
  String _search = '';

  Future<void> _showCreateLedgerDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    var currency = ref.read(erpControllerProvider).db.settings.baseCurrency;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('New Ledger Book'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Ledger Name',
                  hintText: 'e.g., Branch Treasury',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  hintText: 'Optional scope or region',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<CurrencyCode>(
                value: currency,
                decoration: const InputDecoration(labelText: 'Base Currency'),
                items: CurrencyCode.values
                    .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => currency = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create Ledger'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final err = await ref.read(erpControllerProvider.notifier).createLedger(
            name: nameCtrl.text,
            description: descCtrl.text,
            baseCurrency: currency,
          );
      if (err != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      }
    }
  }

  Future<void> _showLedgerActionsSheet(Ledger ledger) async {
    final nameCtrl = TextEditingController(text: ledger.name);
    final descCtrl = TextEditingController(text: ledger.description);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 20 + MediaQuery.viewInsetsOf(ctx).bottom + MediaQuery.paddingOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Manage ${ledger.id}',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Ledger Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (!ledger.isPrimary && ledger.id != 'LED-01')
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: LedgRColors.crimson),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final err =
                          await ref.read(erpControllerProvider.notifier).deleteLedger(ledger.id);
                      if (err != null && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Delete'),
                  ),
                const Spacer(),
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final err = await ref.read(erpControllerProvider.notifier).renameLedger(
                          ledger.id,
                          nameCtrl.text,
                          descCtrl.text,
                        );
                    if (err != null && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    final ledgers = appState.db.ledgers.where((l) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return l.id.toLowerCase().contains(q) ||
          l.name.toLowerCase().contains(q) ||
          l.description.toLowerCase().contains(q);
    }).toList();

    final isWide = MediaQuery.sizeOf(context).width >= 768;

    return RefreshIndicator(
      onRefresh: () => ref.read(erpControllerProvider.notifier).syncNowManual(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ledger Hub',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            Text(
                              '${appState.db.ledgers.length} book(s) · Pull down to sync',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (appState.isAdmin)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: LedgRColors.cobalt,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          ),
                          onPressed: _showCreateLedgerDialog,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('New Book'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(
                      hintText: 'Search ledgers by ID or name...',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isWide)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 84),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 420,
                  mainAxisExtent: 174,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _buildLedgerCard(context, appState, ledgers[i]),
                  childCount: ledgers.length,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 84),
              sliver: SliverList.separated(
                itemCount: ledgers.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) => _buildLedgerCard(context, appState, ledgers[i]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLedgerCard(BuildContext context, ErpAppState appState, Ledger ledger) {
    final summary = AccountingEngine.computeLedgerSummary(
      ledger.id,
      appState.db.accounts,
      appState.db.vouchers,
    );
    final isSelected = appState.activeLedgerId == ledger.id;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final neutralColor = isDark ? LedgRColors.darkText : LedgRColors.lightText;
    final sideColor = summary.closingSide == BalanceSide.Dr
        ? (isDark ? LedgRColors.crimsonDark : LedgRColors.crimson)
        : (isDark ? LedgRColors.emeraldDark : LedgRColors.emerald);

    return LedgRGlassCard(
      borderColor: isSelected ? LedgRColors.cobalt : null,
      onTap: () {
        ref.read(erpControllerProvider.notifier).selectLedger(ledger.id);
        widget.onOpenLedgerWorkspace();
      },
      child: Row(
        children: [
          LedgerArcGauge(
            debitTotal: summary.totalBaseDebit,
            creditTotal: summary.totalBaseCredit,
            size: 52,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: LedgRColors.cobalt.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '#${ledger.index} · ${ledger.id}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: LedgRColors.cobalt,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      ledger.baseCurrency.name,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    if (ledger.isPrimary) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.star_rounded, size: 13, color: LedgRColors.amber),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  ledger.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                ),
                if (ledger.description.isNotEmpty)
                  Text(
                    ledger.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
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
                                  '${AccountingEngine.formatCurrency(summary.closingBalance.abs(), ledger.baseCurrency)} ',
                            ),
                            TextSpan(
                              text: summary.closingSide.name,
                              style: TextStyle(
                                color: sideColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      '${summary.accountCount} accts · ${summary.entryCount} entries',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (appState.isAdmin)
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _showLedgerActionsSheet(ledger),
              icon: const Icon(Icons.more_vert_rounded, size: 18),
            ),
        ],
      ),
    );
  }
}
