import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../data/heatmap_service.dart';
import 'insights_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF030B17),
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(child: _GradientBackdrop()),
            const Positioned.fill(child: RadarSweepLayer()),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: StreamBuilder<HeatmapSnapshot>(
                  stream: HeatmapService.instance.stream,
                  builder: (context, snapshot) {
                    final theme = Theme.of(context);

                    final frame = snapshot.data?.frame;
                    final sections = snapshot.data?.sections ?? const <ZoneStatus>[];
                    final regionLookup = {
                      for (final zone in sections) zone.id: zone,
                    };
                    final hasValues = frame?.hasValues ?? false;
                    final rows = frame?.rows ?? 32;
                    final cols = frame?.cols ?? 24;
                    final values = hasValues ? frame!.values : null;
                    final occupancy = frame?.occupancy ?? 0;
                    final statusLabel = _statusLabel(occupancy);
                    final updatedLabel = frame?.updatedAt != null
                        ? _timeAgo(frame!.updatedAt!)
                        : 'Awaiting feed';

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AFC Radar',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Live occupancy blueprint',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _StatusBar(
                          occupancy: values == null ? '--' : '${occupancy.toStringAsFixed(1)}%',
                          profile: statusLabel,
                          updated: updatedLabel,
                        ),
                        const SizedBox(height: 20),
                        Expanded(
                          child: _BlueprintHeatmap(
                            rows: rows,
                            cols: cols,
                            values: values,
                            regions: HeatmapService.instance.regions,
                            sections: regionLookup,
                          ),
                        ),
                        if (!hasValues)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              'Awaiting live frame data. Connect the Pi sensor feed to populate the radar.',
                              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white60),
                            ),
                          ),
                        if (sections.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _RadarLegend(
                            regions: HeatmapService.instance.regions,
                            sections: regionLookup,
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _statusLabel(double occupancy) {
    if (occupancy >= 75) return 'Busy';
    if (occupancy >= 40) return 'Moderate';
    if (occupancy > 0) return 'Chill';
    return 'Idle';
  }

  static String _timeAgo(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

class _BlueprintHeatmap extends StatefulWidget {
  const _BlueprintHeatmap({
    required this.rows,
    required this.cols,
    required this.values,
    required this.regions,
    required this.sections,
  });

  final int rows;
  final int cols;
  final List<double>? values;
  final List<ZoneRegion> regions;
  final Map<String, ZoneStatus> sections;

  @override
  State<_BlueprintHeatmap> createState() => _BlueprintHeatmapState();
}

class _BlueprintHeatmapState extends State<_BlueprintHeatmap>
    with SingleTickerProviderStateMixin {
  late final TransformationController _transform;
  late final AnimationController _resetController;
  Animation<Matrix4>? _resetAnimation;
  String? _focusedZoneId;
  Offset? _focusAnchor;

  @override
  void initState() {
    super.initState();
    _transform = TransformationController();
    _resetController = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  }

  @override
  void dispose() {
    _resetAnimation?.removeListener(_onAnimate);
    _resetController.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _onAnimate() {
    if (_resetAnimation == null) return;
    _transform.value = _resetAnimation!.value;
  }

  void _handleInteractionStart(ScaleStartDetails details) {
    _resetController.stop();
    _resetAnimation?.removeListener(_onAnimate);
    _resetAnimation = null;
  }

  void _handleInteractionEnd(ScaleEndDetails details) {
    _resetAnimation = Matrix4Tween(
      begin: _transform.value,
      end: Matrix4.identity(),
    ).animate(CurvedAnimation(parent: _resetController, curve: Curves.easeOutCubic))
      ..addListener(_onAnimate);
    _resetController.forward(from: 0);
  }

  void _handleTap(Offset viewportPoint, Size sceneSize) {
    final Offset localPoint = _transform.toScene(viewportPoint);
    final geometry = _BlueprintGeometry.fromSize(sceneSize, widget.regions);

    for (final entry in geometry.zoneRects.entries) {
      if (entry.value.contains(localPoint)) {
        if (_focusedZoneId == entry.key) {
          setState(() {
            _focusedZoneId = null;
            _focusAnchor = null;
          });
        } else {
          setState(() {
            _focusedZoneId = entry.key;
            _focusAnchor = entry.value.center;
          });
        }
        return;
      }
    }

    if (_focusedZoneId != null) {
      setState(() {
        _focusedZoneId = null;
        _focusAnchor = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeRows = widget.rows <= 0 ? 1 : widget.rows;
    final safeCols = widget.cols <= 0 ? 1 : widget.cols;
    final aspectRatio = safeCols / safeRows;

    return Center(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.18), width: 1.2),
            color: Colors.black.withValues(alpha: 0.35),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 30, spreadRadius: -10),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final sceneSize = Size(constraints.maxWidth, constraints.maxHeight);
              final regionLookup = {
                for (final region in widget.regions) region.id: region,
              };
              ZoneStatus? focusedStatus;
              if (_focusedZoneId != null) {
                focusedStatus = widget.sections[_focusedZoneId];
                focusedStatus ??= regionLookup[_focusedZoneId!] == null
                    ? null
                    : ZoneStatus(
                        id: _focusedZoneId!,
                        label: regionLookup[_focusedZoneId!]!.label,
                        occupancy: 0,
                        level: ActivityLevel.idle,
                        history: const [],
                        uptime: 100,
                      );
              }

              final zoneStatus = focusedStatus;

              final content = ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: GymLayoutPainter(
                        regions: widget.regions,
                        highlightZoneId: _focusedZoneId,
                        zoneStatuses: widget.sections,
                      ),
                    ),
                    if (widget.values != null)
                      CustomPaint(
                        painter: HeatmapPainter(
                          values: widget.values!,
                          rows: widget.rows,
                          cols: widget.cols,
                          regions: widget.regions,
                        ),
                      ),
                    if (_focusedZoneId != null &&
                        zoneStatus != null &&
                        _focusAnchor != null)
                      Positioned(
                        left: _bubbleLeft(sceneSize, _focusAnchor!),
                        top: _bubbleTop(sceneSize, _focusAnchor!),
                        child: _ZoneFocusBubble(
                          status: zoneStatus,
                          onViewStats: () => _openZoneStats(zoneStatus.id),
                        ),
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.25),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );

              final interactiveChild = GestureDetector(
                behavior: HitTestBehavior.deferToChild,
                onTapUp: (details) => _handleTap(details.localPosition, sceneSize),
                child: content,
              );

              return InteractiveViewer(
                transformationController: _transform,
                minScale: 0.9,
                maxScale: 2.4,
                boundaryMargin: const EdgeInsets.symmetric(horizontal: 48, vertical: 48),
                clipBehavior: Clip.none,
                onInteractionStart: _handleInteractionStart,
                onInteractionEnd: _handleInteractionEnd,
                child: interactiveChild,
              );
            },
          ),
        ),
      ),
    );
  }

  double _bubbleLeft(Size sceneSize, Offset anchor) {
    final bubbleWidth = _ZoneFocusBubble.width;
    final centered = anchor.dx - bubbleWidth / 2;
    return centered.clamp(8.0, sceneSize.width - bubbleWidth - 8.0);
  }

  double _bubbleTop(Size sceneSize, Offset anchor) {
    final bubbleHeight = _ZoneFocusBubble.height;
    final preferred = anchor.dy - bubbleHeight - 16;
    if (preferred >= 8) return preferred;
    final fallback = anchor.dy + 16;
    return fallback.clamp(8.0, sceneSize.height - bubbleHeight - 8.0);
  }

  void _openZoneStats(String zoneId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => InsightsScreen(
          focusZoneId: zoneId,
          showBackButton: true,
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.occupancy,
    required this.profile,
    required this.updated,
  });

  final String occupancy;
  final String profile;
  final String updated;

  @override
  Widget build(BuildContext context) {
    final baseStyle = const TextStyle(color: Colors.white, fontSize: 11, letterSpacing: 0.3);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Row(
        children: [
          _StatusMetric(
            label: 'Occupancy',
            value: occupancy,
            icon: Icons.radar,
            color: const Color(0xFF5BE7C4),
            style: baseStyle,
          ),
          const _StatusDivider(),
          _StatusMetric(
            label: 'Profile',
            value: profile,
            icon: Icons.timeline,
            color: const Color(0xFFFFC66D),
            style: baseStyle,
          ),
          const _StatusDivider(),
          _StatusMetric(
            label: 'Updated',
            value: updated,
            icon: Icons.schedule,
            color: const Color(0xFF5BB8FF),
            style: baseStyle,
          ),
        ],
      ),
    );
  }
}

