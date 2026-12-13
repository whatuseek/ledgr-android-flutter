import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr_flutter/core/data/default_seed.dart';
import 'package:ledgr_flutter/core/models/erp_models.dart';
import 'package:ledgr_flutter/data/sync/sync_merger.dart';

void main() {
  group('SyncMerger', () {
    test('reconcileVoucherNumbers resolves cross-device voucherNo collisions deterministically', () {
      const vLocal = Voucher(
        id: 'v-local',
        ledgerId: 'LED-01',
        voucherNo: 'PAY-0010',
        date: '2026-12-10',
        type: VoucherType.Payment,
        accountId: 'acc-1',
        narration: 'Local entry',
        currency: CurrencyCode.THB,
        exchangeRate: 1,
        debit: 0,
        credit: 100,
        baseDebit: 0,
        baseCredit: 100,
        createdBy: 'admin',
        createdAt: '2026-12-10T08:00:00.000Z',
        updatedAt: '2026-12-10T08:00:00.000Z',
      );
      const vRemote = Voucher(
        id: 'v-remote',
        ledgerId: 'LED-01',
        voucherNo: 'PAY-0010',
        date: '2026-12-10',
        type: VoucherType.Payment,
        accountId: 'acc-1',
        narration: 'Phone offline entry',
        currency: CurrencyCode.THB,
        exchangeRate: 1,
        debit: 0,
        credit: 250,
        baseDebit: 0,
        baseCredit: 250,
        createdBy: 'admin',
        createdAt: '2026-12-10T09:00:00.000Z',
        updatedAt: '2026-12-10T09:00:00.000Z',
      );

      final res = SyncMerger.reconcileVoucherNumbers([vLocal, vRemote]);
      expect(res.renumberedCount, 1);
      final localOut = res.vouchers.firstWhere((v) => v.id == 'v-local');
      final remoteOut = res.vouchers.firstWhere((v) => v.id == 'v-remote');
      expect(localOut.voucherNo, 'PAY-0010');
      expect(remoteOut.voucherNo, 'PAY-0011');
    });

    test('mergeDatabaseStates respects 120d tombstones and never overwrites local users', () {
      final base = DefaultSeedData.createInitial();
      final remote = base.copyWith(
        users: const [
          UserAccount(
            username: 'admin',
            displayName: 'Remote Admin',
            role: UserRole.admin,
            pin: '9999',
          ),
        ],
        syncTombstones: SyncTombstones(
          vouchers: {'v-seed-002': '2026-12-12T10:00:00.000Z'},
        ),
      );

      final outcome = SyncMerger.mergeDatabaseStates(base, remote, now: DateTime.utc(2026, 12, 13));
      expect(outcome.mergedState.users.first.pin, '1234');
      expect(outcome.mergedState.vouchers.any((v) => v.id == 'v-seed-002'), false);
    });
  });
}
