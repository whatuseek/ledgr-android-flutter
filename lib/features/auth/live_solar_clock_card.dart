import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/time/world_time.dart';

class LiveSolarClockCard extends StatelessWidget {
  final LocalSolarState solar;
  final List<WorldCapitalClock> capitals;
  final bool crystal;

  const LiveSolarClockCard({
    super.key,
    required this.solar,
    required this.capitals,
    this.crystal = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (Color startC, Color endC, IconData icon) = switch (solar.mood) {
      SkyMoodId.sunrise => (const Color(0xFFF59E0B), const Color(0xFFFB923C), Icons.wb_twilight_rounded),
      SkyMoodId.morning => (const Color(0xFF38BDF8), const Color(0xFF2563EB), Icons.wb_sunny_rounded),
      SkyMoodId.afternoon => (const Color(0xFF3B82F6), const Color(0xFF0EA5E9), Icons.wb_sunny_rounded),
      SkyMoodId.sunset => (const Color(0xFFF97316), const Color(0xFFE11D48), Icons.wb_twilight_rounded),
      SkyMoodId.night => (const Color(0xFF6366F1), const Color(0xFF38BDF8), Icons.nights_stay_rounded),
    };

    return LedgRGlassCard(
      crystal: crystal,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: startC.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 14, color: startC),
                    const SizedBox(width: 5),
                    Text(
                      solar.moodLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: startC,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                solar.dateLabel,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      solar.greeting,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      solar.timeLabel,
                      style: LedgRTheme.monoStyle(
                        context,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 92,
                height: 46,
                child: CustomPaint(
                  painter: _SolarArcPainter(
                    progress: solar.arcProgress,
                    startColor: startC,
                    endColor: endC,
                    isDark: isDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: capitals.map((c) {
                return Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white : const Color(0xFF0F172A))
                        .withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: c.hub.primary
                          ? LedgRColors.cobalt.withValues(alpha: 0.5)
                          : (isDark ? LedgRColors.darkBorder : LedgRColors.lightBorder)
                              .withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c.hub.code,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: c.hub.primary ? LedgRColors.cobalt : null,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        c.time24,
                        style: LedgRTheme.monoStyle(
                          context,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _SolarArcPainter extends CustomPainter {
  final double progress;
  final Color startColor;
  final Color endColor;
  final bool isDark;

  const _SolarArcPainter({
    required this.progress,
    required this.startColor,
    required this.endColor,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 6);
    final radius = (size.width / 2) - 8;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawArc(
      rect,
      math.pi,
      math.pi * progress.clamp(0.02, 1.0),
      false,
      Paint()
        ..shader = LinearGradient(colors: [startColor, endColor]).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );

    final angle = math.pi + (math.pi * progress.clamp(0.0, 1.0));
    final marker = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
    canvas.drawCircle(marker, 6, Paint()..color = endColor.withValues(alpha: 0.28));
    canvas.drawCircle(marker, 3.6, Paint()..color = endColor);
  }

  @override
  bool shouldRepaint(covariant _SolarArcPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isDark != isDark;
}