class _StatusMetric extends StatelessWidget {
  const _StatusMetric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.style,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 5),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: style.copyWith(
                    fontSize: 8.5,
                    color: Colors.white60,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          )
        ],
      ),
    );
  }
}

class _StatusDivider extends StatelessWidget {
  const _StatusDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 22,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: Colors.white24.withOpacity(0.35),
    );
  }
}

class _RadarLegend extends StatelessWidget {
  const _RadarLegend({required this.regions, required this.sections});

  final List<ZoneRegion> regions;
  final Map<String, ZoneStatus> sections;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final region in regions)
          _LegendChip(
            label: region.label,
            status: sections[region.id],
          ),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.label, this.status});

  final String label;
  final ZoneStatus? status;

  @override
  Widget build(BuildContext context) {
    final color = _activityColor(status?.level);
    final occupancy = status?.occupancy;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 10, color: color),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
          if (occupancy != null) ...[
            const SizedBox(width: 6),
            Text(
              '${occupancy.toStringAsFixed(0)}%',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _ZoneFocusBubble extends StatelessWidget {
  const _ZoneFocusBubble({required this.status, required this.onViewStats});

  final ZoneStatus status;
  final VoidCallback onViewStats;

  static const double width = 220;
  static const double height = 170;

  @override
  Widget build(BuildContext context) {
    final accent = _activityColor(status.level);
    return SizedBox(
      width: width,
      height: height,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xEE050E1C),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
          boxShadow: const [
            BoxShadow(color: Colors.black54, blurRadius: 18, offset: Offset(0, 12)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.place, size: 14, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _BubbleMetric(
              icon: Icons.speed,
              label: 'Occupancy',
              value: '${status.occupancy.toStringAsFixed(0)}%',
              color: const Color(0xFF5BE7C4),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onViewStats,
                icon: const Icon(Icons.bar_chart_rounded, size: 16),
                label: const Text('View stats card'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  backgroundColor: Colors.white.withOpacity(0.1),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BubbleMetric extends StatelessWidget {
  const _BubbleMetric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 9,
                    letterSpacing: 0.8,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Color _activityColor(ActivityLevel? level) {
  switch (level) {
    case ActivityLevel.idle:
      return const Color(0xFF4CAF50);
    case ActivityLevel.steady:
      return const Color(0xFFFFC107);
    case ActivityLevel.elevated:
      return const Color(0xFFFF9800);
    case ActivityLevel.saturated:
      return const Color(0xFFD32F2F);
    case null:
      return Colors.white54;
  }
}

class _GradientBackdrop extends StatelessWidget {
  const _GradientBackdrop();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1.4,
          colors: [Color(0xFF06162A), Color(0xFF01060E)],
        ),
      ),
    );
  }
}


class RadarSweepLayer extends StatefulWidget {
  const RadarSweepLayer({super.key});

  @override
  State<RadarSweepLayer> createState() => _RadarSweepLayerState();
}


class _RadarSweepLayerState extends State<RadarSweepLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          return CustomPaint(
            painter: _RadarSweepPainter(angle: _controller.value * 2 * math.pi),
          );
        },
      ),
    );
  }
}

