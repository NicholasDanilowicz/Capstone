import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/heatmap_service.dart';

class _ZoneGroupDescriptor {
  const _ZoneGroupDescriptor({
    required this.summaryId,
    required this.label,
    required this.memberIds,
  });

  final String summaryId;
  final String label;
  final List<String> memberIds;
}

const List<_ZoneGroupDescriptor> _zoneGroups = <_ZoneGroupDescriptor>[
  _ZoneGroupDescriptor(
    summaryId: 'squat_racks',
    label: 'Squat Racks',
    memberIds: HeatmapService.squatRackZoneIds,
  ),
  _ZoneGroupDescriptor(
    summaryId: 'bench_press',
    label: 'Bench Press',
    memberIds: HeatmapService.benchPressZoneIds,
  ),
  _ZoneGroupDescriptor(
    summaryId: 'incline_bench',
    label: 'Incline Bench',
    memberIds: HeatmapService.inclineBenchZoneIds,
  ),
  _ZoneGroupDescriptor(
    summaryId: 'barbell_bay',
    label: 'Barbell Bay',
    memberIds: HeatmapService.barbellZoneIds,
  ),
];

final Map<String, _ZoneGroupDescriptor> _memberGroupMap = <String, _ZoneGroupDescriptor>{
  for (final group in _zoneGroups)
    for (final id in group.memberIds) id: group,
};

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key, this.focusZoneId, this.showBackButton = false});

  final String? focusZoneId;
  final bool showBackButton;

  ZoneStatus _placeholderStatus(ZoneRegion region) {
    return ZoneStatus(
      id: region.id,
      label: region.label,
      occupancy: 0,
      level: ActivityLevel.idle,
      history: const <ZoneHistorySample>[],
      uptime: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<HeatmapSnapshot>(
      stream: HeatmapService.instance.stream,
      builder: (context, snapshot) {
        final sections = snapshot.data?.sections ?? const [];
        final sectionMap = {for (final zone in sections) zone.id: zone};
        final regions = HeatmapService.instance.regions;
        final focusedZoneId = focusZoneId;
        final cardMap = <String, _ZoneCardData>{
          for (final region in regions)
            region.id: _ZoneCardData(
              status: sectionMap[region.id] ?? _placeholderStatus(region),
              awaiting: !sectionMap.containsKey(region.id),
              highlighted: focusedZoneId != null && region.id == focusedZoneId,
            ),
        };

        final resolvedEntries = _composeZoneEntries(
          regions: regions,
          cardMap: cardMap,
          focusedZoneId: focusedZoneId,
        );

        if (focusedZoneId != null) {
          resolvedEntries.sort((a, b) {
            final aMatch = a.matches(focusedZoneId) ? 0 : 1;
            final bMatch = b.matches(focusedZoneId) ? 0 : 1;
            return aMatch.compareTo(bMatch);
          });
        }

        final headerTheme = Theme.of(context).textTheme;

        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showBackButton) ...[
              IconButton(
                alignment: Alignment.centerLeft,
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
              ),
              const SizedBox(height: 4),
            ],
            Text(
              'Equipment Status',
              style: headerTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Live IR zones are mapped to each training area so you can spot congestion immediately.',
              style: headerTheme.bodyMedium?.copyWith(color: Colors.white70),
            ),
            const SizedBox(height: 20),
          ],
        );

        final body = SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              header,
              for (final entry in resolvedEntries) ...[
                if (entry.isGroup)
                  _GroupedZoneStatusCard(
                    zone: entry.data.status,
                    awaiting: entry.data.awaiting,
                    highlighted: entry.data.highlighted,
                    racks: entry.children,
                    startExpanded: focusedZoneId != null && entry.matches(focusedZoneId),
                  )
                else
                  _ZoneStatusCard(
                    zone: entry.data.status,
                    awaiting: entry.data.awaiting,
                    highlighted: entry.data.highlighted,
                  ),
                const SizedBox(height: 14),
              ],
            ],
          ),
        );

        if (showBackButton) {
          return Scaffold(
            backgroundColor: const Color(0xFF030B17),
            body: body,
          );
        }

        return body;
      },
    );
  }
}

class _ZoneStatusCard extends StatelessWidget {
  const _ZoneStatusCard({
    required this.zone,
    this.awaiting = false,
    this.highlighted = false,
  });

