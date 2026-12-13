import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr_flutter/core/accounting/accounting_engine.dart';
import 'package:ledgr_flutter/core/models/erp_models.dart';

void main() {
  group('AccountingEngine', () {
    test('round2 avoids float drift and formats Dr/Cr balances', () {
      expect(AccountingEngine.round2(10.005), 10.01);
      expect(
        AccountingEngine.formatSignedBalance(1500.5, CurrencyCode.THB),
        'THB 1,500.50 Dr',
      );
      expect(
        AccountingEngine.formatSignedBalance(-250, CurrencyCode.USD),
        'USD 250.00 Cr',
      );
    });

    test('computes dynamic B/F opening and running balance accurately', () {
      const accounts = [
        Account(
          id: 'acc-1',
          ledgerId: 'LED-01',
          code: '1010',
          name: 'Bank',
          group: AccountGroup.Bank,
          currency: CurrencyCode.THB,
          openingBalance: 1000,
          openingType: BalanceSide.Dr,
          isActive: true,
          createdAt: '2026-01-01T00:00:00.000Z',
        ),
      ];
      const vouchers = [
        Voucher(
          id: 'v1',
          ledgerId: 'LED-01',
          voucherNo: 'REC-0001',
          date: '2026-01-10',
          type: VoucherType.Receipt,
          accountId: 'acc-1',
          narration: 'Pre-period receipt',
          currency: CurrencyCode.THB,
          exchangeRate: 1,
          debit: 500,
          credit: 0,
          baseDebit: 500,
          baseCredit: 0,
          createdBy: 'admin',
          createdAt: '2026-01-10T00:00:00.000Z',
          updatedAt: '2026-01-10T00:00:00.000Z',
        ),
        Voucher(
          id: 'v2',
          ledgerId: 'LED-01',
          voucherNo: 'PAY-0001',
          date: '2026-02-05',
          type: VoucherType.Payment,
          accountId: 'acc-1',
          narration: 'In-period payout',
          currency: CurrencyCode.THB,
          exchangeRate: 1,
          debit: 0,
          credit: 200,
          baseDebit: 0,
          baseCredit: 200,
          createdBy: 'admin',
          createdAt: '2026-02-05T00:00:00.000Z',
          updatedAt: '2026-02-05T00:00:00.000Z',
        ),
      ];

      final stmt = AccountingEngine.computeLedgerStatement(
        'LED-01',
        accounts,
        vouchers,
        const FilterState(fromDate: '2026-02-01', toDate: '2026-02-28'),
      );

      expect(stmt.openingBalance, 1500.0);
      expect(stmt.rows.length, 1);
      expect(stmt.closingBalance, 1300.0);
      expect(stmt.closingSide, BalanceSide.Dr);
    });

    test('period lock guard blocks dates on or before lock date', () {
      expect(AccountingEngine.isDateLocked('2026-10-31', '2026-10-31'), true);
      expect(AccountingEngine.isDateLocked('2026-10-15', '2026-10-31'), true);
      expect(AccountingEngine.isDateLocked('2026-11-01', '2026-10-31'), false);
      expect(AccountingEngine.isDateLocked('2026-01-01', ''), false);
    });

    test('Trial Balance totals reconcile across accounts', () {
      const accounts = [
        Account(
          id: 'a1',
          ledgerId: 'LED-01',
          code: '1001',
          name: 'Cash',
          group: AccountGroup.Cash,
          currency: CurrencyCode.THB,
          openingBalance: 400,
          openingType: BalanceSide.Dr,
          isActive: true,
          createdAt: '2026-01-01T00:00:00Z',
        ),
        Account(
          id: 'a2',
          ledgerId: 'LED-01',
          code: '3001',
          name: 'Capital',
          group: AccountGroup.Equity,
          currency: CurrencyCode.THB,
          openingBalance: 400,
          openingType: BalanceSide.Cr,
          isActive: true,
          createdAt: '2026-01-01T00:00:00Z',
        ),
      ];
      final tb = AccountingEngine.computeTrialBalance('LED-01', accounts, const [], '', '');
      expect(tb.totals.openingDr, 400);
      expect(tb.totals.openingCr, 400);
      expect(tb.totals.closingDr, tb.totals.closingCr);
    });
  });
}
