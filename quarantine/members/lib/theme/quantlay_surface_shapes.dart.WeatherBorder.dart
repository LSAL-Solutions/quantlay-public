// Cut from lib/theme/quantlay_surface_shapes.dart on 2026-09-24 (stale-code quarantine).
// Symbols: WeatherBorder.
// Why stale: Only _WeatherShapeState in ConditionsPanel (quarantined) used it.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/theme/quantlay_surface_shapes.dart lines 151-371 (WeatherBorder) ----
/// The weather's own outline: a rounded square that grows the lobes its
/// condition suggests — a sun's points, a flake's arms, a cloud's billows —
/// and settles back to the square as [depth] reaches zero.
///
/// The lobes are measured in logical pixels rather than as a fraction of each
/// side, so a bump is the same depth all the way round and a flake still
/// reads as a flake on a card that is wider than it is tall. Like the rest of
/// this family it is decoration: the condition is named in the reading, and
/// the shape never stands in for it.
@immutable
class WeatherBorder extends OutlinedBorder {
  const WeatherBorder({
    super.side,
    this.lobes = 4,
    this.depth = 0,
    this.amplitude = 8,
    this.crown = false,
    this.phase = _reading,
  });

  /// The top-left corner, where a reading begins.
  static const _reading = math.pi * 5 / 4;

  /// How many bumps travel the contour.
  final int lobes;

  /// 0 holds the plain rounded square; 1 grows the condition's full lobes.
  final double depth;

  /// Lobe depth in logical pixels at full [depth].
  final double amplitude;

  /// Gather the bumps on the upper half, the way a cloud billows.
  final bool crown;

  /// The direction the reading occupies, in radians. The lobes fade to
  /// nothing there and grow to full depth opposite it, so the words on a
  /// weather card are never bitten by the weather's own outline.
  final double phase;

  static const _segments = 48;

  /// A high superellipse exponent keeps the resting form close to a rounded
  /// rectangle, so the corners never cut into a reading laid over it. The
  /// character comes from the lobes, not from the corners.
  static const _exponent = 12.0;

  /// 0 to 1: a lobe only ever pushes outward from the resting radius, never
  /// inward past it. That bounds the intrusion at [amplitude] everywhere, so
  /// a card's own padding is enough to keep a reading clear of the outline.
  double _wave(double t) {
    final ring = (1 + math.cos(lobes * (t - phase))) / 2;
    // Full depth opposite the reading, nothing at it.
    return _guard(t) * (crown ? math.max(0, -math.sin(t)) * ring : ring);
  }

  double _guard(double t) => (1 - math.cos(t - phase)) / 2;

  Offset _point(Rect rect, double t) {
    final cos = math.cos(t), sin = math.sin(t);
    // A superellipse: the rounded square this shape rests at.
    final base =
        1 /
        math.pow(
          math.pow(cos.abs(), _exponent) + math.pow(sin.abs(), _exponent),
          1 / _exponent,
        );
    // The lobes grow with the card, so a condition reads the same on a wide
    // desktop card as on a phone's: at 320 across they are [amplitude] deep,
    // and up to twice that on the largest cards.
    final scale = (rect.shortestSide / 320).clamp(1.0, 2.0);
    final reach = amplitude * depth * scale;
    // Make room for a lobe only where one grows. A uniform inset would pull
    // the whole outline in by the lobe depth, including the corner the
    // reading sits in, which is how text ends up clipped by a shape that
    // never touches it.
    final room = reach * _guard(t);
    final bump = reach * _wave(t);
    return rect.center.translate(
      (rect.width / 2 - room) * base * cos + bump * cos,
      (rect.height / 2 - room) * base * sin + bump * sin,
    );
  }

