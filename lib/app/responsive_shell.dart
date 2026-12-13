import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/erp_repository.dart';
import '../features/hub/hub_tab.dart';
import '../features/more_sync/cloud_sync_sheet.dart';
import '../features/more_sync/export_sheet.dart';
import '../features/more_sync/more_sync_tab.dart';
import '../features/quick_entry/quick_entry_tab.dart';
import '../features/workspace/workspace_tab.dart';
import 'safe_chrome.dart';
import 'theme.dart';

class ResponsiveShell extends ConsumerStatefulWidget {
  const ResponsiveShell({super.key});

  @override
  ConsumerState<ResponsiveShell> createState() => _ResponsiveShellState();
}

class _ResponsiveShellState extends ConsumerState<ResponsiveShell> {
  int _tabIndex = 0; // 0: Hub, 1: Ledger, 2: + Entry, 3: More

  void _openExportSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ExportSheet(),
    );
  }

  void _openSyncSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.9,
        child: CloudSyncSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    final controller = ref.read(erpControllerProvider.notifier);
    final isDark = appState.db.settings.isDark;
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;

    Widget bodyContent() {
      return switch (_tabIndex) {
        0 => HubTab(
            onOpenLedgerWorkspace: () => setState(() => _tabIndex = 1),
          ),
        1 => WorkspaceTab(
            onOpenQuickEntryTab: () => setState(() => _tabIndex = 2),
            onOpenExportSheet: _openExportSheet,
          ),
        2 => QuickEntryTab(
            onSavedGoToLedger: () => setState(() => _tabIndex = 1),
          ),
        _ => const MoreSyncTab(),
      };
    }

    final shell = Scaffold(
      resizeToAvoidBottomInset: true,
      body: LedgRBackdrop(
        child: Column(
          children: [
            LedgRSafeTopBar(
              title: appState.db.settings.companyName,
              subtitle:
                  '${appState.activeLedger.id} · ${appState.currentUser?.displayName ?? ""}',
              syncPhase: appState.syncPhase,
              pendingQueueCount: appState.pendingQueueCount,
              isDark: isDark,
              onSyncTap: _openSyncSheet,
              onThemeTap: controller.toggleTheme,
              onLockTap: controller.logout,
            ),
            Expanded(
              child: Stack(
                children: [
                  Row(
                    children: [
                      if (isDesktop)
                        NavigationRail(
                          selectedIndex: _tabIndex,
                          labelType: NavigationRailLabelType.all,
                          backgroundColor: isDark
                              ? const Color(0xCC0F172A)
                              : const Color(0xDCFFFFFF),
                          onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
                          destinations: const [
                            NavigationRailDestination(
                              icon: Icon(Icons.grid_view_rounded),
                              label: Text('Hub'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.menu_book_rounded),
                              label: Text('Ledger'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.add_circle_outline_rounded),
                              label: Text('+ Entry'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.tune_rounded),
                              label: Text('More'),
                            ),
                          ],
                        ),
                      Expanded(child: bodyContent()),
                    ],
                  ),
                  if (appState.activeUndo != null)
                    Positioned(
                      left: isDesktop ? 88 : 0,
                      right: 0,
                      bottom: 0,
                      child: UndoToastBanner(
                        undo: appState.activeUndo!,
                        onUndo: controller.triggerUndo,
                        onDismiss: controller.dismissUndoToast,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: isDesktop
          ? null
          : LedgRSafeBottomNavBar(
              currentIndex: _tabIndex,
              isDark: isDark,
              onSelect: (idx) => setState(() => _tabIndex = idx),
            ),
    );

    if (!isDesktop) return shell;

    // Desktop keyboard shortcuts (Alt+N -> Quick Entry, Ctrl+E -> Export, Alt+H -> Hub, Alt+L -> Ledger)
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, alt: true): () =>
            setState(() => _tabIndex = 2),
        const SingleActivator(LogicalKeyboardKey.keyH, alt: true): () =>
            setState(() => _tabIndex = 0),
        const SingleActivator(LogicalKeyboardKey.keyL, alt: true): () =>
            setState(() => _tabIndex = 1),
        const SingleActivator(LogicalKeyboardKey.keyE, control: true): _openExportSheet,
      },
      child: Focus(autofocus: true, child: shell),
    );
  }
}
