import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../platform/main_thread_decode.dart';

Offset _point(dynamic value) {
  final values = value as List<dynamic>;
  if (values.length != 2 || values.any((v) => v is! num || !v.isFinite)) {
    throw const FormatException('Invalid projected model coordinate');
  }
  return Offset((values[0] as num).toDouble(), (values[1] as num).toDouble());
}

double _number(dynamic value) {
  if (value is! num || !value.isFinite) {
    throw const FormatException('Invalid model measurement');
  }
  return value.toDouble();
}

class MotionSegment {
  MotionSegment.fromJson(Map<String, dynamic> json)
    : event = json['event'] as int,
      startSeconds = _number(json['startSeconds']),
      endSeconds = _number(json['endSeconds']),
      start = _point(json['start']),
      end = _point(json['end']),
      velocity = _point(json['velocity']),
      acceleration = _point(json['acceleration']),
      speed = _number(json['speed']),
      accelerationNorm = _number(json['accelerationNorm']),
      kineticEnergy = _number(json['kineticEnergy']),
      dampingPower = _number(json['dampingPower']),
      forceNorms = Map.unmodifiable(
        (json['forceNorms'] as Map<String, dynamic>).map(
          (key, value) => MapEntry(key, _number(value)),
        ),
      ) {
    if (endSeconds <= startSeconds || dampingPower > 0) {
      throw const FormatException('Invalid native mechanical interval');
    }
  }
  final int event;
  final double startSeconds, endSeconds;
  final Offset start, end, velocity, acceleration;
  final double speed, accelerationNorm, kineticEnergy, dampingPower;
  final Map<String, double> forceNorms;
}

class MotionPath {
  MotionPath.fromJson(Map<String, dynamic> json)
    : ordinal = json['ordinal'] as int,
      durationSeconds = _number(json['durationSeconds']),
      stopReason = json['stopReason'] as String,
      segments = List.unmodifiable(
        (json['segments'] as List).map(
          (value) => MotionSegment.fromJson(value as Map<String, dynamic>),
        ),
      ) {
    if (segments.isEmpty ||
        segments.first.startSeconds != 0 ||
        segments.last.endSeconds != durationSeconds) {
      throw const FormatException('Incomplete retained motion');
    }
    for (var i = 1; i < segments.length; i++) {
      if (segments[i].startSeconds != segments[i - 1].endSeconds ||
          segments[i].start != segments[i - 1].end) {
        throw const FormatException('Boundary crossed inside retained motion');
      }
    }
    final points = [segments.first.start, ...segments.map((s) => s.end)];
    bounds = Rect.fromLTRB(
      points.map((p) => p.dx).reduce(math.min),
      points.map((p) => p.dy).reduce(math.min),
      points.map((p) => p.dx).reduce(math.max),
      points.map((p) => p.dy).reduce(math.max),
    );
  }
  final int ordinal;
  final double durationSeconds;
  final String stopReason;
  final List<MotionSegment> segments;
  late final Rect bounds;

  MotionSegment at(double seconds) => segments.firstWhere(
    (s) => seconds < s.endSeconds,
    orElse: () => segments.last,
  );

  Offset positionAt(double seconds) {
    final segment = at(seconds);
    final t =
        ((seconds - segment.startSeconds) /
                (segment.endSeconds - segment.startSeconds))
            .clamp(0.0, 1.0);
    // Display interpolation between saved endpoints, not a new simulation.
    return Offset.lerp(segment.start, segment.end, t)!;
  }
}

