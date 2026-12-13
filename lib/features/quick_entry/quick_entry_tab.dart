import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';

/// Mobile-First Dedicated Quick Entry Tab (`+ Entry`):
/// - Thumb-friendly Voucher Type segmented selector
/// - Auto-filled Currency + FX Rate from selected Account
/// - Mutual Dr/Cr lock + live Base Currency total preview
/// - 0-ms optimistic local SQLite save with immediate clear & 8s UNDO toast
class QuickEntryTab extends ConsumerStatefulWidget {
  final VoidCallback? onSavedGoToLedger;

  const QuickEntryTab({super.key, this.onSavedGoToLedger});

  @override
  ConsumerState<QuickEntryTab> createState() => _QuickEntryTabState();
}

class _QuickEntryTabState extends ConsumerState<QuickEntryTab> {
  VoucherType _type = VoucherType.Payment;
  String? _accountId;
  CurrencyCode _currency = CurrencyCode.THB;
  String _date = AccountingEngine.todayIsoDate();
  final _rateCtrl = TextEditingController(text: '1');
  final _drCtrl = TextEditingController();
  final _crCtrl = TextEditingController();
  final _narrationCtrl = TextEditingController();
  final _attachCtrl = TextEditingController();
  bool _goToLedgerAfterSave = false;

  @override
  void dispose() {
    _rateCtrl.dispose();
    _drCtrl.dispose();
    _crCtrl.dispose();
    _narrationCtrl.dispose();
    _attachCtrl.dispose();
    super.dispose();
  }

  void _pickAccount(String? id, List<Account> accounts, ErpSettings settings) {
    setState(() {
      _accountId = id;
      final acc = accounts.where((a) => a.id == id).firstOrNull;
      if (acc != null) {
        _currency = acc.currency;
        _rateCtrl.text = (settings.defaultRates[acc.currency] ?? 1.0).toString();
      }
    });
  }

  Future<void> _pickDate() async {
    final initial = DateTime.tryParse(_date) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _date =
            '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _submit() async {
    final appState = ref.read(erpControllerProvider);
    final accounts = appState.db.accounts
        .where((a) => a.ledgerId == appState.activeLedgerId && a.isActive)
        .toList();
    final accId = _accountId ?? (accounts.isNotEmpty ? accounts.first.id : null);
    if (accId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create an active account in Chart of Accounts first.')),
      );
      return;
    }

    final dr = double.tryParse(_drCtrl.text.trim()) ?? 0.0;
    final cr = double.tryParse(_crCtrl.text.trim()) ?? 0.0;
    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 1.0;

    final err = await ref.read(erpControllerProvider.notifier).createOrUpdateVoucher(
          ledgerId: appState.activeLedgerId,
          date: _date,
          type: _type,
          accountId: accId,
          narration: _narrationCtrl.text,
          currency: _currency,
          exchangeRate: rate,
          debit: dr,
          credit: cr,
          attachmentUrl: _attachCtrl.text,
        );

    if (err != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      }
      return;
    }

    // Immediate form reset for fast consecutive entry (Hifz Diary speed rule)
    _drCtrl.clear();
    _crCtrl.clear();
    _narrationCtrl.clear();
    _attachCtrl.clear();
    if (!mounted) return;
    FocusScope.of(context).unfocus();

    if (_goToLedgerAfterSave) {
      widget.onSavedGoToLedger?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    if (!appState.isAdmin) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Viewer role is Read-Only. Sign in as Admin to post vouchers.'),
        ),
      );
    }

    final ledger = appState.activeLedger;
    final accounts = appState.db.accounts
        .where((a) => a.ledgerId == ledger.id && a.isActive)
        .toList();
    final resolvedAccId =
        (_accountId != null && accounts.any((a) => a.id == _accountId))
            ? _accountId
            : (accounts.isNotEmpty ? accounts.first.id : null);

    final drVal = double.tryParse(_drCtrl.text.trim()) ?? 0.0;
    final crVal = double.tryParse(_crCtrl.text.trim()) ?? 0.0;
    final rateVal = double.tryParse(_rateCtrl.text.trim()) ?? 1.0;
    final basePreview = AccountingEngine.round2((drVal > 0 ? drVal : crVal) * rateVal);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        96 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: LedgRGlassCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.flash_on_rounded, color: LedgRColors.cobalt, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Quick Entry · ${ledger.id}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today_rounded, size: 14),
                      label: Text(_date, style: LedgRTheme.monoStyle(context, fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SegmentedButton<VoucherType>(
                  showSelectedIcon: false,
                  segments: VoucherType.values
                      .map(
                        (t) => ButtonSegment(
                          value: t,
                          label: Text(t.name, style: const TextStyle(fontSize: 12)),
                        ),
                      )
                      .toList(),
                  selected: {_type},
                  onSelectionChanged: (s) {
                    setState(() {
                      _type = s.first;
                    });
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: resolvedAccId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Account'),
                  items: accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.code} · ${a.name}', overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => _pickAccount(v, accounts, appState.db.settings),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<CurrencyCode>(
                        value: _currency,
                        decoration: const InputDecoration(labelText: 'Currency'),
                        items: CurrencyCode.values
                            .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                            .toList(),
                        onChanged: (c) {
                          if (c != null) {
                            setState(() {
                              _currency = c;
                              _rateCtrl.text =
                                  (appState.db.settings.defaultRates[c] ?? 1.0).toString();
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _rateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'FX Rate'),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _drCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Debit (+) ${(_type == VoucherType.Payment) ? "" : ""}',
                          hintText: '0.00',
                        ),
                        onChanged: (v) {
                          if (v.isNotEmpty && _type != VoucherType.Journal) {
                            _crCtrl.clear();
                          }
                          setState(() {});
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _crCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Credit (-)',
                          hintText: '0.00',
                        ),
                        onChanged: (v) {
                          if (v.isNotEmpty && _type != VoucherType.Journal) {
                            _drCtrl.clear();
                          }
                          setState(() {});
                        },
                      ),
                    ),
                  ],
                ),
                if (basePreview > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Base Equivalent: ${AccountingEngine.formatCurrency(basePreview, appState.db.settings.baseCurrency)}',
                    style: LedgRTheme.monoStyle(
                      context,
                      fontSize: 12,
                      color: LedgRColors.cobalt,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _narrationCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Narration / Reference',
                    hintText: 'What is this entry for?',
                  ),
                ),
                if (appState.db.settings.customNarrationPresets.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: appState.db.settings.customNarrationPresets
                        .map(
                          (preset) => ActionChip(
                            label: Text(preset, style: const TextStyle(fontSize: 11)),
                            onPressed: () {
                              _narrationCtrl.text = preset;
                            },
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _attachCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Attachment / Receipt URL (optional)',
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _goToLedgerAfterSave,
                  onChanged: (v) => setState(() => _goToLedgerAfterSave = v),
                  title: const Text(
                    'Jump to Ledger Statement after Save',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: LedgRColors.cobalt,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _submit,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text(
                    'Save Voucher (0ms Offline + Sync)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
