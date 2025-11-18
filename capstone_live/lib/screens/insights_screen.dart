import 'package:flutter/material.dart';

import '../data/heatmap_service.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key, this.focusZoneId, this.showBackButton = false});

  final String? focusZoneId;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<HeatmapSnapshot>(
      stream: HeatmapService.instance.stream,
      builder: (context, snapshot) {
        final sections = snapshot.data?.sections ?? const [];
        final sectionMap = {for (final zone in sections) zone.id: zone};
        final resolvedZones = HeatmapService.instance.regions
            .map(
              (region) => _ZoneCardData(
                status: sectionMap[region.id] ??
                    ZoneStatus(
                      id: region.id,
                      label: region.label,
                      occupancy: 0,
                      level: ActivityLevel.idle,
                      history: const [],
                      uptime: 0,
                    ),
                awaiting: !sectionMap.containsKey(region.id),
                highlighted: focusZoneId != null && region.id == focusZoneId,
              ),
            )
            .toList(growable: true);

        if (focusZoneId != null) {
          resolvedZones.sort((a, b) {
            final aMatch = a.highlighted ? 0 : 1;
            final bMatch = b.highlighted ? 0 : 1;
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
              for (final zone in resolvedZones) ...[
                _ZoneStatusCard(
                  zone: zone.status,
                  awaiting: zone.awaiting,
                  highlighted: zone.highlighted,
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
    final history = zone.history.isEmpty
        ? List<ActivityLevel>.filled(30, ActivityLevel.idle)
        : (zone.history.length > 60
            ? zone.history.sublist(zone.history.length - 60)
            : zone.history);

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
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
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
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
            ),
            Text(
              awaiting
                  ? 'Latest sweep will populate this zone'
                  : '${zone.uptime.toStringAsFixed(2)}% uptime across latest scans',
              style: const TextStyle(color: Colors.white60),
            ),
            const SizedBox(height: 16),
            _HistoryBar(history: history, accent: statusColor),
          ],
        ),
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
        color: statusColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: statusColor.withOpacity(0.4)),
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

class _HistoryBar extends StatelessWidget {
  const _HistoryBar({required this.history, required this.accent});

  final List<ActivityLevel> history;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final colors = history.map(_levelColor).toList(growable: false);
    return SizedBox(
      height: 38,
      child: Row(
        children: List.generate(colors.length, (index) {
          final color = colors[index];
          return Expanded(
            child: Container(
              margin: EdgeInsets.only(right: index == colors.length - 1 ? 0 : 2),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }
}

Color _levelColor(ActivityLevel level) {
  switch (level) {
    case ActivityLevel.idle:
      return const Color(0xFF4CAF50);
    case ActivityLevel.steady:
      return const Color(0xFFFFC107);
    case ActivityLevel.elevated:
      return const Color(0xFFFF9800);
    case ActivityLevel.saturated:
      return const Color(0xFFD32F2F);
  }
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
