import 'dart:convert';
import 'dart:typed_data';
import '../models/erp_models.dart';

class LedgRCsvJsonExporter {
  LedgRCsvJsonExporter._();

  static String _escape(String raw) {
    if (raw.contains(',') || raw.contains('"') || raw.contains('\n')) {
      return '"${raw.replaceAll('"', '""')}"';
    }
    return raw;
  }

  static Uint8List buildStatementCsv({
    required LedgerStatementResult statement,
    required CurrencyCode baseCurrency,
  }) {
    final buf = StringBuffer();
    buf.writeln('Date,VoucherNo,Type,Account,Currency,ExchangeRate,Debit,Credit,BaseDebit,BaseCredit,RunningBalance,Side,Status,Narration');
    buf.writeln(
      'B/F,—,Opening,Brought Forward,${baseCurrency.name},1,0,0,0,0,${statement.openingBalance.toStringAsFixed(2)},${statement.openingSide.name},Active,""',
    );
    for (final r in statement.rows) {
      final v = r.voucher;
      buf.writeln([
        v.date,
        v.voucherNo,
        v.type.name,
        _escape('${r.accountCode} · ${r.accountName}'),
        v.currency.name,
        v.exchangeRate,
        v.debit.toStringAsFixed(2),
        v.credit.toStringAsFixed(2),
        v.baseDebit.toStringAsFixed(2),
        v.baseCredit.toStringAsFixed(2),
        r.runningBalance.toStringAsFixed(2),
        r.runningSide.name,
        v.status.name,
        _escape(v.narration),
      ].join(','));
    }
    return Uint8List.fromList(utf8.encode(buf.toString()));
  }

  static Uint8List buildFullBackupJson(ErpDatabaseState state) {
    return Uint8List.fromList(utf8.encode(state.toPrettyJson()));
  }
}
