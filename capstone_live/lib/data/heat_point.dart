class HeatPoint {
  const HeatPoint({required this.x, required this.y, required this.value});

  factory HeatPoint.fromMap(Map<String, dynamic> map) {
    double readField(List<String> keys) {
      for (final key in keys) {
        final raw = map[key];
        if (raw is num) return raw.toDouble();
        if (raw is String) {
          final parsed = double.tryParse(raw);
          if (parsed != null) return parsed;
        }
      }
      return 0.0;
    }

    final double x = readField(['x']).clamp(0.0, 1.0).toDouble();
    final double y = readField(['y']).clamp(0.0, 1.0).toDouble();
    final double value = readField(['value', 'heat', 'level']).clamp(0.0, 1.0).toDouble();

    return HeatPoint(x: x, y: y, value: value);
  }

  final double x;
  final double y;
  final double value;
}
