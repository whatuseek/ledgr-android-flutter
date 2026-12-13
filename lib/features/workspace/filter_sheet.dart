import 'package:flutter/material.dart';
import '../../core/accounting/accounting_engine.dart';
import '../../core/models/erp_models.dart';

class FilterSheet extends StatefulWidget {
  final FilterState current;
  final List<Account> ledgerAccounts;

  const FilterSheet({
    super.key,
    required this.current,
    required this.ledgerAccounts,
  });

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late FilterState _draft;
  late TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _draft = widget.current;
    _searchCtrl = TextEditingController(text: widget.current.search);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isFrom) async {
    final initial = DateTime.tryParse(isFrom ? _draft.fromDate : _draft.toDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      final iso =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() {
        _draft = isFrom
            ? _draft.copyWith(fromDate: iso, preset: PeriodPreset.all)
            : _draft.copyWith(toDate: iso, preset: PeriodPreset.all);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    'Filters & Period',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context, const FilterState());
                    },
                    child: const Text('Reset All'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(
                  labelText: 'Search Voucher No / Narration / Account',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) => _draft = _draft.copyWith(search: v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _draft.accountId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Account Scope'),
                items: [
                  const DropdownMenuItem(value: 'ALL', child: Text('All Accounts')),
                  ...widget.ledgerAccounts.map(
                    (a) => DropdownMenuItem(
                      value: a.id,
                      child: Text('${a.code} · ${a.name}', overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _draft = _draft.copyWith(accountId: v));
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _draft.voucherType,
                decoration: const InputDecoration(labelText: 'Voucher Type'),
                items: [
                  const DropdownMenuItem(value: 'ALL', child: Text('All Voucher Types')),
                  ...VoucherType.values.map(
                    (t) => DropdownMenuItem(value: t.name, child: Text(t.name)),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _draft = _draft.copyWith(voucherType: v));
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: PeriodPreset.values.map((preset) {
                  final selected = _draft.preset == preset;
                  final label = switch (preset) {
                    PeriodPreset.today => 'Today',
                    PeriodPreset.thisWeek => 'This Week',
                    PeriodPreset.thisMonth => 'This Month',
                    PeriodPreset.lastMonth => 'Last Month',
                    PeriodPreset.fy => 'FY',
                    PeriodPreset.all => 'All Time',
                  };
                  return ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    onSelected: (_) {
                      final range = AccountingEngine.resolvePeriodPreset(preset);
                      setState(() {
                        _draft = _draft.copyWith(
                          preset: preset,
                          fromDate: range.fromDate,
                          toDate: range.toDate,
                        );
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(true),
                      icon: const Icon(Icons.date_range_rounded, size: 16),
                      label: Text(_draft.fromDate.isEmpty ? 'From Date' : _draft.fromDate),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(false),
                      icon: const Icon(Icons.event_rounded, size: 16),
                      label: Text(_draft.toDate.isEmpty ? 'To Date' : _draft.toDate),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, _draft.copyWith(search: _searchCtrl.text)),
                child: const Text('Apply Filters'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