  final ZoneStatus zone;
  final bool awaiting;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final statusColor = awaiting ? Colors.white54 : _levelColor(zone.level);
    final history = zone.history.length > 60
      ? zone.history.sublist(zone.history.length - 60)
      : zone.history;

    return Card(
      color: const Color(0xFF081628),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: highlighted
            ? const BorderSide(color: Color(0xFF5BE7C4), width: 1.4)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final label = Text(
                  zone.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.25,
                    height: 1.1,
                    shadows: [
                      Shadow(
                        color: Colors.black.withValues(alpha: 0.55),
                        blurRadius: 8,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                );
                final pill = _StatusPill(
                  statusColor: statusColor,
                  awaiting: awaiting,
                  level: zone.level,
                );
                if (constraints.maxWidth < 360) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label,
                      const SizedBox(height: 10),
                      pill,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: label),
                    const SizedBox(width: 12),
                    pill,
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              awaiting
                  ? 'Awaiting live scan'
                  : '${zone.occupancy.toStringAsFixed(0)}% active load',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
            Text(
              awaiting
                  ? 'Latest sweep will populate this zone'
                  : '${zone.uptime.toStringAsFixed(2)}% uptime across latest scans',
              style: const TextStyle(color: Colors.white70, letterSpacing: 0.2),
            ),
            const SizedBox(height: 16),
            _HistoryBar(
              history: history,
              highlightLatest: !awaiting,
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupedZoneStatusCard extends StatefulWidget {
  const _GroupedZoneStatusCard({
    required this.zone,
    required this.awaiting,
    required this.highlighted,
    required this.racks,
    this.startExpanded = false,
  });

  final ZoneStatus zone;
  final bool awaiting;
  final bool highlighted;
  final List<_ZoneCardData> racks;
  final bool startExpanded;

  @override
  State<_GroupedZoneStatusCard> createState() => _GroupedZoneStatusCardState();
}

class _GroupedZoneStatusCardState extends State<_GroupedZoneStatusCard> with TickerProviderStateMixin {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.startExpanded;
  }

  @override
  void didUpdateWidget(covariant _GroupedZoneStatusCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.startExpanded && !oldWidget.startExpanded) {
      _expanded = true;
    }
  }

  void _toggleExpanded() {
    setState(() {
      _expanded = !_expanded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = widget.awaiting ? Colors.white54 : _levelColor(widget.zone.level);
    final history = widget.zone.history.length > 60
        ? widget.zone.history.sublist(widget.zone.history.length - 60)
        : widget.zone.history;
    final int totalStations = widget.racks.length;
    final int engagedStations = widget.racks.where((rack) => _zoneHasCentralLoad(rack.status)).length;
    final int availableStations = math.max(totalStations - engagedStations, 0);

    return Card(
      color: const Color(0xFF081628),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: widget.highlighted
            ? const BorderSide(color: Color(0xFF5BE7C4), width: 1.4)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final label = Text(
                        widget.zone.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.25,
                          height: 1.1,
                          shadows: [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.55),
                              blurRadius: 8,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                      );
                      final pill = _StatusPill(
                        statusColor: statusColor,
                        awaiting: widget.awaiting,
                        level: widget.zone.level,
                      );

                      if (constraints.maxWidth < 360) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            label,
                            const SizedBox(height: 10),
                            pill,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: label),
                          const SizedBox(width: 12),
                          pill,
                        ],
                      );
                    },
                  ),
                ),
                IconButton(
                  onPressed: _toggleExpanded,
                  icon: AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              widget.awaiting
                  ? 'Awaiting live scan'
                  : '$engagedStations of $totalStations stations in use ($availableStations open)',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
            Text(
              widget.awaiting
                  ? 'Latest sweep will populate this group'
                  : '${widget.zone.uptime.toStringAsFixed(2)}% uptime across latest scans',
              style: const TextStyle(color: Colors.white70, letterSpacing: 0.2),
            ),
            const SizedBox(height: 16),
            _HistoryBar(
              history: history,
              highlightLatest: !widget.awaiting,
            ),
            ClipRect(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOut,
                child: _expanded
                    ? Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Column(
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                                  bottom: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                                ),
                              ),
                              child: const Text(
                                'Individual stations',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            for (final rack in widget.racks)
                              _EquipmentDetailRow(
                                rack: rack,
                              ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EquipmentDetailRow extends StatelessWidget {
  const _EquipmentDetailRow({required this.rack});

  final _ZoneCardData rack;

  @override
  Widget build(BuildContext context) {
    final engaged = _zoneHasCentralLoad(rack.status);
    final Color badgeColor = engaged ? const Color(0xFFD32F2F) : const Color(0xFF4CAF50);
    final String stateLabel = engaged ? 'Occupied' : 'Available';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              rack.status.label,
              style: TextStyle(
                color: rack.highlighted ? const Color(0xFF5BE7C4) : Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 16,
                letterSpacing: 0.2,
                height: 1.15,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: badgeColor.withValues(alpha: 0.45)),
            ),
            child: Text(
              stateLabel,
              style: TextStyle(
                color: badgeColor,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.statusColor,
    required this.awaiting,
    required this.level,
  });

  final Color statusColor;
  final bool awaiting;
  final ActivityLevel level;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: statusColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: statusColor),
          const SizedBox(width: 6),
          Text(
            awaiting ? 'Awaiting data' : _levelLabel(level),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: statusColor, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _ZoneCardData {
  const _ZoneCardData({
    required this.status,
    required this.awaiting,
    required this.highlighted,
  });

  final ZoneStatus status;
  final bool awaiting;
  final bool highlighted;
}

class _ZoneEntry {
  const _ZoneEntry({required this.data, this.children = const <_ZoneCardData>[]});

  final _ZoneCardData data;
  final List<_ZoneCardData> children;

  bool get isGroup => children.isNotEmpty;

  bool matches(String zoneId) {
    if (data.status.id == zoneId) return true;
    for (final child in children) {
      if (child.status.id == zoneId) return true;
    }
    return false;
  }
}

List<_ZoneEntry> _composeZoneEntries({
  required List<ZoneRegion> regions,
  required Map<String, _ZoneCardData> cardMap,
  String? focusedZoneId,
}) {
  final List<_ZoneEntry> entries = [];
  final Set<String> insertedGroups = <String>{};

  for (final region in regions) {
    final card = cardMap[region.id];
    if (card == null) continue;

    final group = _memberGroupMap[region.id];
    if (group != null) {
      if (insertedGroups.contains(group.summaryId)) {
        continue;
      }
      insertedGroups.add(group.summaryId);

      final members = group.memberIds
          .map((id) => cardMap[id])
          .whereType<_ZoneCardData>()
          .toList(growable: false);
      if (members.isEmpty) {
        continue;
      }

      final summaryStatus = _summarizeGroupedZones(group, members);
      final awaiting = members.every((item) => item.awaiting);
        final highlighted = focusedZoneId != null &&
          (summaryStatus.id == focusedZoneId ||
            members.any((member) => member.status.id == focusedZoneId));

      entries.add(
        _ZoneEntry(
          data: _ZoneCardData(
            status: summaryStatus,
            awaiting: awaiting,
            highlighted: highlighted,
          ),
          children: members,
        ),
      );
      continue;
    }

    entries.add(_ZoneEntry(data: card));
  }

  return entries;
}

ZoneStatus _summarizeGroupedZones(_ZoneGroupDescriptor group, List<_ZoneCardData> members) {
  final int total = members.length;
  if (total == 0) {
    return ZoneStatus(
      id: group.summaryId,
      label: group.label,
      occupancy: 0,
      level: ActivityLevel.idle,
      history: const <ZoneHistorySample>[],
      uptime: 100,
    );
  }

  final engaged = members.where((member) => _zoneHasCentralLoad(member.status)).length;
  final double engagementPercent = engaged / total * 100;
  final double uptimeAvg = members.fold<double>(0, (sum, member) => sum + member.status.uptime) / total;
  final history = _aggregateGroupHistory(members);

  return ZoneStatus(
    id: group.summaryId,
    label: group.label,
    occupancy: engagementPercent.isNaN ? 0 : engagementPercent,
    level: activityLevelFromOccupancy(engagementPercent),
    history: history,
    uptime: uptimeAvg.isNaN ? 0 : uptimeAvg,
  );
}

List<ZoneHistorySample> _aggregateGroupHistory(List<_ZoneCardData> members) {
  final maxLen = members.fold<int>(0, (length, member) => math.max(length, member.status.history.length));
  if (maxLen == 0) return const <ZoneHistorySample>[];

  final List<ZoneHistorySample> reversed = [];
  for (int offset = 0; offset < maxLen; offset++) {
    double total = 0;
    int contributors = 0;
    for (final member in members) {
      final history = member.status.history;
      final idx = history.length - 1 - offset;
      if (idx >= 0 && idx < history.length) {
        total += history[idx].occupancy;
        contributors++;
      }
    }
    if (contributors == 0) {
      continue;
    }
    final avg = total / contributors;
    reversed.add(ZoneHistorySample(
      level: activityLevelFromOccupancy(avg),
      occupancy: avg,
    ));
  }

  return reversed.reversed.toList(growable: false);
}

bool _zoneHasCentralLoad(ZoneStatus status) {
  const double engagedThreshold = 25;
  if (status.occupancy >= engagedThreshold) return true;
  if (status.history.isEmpty) return false;
  return status.history.last.occupancy >= engagedThreshold;
}

class _HistoryBar extends StatelessWidget {
  const _HistoryBar({
    required this.history,
    this.highlightLatest = false,
  });

  static const int _maxSamples = 60;
  final List<ZoneHistorySample> history;
  final bool highlightLatest;

  @override
  Widget build(BuildContext context) {
    final samples = history.isEmpty
      ? const [ZoneHistorySample(level: ActivityLevel.idle, occupancy: 0)]
      : history;
    return SizedBox(
      height: 38,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          final segmentSlot = _HistorySegment.segmentWidth + _HistorySegment.segmentSpacing;
          int capacity = segmentSlot > 0 ? (availableWidth ~/ segmentSlot) : _maxSamples;
          capacity = capacity.clamp(1, _maxSamples);
            final trimmed = samples.length > capacity
              ? samples.sublist(samples.length - capacity)
              : List<ZoneHistorySample>.from(samples, growable: false);

          return Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(trimmed.length, (index) {
                final sample = trimmed[index];
                final isLatest = highlightLatest && index == trimmed.length - 1;
                return Padding(
                  padding: EdgeInsets.only(left: index == 0 ? 0 : _HistorySegment.segmentSpacing),
                  child: _HistorySegment(
                    sample: sample,
                    emphasize: isLatest,
                  ),
                );
              }),
            ),
          );
        },
      ),
    );
  }
}

class _HistorySegment extends StatelessWidget {
  const _HistorySegment({required this.sample, this.emphasize = false});

