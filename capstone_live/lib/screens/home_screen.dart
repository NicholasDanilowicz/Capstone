import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../data/heat_point.dart';
import '../data/heatmap_service.dart';
import '../data/radar_service.dart';
import 'insights_screen.dart';

enum RadarViewMode { heatmap, equipment }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  RadarViewMode _mode = RadarViewMode.heatmap;

  void _updateMode(RadarViewMode mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF030B17),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            const Positioned.fill(child: _GradientBackdrop()),
            const Positioned.fill(child: RadarSweepLayer()),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: StreamBuilder<HeatmapSnapshot>(
                  stream: HeatmapService.instance.stream,
                  builder: (context, snapshot) {
                    final theme = Theme.of(context);

                    final frame = snapshot.data?.frame ?? HeatmapFrame.empty();
                    final sections = snapshot.data?.sections ?? const <ZoneStatus>[];
                    final regionLookup = {
                      for (final zone in sections) zone.id: zone,
                    };
                    final hasValues = frame.hasValues;
                    final values = hasValues ? frame.values : null;
                    final occupancy = frame.occupancy;
                    final statusLabel = _statusLabel(occupancy);
                    final updatedLabel = frame.updatedAt != null
                        ? _timeAgo(frame.updatedAt!)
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
                        const SizedBox(height: 12),
                        _ModeToggle(mode: _mode, onChanged: _updateMode),
                        const SizedBox(height: 12),
                        Expanded(
                          child: StreamBuilder<List<HeatPoint>>(
                            stream: RadarPointService.instance.stream,
                            builder: (context, radarSnapshot) {
                              final radarPoints = radarSnapshot.data ?? const <HeatPoint>[];
                              return _BlueprintHeatmap(
                                frame: frame,
                                regions: HeatmapService.instance.regions,
                                sections: regionLookup,
                                radarPoints: radarPoints,
                                mode: _mode,
                              );
                            },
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
    if (occupancy > 0) return 'Calm';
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
    required this.frame,
    required this.regions,
    required this.sections,
    required this.radarPoints,
    required this.mode,
  });

  final HeatmapFrame frame;
  final List<ZoneRegion> regions;
  final Map<String, ZoneStatus> sections;
  final List<HeatPoint> radarPoints;
  final RadarViewMode mode;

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
    final frame = widget.frame;

    return DecoratedBox(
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
                        history: const <ZoneHistorySample>[],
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
                        drawForeground: false,
                      ),
                    ),
                    if (widget.mode == RadarViewMode.heatmap &&
                        (frame.hasValues || widget.radarPoints.isNotEmpty))
                      CustomPaint(
                        painter: HeatmapPainter(
                          frame: frame,
                          regions: widget.regions,
                          overlayPoints: widget.radarPoints,
                        ),
                      ),
                    CustomPaint(
                      painter: EquipmentOccupancyPainter(
                        sections: widget.sections,
                        regions: widget.regions,
                        showOccupancyFill: widget.mode == RadarViewMode.equipment,
                      ),
                    ),
                    CustomPaint(
                      painter: GymLayoutPainter(
                        regions: widget.regions,
                        highlightZoneId: _focusedZoneId,
                        zoneStatuses: widget.sections,
                        drawBackground: false,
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
        color: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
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

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onChanged});

  final RadarViewMode mode;
  final ValueChanged<RadarViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final isHeatmap = mode == RadarViewMode.heatmap;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: ToggleButtons(
        isSelected: [isHeatmap, !isHeatmap],
        borderRadius: BorderRadius.circular(10),
        fillColor: Colors.white,
        selectedColor: Colors.black87,
        color: Colors.white70,
        borderColor: Colors.transparent,
        selectedBorderColor: Colors.transparent,
        constraints: const BoxConstraints(minWidth: 110, minHeight: 34),
        onPressed: (index) {
          final next = index == 0 ? RadarViewMode.heatmap : RadarViewMode.equipment;
          onChanged(next);
        },
        children: const [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.blur_on, size: 18),
              SizedBox(width: 6),
              Text('Heatmap'),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.devices_other, size: 18),
              SizedBox(width: 6),
              Text('Equipment'),
            ],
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
      color: Colors.white.withValues(alpha: 0.35),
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
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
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
                  backgroundColor: Colors.white.withValues(alpha: 0.1),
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
        color: Colors.white.withValues(alpha: 0.04),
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
    this.drawBackground = true,
    this.drawForeground = true,
  });

  final List<ZoneRegion> regions;
  final String? highlightZoneId;
  final Map<String, ZoneStatus> zoneStatuses;
  final bool drawBackground;
  final bool drawForeground;

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = _BlueprintGeometry.fromSize(size, regions);
    const Color defaultZoneFill = Color(0xFF0A1D31);

    if (drawBackground) {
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

      final shellFill = Paint()
        ..color = const Color(0xFF041322).withValues(alpha: 0.92)
        ..style = PaintingStyle.fill;
      canvas.drawRRect(geometry.shell, shellFill);

      geometry.zoneRects.forEach((id, rect) {
        final target = RRect.fromRectAndRadius(rect, const Radius.circular(26));
        final fillPaint = Paint()
          ..color = defaultZoneFill.withValues(alpha: 0.88)
          ..style = PaintingStyle.fill;
        canvas.drawRRect(target, fillPaint);
      });
    }

    if (!drawForeground) {
      return;
    }

    final shellStroke = Paint()
      ..color = const Color(0xFF03070C).withValues(alpha: 0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawRRect(geometry.shell, shellStroke);

    final zoneStroke = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final focusStroke = Paint()
      ..color = Colors.cyanAccent.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    geometry.zoneRects.forEach((id, rect) {
      final target = RRect.fromRectAndRadius(rect, const Radius.circular(26));

      canvas.drawRRect(target, zoneStroke);
      canvas.drawRRect(
        target.inflate(4),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawRRect(
        target.deflate(3),
        Paint()
          ..color = const Color(0xFF071021).withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );

      if (highlightZoneId == id) {
        canvas.drawRRect(target.inflate(2), focusStroke);
      }
    });

    final walkwayPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..strokeWidth = 1.6;
    final shellRect = geometry.shell.outerRect;
    canvas.drawLine(
      Offset(shellRect.left + shellRect.width * 0.04, shellRect.top + shellRect.height * 0.24),
      Offset(shellRect.right - shellRect.width * 0.04, shellRect.top + shellRect.height * 0.24),
      walkwayPaint,
    );
    canvas.drawLine(
      Offset(shellRect.left + shellRect.width * 0.30, shellRect.top + shellRect.height * 0.74),
      Offset(shellRect.right - shellRect.width * 0.05, shellRect.top + shellRect.height * 0.74),
      walkwayPaint,
    );
    canvas.drawLine(
      Offset(shellRect.center.dx, shellRect.top + shellRect.height * 0.24),
      Offset(shellRect.center.dx, shellRect.bottom - shellRect.height * 0.08),
      walkwayPaint,
    );
  }

  @override
  bool shouldRepaint(covariant GymLayoutPainter oldDelegate) {
    return oldDelegate.regions != regions ||
        oldDelegate.highlightZoneId != highlightZoneId ||
        oldDelegate.zoneStatuses != zoneStatuses ||
        oldDelegate.drawBackground != drawBackground ||
        oldDelegate.drawForeground != drawForeground;
  }
}

