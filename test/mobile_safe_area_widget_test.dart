import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr_flutter/app/responsive_shell.dart';
import 'package:ledgr_flutter/app/theme.dart';
import 'package:ledgr_flutter/core/models/erp_models.dart';
import 'package:ledgr_flutter/data/db/app_database.dart';
import 'package:ledgr_flutter/data/repositories/erp_repository.dart';
import 'package:path/path.dart' as p;

void main() {
  testWidgets('Mobile 4-Tab shell & Quick Entry have zero overflow under Android insets + IME',
      (tester) async {
    final testDir = Directory(r'D:\LedgR\LedgR_AG_app\ledgr_flutter\.dart_tool\test_widget_db');
    late AppDatabase db;
    late ProviderContainer container;

    await tester.runAsync(() async {
      if (await testDir.exists()) {
        await testDir.delete(recursive: true);
      }
      await testDir.create(recursive: true);

      db = AppDatabase(
        customDbPath: p.join(testDir.path, 'widget.db'),
        customBackupsDir: p.join(testDir.path, 'backups'),
      );
      container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );

      final notifier = container.read(erpControllerProvider.notifier);
      for (var i = 0; i < 60 && container.read(erpControllerProvider).loading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      notifier.loginWithPin(UserRole.admin, '1234');
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 780),
            padding: EdgeInsets.only(top: 48, bottom: 34),
            viewPadding: EdgeInsets.only(top: 48, bottom: 34),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: MaterialApp(
            theme: LedgRTheme.light(),
            home: const ResponsiveShell(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify 4 bottom tabs are rendered without overflow
    expect(find.text('Hub'), findsOneWidget);
    expect(find.text('Ledger'), findsOneWidget);
    expect(find.text('+ Entry'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);

    // Switch to Quick Entry tab with active 300px keyboard inset
    await tester.tap(find.text('+ Entry'));
    await tester.pumpAndSettle();
    expect(find.text('Save Voucher (0ms Offline + Sync)'), findsOneWidget);

    // Switch to Ledger tab and More tab
    await tester.tap(find.text('Ledger'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Export Center (Excel / PDF / CSV / JSON)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      container.dispose();
      await db.close();
    });
  });
}
