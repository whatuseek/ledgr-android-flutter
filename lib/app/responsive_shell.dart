import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/erp_repository.dart';
import '../features/hub/hub_tab.dart';
import '../features/more_sync/audit_log_sheet.dart';
import '../features/more_sync/cloud_sync_sheet.dart';
import '../features/more_sync/coa_manager_sheet.dart';
import '../features/more_sync/export_sheet.dart';
import '../features/more_sync/more_sync_tab.dart';
import '../features/more_sync/recycle_bin_sheet.dart';
import '../features/more_sync/settings_sheet.dart';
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
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _tabIndex = 0; // 0: Ledgers, 1: Books, 2: Sync & Tools
  bool _lockDialogOpen = false;

  Future<void> _handleBackPressed() async {
    if (_scaffoldKey.currentState?.isDrawerOpen == true) {
      _scaffoldKey.currentState?.closeDrawer();
      return;
    }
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
          title: const Text('Log out to Lock Screen?'),
          content: const Text(
            'Lock the current vault session and return to the Login screen?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Log Out'),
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

  void _openQuickEntryPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('New Voucher Entry')),
          body: SafeArea(
            child: QuickEntryTab(
              onSavedGoToLedger: () => Navigator.of(ctx).pop(),
            ),
          ),
        ),
      ),
    );
  }

  void _openSheet(Widget sheet) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: sheet),
    );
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
            onOpenQuickEntryTab: _openQuickEntryPage,
            onOpenExportSheet: _openExportSheet,
          ),
        _ => const MoreSyncTab(),
      };
    }

    final shell = Scaffold(
      key: _scaffoldKey,
      resizeToAvoidBottomInset: true,
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              DrawerHeader(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF1E3A8A), Color(0xFF0F172A)]
                        : const [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      appState.db.settings.companyName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${appState.activeLedger.id} · ${appState.currentUser?.displayName ?? ""}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (appState.isAdmin)
                ListTile(
                  leading: const Icon(Icons.add_circle_rounded, color: LedgRColors.cobalt),
                  title: const Text('+ New Voucher Entry'),
                  onTap: () {
                    Navigator.pop(context);
                    _openQuickEntryPage();
                  },
                ),
              ListTile(
                leading: const Icon(Icons.download_for_offline_rounded, color: LedgRColors.cobalt),
                title: const Text('Export Center (Excel / PDF / CSV / JSON)'),
                onTap: () {
                  Navigator.pop(context);
                  _openExportSheet();
                },
              ),
              ListTile(
                leading: const Icon(Icons.cloud_sync_rounded, color: LedgRColors.cobalt),
                title: const Text('Cloud Bridge Sync & QR Pair'),
                onTap: () {
                  Navigator.pop(context);
                  _openSyncSheet();
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.account_tree_rounded),
                title: const Text('Chart of Accounts (7 Groups)'),
                onTap: () {
                  Navigator.pop(context);
                  _openSheet(const CoaManagerSheet());
                },
              ),
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: const Text('Audit Log'),
                onTap: () {
                  Navigator.pop(context);
                  _openSheet(const AuditLogSheet());
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: LedgRColors.amber),
                title: const Text('Recycle Bin'),
                onTap: () {
                  Navigator.pop(context);
                  _openSheet(const RecycleBinSheet());
                },
              ),
              ListTile(
                leading: const Icon(Icons.settings_rounded),
                title: const Text('ERP Settings & Period Lock'),
                onTap: () {
                  Navigator.pop(context);
                  _openSheet(const SettingsSheet());
                },
              ),
              const Divider(),
              ListTile(
                leading: Icon(isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
                title: Text(isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode'),
                onTap: () {
                  Navigator.pop(context);
                  controller.toggleTheme();
                },
              ),
              ListTile(
                leading: const Icon(Icons.lock_rounded, color: LedgRColors.crimson),
                title: const Text('Log out to Lock Screen'),
                onTap: () {
                  Navigator.pop(context);
                  controller.logout();
                },
              ),
            ],
          ),
        ),
      ),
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
              onMenuTap: () => _scaffoldKey.currentState?.openDrawer(),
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
        const SingleActivator(LogicalKeyboardKey.keyN, alt: true): _openQuickEntryPage,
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