class _BlueprintGeometry {
  const _BlueprintGeometry({required this.shell, required this.zoneRects});

  final RRect shell;
  final Map<String, Rect> zoneRects;

  static _BlueprintGeometry fromSize(Size size, List<ZoneRegion> regions) {
    final shellRect = Rect.fromLTWH(
      size.width * 0.004,
      size.height * 0.006,
      size.width * 0.992,
      size.height * 0.988,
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
    required this.frame,
    required this.regions,
    required this.overlayPoints,
  });

  final HeatmapFrame frame;
  final List<ZoneRegion> regions;
  final List<HeatPoint> overlayPoints;
  static const int _fallbackRows = 32;
  static const int _fallbackCols = 24;
  static const double _overlayBase = 0.04;

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = _BlueprintGeometry.fromSize(size, regions);
    final Rect shellRect = geometry.shell.outerRect;
    final bool hasGridValues = frame.hasValues;
    final int rows = hasGridValues && frame.rows > 0 ? frame.rows : _fallbackRows;
    final int cols = hasGridValues && frame.cols > 0 ? frame.cols : _fallbackCols;

    List<double> cellValues = hasGridValues ? frame.values : const <double>[];
    if (!hasGridValues && overlayPoints.isNotEmpty) {
      cellValues = _rasterizeOverlayPoints(overlayPoints, rows, cols);
    }

