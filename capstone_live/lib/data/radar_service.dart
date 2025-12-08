import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'heat_point.dart';

class RadarPointService {
  RadarPointService._() {
    _controller = StreamController<List<HeatPoint>>.broadcast(
      onListen: _emitCached,
    );
    stream = _controller.stream;
    _subscribe();
  }

  static final RadarPointService instance = RadarPointService._();

  late final Stream<List<HeatPoint>> stream;

  late final StreamController<List<HeatPoint>> _controller;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  Timer? _loopTimer;
  List<HeatPoint> _latestPoints = const <HeatPoint>[];
  static const Duration _loopInterval = Duration(milliseconds: 900);
  static const Duration _staleAfter = Duration(seconds: 3);
  static const int _historyLimit = 240;

  final List<_RadarFrame> _history = <_RadarFrame>[];
  DateTime? _lastRealtimeUpdate;
  int _loopIndex = 0;

  void _subscribe() {
    _subscription ??= FirebaseFirestore.instance
        .collection('radar')
        .snapshots(includeMetadataChanges: true)
        .listen(_handleSnapshot, onError: (_) {});

    _loopTimer ??= Timer.periodic(_loopInterval, (_) => _tickLoop());
  }

  void _handleSnapshot(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final docs = snapshot.docs;
    if (docs.isEmpty) {
      _emitCurrentOrEmpty();
      return;
    }

    final bool hasPi = docs.any(_isPiDoc);
    final Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> filtered =
        hasPi ? docs.where(_isPiDoc) : docs;

    final points = filtered
        .map((doc) => HeatPoint.fromMap(doc.data()))
        .where((point) => point.x >= 0 && point.y >= 0)
        .toList(growable: false);

    final now = DateTime.now();
    debugPrint(
        '[Radar] snapshot docs=${docs.length} filtered=${filtered.length} points=${points.length} cache=${snapshot.metadata.isFromCache}');
    if (points.isEmpty) {
      _emitCurrentOrEmpty();
      return;
    }

    _lastRealtimeUpdate = now;
    _latestPoints = points;
    _recordFrame(points, now);
    if (_history.isNotEmpty) {
      _loopIndex = _history.length - 1;
    }
    _controller.add(List<HeatPoint>.from(points));
  }

  void _emitCached() {
    if (_latestPoints.isNotEmpty) {
      _controller.add(List<HeatPoint>.from(_latestPoints));
      return;
    }
    if (_history.isNotEmpty) {
      final frame = _history[_loopIndex.clamp(0, _history.length - 1)];
      _controller.add(List<HeatPoint>.from(frame.points));
      return;
    }
    _controller.add(const <HeatPoint>[]);
  }

  bool _isPiDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final source = doc.data()['source'];
    if (source is String && source.toLowerCase() == 'pi') {
      return true;
    }
    return doc.id.startsWith('pi_');
  }

  void _emitCurrentOrEmpty() {
    if (_latestPoints.isNotEmpty) {
      _controller.add(List<HeatPoint>.from(_latestPoints));
    } else {
      _controller.add(const <HeatPoint>[]);
    }
  }

  void _recordFrame(List<HeatPoint> points, DateTime timestamp) {
    final frame = _RadarFrame(
      timestamp: timestamp.millisecondsSinceEpoch.toDouble(),
      points: List<HeatPoint>.from(points),
    );
    _history.add(frame);
    if (_history.length > _historyLimit) {
      final int overflow = _history.length - _historyLimit;
      _history.removeRange(0, overflow);
      if (_history.isEmpty) {
        _loopIndex = 0;
      } else {
        _loopIndex -= overflow;
        if (_loopIndex < 0) {
          _loopIndex = 0;
        } else if (_loopIndex >= _history.length) {
          _loopIndex = _history.length - 1;
        }
      }
    }
  }

  void _tickLoop() {
    if (_history.isEmpty && _latestPoints.isEmpty) {
      return;
    }

    final DateTime now = DateTime.now();
    final bool stale =
        _lastRealtimeUpdate == null || now.difference(_lastRealtimeUpdate!) >= _staleAfter;
    if (!stale) {
      return;
    }

    if (_history.isEmpty) {
      if (_latestPoints.isNotEmpty) {
        _controller.add(List<HeatPoint>.from(_latestPoints));
      }
      return;
    }

    if (_history.length == 1) {
      _controller.add(List<HeatPoint>.from(_history.first.points));
      return;
    }

    _loopIndex = (_loopIndex + 1) % _history.length;
    final frame = _history[_loopIndex];
    _latestPoints = frame.points;
    _controller.add(List<HeatPoint>.from(frame.points));
  }
}

class _RadarFrame {
  const _RadarFrame({required this.timestamp, required this.points});
  final double timestamp;
  final List<HeatPoint> points;
}
