import 'dart:typed_data';
import 'package:excel/excel.dart';
import '../accounting/accounting_engine.dart';
import '../models/erp_models.dart';

class LedgRExcelExporter {
  LedgRExcelExporter._();

  static final CellStyle _headerStyle = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: ExcelColor.fromHexString('#0F172A'),
    horizontalAlign: HorizontalAlign.Left,
  );

  static String _safeSheetName(String raw, Set<String> used) {
    final cleaned = raw.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
    var candidate = cleaned.isEmpty ? 'Sheet' : cleaned;
    if (candidate.length > 31) candidate = candidate.substring(0, 31).trim();
    var finalName = candidate;
    var suffix = 2;
    while (used.contains(finalName)) {
      final tag = ' $suffix';
      final maxBase = 31 - tag.length;
      finalName = '${candidate.substring(0, candidate.length.clamp(0, maxBase))}$tag';
      suffix += 1;
    }
    used.add(finalName);
    return finalName;
  }

  static void _appendRow(Sheet sheet, int rowIdx, List<dynamic> values, {bool header = false}) {
    for (var c = 0; c < values.length; c++) {
      final val = values[c];
      final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx));
      if (val is num) {
        cell.value = DoubleCellValue(val.toDouble());
      } else {
        cell.value = TextCellValue(val?.toString() ?? '');
      }
      if (header) cell.cellStyle = _headerStyle;
    }
  }

  /// Generates Master Multi-Sheet Excel Backup matching ledgr_desktop masterExcelBackup.ts:
  /// Sheets: Overview, Ledgers, Accounts, one tab per Ledger, Recycle Bin, Settings.
  static Uint8List buildMasterBackupWorkbook(ErpDatabaseState db) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    final usedNames = <String>{};

    // 1. Overview
    final ovName = _safeSheetName('Overview', usedNames);
    final ov = excel[ovName];
    _appendRow(ov, 0, ['LedgR Master Backup Summary', 'Value'], header: true);
    _appendRow(ov, 1, ['Company', db.settings.companyName]);
    _appendRow(ov, 2, ['Base Currency', db.settings.baseCurrency.name]);
    _appendRow(ov, 3, ['Period Lock Date', db.settings.periodLockDate.isEmpty ? 'None' : db.settings.periodLockDate]);
    _appendRow(ov, 4, ['Total Ledgers', db.ledgers.length]);
    _appendRow(ov, 5, ['Total Accounts', db.accounts.length]);
    _appendRow(ov, 6, ['Active Vouchers', db.vouchers.where((v) => !v.isDeleted).length]);
    _appendRow(ov, 7, ['Recycle Bin Vouchers', db.vouchers.where((v) => v.isDeleted).length]);
    _appendRow(ov, 8, ['Exported At (UTC)', DateTime.now().toUtc().toIso8601String()]);

    // 2. Ledgers
    final ledSheet = excel[_safeSheetName('Ledgers', usedNames)];
    _appendRow(
      ledSheet,
      0,
      ['Ledger ID', 'Index', 'Name', 'Currency', 'Primary', 'Net Balance', 'Side', 'Entries'],
      header: true,
    );
    for (var i = 0; i < db.ledgers.length; i++) {
      final l = db.ledgers[i];
      final sum = AccountingEngine.computeLedgerSummary(l.id, db.accounts, db.vouchers);
      _appendRow(ledSheet, i + 1, [
        l.id,
        l.index,
        l.name,
        l.baseCurrency.name,
        l.isPrimary ? 'Yes' : 'No',
        sum.closingBalance.abs(),
        sum.closingSide.name,
        sum.entryCount,
      ]);
    }

    // 3. Accounts
    final accSheet = excel[_safeSheetName('Accounts', usedNames)];
    _appendRow(
      accSheet,
      0,
      ['ID', 'Ledger', 'Code', 'Name', 'Group', 'Currency', 'Opening', 'Side', 'Active'],
      header: true,
    );
    for (var i = 0; i < db.accounts.length; i++) {
      final a = db.accounts[i];
      _appendRow(accSheet, i + 1, [
        a.id,
        a.ledgerId,
        a.code,
        a.name,
        a.group.name,
        a.currency.name,
        a.openingBalance,
        a.openingType.name,
        a.isActive ? 'Yes' : 'No',
      ]);
    }

    // 4. Individual Ledger Tabs
    final accMap = {for (final a in db.accounts) a.id: a};
    for (final l in db.ledgers) {
      final tab = excel[_safeSheetName('${l.id} ${l.name}', usedNames)];
      _appendRow(
        tab,
        0,
        ['Voucher No', 'Date', 'Type', 'Account', 'Currency', 'Rate', 'Debit', 'Credit', 'Base Dr', 'Base Cr', 'Status', 'Narration'],
        header: true,
      );
      final list = AccountingEngine.sortVouchersChronologically(
        db.vouchers.where((v) => v.ledgerId == l.id && !v.isDeleted).toList(),
      );
      for (var i = 0; i < list.length; i++) {
        final v = list[i];
        final acc = accMap[v.accountId];
        _appendRow(tab, i + 1, [
          v.voucherNo,
          v.date,
          v.type.name,
          acc != null ? '${acc.code} · ${acc.name}' : v.accountId,
          v.currency.name,
          v.exchangeRate,
          v.debit,
          v.credit,
          v.baseDebit,
          v.baseCredit,
          v.status.name,
          v.narration,
        ]);
      }
    }

    // 5. Recycle Bin
    final binSheet = excel[_safeSheetName('Recycle Bin', usedNames)];
    _appendRow(
      binSheet,
      0,
      ['Voucher No', 'Ledger', 'Date', 'Type', 'Base Dr', 'Base Cr', 'Deleted At', 'Deleted By', 'Narration'],
      header: true,
    );
    final deleted = db.vouchers.where((v) => v.isDeleted).toList();
    for (var i = 0; i < deleted.length; i++) {
      final v = deleted[i];
      _appendRow(binSheet, i + 1, [
        v.voucherNo,
        v.ledgerId,
        v.date,
        v.type.name,
        v.baseDebit,
        v.baseCredit,
        v.deletedAt ?? '',
        v.deletedBy ?? '',
        v.narration,
      ]);
    }

    // 6. Settings
    final setSheet = excel[_safeSheetName('Settings', usedNames)];
    _appendRow(setSheet, 0, ['Setting Key', 'Value'], header: true);
    _appendRow(setSheet, 1, ['Company Name', db.settings.companyName]);
    _appendRow(setSheet, 2, ['Base Currency', db.settings.baseCurrency.name]);
    _appendRow(setSheet, 3, ['Period Lock', db.settings.periodLockDate]);
    var row = 4;
    for (final e in db.settings.defaultRates.entries) {
      _appendRow(setSheet, row++, ['FX Rate ${e.key.name}', e.value]);
    }

    if (defaultSheet != null && !usedNames.contains(defaultSheet)) {
      excel.delete(defaultSheet);
    }

    return Uint8List.fromList(excel.encode()!);
  }

  /// Exports active workspace view (`Ledger Statement`, `Trial Balance`, or `Day Book Summary`).
  static Uint8List buildReportWorkbook({
    required WorkspaceView view,
    required Ledger ledger,
    required CurrencyCode baseCurrency,
    required LedgerStatementResult statement,
    required TrialBalanceResult trialBalance,
    required DayBookSummary dayBook,
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();

    final String sheetTitle = switch (view) {
      WorkspaceView.ledger => 'Ledger Statement',
      WorkspaceView.trialBalance => 'Trial Balance',
      WorkspaceView.dayBook => 'Day Book Summary',
    };
    final sheet = excel[sheetTitle];

    if (view == WorkspaceView.ledger) {
      _appendRow(
        sheet,
        0,
        ['Date', 'Voucher No', 'Type', 'Account', 'Currency', 'Debit', 'Credit', 'Running (${baseCurrency.name})', 'Side', 'Narration'],
        header: true,
      );
      _appendRow(sheet, 1, [
        'B/F',
        '—',
        'Opening',
        'Brought Forward Balance',
        baseCurrency.name,
        0,
        0,
        statement.openingBalance.abs(),
        statement.openingSide.name,
        '',
      ]);
      for (var i = 0; i < statement.rows.length; i++) {
        final r = statement.rows[i];
        final v = r.voucher;
        _appendRow(sheet, i + 2, [
          v.date,
          v.voucherNo,
          v.type.name,
          '${r.accountCode} · ${r.accountName}',
          v.currency.name,
          v.baseDebit,
          v.baseCredit,
          r.runningBalance.abs(),
          r.runningSide.name,
          v.narration,
        ]);
      }
    } else if (view == WorkspaceView.trialBalance) {
      _appendRow(
        sheet,
        0,
        ['Code', 'Account', 'Group', 'Open Dr', 'Open Cr', 'Period Dr', 'Period Cr', 'Close Dr', 'Close Cr'],
        header: true,
      );
      for (var i = 0; i < trialBalance.rows.length; i++) {
        final r = trialBalance.rows[i];
        _appendRow(sheet, i + 1, [
          r.account.code,
          r.account.name,
          r.account.group.name,
          r.openingDr,
          r.openingCr,
          r.periodDr,
          r.periodCr,
          r.closingDr,
          r.closingCr,
        ]);
      }
    } else {
      _appendRow(
        sheet,
        0,
        ['Voucher No', 'Date', 'Type', 'Account', 'Base Dr', 'Base Cr', 'Narration'],
        header: true,
      );
      for (var i = 0; i < dayBook.rows.length; i++) {
        final r = dayBook.rows[i];
        final v = r.voucher;
        _appendRow(sheet, i + 1, [
          v.voucherNo,
          v.date,
          v.type.name,
          '${r.accountCode} · ${r.accountName}',
          v.baseDebit,
          v.baseCredit,
          v.narration,
        ]);
      }
    }

    if (defaultSheet != null && defaultSheet != sheetTitle) {
      excel.delete(defaultSheet);
    }

    return Uint8List.fromList(excel.encode()!);
  }
}
