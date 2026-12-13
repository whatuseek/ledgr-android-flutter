import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../data/repositories/erp_repository.dart';

class AuditLogSheet extends ConsumerStatefulWidget {
  const AuditLogSheet({super.key});

  @override
  ConsumerState<AuditLogSheet> createState() => _AuditLogSheetState();
}

class _AuditLogSheetState extends ConsumerState<AuditLogSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(erpControllerProvider).db.auditLogs.where((a) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return a.action.toLowerCase().contains(q) ||
          a.summary.toLowerCase().contains(q) ||
          a.username.toLowerCase().contains(q);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Audit Log (${logs.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: const InputDecoration(
                hintText: 'Filter action, summary, or user...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: logs.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final a = logs[i];
                  return LedgRGlassCard(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              a.action,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: LedgRColors.cobalt,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              a.timestamp.replaceFirst('T', ' ').substring(0, a.timestamp.length.clamp(0, 19)),
                              style: LedgRTheme.monoStyle(context, fontSize: 10),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(a.summary, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        Text(
                          'By ${a.username} (${a.role.name})',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10.5),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
