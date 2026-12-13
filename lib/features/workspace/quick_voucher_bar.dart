import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';

/// Desktop inline Quick Entry Bar (>= 768px) mirroring ledgr_desktop QuickVoucherBar.tsx.
class QuickVoucherBar extends ConsumerStatefulWidget {
  const QuickVoucherBar({super.key});

  @override
  ConsumerState<QuickVoucherBar> createState() => _QuickVoucherBarState();
}

class _QuickVoucherBarState extends ConsumerState<QuickVoucherBar> {
  VoucherType _type = VoucherType.Payment;
  String? _accountId;
  CurrencyCode _currency = CurrencyCode.THB;
  final _rateCtrl = TextEditingController(text: '1');
  final _debitCtrl = TextEditingController();
  final _creditCtrl = TextEditingController();
  final _narrationCtrl = TextEditingController();
  final String _date = AccountingEngine.todayIsoDate();

  @override
  void dispose() {
    _rateCtrl.dispose();
    _debitCtrl.dispose();
    _creditCtrl.dispose();
    _narrationCtrl.dispose();
    super.dispose();
  }

  void _onAccountChanged(String? id, List<Account> accounts, ErpSettings settings) {
    setState(() {
      _accountId = id;
      final acc = accounts.where((a) => a.id == id).firstOrNull;
      if (acc != null) {
        _currency = acc.currency;
        final rate = settings.defaultRates[acc.currency] ?? 1.0;
        _rateCtrl.text = rate.toString();
      }
    });
  }

  Future<void> _submit() async {
    final appState = ref.read(erpControllerProvider);
    final ledgerAccounts = appState.db.accounts
        .where((a) => a.ledgerId == appState.activeLedgerId && a.isActive)
        .toList();
    final resolvedAccountId =
        _accountId ?? (ledgerAccounts.isNotEmpty ? ledgerAccounts.first.id : null);
    if (resolvedAccountId == null) return;

    final rate = double.tryParse(_rateCtrl.text.trim()) ?? 1.0;
    final dr = double.tryParse(_debitCtrl.text.trim()) ?? 0.0;
    final cr = double.tryParse(_creditCtrl.text.trim()) ?? 0.0;

    final err = await ref.read(erpControllerProvider.notifier).createOrUpdateVoucher(
          ledgerId: appState.activeLedgerId,
          date: _date,
          type: _type,
          accountId: resolvedAccountId,
          narration: _narrationCtrl.text,
          currency: _currency,
          exchangeRate: rate,
          debit: dr,
          credit: cr,
        );

    if (err != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      }
      return;
    }

    _debitCtrl.clear();
    _creditCtrl.clear();
    _narrationCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    if (!appState.isAdmin) return const SizedBox.shrink();

    final accounts = appState.db.accounts
        .where((a) => a.ledgerId == appState.activeLedgerId && a.isActive)
        .toList();
    final activeAccId =
        (_accountId != null && accounts.any((a) => a.id == _accountId))
            ? _accountId
            : (accounts.isNotEmpty ? accounts.first.id : null);

    return LedgRGlassCard(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.all(10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 120,
            child: DropdownButtonFormField<VoucherType>(
              value: _type,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Type'),
              items: VoucherType.values
                  .map((t) => DropdownMenuItem(value: t, child: Text(t.name)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _type = v);
              },
            ),
          ),
          SizedBox(
            width: 210,
            child: DropdownButtonFormField<String>(
              value: activeAccId,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Account'),
              items: accounts
                  .map(
                    (a) => DropdownMenuItem(
                      value: a.id,
                      child: Text('${a.code} · ${a.name}', overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (v) => _onAccountChanged(v, accounts, appState.db.settings),
            ),
          ),
          SizedBox(
            width: 90,
            child: DropdownButtonFormField<CurrencyCode>(
              value: _currency,
              isDense: true,
              decoration: const InputDecoration(labelText: 'Curr'),
              items: CurrencyCode.values
                  .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    _currency = v;
                    _rateCtrl.text = (appState.db.settings.defaultRates[v] ?? 1.0).toString();
                  });
                }
              },
            ),
          ),
          SizedBox(
            width: 78,
            child: TextField(
              controller: _rateCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'FX Rate', isDense: true),
            ),
          ),
          SizedBox(
            width: 112,
            child: TextField(
              controller: _debitCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Debit (+)', isDense: true),
              onChanged: (v) {
                if (v.isNotEmpty && _type != VoucherType.Journal) _creditCtrl.clear();
              },
            ),
          ),
          SizedBox(
            width: 112,
            child: TextField(
              controller: _creditCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Credit (-)', isDense: true),
              onChanged: (v) {
                if (v.isNotEmpty && _type != VoucherType.Journal) _debitCtrl.clear();
              },
            ),
          ),
          SizedBox(
            width: 200,
            child: TextField(
              controller: _narrationCtrl,
              decoration: const InputDecoration(labelText: 'Narration', isDense: true),
              onSubmitted: (_) => _submit(),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: LedgRColors.cobalt,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onPressed: _submit,
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: const Text('Post'),
          ),
        ],
      ),
    );
  }
}
