import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/models.dart';

/// Radar circular del mapa: representa la posición GPS y reportes cercanos.
class TacticalMinimap extends StatefulWidget {
  final List<Report> reports;
  final LatLng center;
  final double heading;
  final double rangeMeters;
  final bool hasGps;
  final String? selectedReportId;
  final ValueChanged<Report> onReportTap;
  final VoidCallback onMapTap;
  final VoidCallback onLocate;
  final ValueChanged<double> onRangeChanged;

  const TacticalMinimap({
    super.key,
    required this.reports,
    required this.center,
    required this.heading,
    required this.rangeMeters,
    required this.hasGps,
    required this.selectedReportId,
    required this.onReportTap,
    required this.onMapTap,
    required this.onLocate,
    required this.onRangeChanged,
  });

  @override
  State<TacticalMinimap> createState() => _TacticalMinimapState();
}

class _TacticalMinimapState extends State<TacticalMinimap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  Offset? _reportOffset(Report report, Size size) {
    final latitudeRadians = widget.center.latitude * math.pi / 180;
    final dx = (report.lng - widget.center.longitude) *
        111320 *
        math.cos(latitudeRadians);
    final dy = (report.lat - widget.center.latitude) * 111320;
    final distance = math.sqrt(dx * dx + dy * dy);
    if (distance > widget.rangeMeters) return null;

