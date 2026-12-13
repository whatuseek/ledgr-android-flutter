import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../accounting/accounting_engine.dart';
import '../models/erp_models.dart';

class LedgRPdfExporter {
  LedgRPdfExporter._();

  static Future<Uint8List> buildExecutivePdf({
    required String companyName,
    required Ledger ledger,
    required CurrencyCode baseCurrency,
    required WorkspaceView activeView,
    required FilterState filters,
    required LedgerStatementResult statement,
    required TrialBalanceResult trialBalance,
    required DayBookSummary dayBook,
    String sortOrder = 'asc',
  }) async {
    final doc = pw.Document();
    final viewTitle = switch (activeView) {
      WorkspaceView.ledger => 'General Ledger Statement',
      WorkspaceView.trialBalance => 'Trial Balance Summary',
      WorkspaceView.dayBook => 'Day Book Voucher Register',
    };

    final periodStr = (filters.fromDate.isNotEmpty || filters.toDate.isNotEmpty)
        ? '${filters.fromDate.isEmpty ? "Beginning" : filters.fromDate} to ${filters.toDate.isEmpty ? "Present" : filters.toDate}'
        : 'All Recorded Periods';

    late final List<String> headers;
    late final List<List<String>> rows;

    if (activeView == WorkspaceView.ledger) {
      headers = ['Date', 'Voucher No', 'Type', 'Account', 'Narration', 'Base Dr', 'Base Cr', 'Running Bal'];
      final ordered = sortOrder == 'desc' ? statement.rows.reversed.toList() : statement.rows;
      rows = [
        [
          'B/F',
          '—',
          'Opening',
          'Brought Forward Balance',
          '',
          '—',
          '—',
          AccountingEngine.formatSignedBalance(statement.openingBalance, baseCurrency),
        ],
        ...ordered.map((r) {
          final v = r.voucher;
          return [
            v.date,
            v.voucherNo,
            v.type.name,
            '${r.accountCode} · ${r.accountName}',
            v.narration,
            v.baseDebit > 0 ? AccountingEngine.formatNumber(v.baseDebit) : '—',
            v.baseCredit > 0 ? AccountingEngine.formatNumber(v.baseCredit) : '—',
            AccountingEngine.formatSignedBalance(r.runningBalance, baseCurrency),
          ];
        }),
      ];
    } else if (activeView == WorkspaceView.trialBalance) {
      headers = ['Code', 'Account', 'Group', 'Open Dr', 'Open Cr', 'Period Dr', 'Period Cr', 'Close Dr', 'Close Cr'];
      rows = [
        ...trialBalance.rows.map((r) => [
              r.account.code,
              r.account.name,
              r.account.group.name,
              AccountingEngine.formatNumber(r.openingDr),
              AccountingEngine.formatNumber(r.openingCr),
              AccountingEngine.formatNumber(r.periodDr),
              AccountingEngine.formatNumber(r.periodCr),
              AccountingEngine.formatNumber(r.closingDr),
              AccountingEngine.formatNumber(r.closingCr),
            ]),
        [
          'TOTAL',
          '',
          '',
          AccountingEngine.formatNumber(trialBalance.totals.openingDr),
          AccountingEngine.formatNumber(trialBalance.totals.openingCr),
          AccountingEngine.formatNumber(trialBalance.totals.periodDr),
          AccountingEngine.formatNumber(trialBalance.totals.periodCr),
          AccountingEngine.formatNumber(trialBalance.totals.closingDr),
          AccountingEngine.formatNumber(trialBalance.totals.closingCr),
        ],
      ];
    } else {
      headers = ['Voucher No', 'Date', 'Type', 'Account', 'Narration', 'Base Dr', 'Base Cr'];
      rows = dayBook.rows.map((r) {
        final v = r.voucher;
        return [
          v.voucherNo,
          v.date,
          v.type.name,
          '${r.accountCode} · ${r.accountName}',
          v.narration,
          v.baseDebit > 0 ? AccountingEngine.formatNumber(v.baseDebit) : '—',
          v.baseCredit > 0 ? AccountingEngine.formatNumber(v.baseCredit) : '—',
        ];
      }).toList();
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        header: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.all(14),
          margin: const pw.EdgeInsets.only(bottom: 12),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF0F172A),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    companyName,
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    '$viewTitle  •  ${ledger.id} — ${ledger.name}',
                    style: const pw.TextStyle(
                      color: PdfColor.fromInt(0xFF94A3B8),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Period: $periodStr',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 9),
                  ),
                  pw.Text(
                    'Base Currency: ${baseCurrency.name}',
                    style: const pw.TextStyle(color: PdfColor.fromInt(0xFFCBD5E1), fontSize: 9),
                  ),
                ],
              ),
            ],
          ),
        ),
        build: (ctx) => [
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 8.5,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF1E3A5F),
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            oddRowDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF8FAFC),
            ),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          ),
        ],
      ),
    );

    return doc.save();
  }
}
