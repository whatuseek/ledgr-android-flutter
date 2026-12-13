import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../data/repositories/erp_repository.dart';
import 'audit_log_sheet.dart';
import 'cloud_sync_sheet.dart';
import 'coa_manager_sheet.dart';
import 'export_sheet.dart';
import 'recycle_bin_sheet.dart';
import 'settings_sheet.dart';

class MoreSyncTab extends ConsumerWidget {
  const MoreSyncTab({super.key});

  void _openModal(BuildContext context, Widget sheet) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(heightFactor: 0.9, child: sheet),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(erpControllerProvider);
    final cfg = appState.db.settings.gmailSync;
    final deletedCount = appState.db.vouchers.where((v) => v.isDeleted).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 92),
      children: [
        LedgRGlassCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: LedgRColors.cobalt.withValues(alpha: 0.16),
                child: const Icon(Icons.cloud_sync_rounded, color: LedgRColors.cobalt),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cfg?.enabled == true
                          ? 'Cloud Bridge Connected'
                          : 'Cloud Bridge Not Linked',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    Text(
                      cfg?.lastSyncSummary ??
                          'Pair via QR with LedgR Desktop for live 2-way AES-256 sync',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: LedgRColors.cobalt),
                onPressed: () => _openModal(context, const CloudSyncSheet()),
                child: Text(cfg?.enabled == true ? 'Sync / QR' : 'Pair QR'),
              ),
            ],
          ),
        ),
        if (appState.duplicateGroups.isNotEmpty) ...[
          const SizedBox(height: 10),
          LedgRGlassCard(
            borderColor: LedgRColors.amber,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: LedgRColors.amber),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${appState.duplicateGroups.length} potential duplicate group(s) detected on sync.',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(erpControllerProvider.notifier).dismissDuplicateGroups(),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        LedgRGlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.account_tree_rounded, color: LedgRColors.cobalt),
                title: const Text('Chart of Accounts (7 Groups)'),
                subtitle: Text('${appState.db.accounts.length} account(s) across books'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openModal(context, const CoaManagerSheet()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.download_for_offline_rounded, color: LedgRColors.emerald),
                title: const Text('Export Center (Excel / PDF / CSV / JSON)'),
                subtitle: const Text('Master Workbook & Executive A4 Reports'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const ExportSheet(),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: const Text('Audit Log'),
                subtitle: Text('${appState.db.auditLogs.length} recorded event(s)'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openModal(context, const AuditLogSheet()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: LedgRColors.amber),
                title: const Text('Recycle Bin'),
                subtitle: Text('$deletedCount soft-deleted voucher(s)'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openModal(context, const RecycleBinSheet()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.settings_rounded),
                title: const Text('ERP Settings, FX Rates, Period Lock & Import'),
                subtitle: Text(
                  '${appState.db.settings.companyName} · ${appState.db.settings.baseCurrency.name}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openModal(context, const SettingsSheet()),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.lock_rounded, color: LedgRColors.crimson),
                title: const Text('Lock Vault & Switch User'),
                onTap: () => ref.read(erpControllerProvider.notifier).logout(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