  static const double segmentWidth = 10;
  static const double segmentSpacing = 3;

  final ZoneHistorySample sample;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final intensity = _aggressiveIntensity(sample.occupancy);
    final endColor = _crowdColorFromIntensity(intensity);
    final startAlpha = (0.25 + 0.45 * intensity).clamp(0.2, 0.95);
    final gradient = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        _crowdLowColor.withValues(alpha: startAlpha),
        endColor,
      ],
    );

    return Container(
      width: segmentWidth,
      height: 34,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: emphasize
              ? Colors.white.withValues(alpha: 0.6)
              : Colors.white.withValues(alpha: 0.15),
          width: emphasize ? 1 : 0.6,
        ),
      ),
    );
  }
}

const Color _crowdLowColor = Color(0xFF4CAF50);
const Color _crowdMidColor = Color(0xFFFFC107);
const Color _crowdHighColor = Color(0xFFD32F2F);

double _levelIntensity(ActivityLevel level) {
  switch (level) {
    case ActivityLevel.idle:
      return 0;
    case ActivityLevel.steady:
      return 0.45;
    case ActivityLevel.elevated:
      return 0.75;
    case ActivityLevel.saturated:
      return 1;
  }
}

Color _levelColor(ActivityLevel level) {
  return _crowdColorFromIntensity(_levelIntensity(level));
}

Color _crowdColorFromIntensity(double intensity) {
  final clamped = intensity.clamp(0.0, 1.0);
  if (clamped <= 0.5) {
    final t = clamped / 0.5;
    return Color.lerp(_crowdLowColor, _crowdMidColor, t)!;
  }
  final t = (clamped - 0.5) / 0.5;
  return Color.lerp(_crowdMidColor, _crowdHighColor, t)!;
}

double _aggressiveIntensity(double occupancyPercent) {
  final normalized = (occupancyPercent / 100).clamp(0.0, 1.0);
  if (normalized == 0) return 0;
  final curved = math.pow(normalized, 0.55).toDouble();
  return (normalized * 0.35 + curved * 0.65).clamp(0.0, 1.0);
}

String _levelLabel(ActivityLevel level) {
  switch (level) {
    case ActivityLevel.idle:
      return 'Operational';
    case ActivityLevel.steady:
      return 'Moderate';
    case ActivityLevel.elevated:
      return 'Busy';
    case ActivityLevel.saturated:
      return 'Over capacity';
  }
}