    final bearing = math.atan2(dx, dy) - widget.heading * math.pi / 180;
    final radius = size.shortestSide / 2 - 17;
    final scaledDistance = distance / widget.rangeMeters * radius;
    final center = Offset(size.width / 2, size.height / 2);
    return Offset(
      center.dx + math.sin(bearing) * scaledDistance,
      center.dy - math.cos(bearing) * scaledDistance,
    );
  }

  void _handleTap(TapUpDetails details, Size size) {
    Report? nearest;
    var nearestDistance = 16.0;
    for (final report in widget.reports) {
      final point = _reportOffset(report, size);
      if (point == null) continue;
      final distance = (point - details.localPosition).distance;
      if (distance < nearestDistance) {
        nearest = report;
        nearestDistance = distance;
      }
    }
    if (nearest != null) {
      widget.onReportTap(nearest);
    } else {
      widget.onMapTap();
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeReports =
        widget.reports.where((report) => report.status != 'resuelto').length;
    const radarSize = 166.0;

    return Container(
      width: 194,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 8),
      decoration: BoxDecoration(
        color: const Color(0xEE061426),
        borderRadius: BorderRadius.circular(19),
        border:
            Border.all(color: const Color(0xFF75F0D0).withValues(alpha: .4)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF03101F).withValues(alpha: .4),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.radar_rounded,
                  size: 15, color: Color(0xFF75F0D0)),
              const SizedBox(width: 5),
              const Text(
                'RADAR',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.3,
                ),
              ),
              const Spacer(),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: activeReports > 0
                      ? const Color(0xFFFF6B72)
                      : const Color(0xFF75F0D0),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: (activeReports > 0
                              ? const Color(0xFFFF6B72)
                              : const Color(0xFF75F0D0))
                          .withValues(alpha: .75),
                      blurRadius: 7,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '$activeReports ACTIVOS',
                style: const TextStyle(
                  color: Color(0xFFDCE8F5),
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .5,
                ),
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: widget.hasGps ? 'Actualizar ubicación' : 'Activar GPS',
                onPressed: widget.onLocate,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 26, height: 26),
                icon: Icon(
                  widget.hasGps ? Icons.my_location : Icons.location_searching,
                  color: widget.hasGps
                      ? const Color(0xFF75F0D0)
                      : const Color(0xFFFFC875),
                  size: 15,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          GestureDetector(
            onTapUp: (details) => _handleTap(
              details,
              const Size(radarSize, radarSize),
            ),
            child: SizedBox(
              width: radarSize,
              height: radarSize,
              child: AnimatedBuilder(
                animation: _sweep,
                builder: (context, _) => CustomPaint(
                  painter: _TacticalRadarPainter(
                    reports: widget.reports,
                    center: widget.center,
                    heading: widget.heading,
                    rangeMeters: widget.rangeMeters,
                    selectedReportId: widget.selectedReportId,
                    hasGps: widget.hasGps,
                    sweep: _sweep.value,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Text(
                widget.hasGps ? 'GPS ACTIVO' : 'CENTRO ESPOCH',
                style: const TextStyle(
                  color: Color(0xFF9CB1C9),
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Alejar el radar',
                onPressed: widget.rangeMeters >= 800
                    ? null
                    : () => widget.onRangeChanged(
                          (widget.rangeMeters * 1.5)
                              .clamp(100, 1200)
                              .toDouble(),
                        ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 25, height: 25),
                icon: const Icon(Icons.remove_circle_outline,
                    size: 17, color: Colors.white70),
              ),
              Text(
                '${widget.rangeMeters.round()} m',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              IconButton(
                tooltip: 'Acercar el radar',
                onPressed: widget.rangeMeters <= 100
                    ? null
                    : () => widget.onRangeChanged(
                          (widget.rangeMeters / 1.5)
                              .clamp(100, 1200)
                              .toDouble(),
                        ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 25, height: 25),
                icon: const Icon(Icons.add_circle_outline,
                    size: 17, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _RadarLegendDot(color: Color(0xFFFF6B72), label: 'Pendiente'),
              SizedBox(width: 9),
              _RadarLegendDot(color: Color(0xFFFFC875), label: 'En atención'),
              SizedBox(width: 9),
              _RadarLegendDot(color: Color(0xFF75F0D0), label: 'Resuelto'),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadarLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _RadarLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF9CB1C9),
              fontSize: 7,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
}

class _TacticalRadarPainter extends CustomPainter {
  final List<Report> reports;
  final LatLng center;
  final double heading;
  final double rangeMeters;
  final String? selectedReportId;
  final bool hasGps;
  final double sweep;

  const _TacticalRadarPainter({
    required this.reports,
    required this.center,
    required this.heading,
    required this.rangeMeters,
    required this.selectedReportId,
    required this.hasGps,
    required this.sweep,
  });

  Offset? _pointFor(Report report, Size size) {
    final latRadians = center.latitude * math.pi / 180;
    final east =
        (report.lng - center.longitude) * 111320 * math.cos(latRadians);
    final north = (report.lat - center.latitude) * 111320;
    final distance = math.sqrt(east * east + north * north);
    if (distance > rangeMeters) return null;

    final angle = math.atan2(east, north) - heading * math.pi / 180;
    final radarRadius = size.shortestSide / 2 - 17;
    final pointRadius = radarRadius * distance / rangeMeters;
    final centerPoint = Offset(size.width / 2, size.height / 2);
    return Offset(
      centerPoint.dx + math.sin(angle) * pointRadius,
      centerPoint.dy - math.cos(angle) * pointRadius,
    );
  }

  Color _statusColor(String status) {
    if (status == 'resuelto') return const Color(0xFF75F0D0);
    if (status == 'en_revision' || status == 'en_atencion') {
      return const Color(0xFFFFC875);
    }
    return const Color(0xFFFF6B72);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final centerPoint = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.shortestSide / 2 - 2;
    final radarRect = Rect.fromCircle(center: centerPoint, radius: outerRadius);

    canvas.drawCircle(
      centerPoint,
      outerRadius,
      Paint()..color = const Color(0xFF07182B),
    );

    final sweepGradient = SweepGradient(
      colors: const [
        Colors.transparent,
        Colors.transparent,
        Color(0x6675F0D0),
        Color(0x1175F0D0),
        Colors.transparent,
      ],
      stops: const [0, .73, .86, .92, 1],
      transform: GradientRotation(sweep * math.pi * 2),
    );
    canvas.drawCircle(
      centerPoint,
      outerRadius,
      Paint()..shader = sweepGradient.createShader(radarRect),
    );

    final ringPaint = Paint()
      ..color = const Color(0xFFB4D8E7).withValues(alpha: .20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (final ratio in const [.33, .66, 1.0]) {
      canvas.drawCircle(centerPoint, outerRadius * ratio, ringPaint);
    }

    final gridPaint = Paint()
      ..color = const Color(0xFFB4D8E7).withValues(alpha: .13)
      ..strokeWidth = .7;
    for (var index = 0; index < 8; index++) {
      final angle = index * math.pi / 4;
      canvas.drawLine(
        centerPoint,
        Offset(
          centerPoint.dx + math.sin(angle) * outerRadius,
          centerPoint.dy - math.cos(angle) * outerRadius,
        ),
        gridPaint,
      );
    }

    for (final report in reports) {
      final point = _pointFor(report, size);
      if (point == null) continue;
      final color = _statusColor(report.status);
      final selected = report.id == selectedReportId;
      if (selected) {
        canvas.drawCircle(
          point,
          10,
          Paint()..color = color.withValues(alpha: .25),
        );
      }
      canvas.drawCircle(
        point,
        selected ? 5.5 : 4.5,
        Paint()..color = color,
      );
      canvas.drawCircle(
        point,
        selected ? 5.5 : 4.5,
        Paint()
          ..color = Colors.white.withValues(alpha: .9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    if (hasGps) {
      final pulseRadius = 7 + (1 - (sweep * 2 % 1)) * 7;
      canvas.drawCircle(
        centerPoint,
        pulseRadius,
        Paint()
          ..color = const Color(0xFF75F0D0)
              .withValues(alpha: .28 * (1 - (sweep * 2 % 1)))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      final arrow = ui.Path()
        ..moveTo(centerPoint.dx, centerPoint.dy - 9)
        ..lineTo(centerPoint.dx + 6, centerPoint.dy + 6)
        ..lineTo(centerPoint.dx, centerPoint.dy + 3)
        ..lineTo(centerPoint.dx - 6, centerPoint.dy + 6)
        ..close();
      canvas.drawPath(
        arrow,
        Paint()
          ..color = const Color(0xFF75F0D0)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        arrow,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    } else {
      canvas.drawCircle(
        centerPoint,
        5,
        Paint()
          ..color = const Color(0xFFFFC875)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(
        centerPoint,
        1.8,
        Paint()..color = const Color(0xFFFFC875),
      );
    }

    final borderPaint = Paint()
      ..color = const Color(0xFF75F0D0).withValues(alpha: .75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(centerPoint, outerRadius, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _TacticalRadarPainter oldDelegate) =>
      oldDelegate.reports != reports ||
      oldDelegate.center != center ||
      oldDelegate.heading != heading ||
      oldDelegate.rangeMeters != rangeMeters ||
      oldDelegate.selectedReportId != selectedReportId ||
      oldDelegate.hasGps != hasGps ||
      oldDelegate.sweep != sweep;
}