    if (cellValues.isEmpty && overlayPoints.isEmpty) return;
    final double cellWidth = shellRect.width / cols;
    final double cellHeight = shellRect.height / rows;

    canvas.save();
    final clip = Path()..addRRect(geometry.shell);
    canvas.clipPath(clip);

    final paint = Paint();
    final markerPaint = Paint()..style = PaintingStyle.fill;
    final baseRadius = math.min(cellWidth, cellHeight);

    final textThreshold = cellWidth >= 18 && cellHeight >= 14;
    final bool drawCells = cellValues.isNotEmpty;

    if (drawCells) {
      final int limit = math.min(cellValues.length, rows * cols);
      for (int i = 0; i < limit; i++) {
        final row = i ~/ cols;
        final col = i % cols;
        final intensity = cellValues[i];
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

        markerPaint.color = color.withValues(alpha: 0.55);
        final markerRadius = baseRadius * 0.18;
        final center = rect.center;
        canvas.drawCircle(center, markerRadius, markerPaint);

        if (textThreshold) {
          final label = _labelForIntensity(intensity);
          final textPainter = TextPainter(
            text: TextSpan(
              text: label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontWeight: FontWeight.w600,
                fontSize: math.min(cellWidth, cellHeight) * 0.28,
                letterSpacing: 0.4,
              ),
            ),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            maxLines: 1,
          )..layout(maxWidth: cellWidth - 2);
          final labelOffset = center - Offset(textPainter.width / 2, textPainter.height / 2);
          textPainter.paint(canvas, labelOffset);
        }
      }
    }

    if (drawCells) {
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
    }

    final points = overlayPoints.isNotEmpty ? overlayPoints : frame.points;
    if (points.isNotEmpty) {
      final haloPaint = Paint()..style = PaintingStyle.fill;
      final corePaint = Paint()..style = PaintingStyle.fill;
      final haloRadius = math.min(shellRect.width, shellRect.height) * 0.035;
      for (final point in points) {
        final dx = shellRect.left + point.x * shellRect.width;
        final dy = shellRect.top + point.y * shellRect.height;
        final center = Offset(dx, dy);
        final color = _pointColor(point.value);
        final double radius = haloRadius.clamp(8.0, 36.0).toDouble();
        haloPaint.shader = RadialGradient(
          colors: [
            color.withValues(alpha: 0.35),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 2.1));
        canvas.drawCircle(center, radius * 2.1, haloPaint);
        haloPaint.shader = null;

        corePaint.color = color.withValues(alpha: 0.55);
        canvas.drawCircle(center, radius * 0.65, corePaint);
      }
    }

    canvas.restore();
  }

  Color _colorForIntensity(double value) {
    if (value >= 0.66) {
      return const Color(0xFFE74C3C).withValues(alpha: 0.55);
    }
    if (value >= 0.33) {
      return const Color(0xFFF1C40F).withValues(alpha: 0.45);
    }
    return const Color(0xFF2ECC71).withValues(alpha: 0.38);
  }

  Color _pointColor(double value) {
    if (value >= 0.66) return const Color(0xFFE74C3C);
    if (value >= 0.33) return const Color(0xFFF1C40F);
    return const Color(0xFF2ECC71);
  }

  List<double> _rasterizeOverlayPoints(List<HeatPoint> points, int rows, int cols) {
    final int total = rows * cols;
    if (total <= 0) return const <double>[];
    final List<double> grid = List<double>.filled(total, _overlayBase);

    for (final point in points) {
      final double px = point.x.clamp(0.0, 1.0) * cols;
      final double py = point.y.clamp(0.0, 1.0) * rows;
      final double weight = point.value.clamp(0.0, 1.0);
      for (int r = 0; r < rows; r++) {
        for (int c = 0; c < cols; c++) {
          final double dx = (c + 0.5) - px;
          final double dy = (r + 0.5) - py;
          final double dist2 = dx * dx + dy * dy;
          final double influence = math.exp(-dist2 / 6.0);
          final int index = r * cols + c;
          grid[index] += weight * influence;
        }
      }
    }

    double maxVal = grid.first;
    double minVal = grid.first;
    for (final value in grid) {
      if (value > maxVal) maxVal = value;
      if (value < minVal) minVal = value;
    }
    final double span = (maxVal - minVal).abs() < 1e-6 ? 1.0 : (maxVal - minVal);
    return grid
        .map((value) => ((value - minVal) / span).clamp(0.0, 1.0))
        .toList(growable: false);
  }

  String _labelForIntensity(double value) {
    if (value >= 0.75) return 'HOT';
    if (value >= 0.5) return 'MED';
    if (value >= 0.25) return 'COOL';
    return 'IDLE';
  }

  @override
  bool shouldRepaint(covariant HeatmapPainter oldDelegate) {
    return oldDelegate.frame != frame ||
        oldDelegate.regions != regions ||
        oldDelegate.overlayPoints != overlayPoints;
  }
}

