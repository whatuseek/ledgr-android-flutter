import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr_flutter/core/models/erp_models.dart';
import 'package:ledgr_flutter/data/db/app_database.dart';
import 'package:ledgr_flutter/data/repositories/erp_repository.dart';
import 'package:path/path.dart' as p;

void main() {
  test('SQLite 0-ms optimistic voucher save enqueues sync_queue and 1-Tap UNDO reverts atomically', () async {
    final testDir = Directory(r'D:\LedgR\LedgR_AG_app\ledgr_flutter\.dart_tool\test_db');
    if (await testDir.exists()) {
      await testDir.delete(recursive: true);
    }
    await testDir.create(recursive: true);

    final dbPath = p.join(testDir.path, 'unit_test.db');
    final backupsPath = p.join(testDir.path, 'backups');
    final database = AppDatabase(customDbPath: dbPath, customBackupsDir: backupsPath);
    final controller = ErpController(database);

    // Wait briefly for initial _bootstrap to load seeded state
    for (var i = 0; i < 30 && controller.state.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    expect(controller.loginWithPin(UserRole.admin, '1234'), true);
    final initialCount = controller.state.db.vouchers.length;

    final err = await controller.createOrUpdateVoucher(
      ledgerId: 'LED-01',
      date: '2026-12-13',
      type: VoucherType.Payment,
      accountId: 'acc-01-cash',
      narration: 'Courier dispatch test',
      currency: CurrencyCode.THB,
      exchangeRate: 1.0,
      debit: 0,
      credit: 150,
    );

    expect(err, isNull);
    expect(controller.state.db.vouchers.length, initialCount + 1);
    expect(controller.state.activeUndo, isNotNull);
    expect(await database.getPendingQueueCount(), 1);

    // Trigger 8-second UNDO before sync
    await controller.triggerUndo();
    expect(controller.state.activeUndo, isNull);
    expect(controller.state.db.vouchers.length, initialCount);
    expect(await database.getPendingQueueCount(), 0);

    controller.dispose();
    await database.close();
  });
}