class _RadarSweepPainter extends CustomPainter {
  const _RadarSweepPainter({required this.angle});

  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide * 0.8;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: radius);

    final paint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi / 6,
        colors: const [
          Color(0x0080FFE8),
          Color(0x3380FFE8),
          Color(0x5580FFE8),
          Color(0x0080FFE8),
        ],
      ).createShader(rect)
      ..blendMode = BlendMode.plus;

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(angle);
    canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: radius), 0, math.pi / 6, true, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RadarSweepPainter oldDelegate) => oldDelegate.angle != angle;
}

class GymLayoutPainter extends CustomPainter {
  const GymLayoutPainter({
    required this.regions,
    this.highlightZoneId,
    this.zoneStatuses = const {},
  });

  final List<ZoneRegion> regions;
  final String? highlightZoneId;
  final Map<String, ZoneStatus> zoneStatuses;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF0C2A3E).withValues(alpha: 0.35)
      ..strokeWidth = 1;

    const spacing = 32.0;
    for (double x = 0; x <= size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final geometry = _BlueprintGeometry.fromSize(size, regions);

    final shellFill = Paint()
      ..color = const Color(0xFF041322).withValues(alpha: 0.92)
      ..style = PaintingStyle.fill;
    final shellStroke = Paint()
      ..color = const Color(0xFF3DDCFF).withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    canvas.drawRRect(geometry.shell, shellFill);
    canvas.drawRRect(geometry.shell, shellStroke);

    final defaultZoneFill = const Color(0xFF0A253A).withValues(alpha: 0.85);
    final zoneStroke = Paint()
      ..color = const Color(0xFF52E4FF).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final focusStroke = Paint()
      ..color = Colors.cyanAccent.withOpacity(0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final regionLookup = {
      for (final region in regions) region.id: region,
    };

    geometry.zoneRects.forEach((id, rect) {
      final target = RRect.fromRectAndRadius(rect, const Radius.circular(26));
      final levelColor = zoneStatuses[id] != null
          ? _activityColor(zoneStatuses[id]!.level).withValues(alpha: 0.35)
          : defaultZoneFill;
      final fillPaint = Paint()
        ..color = levelColor
        ..style = PaintingStyle.fill;
      canvas.drawRRect(target, fillPaint);
      canvas.drawRRect(target, zoneStroke);
      if (highlightZoneId == id) {
        canvas.drawRRect(target.inflate(2), focusStroke);
      }

      final region = regionLookup[id];
      if (region != null) {
        final vertical = id == 'left_racks' || id == 'right_racks';
        _paintLabel(
          canvas,
          target.outerRect.center,
          region.label,
          geometry.shell.outerRect.width,
          vertical: vertical,
        );
      }
    });

    final walkwayPaint = Paint()
      ..color = const Color(0xFF2A78B3).withValues(alpha: 0.45)
      ..strokeWidth = 1.2;
    final shellRect = geometry.shell.outerRect;
    // Horizontal lane just under dumbbells
    canvas.drawLine(
      Offset(shellRect.left + shellRect.width * 0.04, shellRect.top + shellRect.height * 0.24),
      Offset(shellRect.right - shellRect.width * 0.04, shellRect.top + shellRect.height * 0.24),
      walkwayPaint,
    );
    // Divider before barbell bay
    canvas.drawLine(
      Offset(shellRect.left + shellRect.width * 0.30, shellRect.top + shellRect.height * 0.74),
      Offset(shellRect.right - shellRect.width * 0.05, shellRect.top + shellRect.height * 0.74),
      walkwayPaint,
    );
    // Center vertical guideline
    canvas.drawLine(
      Offset(shellRect.center.dx, shellRect.top + shellRect.height * 0.24),
      Offset(shellRect.center.dx, shellRect.bottom - shellRect.height * 0.08),
      walkwayPaint,
    );
  }

  void _paintLabel(
    Canvas canvas,
    Offset center,
    String text,
    double maxWidth, {
    bool vertical = false,
  }) {
    final span = TextSpan(
      text: text.toUpperCase(),
      style: const TextStyle(
        color: Color(0xFF9DE9FF),
        fontSize: 12,
        letterSpacing: 1.1,
        fontWeight: FontWeight.w600,
      ),
    );
    final painter = TextPainter(
      text: span,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth * 0.7);

    if (vertical) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(-math.pi / 2);
      final offset = Offset(-painter.width / 2, -painter.height / 2);
      painter.paint(canvas, offset);
      canvas.restore();
      return;
    }

    final offset = center - Offset(painter.width / 2, painter.height / 2);
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant GymLayoutPainter oldDelegate) {
    return oldDelegate.regions != regions || oldDelegate.highlightZoneId != highlightZoneId;
  }
}

