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
  int _tabIndex = 0; // 0: Ledgers, 1: Books, 2: + Entry, 3: Sync & Tools
  bool _lockDialogOpen = false;

  Future<void> _handleBackPressed() async {
    if (_tabIndex != 0) {
      setState(() => _tabIndex = 0);
      return;
    }
    if (_lockDialogOpen || !mounted) return;
    _lockDialogOpen = true;
    try {
      final shouldLock = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Return to Login?'),
          content: const Text(
            'Lock the current vault session and return to the Login screen?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Stay'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Lock & Return'),
            ),
          ],
        ),
      );
      if (shouldLock == true && mounted) {
        ref.read(erpControllerProvider.notifier).logout();
      }
    } finally {
      _lockDialogOpen = false;
    }
  }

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
                              icon: Icon(Icons.dashboard_outlined),
                              selectedIcon: Icon(Icons.dashboard_rounded),
                              label: Text('Ledgers'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.menu_book_outlined),
                              selectedIcon: Icon(Icons.menu_book_rounded),
                              label: Text('Books'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.add_circle_outline_rounded),
                              selectedIcon: Icon(Icons.add_circle_rounded),
                              label: Text('+ Entry'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.cloud_sync_outlined),
                              selectedIcon: Icon(Icons.cloud_sync_rounded),
                              label: Text('Sync & Tools'),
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

    final guardedShell = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackPressed();
      },
      child: shell,
    );

    if (!isDesktop) return guardedShell;

    // Desktop keyboard shortcuts (Alt+N -> Quick Entry, Ctrl+E -> Export, Alt+H -> Ledgers, Alt+L -> Books)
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
      child: Focus(autofocus: true, child: guardedShell),
    );
  }
}