class MastheadScene {
  MastheadScene.fromJson(Map<String, dynamic> json)
    : source = Map.unmodifiable(json['source'] as Map<String, dynamic>),
      principalAxes = List.unmodifiable(
        (json['geometry']['principalAxes'] as List).map(_point),
      ),
      outline = List.unmodifiable(
        (json['geometry']['outline'] as List).map(_point),
      ),
      spectra = Map.unmodifiable(
        (json['spectra'] as Map<String, dynamic>).map(
          (key, value) => MapEntry(
            key,
            List<double>.unmodifiable((value as List).map(_number)),
          ),
        ),
      ),
      paths = List.unmodifiable(
        (json['paths'] as List).map(
          (value) => MotionPath.fromJson(value as Map<String, dynamic>),
        ),
      ) {
    if (json['schema'] != 1 ||
        principalAxes.length != 8 ||
        outline.length < 3 ||
        paths.isEmpty) {
      throw const FormatException('Unsupported masthead model data');
    }
  }
  final Map<String, dynamic> source;
  final List<Offset> principalAxes, outline;
  final Map<String, List<double>> spectra;
  final List<MotionPath> paths;
  static Future<MastheadScene>? _loaded;
  static MastheadScene? cached;
  static Future<MastheadScene> load() => _loaded ??= rootBundle
      .loadString('assets/model/masthead.json')
      .then(
        (value) => cached = MastheadScene.fromJson(
          decodeJson(value) as Map<String, dynamic>,
        ),
      );
}

class MastheadPlayback extends ChangeNotifier {
  MastheadPlayback({MastheadScene? initialScene}) {
    if (initialScene != null) {
      scene = initialScene;
    } else {
      MastheadScene.load().then(
        (value) {
          if (_disposed) return;
          scene = value;
          _publish();
        },
        onError: (Object error) {
          if (_disposed) return;
          loadError = true;
          _publish();
        },
      );
    }
  }
  static const nativeSecondsPerDisplaySecond = 6.0;
  static const leadSeconds = .8;
  static const tailSeconds = 1.2;
  final controls = ValueNotifier<int>(0);
  MastheadScene? scene;
  bool loadError = false, paused = false, _disposed = false;
  int pathIndex = 0;
  double _elapsed = leadSeconds, _sinceReadout = 0, speed = 1;
  MotionPath? get path => scene?.paths[pathIndex];
  double get nativeSeconds => path == null
      ? 0
      : ((_elapsed - leadSeconds) * nativeSecondsPerDisplaySecond)
            .clamp(0, path!.durationSeconds)
            .toDouble();
  double get progress =>
      path == null ? 0 : nativeSeconds / path!.durationSeconds;
  Offset get position => path?.positionAt(nativeSeconds) ?? Offset.zero;
  MotionSegment? get segment => path?.at(nativeSeconds);
  double get opacity {
    if (path == null) return 0;
    final end =
        leadSeconds +
        path!.durationSeconds / nativeSecondsPerDisplaySecond +
        tailSeconds;
    return math.min(
      (_elapsed / .55).clamp(0.0, 1.0),
      ((end - _elapsed) / .55).clamp(0.0, 1.0),
    );
  }

  void advance(double displaySeconds) {
    if (scene == null || paused || displaySeconds <= 0) return;
    _elapsed += displaySeconds * speed;
    var boundary = false;
    while (true) {
      final end =
          leadSeconds +
          path!.durationSeconds / nativeSecondsPerDisplaySecond +
          tailSeconds;
      if (_elapsed < end) break;
      _elapsed -= end;
      pathIndex = (pathIndex + 1) % scene!.paths.length;
      boundary = true;
    }
    notifyListeners();
    _sinceReadout += displaySeconds;
    if (boundary || _sinceReadout >= .12) {
      _sinceReadout = 0;
      controls.value++;
    }
  }

  void toggle() {
    paused = !paused;
    _publish();
  }

  void select(int index) {
    if (scene == null || index < 0 || index >= scene!.paths.length) return;
    pathIndex = index;
    _elapsed = leadSeconds;
    _publish();
  }

  void seek(double fraction) {
    if (path == null) return;
    paused = true;
    _elapsed =
        leadSeconds +
        fraction.clamp(0.0, 1.0) *
            path!.durationSeconds /
            nativeSecondsPerDisplaySecond;
    _publish();
  }

  void setSpeed(double value) {
    if (![.5, 1.0, 2.0].contains(value)) return;
    speed = value;
    _publish();
  }

  void restart() {
    _elapsed = leadSeconds;
    _publish();
  }

  void _publish() {
    notifyListeners();
    controls.value++;
  }

  @override
  void dispose() {
    _disposed = true;
    controls.dispose();
    super.dispose();
  }
}
