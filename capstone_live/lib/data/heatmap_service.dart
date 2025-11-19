import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'heat_point.dart';
import 'radar_service.dart';

class HeatmapService {
  HeatmapService._() {
    stream = _controller.stream;

    _docRef.snapshots().listen(
      (snapshot) {
        final mapped = _mapSnapshot(snapshot);
        _controller.add(mapped);
      },
      onError: (error, stack) {
        debugPrint('[HeatmapService] snapshot error: $error');
        _controller.add(_fallbackSnapshot('stream error'));
      },
    );

    RadarPointService.instance.stream.listen(
      (points) {
        if (points.isEmpty) {
          return;
        }
        try {
          final snapshot = _snapshotFromPoints(points);
          if (!snapshot.frame.hasValues) {
            return;
          }
          _latestRadarSnapshot = snapshot;
          _controller.add(snapshot);
        } catch (error, stack) {
          debugPrint('[HeatmapService] radar snapshot error: $error');
          debugPrintStack(stackTrace: stack);
        }
      },
      onError: (error, stack) {
        debugPrint('[HeatmapService] radar cache error: $error');
      },
    );
  }

  static final HeatmapService instance = HeatmapService._();

  static const List<String> squatRackZoneIds = <String>[
    'left_rack_a',
    'left_rack_b',
    'left_rack_c',
    'left_rack_d',
    'right_rack_a',
    'right_rack_b',
    'right_rack_c',
    'right_rack_d',
    'center_rack_upper_left',
    'center_rack_upper_right',
    'center_rack_mid_left',
    'center_rack_mid_right',
  ];

  static const List<String> barbellZoneIds = <String>[
    'barbell_a',
    'barbell_b',
  ];

  static const List<String> benchPressZoneIds = <String>[
    'center_bench_press_upper_left',
    'center_bench_press_upper_right',
    'center_bench_press_lower_left',
    'center_bench_press_lower_right',
    'left_bench',
  ];

  static const List<String> inclineBenchZoneIds = <String>[
    'center_incline_left',
    'center_incline_right',
  ];

  static const List<String> _centerSensitiveZoneIds = <String>[
    ...squatRackZoneIds,
    ...barbellZoneIds,
    ...benchPressZoneIds,
    ...inclineBenchZoneIds,
  ];

  late final Stream<HeatmapSnapshot> stream;
  final StreamController<HeatmapSnapshot> _controller =
      StreamController<HeatmapSnapshot>.broadcast();

  static const String _documentId = '006wFcslRtkKtQHXQJj8';
  static const Duration _radarFallbackTtl = Duration(seconds: 8);
  static const int _defaultRows = 32;
  static const int _defaultCols = 24;
  static const double _activeCellThreshold = 0.42;

  final DocumentReference<Map<String, dynamic>> _docRef = FirebaseFirestore.instance
      .collection('heatmap')
      .doc(_documentId);