class _BlueprintGeometry {
  const _BlueprintGeometry({required this.shell, required this.zoneRects});

  final RRect shell;
  final Map<String, Rect> zoneRects;

  static _BlueprintGeometry fromSize(Size size, List<ZoneRegion> regions) {
    final shellRect = Rect.fromLTWH(
      size.width * 0.03,
      size.height * 0.05,
      size.width * 0.94,
      size.height * 0.9,
    );
    final shell = RRect.fromRectAndRadius(shellRect, const Radius.circular(34));
    final zoneRects = <String, Rect>{};
    for (final region in regions) {
      zoneRects[region.id] = Rect.fromLTWH(
        shellRect.left + shellRect.width * region.left,
        shellRect.top + shellRect.height * region.top,
        shellRect.width * region.width,
        shellRect.height * region.height,
      );
    }
    return _BlueprintGeometry(shell: shell, zoneRects: zoneRects);
  }
}

class HeatmapPainter extends CustomPainter {
  HeatmapPainter({
    required this.values,
    required this.rows,
    required this.cols,
    required this.regions,
  });

  final List<double> values;
  final int rows;
  final int cols;
  final List<ZoneRegion> regions;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final geometry = _BlueprintGeometry.fromSize(size, regions);
    final Rect shellRect = geometry.shell.outerRect;
    final double cellWidth = shellRect.width / cols;
    final double cellHeight = shellRect.height / rows;