  Path _path(Rect rect) {
    final path = Path();
    if (rect.isEmpty) return path;
    const step = 2 * math.pi / _segments;
    // Cubic Hermite segments with central-difference tangents: a smooth
    // contour from few curves, crisp at any device pixel ratio.
    Offset tangent(double t) =>
        (_point(rect, t + step / 64) - _point(rect, t - step / 64)) /
        (step / 32);
    path.moveTo(_point(rect, 0).dx, _point(rect, 0).dy);
    for (var i = 0; i < _segments; i++) {
      final t0 = i * step, t1 = t0 + step;
      final p0 = _point(rect, t0), p1 = _point(rect, t1);
      final m0 = tangent(t0) * step, m1 = tangent(t1) * step;
      final c0 = p0 + m0 / 3, c1 = p1 - m1 / 3;
      path.cubicTo(c0.dx, c0.dy, c1.dx, c1.dy, p1.dx, p1.dy);
    }
    return path..close();
  }

  /// The outline this product reads for a weather condition code, as the
  /// weather surface publishes them.
  static WeatherBorder forCondition(String code, {double depth = 1}) =>
      switch (code) {
        // A sun: many shallow points.
        'clear' => WeatherBorder(lobes: 12, amplitude: 9, depth: depth),
        'partly-cloudy' => WeatherBorder(
          lobes: 8,
          amplitude: 10,
          depth: depth,
          crown: true,
        ),
        // Cloud and fog: a few soft billows gathered on top.
        'cloudy' || 'overcast' || 'fog' => WeatherBorder(
          lobes: 4,
          amplitude: 11,
          depth: depth,
          crown: true,
        ),
        'drizzle' || 'rain' || 'heavy-rain' || 'thunderstorm' => WeatherBorder(
          lobes: 3,
          amplitude: 13,
          depth: depth,
          crown: true,
        ),
        // A flake: six arms, the deepest of the set.
        'snow' ||
        'sleet' ||
        'hail' => WeatherBorder(lobes: 6, amplitude: 14, depth: depth),
        // Anything unnamed keeps the resting square rather than guessing.
        _ => WeatherBorder(lobes: 4, amplitude: 8, depth: 0),
      };

  /// The room the lobes consume at the edges, for anything that has to sit
  /// clear of them.
  EdgeInsets get inset => EdgeInsets.all(amplitude * depth);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.strokeInset));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.strokeInset)), side.toPaint());
  }

  @override
  WeatherBorder copyWith({
    BorderSide? side,
    int? lobes,
    double? depth,
    double? amplitude,
    bool? crown,
    double? phase,
  }) => WeatherBorder(
    side: side ?? this.side,
    lobes: lobes ?? this.lobes,
    depth: depth ?? this.depth,
    amplitude: amplitude ?? this.amplitude,
    crown: crown ?? this.crown,
    phase: phase ?? this.phase,
  );

  @override
  WeatherBorder scale(double t) => WeatherBorder(
    side: side.scale(t),
    lobes: lobes,
    depth: depth,
    amplitude: amplitude * t,
    crown: crown,
    phase: phase,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is WeatherBorder
      ? WeatherBorder(
          side: BorderSide.lerp(a.side, side, t),
          lobes: t < .5 ? a.lobes : lobes,
          depth: lerpDouble(a.depth, depth, t)!,
          amplitude: lerpDouble(a.amplitude, amplitude, t)!,
          crown: t < .5 ? a.crown : crown,
          phase: lerpDouble(a.phase, phase, t)!,
        )
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is WeatherBorder
      ? WeatherBorder(
          side: BorderSide.lerp(side, b.side, t),
          lobes: t < .5 ? lobes : b.lobes,
          depth: lerpDouble(depth, b.depth, t)!,
          amplitude: lerpDouble(amplitude, b.amplitude, t)!,
          crown: t < .5 ? crown : b.crown,
          phase: lerpDouble(phase, b.phase, t)!,
        )
      : super.lerpTo(b, t);

  @override
  bool operator ==(Object other) =>
      other is WeatherBorder &&
      other.side == side &&
      other.lobes == lobes &&
      other.depth == depth &&
      other.amplitude == amplitude &&
      other.crown == crown &&
      other.phase == phase;

  @override
  int get hashCode => Object.hash(side, lobes, depth, amplitude, crown, phase);
}
