import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';
import '../../data/repositories/erp_repository.dart';

class VoucherEditSheet extends ConsumerStatefulWidget {
  final Voucher voucher;

  const VoucherEditSheet({super.key, required this.voucher});

  @override
  ConsumerState<VoucherEditSheet> createState() => _VoucherEditSheetState();
}

class _VoucherEditSheetState extends ConsumerState<VoucherEditSheet> {
  late TextEditingController _dateCtrl;
  late TextEditingController _narrationCtrl;
  late TextEditingController _rateCtrl;
  late TextEditingController _drCtrl;
  late TextEditingController _crCtrl;
  late TextEditingController _attachCtrl;
  late VoucherType _type;
  late String _accountId;
  late CurrencyCode _currency;

  @override
  void initState() {
    super.initState();
    final v = widget.voucher;
    _dateCtrl = TextEditingController(text: v.date);
    _narrationCtrl = TextEditingController(text: v.narration);
    _rateCtrl = TextEditingController(text: v.exchangeRate.toString());
    _drCtrl = TextEditingController(text: v.debit > 0 ? v.debit.toStringAsFixed(2) : '');
    _crCtrl = TextEditingController(text: v.credit > 0 ? v.credit.toStringAsFixed(2) : '');
    _attachCtrl = TextEditingController(text: v.attachmentUrl ?? '');
    _type = v.type;
    _accountId = v.accountId;
    _currency = v.currency;
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _narrationCtrl.dispose();
    _rateCtrl.dispose();
    _drCtrl.dispose();
    _crCtrl.dispose();
    _attachCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(erpControllerProvider);
    final v = widget.voucher;
    final isLocked =
        AccountingEngine.isDateLocked(v.date, appState.db.settings.periodLockDate);
    final canEdit =
        appState.isAdmin && !isLocked && v.status == VoucherStatus.Active && !v.isDeleted;

    final accounts = appState.db.accounts
        .where((a) => a.ledgerId == v.ledgerId && (a.isActive || a.id == v.accountId))
        .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: LedgRColors.cobalt.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      v.voucherNo,
                      style: LedgRTheme.monoStyle(
                        context,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: LedgRColors.cobalt,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(v.status.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
              if (isLocked)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Period locked up to ${appState.db.settings.periodLockDate} — read only.',
                    style: const TextStyle(color: LedgRColors.amber, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _dateCtrl,
                      enabled: canEdit,
                      decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<VoucherType>(
                      value: _type,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: VoucherType.values
                          .map((t) => DropdownMenuItem(value: t, child: Text(t.name)))
                          .toList(),
                      onChanged: canEdit ? (val) => setState(() => _type = val ?? _type) : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: accounts.any((a) => a.id == _accountId)
                    ? _accountId
                    : (accounts.isNotEmpty ? accounts.first.id : null),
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
                onChanged: canEdit ? (val) => setState(() => _accountId = val ?? _accountId) : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<CurrencyCode>(
                      value: _currency,
                      decoration: const InputDecoration(labelText: 'Currency'),
                      items: CurrencyCode.values
                          .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                          .toList(),
                      onChanged: canEdit
                          ? (c) {
                              if (c != null) {
                                setState(() {
                                  _currency = c;
                                  _rateCtrl.text =
                                      (appState.db.settings.defaultRates[c] ?? 1.0).toString();
                                });
                              }
                            }
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _rateCtrl,
                      enabled: canEdit,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'FX Rate'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _drCtrl,
                      enabled: canEdit,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Debit (+)'),
                      onChanged: (val) {
                        if (val.isNotEmpty && _type != VoucherType.Journal) _crCtrl.clear();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _crCtrl,
                      enabled: canEdit,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Credit (-)'),
                      onChanged: (val) {
                        if (val.isNotEmpty && _type != VoucherType.Journal) _drCtrl.clear();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _narrationCtrl,
                enabled: canEdit,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Narration'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _attachCtrl,
                enabled: canEdit,
                decoration: const InputDecoration(
                  labelText: 'Receipt / Attachment URL (http/https)',
                ),
              ),
              const SizedBox(height: 14),
              if (appState.isAdmin && !v.isDeleted)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canEdit)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: LedgRColors.cobalt),
                        onPressed: () async {
                          final err = await ref
                              .read(erpControllerProvider.notifier)
                              .createOrUpdateVoucher(
                                existingId: v.id,
                                ledgerId: v.ledgerId,
                                date: _dateCtrl.text.trim(),
                                type: _type,
                                accountId: _accountId,
                                narration: _narrationCtrl.text,
                                currency: _currency,
                                exchangeRate: double.tryParse(_rateCtrl.text.trim()) ?? 1.0,
                                debit: double.tryParse(_drCtrl.text.trim()) ?? 0.0,
                                credit: double.tryParse(_crCtrl.text.trim()) ?? 0.0,
                                attachmentUrl: _attachCtrl.text,
                              );
                          if (!context.mounted) return;
                          if (err != null) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text(err)));
                          } else {
                            Navigator.pop(context);
                          }
                        },
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: const Text('Save Changes'),
                      ),
                    if (v.status == VoucherStatus.Active)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final err = await ref
                              .read(erpControllerProvider.notifier)
                              .reverseVoucher(v.id, AccountingEngine.todayIsoDate());
                          if (!context.mounted) return;
                          if (err != null) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text(err)));
                          } else {
                            Navigator.pop(context);
                          }
                        },
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: const Text('SAP FB08 Reverse'),
                      ),
                    if (!isLocked)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: LedgRColors.crimson),
                        onPressed: () async {
                          final err = await ref
                              .read(erpControllerProvider.notifier)
                              .softDeleteVoucher(v.id);
                          if (!context.mounted) return;
                          if (err != null) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text(err)));
                          } else {
                            Navigator.pop(context);
                          }
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('Recycle Bin'),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
