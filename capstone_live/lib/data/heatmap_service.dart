import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

class HeatmapService {
  static const String _documentId = '006wFcslRtkKtQHXQJj8';

  HeatmapService._() {
    stream = _docRef.snapshots().map(_mapSnapshot).asBroadcastStream();
  }

  static final HeatmapService instance = HeatmapService._();

  late final Stream<HeatmapSnapshot> stream;

    final DocumentReference<Map<String, dynamic>> _docRef = FirebaseFirestore
      .instance
      .collection('heatmap')
      .doc(_documentId);

  final Map<String, List<ActivityLevel>> _history = {};

  final List<ZoneRegion> _regions = const [
    ZoneRegion(
      id: 'dumbbells',
      label: 'Dumbbells / Free Weights',
      left: 0.05,
      top: 0.02,
      width: 0.90,
      height: 0.20,
    ),
    ZoneRegion(
      id: 'benches',
      label: 'Weight Benches',
      left: 0.30,
      top: 0.24,
      width: 0.40,
      height: 0.52,
    ),
    ZoneRegion(
      id: 'left_racks',
      label: 'Left Squat Racks',
      left: 0.02,
      top: 0.24,
      width: 0.22,
      height: 0.75,
    ),
    ZoneRegion(
      id: 'right_racks',
      label: 'Right Squat Racks',
      left: 0.76,
      top: 0.24,
      width: 0.22,
      height: 0.48,
    ),
    ZoneRegion(
      id: 'barbell',
      label: 'Barbell Bay',
      left: 0.25,
      top: 0.78,
      width: 0.73,
      height: 0.22,
    ),
  ];

  List<ZoneRegion> get regions => List<ZoneRegion>.unmodifiable(_regions);

  HeatmapSnapshot _mapSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists) {
      return HeatmapSnapshot(frame: HeatmapFrame.empty(), sections: _placeholderZones);
    }

    try {
      final frame = HeatmapFrame.fromData(snap.data() ?? {});
      final sections = _regions.map((region) {
        final regionValues = frame.slice(region);
        final double occupancy = regionValues.isEmpty
          ? 0.0
          : regionValues.where((v) => v > 0.65).length / regionValues.length * 100;
        final level = activityLevelFromOccupancy(occupancy);
        final history = _history.putIfAbsent(region.id, () => <ActivityLevel>[]);
        history.add(level);
        if (history.length > 90) {
          history.removeAt(0);
        }
        final double uptime = history.isEmpty
            ? 100.0
            : history.where((lvl) => lvl != ActivityLevel.saturated).length /
                    history.length *
                100;
        return ZoneStatus(
          id: region.id,
          label: region.label,
          occupancy: occupancy.isNaN ? 0.0 : occupancy,
          level: level,
          history: List<ActivityLevel>.from(history),
          uptime: uptime.isNaN ? 0.0 : uptime,
        );
      }).toList();

      return HeatmapSnapshot(frame: frame, sections: sections);
    } catch (_) {
      return HeatmapSnapshot(frame: HeatmapFrame.empty(), sections: _placeholderZones);
    }
  }

  List<ZoneStatus> get _placeholderZones => _regions
      .map(
        (region) => ZoneStatus(
          id: region.id,
          label: region.label,
          occupancy: 0.0,
          level: ActivityLevel.idle,
          history: const [],
          uptime: 100.0,
        ),
      )
      .toList(growable: false);
}

class HeatmapSnapshot {
  const HeatmapSnapshot({required this.frame, required this.sections});

  final HeatmapFrame frame;
  final List<ZoneStatus> sections;
}

class HeatmapFrame {
  const HeatmapFrame({
    required this.values,
    required this.rows,
    required this.cols,
    required this.updatedAt,
    required this.occupancy,
  });

  factory HeatmapFrame.empty() => const HeatmapFrame(
        values: <double>[],
        rows: 0,
        cols: 0,
        updatedAt: null,
        occupancy: 0,
      );

  factory HeatmapFrame.fromData(Map<String, dynamic> data) {
    final rows = (data['rows'] ?? 24) as int;
    final cols = (data['cols'] ?? 32) as int;
    final raw = (data['norm'] ?? data['data'] ?? []) as List<dynamic>;

    if (raw.isEmpty) {
      return HeatmapFrame.empty();
    }

    final rawValues = raw.map((e) => (e as num).toDouble()).toList();
    final lo = rawValues.reduce(math.min);
    final hi = rawValues.reduce(math.max);
    final range = (hi - lo).abs() < 1e-9 ? 1.0 : (hi - lo);
    final normalized = rawValues
        .map((v) => ((v - lo) / range).clamp(0.0, 1.0))
        .toList(growable: false);

    DateTime? updated;
    final rawStamp = data['at'] ?? data['ts'];
    if (rawStamp is Timestamp) {
      updated = rawStamp.toDate();
    } else if (rawStamp is String) {
      updated = DateTime.tryParse(rawStamp);
    }

    final double occupancy = normalized.isEmpty
      ? 0.0
      : normalized.where((v) => v > 0.65).length / normalized.length * 100;

    return HeatmapFrame(
      values: normalized,
      rows: rows,
      cols: cols,
      updatedAt: updated,
      occupancy: occupancy.isNaN ? 0.0 : occupancy,
    );
  }

  final List<double> values;
  final int rows;
  final int cols;
  final DateTime? updatedAt;
  final double occupancy;

  bool get hasValues => values.isNotEmpty && rows > 0 && cols > 0;

  List<double> slice(ZoneRegion region) {
    if (!hasValues) return const [];

    final startCol = _clampIndex((region.left * cols).floor(), cols);
    final endCol = _clampIndex(((region.left + region.width) * cols).ceil(), cols);
    final startRow = _clampIndex((region.top * rows).floor(), rows);
    final endRow = _clampIndex(((region.top + region.height) * rows).ceil(), rows);

    final extracted = <double>[];
    for (int r = startRow; r < endRow; r++) {
      for (int c = startCol; c < endCol; c++) {
        final index = r * cols + c;
        if (index >= 0 && index < values.length) {
          extracted.add(values[index]);
        }
      }
    }
    return extracted;
  }

  int _clampIndex(int value, int max) {
    if (max <= 0) return 0;
    final upper = max - 1;
    final num result = value.clamp(0, upper);
    return result.toInt();
  }
}

class ZoneStatus {
  const ZoneStatus({
    required this.id,
    required this.label,
    required this.occupancy,
    required this.level,
    required this.history,
    required this.uptime,
  });

  final String id;
  final String label;
  final double occupancy;
  final ActivityLevel level;
  final List<ActivityLevel> history;
  final double uptime;
}

class ZoneRegion {
  const ZoneRegion({
    required this.id,
    required this.label,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final String id;
  final String label;
  final double left;
  final double top;
  final double width;
  final double height;
}

enum ActivityLevel { idle, steady, elevated, saturated }

ActivityLevel activityLevelFromOccupancy(double value) {
  if (value >= 85) return ActivityLevel.saturated;
  if (value >= 65) return ActivityLevel.elevated;
  if (value >= 35) return ActivityLevel.steady;
  return ActivityLevel.idle;
}