  final Map<String, List<ZoneHistorySample>> _history = {};
  HeatmapSnapshot? _latestRadarSnapshot;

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
      id: 'center_rack_upper_left',
      label: 'Center Rack Upper L',
      left: 0.30,
      top: 0.24,
      width: 0.20,
      height: 0.08,
    ),
    ZoneRegion(
      id: 'center_rack_upper_right',
      label: 'Center Rack Upper R',
      left: 0.50,
      top: 0.24,
      width: 0.20,
      height: 0.08,
    ),
    ZoneRegion(
      id: 'center_bench_press_upper_left',
      label: 'Bench Press Upper L',
      left: 0.30,
      top: 0.32,
      width: 0.20,
      height: 0.085,
    ),
    ZoneRegion(
      id: 'center_bench_press_upper_right',
      label: 'Bench Press Upper R',
      left: 0.50,
      top: 0.32,
      width: 0.20,
      height: 0.085,
    ),
    ZoneRegion(
      id: 'center_bench_press_lower_left',
      label: 'Bench Press Lower L',
      left: 0.30,
      top: 0.405,
      width: 0.20,
      height: 0.085,
    ),
    ZoneRegion(
      id: 'center_bench_press_lower_right',
      label: 'Bench Press Lower R',
      left: 0.50,
      top: 0.405,
      width: 0.20,
      height: 0.085,
    ),
    ZoneRegion(
      id: 'center_rack_mid_left',
      label: 'Center Rack Mid L',
      left: 0.30,
      top: 0.49,
      width: 0.20,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'center_rack_mid_right',
      label: 'Center Rack Mid R',
      left: 0.50,
      top: 0.49,
      width: 0.20,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'center_incline_left',
      label: 'Incline Bench Left',
      left: 0.30,
      top: 0.61,
      width: 0.20,
      height: 0.15,
    ),
    ZoneRegion(
      id: 'center_incline_right',
      label: 'Incline Bench Right',
      left: 0.50,
      top: 0.61,
      width: 0.20,
      height: 0.15,
    ),
    ZoneRegion(
      id: 'left_rack_a',
      label: 'Left Rack A',
      left: 0.02,
      top: 0.24,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'left_rack_b',
      label: 'Left Rack B',
      left: 0.02,
      top: 0.36,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'left_rack_c',
      label: 'Left Rack C',
      left: 0.02,
      top: 0.48,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'left_rack_d',
      label: 'Left Rack D',
      left: 0.02,
      top: 0.60,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'left_bench',
      label: 'Bench Press Corner',
      left: 0.02,
      top: 0.74,
      width: 0.22,
      height: 0.115,
    ),
    ZoneRegion(
      id: 'right_rack_a',
      label: 'Right Rack A',
      left: 0.76,
      top: 0.24,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'right_rack_b',
      label: 'Right Rack B',
      left: 0.76,
      top: 0.36,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'right_rack_c',
      label: 'Right Rack C',
      left: 0.76,
      top: 0.48,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'right_rack_d',
      label: 'Right Rack D',
      left: 0.76,
      top: 0.60,
      width: 0.22,
      height: 0.12,
    ),
    ZoneRegion(
      id: 'barbell_a',
      label: 'Barbell Bay A',
      left: 0.25,
      top: 0.78,
      width: 0.36,
      height: 0.22,
    ),
    ZoneRegion(
      id: 'barbell_b',
      label: 'Barbell Bay B',
      left: 0.61,
      top: 0.78,
      width: 0.37,
      height: 0.22,
    ),
  ];

  List<ZoneRegion> get regions => List<ZoneRegion>.unmodifiable(_regions);

  HeatmapSnapshot _mapSnapshot(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    if (!snapshot.exists) {
      return _fallbackSnapshot('missing document');
    }

    try {
      final data = snapshot.data();
      if (data == null || data.isEmpty) {
        return _fallbackSnapshot('empty payload');
      }

      final frame = HeatmapFrame.fromData(data);
      if (!frame.hasValues) {
        return _fallbackSnapshot('empty frame');
      }

      return HeatmapSnapshot(frame: frame, sections: _buildSections(frame));
    } catch (error, stack) {
      debugPrint('[HeatmapService] Failed to parse frame: $error');
      debugPrintStack(stackTrace: stack);
      return _fallbackSnapshot('parse failure');
    }
  }

  HeatmapSnapshot _fallbackSnapshot(String reason) {
    final fallback = _latestRadarSnapshot;
    final updatedAt = fallback?.frame.updatedAt;
    if (fallback != null && updatedAt != null) {
      final age = DateTime.now().difference(updatedAt);
      if (age <= _radarFallbackTtl) {
        debugPrint('[HeatmapService] Using radar fallback ($reason)');
        return fallback;
      }
    }
    debugPrint('[HeatmapService] No radar fallback available ($reason)');
    return HeatmapSnapshot(frame: HeatmapFrame.empty(), sections: _placeholderZones);
  }

  HeatmapSnapshot _snapshotFromPoints(List<HeatPoint> points) {
    if (points.isEmpty) {
      return HeatmapSnapshot(frame: HeatmapFrame.empty(), sections: _placeholderZones);
    }
    final frame = _frameFromPoints(points);
    return HeatmapSnapshot(frame: frame, sections: _buildSections(frame));
  }

  List<ZoneStatus> _buildSections(HeatmapFrame frame) {
    return _regions.map((region) {
      final regionValues = frame.slice(region);
      final double occupancy = _centerSensitiveZoneIds.contains(region.id)
          ? _centerFocusOccupancy(region, frame, regionValues)
          : _occupancyFromValues(regionValues);
      final level = activityLevelFromOccupancy(occupancy);
      final history = _history.putIfAbsent(region.id, () => <ZoneHistorySample>[]);
      final sample = ZoneHistorySample(level: level, occupancy: occupancy.isNaN ? 0.0 : occupancy);
      history.add(sample);
      if (history.length > 90) {
        history.removeAt(0);
      }
      final double uptime = history.isEmpty
          ? 100.0
          : history.where((sample) => sample.level != ActivityLevel.saturated).length / history.length * 100;
      return ZoneStatus(
        id: region.id,
        label: region.label,
        occupancy: occupancy.isNaN ? 0.0 : occupancy,
        level: level,
        history: List<ZoneHistorySample>.from(history),
        uptime: uptime.isNaN ? 0.0 : uptime,
      );
    }).toList();
  }

  double _centerFocusOccupancy(ZoneRegion region, HeatmapFrame frame, List<double> fallbackValues) {
    final points = frame.points;
    if (points.isEmpty) {
      return _occupancyFromValues(fallbackValues);
    }

    final double left = region.left;
    final double top = region.top;
    final double right = left + region.width;
    final double bottom = top + region.height;
    final double centerX = left + region.width / 2;
    final double centerY = top + region.height / 2;
    final double radiusX = math.max(region.width * 0.35, 0.02);
    final double radiusY = math.max(region.height * 0.35, 0.02);

    double signal = 0;
    double weightTotal = 0;

    for (final point in points) {
      if (point.x < left || point.x > right || point.y < top || point.y > bottom) {
        continue;
      }
      final double dx = (point.x - centerX).abs();
      final double dy = (point.y - centerY).abs();
      final double normX = dx / radiusX;
      final double normY = dy / radiusY;
      final double radial = math.sqrt(normX * normX + normY * normY);
      if (radial > 1) {
        continue;
      }
      final double influence = (1 - radial).clamp(0.0, 1.0);
      signal += influence * point.value;
      weightTotal += point.value;
    }

    if (weightTotal == 0) {
      return _occupancyFromValues(fallbackValues);
    }

    final double normalized = (signal / weightTotal).clamp(0.0, 1.0);
    return normalized * 100;
  }

  HeatmapFrame _frameFromPoints(List<HeatPoint> points) {
    final values = _rasterize(points, _defaultRows, _defaultCols);
    final double occupancy = _occupancyFromValues(values);
    return HeatmapFrame(
      values: values,
      rows: _defaultRows,
      cols: _defaultCols,
      updatedAt: DateTime.now(),
      occupancy: occupancy.isNaN ? 0.0 : occupancy,
      points: List<HeatPoint>.from(points),
    );
  }

  List<double> _rasterize(List<HeatPoint> points, int rows, int cols) {
    final int total = rows * cols;
    if (total <= 0) return const <double>[];
    final List<double> grid = List<double>.filled(total, 0.0);
    if (points.isEmpty) return grid;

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

  double _occupancyFromValues(List<double> values) {
    if (values.isEmpty) return 0.0;
    final active = values.where((value) => value >= _activeCellThreshold).length;
    if (active == 0) return 0.0;
    return active / values.length * 100;
  }

  List<ZoneStatus> get _placeholderZones => _regions
      .map(
        (region) => ZoneStatus(
          id: region.id,
          label: region.label,
          occupancy: 0.0,
          level: ActivityLevel.idle,
          history: const <ZoneHistorySample>[],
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
    required this.points,
  });

  factory HeatmapFrame.empty() => const HeatmapFrame(
        values: <double>[],
        rows: 0,
        cols: 0,
        updatedAt: null,
        occupancy: 0,
        points: <HeatPoint>[],
      );

  factory HeatmapFrame.fromData(Map<String, dynamic> data) {
    final rows = (data['rows'] ?? 24) as int;
    final cols = (data['cols'] ?? 32) as int;
    final raw = (data['norm'] ?? data['data'] ?? []) as List<dynamic>;
    final rawPoints = data['points'];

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

    final List<HeatPoint> points;
    if (rawPoints is List) {
      points = rawPoints
          .whereType<Map<String, dynamic>>()
          .map(HeatPoint.fromMap)
          .toList(growable: false);
    } else {
      points = const <HeatPoint>[];
    }

    return HeatmapFrame(
      values: normalized,
      rows: rows,
      cols: cols,
      updatedAt: updated,
      occupancy: occupancy.isNaN ? 0.0 : occupancy,
      points: points,
    );
  }

  final List<double> values;
  final int rows;
  final int cols;
  final DateTime? updatedAt;
  final double occupancy;
  final List<HeatPoint> points;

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
  final List<ZoneHistorySample> history;
  final double uptime;
}

class ZoneHistorySample {
  const ZoneHistorySample({
    required this.level,
    required this.occupancy,
  });

  final ActivityLevel level;
  final double occupancy;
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
