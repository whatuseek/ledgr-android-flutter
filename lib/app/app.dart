import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/erp_repository.dart';
import '../features/auth/login_screen.dart';
import 'responsive_shell.dart';
import 'safe_chrome.dart';
import 'theme.dart';

class LedgRApp extends ConsumerWidget {
  const LedgRApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(erpControllerProvider);
    final isDark = appState.db.settings.isDark;

    return MaterialApp(
      title: 'LedgR ERP',
      debugShowCheckedModeBanner: false,
      theme: LedgRTheme.light(),
      darkTheme: LedgRTheme.dark(),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: LedgRSafeChrome(
        isDark: isDark,
        child: appState.loading
            ? const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              )
            : (appState.currentUser == null
                ? const LoginScreen()
                : const ResponsiveShell()),
      ),
    );
  }
}
