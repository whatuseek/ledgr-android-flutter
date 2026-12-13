import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/repositories/erp_repository.dart';
import 'theme.dart';

/// Enforces crisp Android edge-to-edge system bar icon colors & contrast
/// aligned dynamically to Light/Dark theme.
class LedgRSafeChrome extends StatelessWidget {
  final bool isDark;
  final Widget child;

  const LedgRSafeChrome({
    super.key,
    required this.isDark,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final style = isDark
        ? const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.light,
            statusBarBrightness: Brightness.dark,
            systemNavigationBarColor: Color(0xFF0F172A),
            systemNavigationBarDividerColor: Color(0xFF1E293B),
            systemNavigationBarIconBrightness: Brightness.light,
            systemNavigationBarContrastEnforced: true,
          )
        : const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
            systemNavigationBarColor: Color(0xFFFFFFFF),
            systemNavigationBarDividerColor: Color(0xFFE2E8F0),
            systemNavigationBarIconBrightness: Brightness.dark,
            systemNavigationBarContrastEnforced: true,
          );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: child,
    );
  }
}

/// Top header container strictly padded with `SafeArea(top: true, bottom: false)`
/// so content never overlaps Android status bar, clock, or display cutouts.
class LedgRSafeTopBar extends StatelessWidget {
  final String title;
  final String? subtitle;
  final SyncStatusPhase syncPhase;
  final int pendingQueueCount;
  final VoidCallback? onSyncTap;
  final VoidCallback? onThemeTap;
  final VoidCallback? onLockTap;
  final bool isDark;

  const LedgRSafeTopBar({
    super.key,
    required this.title,
    this.subtitle,
    required this.syncPhase,
    required this.pendingQueueCount,
    this.onSyncTap,
    this.onThemeTap,
    this.onLockTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xF20F172A) : const Color(0xF2FFFFFF);
    final border = isDark ? LedgRColors.darkBorder : LedgRColors.lightBorder;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border.withValues(alpha: 0.7))),
      ),
      child: SafeArea(
        top: true,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'L',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                            ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _SyncStatusChip(
                phase: syncPhase,
                pendingCount: pendingQueueCount,
                onTap: onSyncTap,
              ),
              if (onThemeTap != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: isDark ? 'Switch to Light theme' : 'Switch to Dark theme',
                  visualDensity: VisualDensity.compact,
                  onPressed: onThemeTap,
                  icon: Icon(
                    isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                    size: 20,
                  ),
                ),
              ],
              if (onLockTap != null)
                IconButton(
                  tooltip: 'Lock Session',
                  visualDensity: VisualDensity.compact,
                  onPressed: onLockTap,
                  icon: const Icon(Icons.lock_outline_rounded, size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncStatusChip extends StatelessWidget {
  final SyncStatusPhase phase;
  final int pendingCount;
  final VoidCallback? onTap;

  const _SyncStatusChip({
    required this.phase,
    required this.pendingCount,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (String label, Color bg, Color fg, IconData icon) = switch (phase) {
      SyncStatusPhase.syncing => (
          'Syncing...',
          LedgRColors.cobalt.withValues(alpha: 0.14),
          LedgRColors.cobalt,
          Icons.sync_rounded,
        ),
      SyncStatusPhase.synced => (
          'Synced',
          LedgRColors.emerald.withValues(alpha: 0.14),
          LedgRColors.emerald,
          Icons.cloud_done_rounded,
        ),
      SyncStatusPhase.offlineRetry => (
          pendingCount > 0 ? 'Retry ($pendingCount)' : 'Offline',
          LedgRColors.amber.withValues(alpha: 0.16),
          LedgRColors.amber,
          Icons.cloud_off_rounded,
        ),
      SyncStatusPhase.idle => (
          pendingCount > 0 ? '$pendingCount queued' : 'Local',
          _slateColor(context).withValues(alpha: 0.12),
          _slateColor(context),
          Icons.storage_rounded,
        ),
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: fg.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _slateColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF475569);

/// 4-Tab Android/Mobile Bottom Bar strictly wrapped inside `SafeArea(top: false, bottom: true)`
/// over an opaque surface so Android gesture pills or 3-button nav keys never overlap tabs.
class LedgRSafeBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelect;
  final bool isDark;

  const LedgRSafeBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final border = isDark ? LedgRColors.darkBorder : LedgRColors.lightBorder;
    final inactive = isDark ? LedgRColors.darkMuted : LedgRColors.lightMuted;
    final active = isDark ? LedgRColors.cobaltBright : LedgRColors.cobalt;

    final items = const [
      (
        icon: Icons.dashboard_outlined,
        activeIcon: Icons.dashboard_rounded,
        label: 'Ledgers',
      ),
      (
        icon: Icons.menu_book_outlined,
        activeIcon: Icons.menu_book_rounded,
        label: 'Books',
      ),
      (
        icon: Icons.add_circle_outline_rounded,
        activeIcon: Icons.add_circle_rounded,
        label: '+ Entry',
      ),
      (
        icon: Icons.cloud_sync_outlined,
        activeIcon: Icons.cloud_sync_rounded,
        label: 'Sync & Tools',
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: border.withValues(alpha: 0.8))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        bottom: true,
        child: SizedBox(
          height: 64,
          child: Row(
            children: List.generate(items.length, (idx) {
              final item = items[idx];
              final selected = currentIndex == idx;
              final isEntry = idx == 2;
              return Expanded(
                child: InkWell(
                  onTap: () => onSelect(idx),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: EdgeInsets.symmetric(
                          horizontal: isEntry || selected ? 14 : 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isEntry
                              ? (selected ? active : active.withValues(alpha: 0.14))
                              : (selected
                                  ? active.withValues(alpha: isDark ? 0.22 : 0.13)
                                  : Colors.transparent),
                          borderRadius: BorderRadius.circular(18),
                          border: selected && !isEntry
                              ? Border.all(color: active.withValues(alpha: 0.35))
                              : null,
                        ),
                        child: Icon(
                          selected ? item.activeIcon : item.icon,
                          size: 21,
                          color: isEntry
                              ? (selected ? Colors.white : active)
                              : (selected ? active : inactive),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? active : inactive,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// 8-second 1-Tap UNDO floating banner (Hifz Diary speed UX).
class UndoToastBanner extends StatelessWidget {
  final UndoToastState undo;
  final VoidCallback onUndo;
  final VoidCallback onDismiss;

  const UndoToastBanner({
    super.key,
    required this.undo,
    required this.onUndo,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: LedgRColors.cobalt.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.32),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: LedgRColors.emeraldDark, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                undo.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${undo.secondsRemaining}s',
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: LedgRColors.cobalt,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onUndo,
              child: const Text(
                'UNDO',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8), size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
