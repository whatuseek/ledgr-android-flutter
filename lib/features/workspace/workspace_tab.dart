import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';
import '../quick_entry/voucher_edit_sheet.dart';
import 'day_book_view.dart';
import 'filter_sheet.dart';
import 'quick_voucher_bar.dart';
import 'statement_view.dart';
import 'trial_balance_view.dart';
import 'visualizer_strip.dart';

class WorkspaceTab extends ConsumerWidget {
  final VoidCallback onOpenQuickEntryTab;
  final VoidCallback onOpenExportSheet;

  const WorkspaceTab({
    super.key,
    required this.onOpenQuickEntryTab,
    required this.onOpenExportSheet,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(erpControllerProvider);
    final controller = ref.read(erpControllerProvider.notifier);
    final ledger = appState.activeLedger;
    final ledgerAccounts =
        appState.db.accounts.where((a) => a.ledgerId == ledger.id).toList();
    final isWide = MediaQuery.sizeOf(context).width >= 768;

    final statement = AccountingEngine.computeLedgerStatement(
      ledger.id,
      appState.db.accounts,
      appState.db.vouchers,
      appState.filters,
    );

    final trialBalance = AccountingEngine.computeTrialBalance(
      ledger.id,
      appState.db.accounts,
      appState.db.vouchers,
      appState.filters.fromDate,
      appState.filters.toDate,
      search: appState.filters.search,
    );

    final dayBook = AccountingEngine.computeDayBook(
      ledger.id,
      appState.db.accounts,
      appState.db.vouchers,
      appState.filters,
    );

    Future<void> openFilters() async {
      final result = await showModalBottomSheet<FilterState>(
        context: context,
        isScrollControlled: true,
        builder: (_) => FilterSheet(
          current: appState.filters,
          ledgerAccounts: ledgerAccounts,
        ),
      );
      if (result != null) controller.updateFilters(result);
    }

    void openVoucherEditor(Voucher v) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => VoucherEditSheet(voucher: v),
      );
    }

    final hasActiveFilters = appState.filters.accountId != 'ALL' ||
        appState.filters.voucherType != 'ALL' ||
        appState.filters.fromDate.isNotEmpty ||
        appState.filters.toDate.isNotEmpty ||
        appState.filters.search.isNotEmpty;

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Toolbar: Ledger Dropdown + Filters + Export
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: ledger.id,
                      isDense: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Active Ledger',
                        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      items: appState.db.ledgers
                          .map(
                            (l) => DropdownMenuItem(
                              value: l.id,
                              child: Text('${l.id} · ${l.name}', overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (id) {
                        if (id != null) controller.selectLedger(id);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Filter & Period',
                    style: hasActiveFilters
                        ? IconButton.styleFrom(
                            backgroundColor: LedgRColors.cobalt.withValues(alpha: 0.18),
                            foregroundColor: LedgRColors.cobalt,
                          )
                        : null,
                    onPressed: openFilters,
                    icon: const Icon(Icons.filter_list_rounded),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Export Excel / PDF / CSV',
                    onPressed: onOpenExportSheet,
                    icon: const Icon(Icons.download_rounded),
                  ),
                ],
              ),
            ),

            // 3-View Switcher (Statement | Trial Balance | Day Book)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: SegmentedButton<WorkspaceView>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: WorkspaceView.ledger, label: Text('Statement')),
                  ButtonSegment(value: WorkspaceView.trialBalance, label: Text('Trial Bal')),
                  ButtonSegment(value: WorkspaceView.dayBook, label: Text('Day Book')),
                ],
                selected: {appState.activeView},
                onSelectionChanged: (s) => controller.setWorkspaceView(s.first),
              ),
            ),

            const SizedBox(height: 6),
            VisualizerStrip(
              statement: statement,
              baseCurrency: appState.db.settings.baseCurrency,
            ),

            if (isWide) const QuickVoucherBar(),

            const SizedBox(height: 6),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => controller.syncNowManual(),
                child: switch (appState.activeView) {
                  WorkspaceView.ledger => StatementView(
                      statement: statement,
                      baseCurrency: appState.db.settings.baseCurrency,
                      sortOrder: appState.sortOrder,
                      onToggleSort: controller.toggleSortOrder,
                      onTapVoucher: openVoucherEditor,
                    ),
                  WorkspaceView.trialBalance => TrialBalanceView(
                      result: trialBalance,
                      baseCurrency: appState.db.settings.baseCurrency,
                    ),
                  WorkspaceView.dayBook => DayBookView(
                      summary: dayBook,
                      baseCurrency: appState.db.settings.baseCurrency,
                      onTapVoucher: openVoucherEditor,
                    ),
                },
              ),
            ),
          ],
        ),
        if (!isWide && appState.isAdmin)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              backgroundColor: LedgRColors.cobalt,
              foregroundColor: Colors.white,
              onPressed: onOpenQuickEntryTab,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Entry', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
      ],
    );
  }
}
