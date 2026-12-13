import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';

class SettingsSheet extends ConsumerStatefulWidget {
  const SettingsSheet({super.key});

  @override
  ConsumerState<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<SettingsSheet> {
  late TextEditingController _companyCtrl;
  late TextEditingController _lockCtrl;
  late TextEditingController _presetsCtrl;
  late TextEditingController _adminPinCtrl;
  late TextEditingController _viewerPinCtrl;
  late CurrencyCode _baseCurrency;
  late Map<CurrencyCode, TextEditingController> _rateCtrls;

  @override
  void initState() {
    super.initState();
    final s = ref.read(erpControllerProvider).db.settings;
    _companyCtrl = TextEditingController(text: s.companyName);
    _lockCtrl = TextEditingController(text: s.periodLockDate);
    _presetsCtrl = TextEditingController(text: s.customNarrationPresets.join(', '));
    _adminPinCtrl = TextEditingController();
    _viewerPinCtrl = TextEditingController();
    _baseCurrency = s.baseCurrency;
    _rateCtrls = {
      for (final c in CurrencyCode.values)
        c: TextEditingController(text: (s.defaultRates[c] ?? 1.0).toString()),
    };
  }

  @override
  void dispose() {
    _companyCtrl.dispose();
    _lockCtrl.dispose();
    _presetsCtrl.dispose();
    _adminPinCtrl.dispose();
    _viewerPinCtrl.dispose();
    for (final c in _rateCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _importLegacyJson() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (res == null || res.files.single.path == null) return;
    try {
      final text = await File(res.files.single.path!).readAsString();
      await ref.read(erpControllerProvider.notifier).importLegacyJson(text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Imported ledgr-data.json into SQLite successfully!')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    final controller = ref.read(erpControllerProvider.notifier);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'ERP Settings & Security',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: appState.db.settings.isDark,
                onChanged: (_) => controller.toggleTheme(),
                title: const Text('Dark Frosted Glass Theme'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _companyCtrl,
                enabled: appState.isAdmin,
                decoration: const InputDecoration(labelText: 'Company / Entity Name'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<CurrencyCode>(
                      value: _baseCurrency,
                      decoration: const InputDecoration(labelText: 'Base Currency'),
                      items: CurrencyCode.values
                          .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                          .toList(),
                      onChanged: appState.isAdmin
                          ? (c) {
                              if (c != null) setState(() => _baseCurrency = c);
                            }
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _lockCtrl,
                      enabled: appState.isAdmin,
                      decoration: const InputDecoration(
                        labelText: 'Period Lock (YYYY-MM-DD)',
                        hintText: 'Leave blank = unlocked',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Default FX Rates (vs ${_baseCurrency.name})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: CurrencyCode.values.map((c) {
                  return SizedBox(
                    width: 100,
                    child: TextField(
                      controller: _rateCtrls[c],
                      enabled: appState.isAdmin,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: c.name, isDense: true),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _presetsCtrl,
                enabled: appState.isAdmin,
                decoration: const InputDecoration(
                  labelText: 'Quick Narration Presets (comma separated)',
                ),
              ),
              if (appState.isAdmin) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: LedgRColors.cobalt),
                  onPressed: () async {
                    final rates = {
                      for (final c in CurrencyCode.values)
                        c: double.tryParse(_rateCtrls[c]!.text.trim()) ?? 1.0,
                    };
                    final presets = _presetsCtrl.text
                        .split(',')
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList();
                    await controller.updateSettings(
                      companyName: _companyCtrl.text.trim(),
                      baseCurrency: _baseCurrency,
                      defaultRates: rates,
                      periodLockDate: _lockCtrl.text.trim(),
                      customNarrationPresets: presets,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Settings saved & queued for sync.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Save General Settings'),
                ),
                const Divider(height: 24),
                Text('Update Security PINs',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _adminPinCtrl,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'New Admin PIN'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        final err = await controller.changeUserPin(
                          UserRole.admin,
                          _adminPinCtrl.text,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(err ?? 'Admin PIN updated.')),
                          );
                        }
                        if (err == null) _adminPinCtrl.clear();
                      },
                      child: const Text('Set'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _viewerPinCtrl,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'New Viewer PIN'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        final err = await controller.changeUserPin(
                          UserRole.viewer,
                          _viewerPinCtrl.text,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(err ?? 'Viewer PIN updated.')),
                          );
                        }
                        if (err == null) _viewerPinCtrl.clear();
                      },
                      child: const Text('Set'),
                    ),
                  ],
                ),
                const Divider(height: 24),
                OutlinedButton.icon(
                  onPressed: _importLegacyJson,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Import v1.0.27 ledgr-data.json Backup'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: LedgRColors.crimson),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Start Fresh Blank Books?'),
                        content: const Text(
                          'Creates a rolling snapshot first, clears all demo vouchers, and starts clean LED-01 books.',
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: LedgRColors.crimson),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Clear to Blank'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await controller.clearAllBooksBlank();
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                  icon: const Icon(Icons.cleaning_services_rounded),
                  label: const Text('Clear All Data & Start Fresh Blank Books'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