class EquipmentOccupancyPainter extends CustomPainter {
  EquipmentOccupancyPainter({
    required this.sections,
    required this.regions,
    this.showOccupancyFill = false,
  });

  final Map<String, ZoneStatus> sections;
  final List<ZoneRegion> regions;
  final bool showOccupancyFill;
  static const IconData _defaultIcon = Icons.fitness_center;

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = _BlueprintGeometry.fromSize(size, regions);
    for (final region in regions) {
      final Rect? rect = geometry.zoneRects[region.id];
      if (rect == null) continue;
      final ZoneStatus? status = sections[region.id];
      final bool occupied = (status?.occupancy ?? 0) > 5;

      if (occupied && showOccupancyFill) {
        final Paint fill = Paint()
          ..color = Colors.redAccent.withValues(alpha: 0.6)
          ..style = PaintingStyle.fill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(6), const Radius.circular(20)),
          fill,
        );
      }

      final icon = _iconForZone(region.id);
      final double iconSize = math.min(rect.width, rect.height) * 0.35;
      final textPainter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: iconSize,
            color: occupied ? Colors.white : Colors.white70.withValues(alpha: 0.9),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final offset = rect.center - Offset(textPainter.width / 2, textPainter.height / 2);
      textPainter.paint(canvas, offset);
    }
  }

  @override
  bool shouldRepaint(covariant EquipmentOccupancyPainter oldDelegate) {
    return oldDelegate.sections != sections || oldDelegate.regions != regions;
  }

  IconData _iconForZone(String id) {
    if (id.startsWith('left_rack') || id.startsWith('right_rack') || id.contains('rack')) {
      return Icons.view_stream_rounded;
    }
    if (id.contains('bench') || id.contains('press')) {
      return Icons.event_seat_rounded;
    }
    if (id.contains('barbell')) {
      return Icons.horizontal_rule_rounded;
    }
    return _defaultIcon;
  }
}
