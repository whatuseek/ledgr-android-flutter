import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/time/world_time.dart';
import '../../app/theme.dart';

class FlatAtlasWorldMap extends StatefulWidget {
  final DateTime now;
  final bool isDark;
  final List<WorldCapitalClock> hubs;

  const FlatAtlasWorldMap({
    super.key,
    required this.now,
    required this.isDark,
    required this.hubs,
  });

  @override
  State<FlatAtlasWorldMap> createState() => _FlatAtlasWorldMapState();
}

class _FlatAtlasWorldMapState extends State<FlatAtlasWorldMap> {
  List<List<Offset>> _polygons = const [];

  @override
  void initState() {
    super.initState();
    _loadAsset();
  }

  Future<void> _loadAsset() async {
    try {
      final raw = await rootBundle.loadString('assets/geo/world_countries_110m.json');
      final list = jsonDecode(raw) as List<dynamic>;
      final polys = <List<Offset>>[];
      for (final polyRaw in list) {
        final ring = polyRaw as List<dynamic>;
        final pts = <Offset>[];
        for (final pt in ring) {
          final pair = pt as List<dynamic>;
          final lon = (pair[0] as num).toDouble();
          final lat = (pair[1] as num).toDouble();
          final p = WorldTimeEngine.projectLatLon(lat, lon);
          pts.add(Offset(p.x, p.y));
        }
        if (pts.length >= 3) polys.add(pts);
      }
      if (mounted) {
        setState(() => _polygons = polys);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _WorldAtlasPainter(
        polygons: _polygons,
        now: widget.now,
        isDark: widget.isDark,
        hubs: widget.hubs,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _WorldAtlasPainter extends CustomPainter {
  final List<List<Offset>> polygons;
  final DateTime now;
  final bool isDark;
  final List<WorldCapitalClock> hubs;

  const _WorldAtlasPainter({
    required this.polygons,
    required this.now,
    required this.isDark,
    required this.hubs,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // Map 1000 x 416 crop (y: 28..444) cleanly onto widget bounds
    const viewY = 28.0;
    const viewH = 416.0;
    final sx = size.width / 1000.0;
    final sy = size.height / viewH;

    Offset mapPt(double x, double y) => Offset(x * sx, (y - viewY) * sy);

    // Subtle longitude/latitude graticule
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : const Color(0xFF1E3A8A)).withValues(alpha: 0.05)
      ..strokeWidth = 0.8;
    for (var lon = -150; lon <= 150; lon += 30) {
      final p1 = WorldTimeEngine.projectLatLon(80, lon.toDouble());
      final p2 = WorldTimeEngine.projectLatLon(-60, lon.toDouble());
      canvas.drawLine(mapPt(p1.x, p1.y), mapPt(p2.x, p2.y), gridPaint);
    }
    for (var lat = -30; lat <= 60; lat += 30) {
      final p1 = WorldTimeEngine.projectLatLon(lat.toDouble(), -180);
      final p2 = WorldTimeEngine.projectLatLon(lat.toDouble(), 180);
      canvas.drawLine(mapPt(p1.x, p1.y), mapPt(p2.x, p2.y), gridPaint);
    }

    // Landmass polygons
    final fillPaint = Paint()
      ..color = isDark
          ? const Color(0xFF1E293B).withValues(alpha: 0.72)
          : const Color(0xFFCBD5E1).withValues(alpha: 0.55)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = isDark
          ? const Color(0xFF475569).withValues(alpha: 0.45)
          : const Color(0xFF94A3B8).withValues(alpha: 0.65)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;

    for (final ring in polygons) {
      final path = Path();
      final first = mapPt(ring.first.dx, ring.first.dy);
      path.moveTo(first.dx, first.dy);
      for (var i = 1; i < ring.length; i++) {
        final pt = mapPt(ring[i].dx, ring[i].dy);
        path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, strokePaint);
    }

    // Live Solar Terminator band
    final solar = WorldTimeEngine.computeSolarPosition(now);
    final sunPt = WorldTimeEngine.projectLatLon(solar.subsolarLatDeg, solar.subsolarLonDeg);
    final subSolarMapped = mapPt(sunPt.x, sunPt.y);

    final sunGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFBBF24).withValues(alpha: isDark ? 0.16 : 0.22),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: subSolarMapped, radius: size.width * 0.28));
    canvas.drawCircle(subSolarMapped, size.width * 0.28, sunGlow);

    // Night shadow curve approximation across longitudes
    final decRad = solar.subsolarLatDeg * math.pi / 180.0;
    if (decRad.abs() > 0.01) {
      final nightPath = Path();
      final isNorthernSummer = decRad > 0;
      nightPath.moveTo(0, isNorthernSummer ? size.height : 0);
      for (var px = 0.0; px <= 1000.0; px += 20.0) {
        final lon = (px / 1000.0) * 360.0 - 180.0;
        final dLonRad = (lon - solar.subsolarLonDeg) * math.pi / 180.0;
        final latRad = math.atan(-math.cos(dLonRad) / math.tan(decRad));
        final latDeg = (latRad * 180.0 / math.pi).clamp(-78.0, 58.0);
        final projected = WorldTimeEngine.projectLatLon(latDeg, lon);
        final pt = mapPt(projected.x, projected.y);
        nightPath.lineTo(pt.dx, pt.dy);
      }
      nightPath.lineTo(size.width, isNorthernSummer ? size.height : 0);
      nightPath.close();

      canvas.drawPath(
        nightPath,
        Paint()
          ..color = (isDark ? const Color(0xFF020617) : const Color(0xFF1E293B))
              .withValues(alpha: isDark ? 0.34 : 0.11),
      );
    }

    // Hub markers
    for (final c in hubs) {
      final p = mapPt(c.svgX, c.svgY);
      final pinColor = switch (c.solarPhase) {
        HubSolarPhase.day => LedgRColors.cobaltBright,
        HubSolarPhase.dawn => LedgRColors.amberDark,
        HubSolarPhase.evening => const Color(0xFFF97316),
        HubSolarPhase.night => const Color(0xFF818CF8),
      };

      canvas.drawCircle(
        p,
        c.hub.primary ? 7.5 : 5.5,
        Paint()..color = pinColor.withValues(alpha: 0.25),
      );
      canvas.drawCircle(
        p,
        c.hub.primary ? 4.0 : 3.0,
        Paint()..color = pinColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WorldAtlasPainter oldDelegate) =>
      oldDelegate.polygons.length != polygons.length ||
      oldDelegate.isDark != isDark ||
      oldDelegate.now.minute != now.minute;
}
