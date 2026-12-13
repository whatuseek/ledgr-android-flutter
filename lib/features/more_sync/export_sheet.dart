import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/exporters/csv_json_exporter.dart';
import '../../core/exporters/excel_exporter.dart';
import '../../core/exporters/export_helper.dart';
import '../../core/exporters/pdf_exporter.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';

class ExportSheet extends ConsumerWidget {
  const ExportSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(erpControllerProvider);
    final ledger = appState.activeLedger;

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

    Future<void> runExport(String label, Future<void> Function() task) async {
      try {
        await task();
        if (context.mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$label ready.')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$label failed: $e')),
          );
        }
      }
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.ios_share_rounded, color: LedgRColors.cobalt),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Export & Backup (${ledger.id})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.table_chart_rounded, color: LedgRColors.emerald),
              title: const Text('Master Excel Backup (.xlsx)'),
              subtitle: const Text('All ledgers, CoA, vouchers, Recycle Bin & settings'),
              onTap: () => runExport('Master Excel Backup', () async {
                final bytes = LedgRExcelExporter.buildMasterBackupWorkbook(appState.db);
                await ExportPlatformHelper.saveOrShareBytes(
                  bytes: bytes,
                  fileName: 'ledgr-master-backup.xlsx',
                  mimeType:
                      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                );
              }),
            ),
            ListTile(
              leading: const Icon(Icons.grid_on_rounded, color: LedgRColors.cobalt),
              title: Text('Export ${appState.activeView.wireName} Excel (.xlsx)'),
              subtitle: const Text('Active view report workbook'),
              onTap: () => runExport('Report Excel', () async {
                final bytes = LedgRExcelExporter.buildReportWorkbook(
                  view: appState.activeView,
                  ledger: ledger,
                  baseCurrency: appState.db.settings.baseCurrency,
                  statement: statement,
                  trialBalance: trialBalance,
                  dayBook: dayBook,
                );
                await ExportPlatformHelper.saveOrShareBytes(
                  bytes: bytes,
                  fileName: 'ledgr-${ledger.id.toLowerCase()}-${appState.activeView.wireName}.xlsx',
                  mimeType:
                      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                );
              }),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded, color: LedgRColors.crimson),
              title: const Text('Executive PDF Report (A4 Landscape)'),
              subtitle: Text('Styled ${appState.activeView.wireName} report'),
              onTap: () => runExport('Executive PDF', () async {
                final bytes = await LedgRPdfExporter.buildExecutivePdf(
                  companyName: appState.db.settings.companyName,
                  ledger: ledger,
                  baseCurrency: appState.db.settings.baseCurrency,
                  activeView: appState.activeView,
                  filters: appState.filters,
                  statement: statement,
                  trialBalance: trialBalance,
                  dayBook: dayBook,
                  sortOrder: appState.sortOrder,
                );
                await ExportPlatformHelper.saveOrShareBytes(
                  bytes: bytes,
                  fileName: 'ledgr-${ledger.id.toLowerCase()}-${appState.activeView.wireName}.pdf',
                  mimeType: 'application/pdf',
                );
              }),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined, color: LedgRColors.amber),
              title: const Text('CSV Statement Export (.csv)'),
              subtitle: const Text('UTF-8 comma-separated ledger entries'),
              onTap: () => runExport('CSV Export', () async {
                final bytes = LedgRCsvJsonExporter.buildStatementCsv(
                  statement: statement,
                  baseCurrency: appState.db.settings.baseCurrency,
                );
                await ExportPlatformHelper.saveOrShareBytes(
                  bytes: bytes,
                  fileName: 'ledgr-${ledger.id.toLowerCase()}-statement.csv',
                  mimeType: 'text/csv',
                );
              }),
            ),
            ListTile(
              leading: const Icon(Icons.data_object_rounded),
              title: const Text('Full JSON Vault Backup (ledgr-data.json)'),
              subtitle: const Text('Cross-compatible with v1.0.27 Desktop JSON'),
              onTap: () => runExport('JSON Backup', () async {
                final bytes = LedgRCsvJsonExporter.buildFullBackupJson(appState.db);
                await ExportPlatformHelper.saveOrShareBytes(
                  bytes: bytes,
                  fileName: 'ledgr-data.json',
                  mimeType: 'application/json',
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