    canvas.save();
    final clip = Path()..addRRect(geometry.shell);
    canvas.clipPath(clip);

    final paint = Paint();
    final markerPaint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < values.length && i < rows * cols; i++) {
      final row = i ~/ cols;
      final col = i % cols;
      final intensity = values[i];
      final color = _colorForIntensity(intensity);
      paint
        ..color = color
        ..style = PaintingStyle.fill;
      final rect = Rect.fromLTWH(
        shellRect.left + col * cellWidth,
        shellRect.top + row * cellHeight,
        cellWidth,
        cellHeight,
      );
      canvas.drawRect(rect, paint);

      markerPaint.color = color.withValues(alpha: 0.95);
      final markerRadius = math.min(cellWidth, cellHeight) * 0.18;
      final center = rect.center;
      canvas.drawCircle(center, markerRadius, markerPaint);
    }

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 0.6;
    for (int c = 0; c <= cols; c++) {
      final dx = shellRect.left + c * cellWidth;
      canvas.drawLine(Offset(dx, shellRect.top), Offset(dx, shellRect.bottom), gridPaint);
    }
    for (int r = 0; r <= rows; r++) {
      final dy = shellRect.top + r * cellHeight;
      canvas.drawLine(Offset(shellRect.left, dy), Offset(shellRect.right, dy), gridPaint);
    }

    canvas.restore();
  }

  Color _colorForIntensity(double t) {
    if (t <= 0.33) {
        return Color.lerp(const Color(0xFF0F8B8D), const Color(0xFF81D4FA), t / 0.33)!
          .withValues(alpha: 0.7);
    }
    if (t <= 0.66) {
        return Color.lerp(const Color(0xFF81D4FA), const Color(0xFFFFF176), (t - 0.33) / 0.33)!
          .withValues(alpha: 0.75);
    }
    return Color.lerp(const Color(0xFFFFF176), const Color(0xFFFF7043), (t - 0.66) / 0.34)!
      .withValues(alpha: 0.85);
  }

  @override
  bool shouldRepaint(covariant HeatmapPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.rows != rows ||
        oldDelegate.cols != cols ||
        oldDelegate.regions != regions;
  }
}
