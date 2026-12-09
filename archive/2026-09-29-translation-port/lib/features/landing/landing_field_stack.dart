import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme.dart';

/// The landing hero's one timeline, in seconds, after the owner's reference
/// animation (`docs/treatments/gemini_generated_video_*.mp4`), paced for a
/// page. A beat of faint dots. The bottom field slides in from the right
/// with the kickoff coin on it, and the path grows from the coin, which
/// sparks, under a lit head. The middle and top slots arrive as frosted
/// glass while the path climbs through them, and tendrils (the ways the game
/// did not go) sprout off it. Solid fields slide into the empty slots and
/// over the middle glass; the goalposts pop up. The middle field marks its
/// down and distance. A glint runs the path from kickoff to the top, the top
/// field warms, and its star flares, then settles. The words rise as it
/// warms.
abstract final class LandingIntro {
  static const dots = .35;

  /// How long a field takes to slide in from beyond the right of the screen.
  static const slide = .6;

  /// When each field's solid face starts to slide in, bottom to top. The top
  /// field has none: it stays glass until it warms.
  static const solid = <double?>[.12, 2.6, 2.45, 1.7, null];

  /// When the middle and top slots arrive as glass.
  static const glass = <double?>[null, null, .6, null, 1.1];

  /// The middle field, where the down and distance is marked.
  static const turn = 2;

  /// The path grows from the coin between these times; the coin sparks.
  static const grow = .4, grown = 1.66, spark = .7;

  /// The goalposts pop up on every field there.
  static const posts = 2.22;

  /// The middle field marks its down and distance, once its solid face has
  /// landed.
  static const chains = 2.95;

  /// The glint's run from kickoff to the top, the top field warming as it
  /// arrives, and the star's flare.
  static const glint = 3.1, glintLength = 1.1;
  static const warm = 4.15, warmLength = .45;
  static const star = 4.5, flareLength = .7;

  static const words = 4.3, action = words + .2, starters = words + .4;
  static const rise = .6;
  static const seconds = 6.0;

  /// How far a stage that starts at [start] and lasts [length] has run at
  /// [t] seconds, eased out.
  static double stage(double t, double start, double length) =>
      Curves.easeOutCubic.transform(((t - start) / length).clamp(0.0, 1.0));

  /// How much of the path has grown at [t]: steady, easing in and out.
  static double growth(double t) {
    final x = ((t - grow) / (grown - grow)).clamp(0.0, 1.0);
    return (1 - math.cos(math.pi * x)) / 2;
  }

  /// When the growing path reaches [share] of its length.
  static double reaches(double share) =>
      grow +
      (grown - grow) * math.acos(1 - 2 * share.clamp(0.0, 1.0)) / math.pi;
}

/// The game state at the turning point, marked on the middle field the way
/// a broadcast marks it: the down box's card, and the time and score under
/// it; the lines of scrimmage and to gain across the field.
const landingDown = '3RD & 7';
const landingClock = 'Q2 2:14 · DOWN 7';
const landingTurningPoint =
    'third and 7 at the 35, down 7 with 2:14 left in the half';

/// The chains on the middle field. The offense drives left: the ball on the
/// opponent's 35 (35 yards from the left goal line), the line to gain on
/// their 28, the series begun on their 38. The crew stands just off the near
/// sideline.
abstract final class _Chains {
  static const scrimmage = 35.0, gain = 28.0, series = 38.0;
  static const sideline = .045;
}

/// Five simulated fields stacked in depth, one copper path threading them
/// from kickoff to final. [turn] (0 to 1) is the page turn: the bottom field
/// swings down toward the reader as the page scrolls on, its stretch of the
/// path with it.
class LandingFieldStack extends StatefulWidget {
  const LandingFieldStack({super.key, required this.clock, required this.turn});

  /// The intro's progress, 0 to 1 over [LandingIntro.seconds].
  final Animation<double> clock;
  final Animation<double> turn;

  @override
  State<LandingFieldStack> createState() => _LandingFieldStackState();
}

class _LandingFieldStackState extends State<LandingFieldStack> {
  final art = _FieldArt();

  @override
  void dispose() {
    art.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = QuantlayLandingTokens.of(context);
    final type = context.qlType;
    final numbers = type.data.fontFamily;
    final label = type.compactMeta;
    return Semantics(
      image: true,
      label:
          'Five simulated fields stacked in depth, threaded by one path from '
          'kickoff to final, with the ways the game did not go branching off '
          'it. At the middle field, $landingTurningPoint: the line of '
          'scrimmage and the line to gain across it, the chains on the '
          'sideline.',
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          if (size.isEmpty || !size.isFinite) return const SizedBox.shrink();
          art.ensure(size, tokens, numbers, label);
          art.reach = MediaQuery.sizeOf(context).width;
          final hinge = art.geometry!.fields.first.nearY / size.height;
          // Fields slide in from beyond the stack's right edge, so nothing
          // here clips.
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // As the page scrolls on toward the history, the stack lifts
              // and fades away while its bottom field turns. The fades are
              // veils: the stage behind the stack is one matte colour, so
              // the stack fading over it is the same as that colour drawn
              // over the stack, and a veil is one rectangle where a fade
              // would be an offscreen copy of the screen on every frame.
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: widget.turn,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(0, -widget.turn.value * 24),
                    child: child,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _StagePainter(widget.clock, tokens, art),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _BackPainter(widget.clock, tokens, art),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // The stack's veil reaches past the right edge, where fields
              // slide in from during the intro: the stage there is the same.
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                right: -art.reach,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _Veil(
                      widget.turn,
                      tokens,
                      const Interval(.1, .8, curve: Curves.easeIn),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: widget.turn,
                  builder: (context, child) => Transform(
                    alignment: Alignment(0, hinge * 2 - 1),
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0014)
                      ..rotateX(widget.turn.value * math.pi * .62),
                    child: child,
                  ),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _PagePainter(widget.clock, tokens, art),
                    ),
                  ),
                ),
              ),
              // The turning field swings below its hinge before it is gone,
              // so its veil reaches under the box; the words there are
              // painted after it.
              Positioned(
                left: 0,
                top: 0,
                right: -art.reach,
                bottom: -size.height * .45,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _Veil(
                      widget.turn,
                      tokens,
                      const Interval(.55, .98, curve: Curves.easeIn),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The hero stage's colour over the stack, as far along [fade] as the page
/// has turned: what the stage painter draws behind the hero, at the alpha
/// the stack has given up. Over a matte stage this equals the stack
/// fading, with no offscreen layer.
class _Veil extends CustomPainter {
  _Veil(this.turn, this.tokens, this.fade) : super(repaint: turn);
  final Animation<double> turn;
  final QuantlayLandingTokens tokens;
  final Interval fade;

  @override
  void paint(Canvas canvas, Size size) {
    final q = turn.value.clamp(0.0, 1.0);
    final alpha = fade.transform(q);
    if (alpha <= 0) return;
    final base = Color.lerp(tokens.stage, tokens.stageWarm, q * .8)!;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = base.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(_Veil old) =>
      old.turn != turn || !identical(old.tokens, tokens) || old.fade != fade;
}

/// One field's place on screen: a slab in perspective, its near edge wider
/// than its far one, points on it named by `u` along its length (0 left, 1
/// right) and `v` across it (0 near, 1 far).
class _Field {
  const _Field(this.nearY, this.depth, this.cx, this.halfNear, this.halfFar);
  final double nearY, depth, cx, halfNear, halfFar;
  static const _foreshorten = .3;

  /// The near part of a field takes more of its height than the far part.
  static double _g(double v) => (1 + _foreshorten) * v / (1 + _foreshorten * v);

  Offset at(double u, double v) {
    final k = _g(v);
    final half = ui.lerpDouble(halfNear, halfFar, k)!;
    return Offset(cx - half + 2 * half * u, nearY - depth * k);
  }

  /// The field's width at [v] against its near edge.
  double scaleAt(double v) => ui.lerpDouble(1, halfFar / halfNear, _g(v))!;

  /// Where a yard line sits along the field (0 the left goal line, 100 the
  /// right one), and a share of the way across the playing surface, as the
  /// field's picture draws them.
  static double yard(double y) => .03 + .94 * (10 + y) / 120;
  static double across(double v) => .09 + .82 * v;
  double get width => 2 * halfNear;
  Offset get centre => at(.5, .5);
  Path get slab => Path()
    ..moveTo(at(0, 0).dx, at(0, 0).dy)
    ..lineTo(at(1, 0).dx, at(1, 0).dy)
    ..lineTo(at(1, 1).dx, at(1, 1).dy)
    ..lineTo(at(0, 1).dx, at(0, 1).dy)
    ..close();
  Rect get bounds => Rect.fromLTRB(
    cx - halfNear,
    nearY - depth - width * .1,
    cx + halfNear,
    nearY + width * .05,
  );
}

/// The stack's settled geometry for one size: the fields, the path through
/// a node on each, and the tendrils off it.
class _Geometry {
  _Geometry(Size s) {
    final w = s.width, h = s.height;
    scale = (w / 390).clamp(.8, 1.9);
    final halfNear0 = math.min(w * .47, h * .52);
    final depth0 = halfNear0 * 2 * .15;
    final post = halfNear0 * 2 * .075;
    final bottom = h - h * .06;
    final top = h * .04 + post;
    final depth4 = halfNear0 * (1 - .035 * 4) * 2 * .09;
    final gap = (bottom - depth4 - top) / 4;
    fields = [
      for (var i = 0; i < 5; i++)
        () {
          final half = halfNear0 * (1 - .035 * i);
          return _Field(
            bottom - gap * i,
            ui.lerpDouble(depth0, depth4, i / 4)!,
            w / 2 + w * .012 * (i - 2),
            half,
            half * .88,
          );
        }(),
    ];
    Offset on(int i, double u, double v) => fields[i].at(u, v);
    // Kickoff by the left ten; the path climbs through a node on each field
    // (the middle one the ball, on the line of scrimmage) to the final's
    // star on the top field's far side.
    nodes = [
      on(0, .22, .34),
      on(1, .47, .52),
      on(2, _Field.yard(_Chains.scrimmage), .50),
      on(3, .57, .52),
      on(4, .74, .78),
    ];
    Path curve(Offset a, Offset b) {
      final mid = (a.dy + b.dy) / 2;
      return Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx, mid, b.dx, mid, b.dx, b.dy);
    }

    segments = [
      for (var k = 0; k < nodes.length - 1; k++)
        curve(nodes[k], nodes[k + 1]).computeMetrics().first,
    ];
    offsets = [0];
    for (var k = 1; k < segments.length; k++) {
      offsets.add(offsets[k - 1] + segments[k - 1].length);
    }
    total = offsets.last + segments.last.length;
    // A tendril off each node between: the way the game did not go there,
    // rising right from the node and stopping short of the next field.
    tendrils = [
      for (var k = 1; k < nodes.length - 1; k++)
        () {
          final a = nodes[k];
          final rise = (a.dy - nodes[k + 1].dy) * (k == 2 ? .5 : .42);
          final run = fields[k].width * (k == 2 ? .27 : .22);
          final end = a + Offset(run, -rise);
          return (Path()
                ..moveTo(a.dx, a.dy)
                ..cubicTo(
                  a.dx + run * .3,
                  a.dy - rise * .8,
                  a.dx + run * .6,
                  end.dy,
                  end.dx,
                  end.dy,
                ))
              .computeMetrics()
              .first;
        }(),
    ];
    // Seventy faint dots: most cool and scattered, a warm few gathered at
    // the star before the path arrives. Fixed, so a reload draws the same.
    final random = math.Random(20260927);
    double gauss() {
      final u = math.max(1e-9, random.nextDouble()), v = random.nextDouble();
      return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
    }

    final star = nodes.last;
    dots = [
      for (var i = 0; i < 58; i++)
        (
          Offset(random.nextDouble() * w, random.nextDouble() * h),
          .6 + random.nextDouble() * .7,
          .45 + random.nextDouble() * .55,
          false,
        ),
      for (var i = 0; i < 12; i++)
        (
          Offset(
            (star.dx + gauss() * w * .07).clamp(0.0, w),
            (star.dy + gauss() * h * .05).clamp(0.0, h),
          ),
          .8 + random.nextDouble() * .8,
          .5 + random.nextDouble() * .5,
          true,
        ),
    ];
  }

  late final double scale;
  late final List<_Field> fields;

  /// The path's nodes, kickoff to final; its stretches between them, where
  /// each starts along the whole, and its whole length.
  late final List<Offset> nodes;
  late final List<ui.PathMetric> segments;
  late final List<double> offsets;
  late final double total;

  /// The tendrils off the middle three nodes.
  late final List<ui.PathMetric> tendrils;

  /// Each dot: where, its radius, its share of the ink's alpha, warm.
  late final List<(Offset, double, double, bool)> dots;

  /// How far left and right the path and its tendrils run between two
  /// heights on screen.
  (double, double) extent(double top, double bottom) {
    var least = double.infinity, most = double.negativeInfinity;
    for (final metric in [...segments, ...tendrils]) {
      for (var d = 0.0; d <= metric.length; d += 1.5) {
        final p = metric.getTangentForOffset(d)?.position;
        if (p != null && p.dy >= top && p.dy <= bottom) {
          least = math.min(least, p.dx);
          most = math.max(most, p.dx);
        }
      }
    }
    return (least, most);
  }
}

/// The stack's geometry and the pictures of its still fields (each solid
/// face, the glass of the middle and top slots, the top field's final ink)
/// and the down box's card, kept for one size, palette and type.
class _FieldArt {
  Size? size;
  QuantlayLandingTokens? tokens;
  String? family;
  TextStyle? label;
  _Geometry? geometry;

  /// How far a plane slides in from: far enough to start beyond the right
  /// of the screen, wherever the stack sits on it.
  double reach = 0;
  List<ui.Picture> pictures = const [];
  List<ui.Picture?> glass = const [];
  ui.Picture? finalPicture;

  /// The down box's card, and where it stands: its pole from the near
  /// sideline at the line of scrimmage, the card beside the pole's top on the
  /// side the path leaves open.
  ui.Picture? card;
  Rect cardRect = Rect.zero;
  Offset poleBase = Offset.zero;
  double poleHeight = 0;

  void dispose() {
    for (final p in pictures) {
      p.dispose();
    }
    for (final p in glass) {
      p?.dispose();
    }
    finalPicture?.dispose();
    card?.dispose();
    pictures = const [];
    glass = const [];
    finalPicture = null;
    card = null;
  }

  void ensure(
    Size s,
    QuantlayLandingTokens t,
    String? numberFamily,
    TextStyle cardType,
  ) {
    if (s == size &&
        identical(t, tokens) &&
        numberFamily == family &&
        cardType == label) {
      return;
    }
    dispose();
    size = s;
    tokens = t;
    family = numberFamily;
    label = cardType;
    final g = geometry = _Geometry(s);
    final numbers = _NumberInks(t, numberFamily);
    pictures = [
      for (var i = 0; i < 5; i++)
        _record(s, g.fields[i], t.fields[i], t, numbers),
    ];
    glass = [
      for (var i = 0; i < 5; i++)
        LandingIntro.glass[i] == null
            ? null
            : _record(s, g.fields[i], t.glass, t, numbers, glass: true),
    ];
    finalPicture = _record(s, g.fields[4], t.finalField, t, numbers);
    numbers.dispose();
    _placeCard(s, g, t, cardType);
  }

  /// The card: the down and distance, and the time and score beneath, set
  /// condensed the way a broadcast sets them, in the sign's ink. It stands
  /// on the down box's pole, clear of the path.
  void _placeCard(
    Size s,
    _Geometry g,
    QuantlayLandingTokens t,
    TextStyle base,
  ) {
    final f = g.fields[LandingIntro.turn];
    final k = g.scale.clamp(.9, 1.35);
    final em = base.fontSize ?? 11;
    final down = TextPainter(
      text: TextSpan(
        text: landingDown,
        style: base.copyWith(
          fontSize: em * 1.4 * k,
          fontWeight: FontWeight.w800,
          fontVariations: const [
            FontVariation('wght', 800),
            FontVariation('wdth', 80),
          ],
          letterSpacing: .6 * k,
          height: 1.05,
          color: t.signInk,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final clock = TextPainter(
      text: TextSpan(
        text: landingClock,
        style: base.copyWith(
          fontSize: em * .84 * k,
          fontWeight: FontWeight.w600,
          fontVariations: const [
            FontVariation('wght', 600),
            FontVariation('wdth', 75),
          ],
          letterSpacing: .4 * k,
          height: 1.1,
          color: t.signInk.withValues(alpha: .72),
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final pad = Offset(6 * k, 4 * k);
    final gap = 1.5 * k;
    final cardSize = Size(
      math.max(down.width, clock.width) + pad.dx * 2,
      down.height + gap + clock.height + pad.dy * 2,
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Offset.zero & cardSize);
    final plate = RRect.fromRectAndRadius(
      Offset.zero & cardSize,
      Radius.circular(2 * k),
    );
    canvas.drawRRect(
      plate.shift(Offset(0, 1.5 * k)),
      Paint()..color = t.shadow,
    );
    canvas.drawRRect(plate, Paint()..color = t.sign);
    canvas.drawRRect(
      plate.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Color.lerp(t.sign, t.signInk, .3)!,
    );
    down.paint(canvas, pad);
    clock.paint(canvas, pad + Offset(0, down.height + gap));
    card = recorder.endRecording();
    down.dispose();
    clock.dispose();

    final post = f.width * .075;
    poleBase = f.at(_Field.yard(_Chains.scrimmage), _Chains.sideline);
    poleHeight = post * .62;
    final bottom = poleBase.dy - poleHeight;
    final top = bottom - cardSize.height;
    final u = g.scale;
    final (least, most) = g.extent(top - 2 * u, bottom + 2 * u);
    final clear = 6.5 * u;
    // Beside the pole's top, on whichever side keeps the card nearer it
    // while clear of the path, and inside the frame.
    final right = math.max(poleBase.dx + 1.5 * u, most + clear);
    final left =
        math.min(poleBase.dx - 1.5 * u, least - clear) - cardSize.width;
    final rightFits = right + cardSize.width <= s.width - 4 * u;
    final leftFits = left >= 4 * u;
    final useRight =
        rightFits &&
        (!leftFits ||
            right - poleBase.dx <= poleBase.dx - (left + cardSize.width));
    final x = useRight ? right : (leftFits ? left : 4 * u);
    cardRect = Rect.fromLTWH(x, top, cardSize.width, cardSize.height);
  }

  /// One still field: its soft shadow, front edge, face, markings and
  /// numbers. Glass is frosted: a lighter shadow, a bright edge, faint lines
  /// and no numbers. The goalposts are drawn live, so they can pop up.
  ui.Picture _record(
    Size s,
    _Field f,
    Color fill,
    QuantlayLandingTokens t,
    _NumberInks numbers, {
    bool glass = false,
  }) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Offset.zero & s);
    final warm = !glass && t.warm(fill);
    final ink = warm ? t.lineOnWarm : t.line;
    final fade = glass ? .5 : 1.0;
    final w = f.width;
    final rim = w * .016;
    final c = f.centre;
    // A soft shadow beneath the plane, in three widening layers.
    for (final (k, alpha) in [(1, .34), (2, .2), (3, .1)]) {
      canvas.save();
      canvas.translate(c.dx, c.dy + rim + k * w * .008);
      canvas.scale(1 + .012 * k, 1 + .05 * k);
      canvas.translate(-c.dx, -c.dy);
      canvas.drawPath(
        f.slab,
        Paint()
          ..color = t.shadow.withValues(
            alpha: t.shadow.a * alpha * (glass ? .35 : 1),
          ),
      );
      canvas.restore();
    }
    // The slab's front edge, then its face, lighter toward the far side.
    final a = f.at(0, 0), b = f.at(1, 0);
    canvas.drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(b.dx, b.dy + rim)
        ..lineTo(a.dx, a.dy + rim)
        ..close(),
      Paint()
        ..color = glass
            ? Color.lerp(fill, Colors.white, .3)!
            : Color.lerp(fill, Colors.black, t.rimShade)!,
    );
    canvas.drawPath(
      f.slab,
      Paint()
        ..shader = ui.Gradient.linear(f.at(.5, 0), f.at(.5, 1), [
          fill,
          Color.lerp(fill, Colors.white, glass ? .3 : t.sheen)!,
        ]),
    );
    canvas.drawPath(
      f.slab,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = ink.withValues(alpha: ink.a * (glass ? .8 : .5)),
    );
    // The playing surface inside the slab's border.
    double pu(double u) => .03 + .94 * u;
    double pv(double v) => .09 + .82 * v;
    Offset p(double u, double v) => f.at(pu(u), pv(v));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void seg(Offset a, Offset b, double width, double alpha) => canvas.drawLine(
      a,
      b,
      line
        ..strokeWidth = width
        ..color = ink.withValues(alpha: ink.a * alpha * fade),
    );
    for (final (from, to) in [(0.0, 10 / 120), (110 / 120, 1.0)]) {
      canvas.drawPath(
        Path()
          ..moveTo(p(from, 0).dx, p(from, 0).dy)
          ..lineTo(p(to, 0).dx, p(to, 0).dy)
          ..lineTo(p(to, 1).dx, p(to, 1).dy)
          ..lineTo(p(from, 1).dx, p(from, 1).dy)
          ..close(),
        Paint()..color = ink.withValues(alpha: ink.a * .08 * fade),
      );
    }
    final hair = w / 1000 * 1.4;
    seg(p(0, 0), p(1, 0), 1.2 * hair, .9);
    seg(p(0, 1), p(1, 1), 1.2 * hair, .9);
    seg(p(0, 0), p(0, 1), 1.2 * hair, .9);
    seg(p(1, 0), p(1, 1), 1.2 * hair, .9);
    for (var yard = 0; yard <= 100; yard += 5) {
      final u = (10 + yard) / 120;
      final goal = yard == 0 || yard == 100;
      seg(
        p(u, 0),
        p(u, 1),
        (goal
                ? 1.4
                : yard % 10 == 0
                ? 1.0
                : .7) *
            hair,
        goal
            ? .95
            : yard % 10 == 0
            ? .75
            : .5,
      );
    }
    for (var yard = 1; yard < 100; yard++) {
      if (yard % 5 == 0) continue;
      final u = (10 + yard) / 120;
      for (final (v0, v1) in [
        (0.0, .045),
        (.955, 1.0),
        (.36, .39),
        (.61, .64),
      ]) {
        seg(p(u, v0), p(u, v1), .5 * hair, .4);
      }
    }
    if (!glass) {
      final flatten = (f.depth / f.width * 2.4).clamp(.22, .6);
      for (var m = 1; m <= 9; m++) {
        final u = (10 + 10 * m) / 120;
        final label = m <= 5 ? 10 * m : 100 - 10 * m;
        final text = numbers.of(label, warm);
        for (final (v, flip) in [(.17, false), (.83, true)]) {
          final at = p(u, v);
          final size = w * .036 * f.scaleAt(pv(v)) / text.height * 1.6;
          canvas.save();
          canvas.translate(at.dx, at.dy);
          canvas.scale(size, size * flatten);
          if (flip) canvas.rotate(math.pi);
          text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
          if (m != 5) {
            final left = (m < 5) != flip;
            final x = left
                ? -text.width / 2 - text.height * .38
                : text.width / 2 + text.height * .38;
            final d = left ? -1.0 : 1.0;
            canvas.drawPath(
              Path()
                ..moveTo(x + d * text.height * .22, 0)
                ..lineTo(x, -text.height * .16)
                ..lineTo(x, text.height * .16)
                ..close(),
              Paint()..color = ink.withValues(alpha: ink.a * .75),
            );
          }
          canvas.restore();
        }
      }
    }
    return recorder.endRecording();
  }
}

/// The yard numbers, laid out once in each ink.
class _NumberInks {
  _NumberInks(this.tokens, this.family);
  final QuantlayLandingTokens tokens;
  final String? family;
  final _cache = <(int, bool), TextPainter>{};
  TextPainter of(int label, bool warm) => _cache.putIfAbsent(
    (label, warm),
    () => TextPainter(
      text: TextSpan(
        text: '$label',
        style: TextStyle(
          fontFamily: family,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: .5,
          color: warm ? tokens.lineOnWarm : tokens.line,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );
  void dispose() {
    for (final t in _cache.values) {
      t.dispose();
    }
  }
}

/// What the three layers share: the clock, the palette and the art, and the
/// timeline's pieces each of them draws.
abstract class _StackLayer extends CustomPainter {
  _StackLayer(this.clock, this.tokens, this.art) : super(repaint: clock);
  final Animation<double> clock;
  final QuantlayLandingTokens tokens;
  final _FieldArt art;
  Size? size;

  double get t => clock.value * LandingIntro.seconds;

  Paint ink(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width * (art.geometry?.scale ?? 1)
    ..color = color;

  /// A gold stroke: a soft glow under it, the stroke, a sheen along it.
  void gold(Canvas canvas, Path part, {double alpha = 1, double width = 2.2}) {
    canvas.drawPath(
      part,
      ink(tokens.copper.withValues(alpha: .16 * alpha), width * 3),
    );
    canvas.drawPath(part, ink(tokens.copper.withValues(alpha: alpha), width));
    final s = art.geometry?.scale ?? 1;
    canvas.save();
    canvas.translate(-.5 * s, -.5 * s);
    canvas.drawPath(
      part,
      ink(tokens.copperLight.withValues(alpha: .7 * alpha), width * .36),
    );
    canvas.restore();
  }

  /// A plane sliding in from [start]: how far it still has to come, from
  /// beyond the right of the screen ([_FieldArt.reach]), and whether it is
  /// there at all. It needs no fade, so it never needs a layer.
  (double, double) slideOf(double? start) {
    if (start == null) return (0, 0);
    final raw = ((t - start) / LandingIntro.slide).clamp(0.0, 1.0);
    if (raw <= 0) return (0, 0);
    final reach = math.max(art.reach, size?.width ?? 400);
    return ((1 - Curves.easeOutCubic.transform(raw)) * reach, 1);
  }

  /// When a slot first has something landed in it: its glass, or its solid
  /// face.
  double landed(int i) {
    final at = LandingIntro.glass[i] ?? LandingIntro.solid[i];
    return at == null ? double.infinity : at + LandingIntro.slide;
  }

  /// One picture of a field, [dx] from its slot at [alpha], with what [on]
  /// lays on it moving with it; through a layer only while it fades.
  void plane(
    Canvas canvas,
    _Field f,
    ui.Picture picture,
    double dx,
    double alpha,
    void Function() on,
  ) {
    if (alpha <= 0) return;
    canvas.save();
    canvas.translate(dx, 0);
    final layered = alpha < 1;
    if (layered) {
      canvas.saveLayer(
        f.bounds.inflate(f.width * .08),
        Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
      );
    }
    canvas.drawPicture(picture);
    on();
    if (layered) canvas.restore();
    canvas.restore();
  }

  /// One field as the timeline has it: its glass sliding in (the middle and
  /// top slots), its solid face sliding in (over the glass, in the middle),
  /// the top one warming to its final ink; goalposts on whatever is there,
  /// and what the layer lays on the solid face.
  void field(Canvas canvas, int i) {
    final f = art.geometry!.fields[i];
    final pop = Curves.easeOutBack.transform(
      ((t - LandingIntro.posts) / .3).clamp(0.0, 1.0),
    );
    final (sx, sa) = slideOf(LandingIntro.solid[i]);
    final glass = art.glass[i];
    final covered = sa >= 1 && sx < .5;
    if (glass != null && !covered) {
      final (gx, ga) = slideOf(LandingIntro.glass[i]);
      final last = art.finalPicture;
      final warm = i == 4 && last != null
          ? LandingIntro.stage(t, LandingIntro.warm, LandingIntro.warmLength)
          : 0.0;
      if (warm < 1) {
        plane(canvas, f, glass, gx, ga, () => posts(canvas, f, pop));
      }
      if (warm > 0 && last != null) {
        plane(
          canvas,
          f,
          last,
          gx,
          math.min(ga, warm),
          () => posts(canvas, f, pop),
        );
      }
    }
    if (sa > 0) {
      plane(canvas, f, art.pictures[i], sx, sa, () {
        posts(canvas, f, pop);
        extra(canvas, i, f);
      });
    }
  }

  /// A field's goalposts, popping up from the middle of its end lines.
  void posts(Canvas canvas, _Field f, double pop) {
    if (pop <= 0) return;
    final w = f.width;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.1, w / 520)
      ..color = tokens.copper.withValues(alpha: .92);
    final height = w * .075 * pop;
    final half = w * .012;
    for (final u in [.03, .97]) {
      final base = f.at(u, .5);
      final bar = base.dy - height * .42;
      final top = base.dy - height;
      canvas.drawLine(base, Offset(base.dx, bar), paint);
      canvas.drawLine(
        Offset(base.dx - half, bar),
        Offset(base.dx + half, bar),
        paint,
      );
      canvas.drawLine(
        Offset(base.dx - half, bar),
        Offset(base.dx - half, top),
        paint,
      );
      canvas.drawLine(
        Offset(base.dx + half, bar),
        Offset(base.dx + half, top),
        paint,
      );
    }
  }

  /// What a layer lays on a field's solid face, inside its slide.
  void extra(Canvas canvas, int i, _Field f) {}

  /// The growing path's lit head.
  void head(Canvas canvas, Offset at) {
    final s = art.geometry!.scale;
    final r = 9 * s;
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..shader = ui.Gradient.radial(at, r, [
          tokens.spill.withValues(alpha: tokens.spill.a * 1.4),
          tokens.spill.withValues(alpha: 0),
        ]),
    );
    canvas.drawCircle(at, 3.4 * s, Paint()..color = tokens.copper);
    canvas.drawCircle(
      at - Offset(s, s),
      1.3 * s,
      Paint()..color = tokens.copperLight,
    );
  }

  /// The path grown so far over stretches [from] to [to], and its head
  /// where the growing tip is among them.
  void path(Canvas canvas, int from, int to) {
    final g = art.geometry!;
    final grown = g.total * LandingIntro.growth(t);
    for (var k = from; k < to; k++) {
      final m = g.segments[k];
      final d = (grown - g.offsets[k]).clamp(0.0, m.length);
      if (d <= 0) return;
      gold(canvas, m.extractPath(0, d));
      if (d < m.length) {
        final tip = m.getTangentForOffset(d)?.position;
        if (tip != null) head(canvas, tip);
      }
    }
  }

  /// The glint running the whole path, kickoff to the top: a streak that
  /// brightens toward its head, over stretches [from] to [to].
  void glint(Canvas canvas, int from, int to) {
    final raw = (t - LandingIntro.glint) / LandingIntro.glintLength;
    if (raw <= 0 || raw >= 1.2) return;
    final g = art.geometry!;
    final s = g.scale;
    final e = (1 - math.cos(math.pi * raw.clamp(0.0, 1.0))) / 2;
    final fade = raw <= 1 ? 1.0 : 1 - (raw - 1) / .2;
    final head = g.total * e;
    final streak = g.total * .14;
    for (var k = from; k < to; k++) {
      final m = g.segments[k];
      final o = g.offsets[k];
      for (var j = 0; j < 5; j++) {
        final a = (head - streak * (1 - j / 5) - o).clamp(0.0, m.length);
        final b = (head - streak * (1 - (j + 1) / 5) - o).clamp(0.0, m.length);
        if (b <= a) continue;
        final part = m.extractPath(a, b);
        final share = (j + 1) / 5;
        canvas.drawPath(
          part,
          ink(tokens.glint.withValues(alpha: .3 * share * fade), 6),
        );
        canvas.drawPath(
          part,
          ink(tokens.glint.withValues(alpha: .95 * share * fade), 2),
        );
      }
      final local = head - o;
      if (local >= 0 && local <= m.length) {
        final p = m.getTangentForOffset(local)?.position;
        if (p != null) {
          final r = 12 * s;
          canvas.drawCircle(
            p,
            r,
            Paint()
              ..shader = ui.Gradient.radial(
                p,
                r,
                [
                  tokens.glint.withValues(alpha: .9 * fade),
                  tokens.copper.withValues(alpha: .25 * fade),
                  tokens.copper.withValues(alpha: 0),
                ],
                const [0, .35, 1],
              ),
          );
        }
      }
    }
  }

  /// A burst of light at [at]: a bloom and four rays, rising fast from [t0]
  /// and fading over [length]; [reach] scales it.
  void spark(Canvas canvas, Offset at, double t0, double length, double reach) {
    final f = (t - t0) / length;
    if (f <= 0 || f >= 1) return;
    final a = f < .2
        ? Curves.easeOut.transform(f / .2)
        : 1 - Curves.easeIn.transform((f - .2) / .8);
    final s = art.geometry!.scale * reach;
    final bloom = 22 * s;
    canvas.drawCircle(
      at,
      bloom,
      Paint()
        ..shader = ui.Gradient.radial(
          at,
          bloom,
          [
            tokens.glint.withValues(alpha: .85 * a),
            tokens.spill.withValues(alpha: tokens.spill.a * 1.5 * a),
            tokens.spill.withValues(alpha: 0),
          ],
          const [0, .3, 1],
        ),
    );
    for (final (dir, long, width) in [
      (const Offset(1, 0), 44.0, 1.4),
      (const Offset(0, 1), 22.0, 1.1),
      (const Offset(.7071, .7071), 12.0, .8),
      (const Offset(.7071, -.7071), 12.0, .8),
    ]) {
      final d = dir * (long * s);
      canvas.drawLine(
        at - d,
        at + d,
        Paint()
          ..strokeWidth = width * s
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(
            at - d,
            at + d,
            [
              tokens.glint.withValues(alpha: 0),
              tokens.glint.withValues(alpha: .9 * a),
              tokens.glint.withValues(alpha: 0),
            ],
            const [0, .5, 1],
          ),
      );
    }
  }

  /// A node lying on its field: a flattened copper disc, the kickoff one a
  /// coin with a lit rim.
  void disc(
    Canvas canvas,
    Offset at,
    double r,
    double alpha, {
    bool coin = false,
  }) {
    final rect = Rect.fromCenter(center: at, width: 2 * r, height: r * .84);
    if (coin) {
      canvas.drawOval(
        rect.shift(Offset(0, r * .12)),
        Paint()
          ..color = Color.lerp(
            tokens.copper,
            Colors.black,
            .35,
          )!.withValues(alpha: alpha),
      );
    }
    canvas.drawOval(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
          tokens.copperLight.withValues(alpha: alpha),
          tokens.copper.withValues(alpha: alpha),
        ]),
    );
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(.8, r * .12)
        ..color = Color.lerp(
          tokens.copper,
          Colors.black,
          .25,
        )!.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(_StackLayer old) =>
      !identical(old.tokens, tokens) || old.clock != clock || old.art != art;
}

/// Behind everything: the dots' one beat, then the broad glow behind the
/// middle field and the copper light spilling at the ball, as its down and
/// distance is marked.
class _StagePainter extends _StackLayer {
  _StagePainter(super.clock, super.tokens, super.art);
  @override
  void paint(Canvas canvas, Size size) {
    final g = art.geometry;
    if (g == null) return;
    final t = this.t;
    final w = size.width;
    final beat = Curves.easeInOut.transform(
      (t / LandingIntro.dots).clamp(0.0, 1.0),
    );
    if (beat > 0) {
      for (final (at, r, share, warm) in g.dots) {
        final ink = warm ? tokens.dotWarm : tokens.dotCool;
        canvas.drawCircle(
          at,
          r * g.scale,
          Paint()..color = ink.withValues(alpha: ink.a * share * beat),
        );
      }
    }
    final glow = LandingIntro.stage(t, LandingIntro.chains - .2, 1);
    if (glow > 0) {
      final c = g.fields[LandingIntro.turn].centre;
      final r = w * .62;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c, r, [
            tokens.stageGlow.withValues(alpha: tokens.stageGlow.a * glow),
            tokens.stageGlow.withValues(alpha: 0),
          ]),
      );
    }
    final spill = LandingIntro.stage(t, LandingIntro.chains, .8);
    if (spill > 0) {
      final c = g.nodes[LandingIntro.turn];
      final r = w * .16;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c, r, [
            tokens.spill.withValues(alpha: tokens.spill.a * spill),
            tokens.spill.withValues(alpha: 0),
          ]),
      );
    }
  }
}

/// The fields above the page, the path from the first field up with its
/// tendrils and nodes, the middle field's down and distance, the glint, and
/// the final's flare and star.
class _BackPainter extends _StackLayer {
  _BackPainter(super.clock, super.tokens, super.art);

  @override
  void extra(Canvas canvas, int i, _Field f) {
    if (i != LandingIntro.turn) return;
    // The middle field lights as its down and distance is marked.
    final lit = LandingIntro.stage(t, LandingIntro.chains, .4);
    if (lit > 0) {
      canvas.drawPath(
        f.slab,
        Paint()..color = tokens.glint.withValues(alpha: .08 * lit),
      );
      canvas.drawPath(
        f.slab,
        ink(tokens.copperLight.withValues(alpha: .55 * lit), 1),
      );
    }
    _downAndDistance(canvas, f);
  }

  /// The line of scrimmage sweeps across the field, then the line to gain;
  /// the chain crew's sticks rise on the near sideline with the chain
  /// between them, and the down box's card flips up on its pole.
  void _downAndDistance(Canvas canvas, _Field f) {
    final at = LandingIntro.chains + .08;
    final s = art.geometry!.scale;
    void sweep(
      double yard,
      Color color,
      double width,
      double t0,
      double length,
    ) {
      final e = LandingIntro.stage(t, t0, length);
      if (e <= 0) return;
      final u = _Field.yard(yard);
      final from = f.at(u, _Field.across(0));
      final to = f.at(u, _Field.across(e));
      canvas.drawLine(
        from,
        to,
        ink(color.withValues(alpha: color.a * .28), width * 2.6),
      );
      canvas.drawLine(from, to, ink(color, width));
    }

    sweep(_Chains.scrimmage, tokens.scrimmage, 1.5, at - .08, .32);
    sweep(_Chains.gain, tokens.toGain, 1.7, at + .06, .36);

    // The sticks: the series' start and the line to gain, a paddle on each.
    final post = f.width * .075;
    final pole = ink(tokens.copper, 1.1);
    Offset? rear, front;
    for (final (yard, start) in [
      (_Chains.series, at + .12),
      (_Chains.gain, at + .2),
    ]) {
      final e = LandingIntro.stage(t, start, .3);
      if (e <= 0) continue;
      final base = f.at(_Field.yard(yard), _Chains.sideline);
      final top = base - Offset(0, post * .42 * e);
      canvas.drawLine(base, top, pole);
      canvas.drawRect(
        Rect.fromCenter(center: top, width: 4.4 * s, height: 2.4 * s),
        Paint()..color = tokens.toGain.withValues(alpha: e),
      );
      if (yard == _Chains.series) {
        rear = base;
      } else {
        front = base;
      }
    }
    // The chain, slack between them a little off the ground.
    final chain = LandingIntro.stage(t, at + .3, .3);
    if (chain > 0 && rear != null && front != null) {
      final lift = Offset(0, post * .1);
      final a = rear - lift, b = front - lift;
      final sag = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2 + post * .06);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(sag.dx, sag.dy, b.dx, b.dy);
      final metric = path.computeMetrics().first;
      final link = Paint()..color = tokens.copperLight.withValues(alpha: .85);
      for (var d = 0.0; d <= metric.length * chain; d += 1.8 * s) {
        final p = metric.getTangentForOffset(d)?.position;
        if (p != null) canvas.drawCircle(p, .55 * s, link);
      }
    }

    // The down box: its pole at the line of scrimmage, the card beside it.
    final rise = LandingIntro.stage(t, at + .16, .3);
    if (rise <= 0) return;
    final base = art.poleBase;
    final top = base - Offset(0, art.poleHeight * rise);
    canvas.drawLine(base, top, pole);
    final card = art.card;
    final rect = art.cardRect;
    final flip = ((t - (at + .46)) / .36).clamp(0.0, 1.0);
    if (card == null || flip <= 0) return;
    // A short arm from the pole's top to the card, which stands off the
    // path on whichever side it leaves open.
    if (rect.left > top.dx) {
      canvas.drawLine(top, Offset(rect.left + 3 * s, top.dy), pole);
    } else if (rect.right < top.dx) {
      canvas.drawLine(top, Offset(rect.right - 3 * s, top.dy), pole);
    }
    canvas.save();
    canvas.translate(rect.left, rect.bottom);
    canvas.scale(1, Curves.easeOutBack.transform(flip));
    canvas.translate(0, -rect.height);
    canvas.drawPicture(card);
    canvas.restore();
  }

  /// A node on its field, once the path has reached it and something has
  /// landed in its slot: up to full, with a soft pulse of warmth.
  void node(Canvas canvas, int k, double r) {
    final g = art.geometry!;
    final at = math.max(
      LandingIntro.reaches(g.offsets[k] / g.total),
      landed(k),
    );
    final lit = LandingIntro.stage(t, at, .3);
    if (lit <= 0) return;
    final s = g.scale;
    final c = g.nodes[k];
    disc(canvas, c, r * s * (.5 + .5 * lit), lit);
    final pulse = ((t - at) / .7).clamp(0.0, 1.0);
    if (pulse > 0 && pulse < 1) {
      final fade = 1 - Curves.easeOut.transform(pulse);
      final radius = r * s * (1.2 + 1.8 * pulse);
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(c, radius, [
            tokens.spill.withValues(alpha: tokens.spill.a * 1.6 * fade),
            tokens.spill.withValues(alpha: 0),
          ]),
      );
    }
  }

  /// The tendrils off the middle three nodes: dotted, each sprouting just
  /// after the path passes its node, a dot at its end.
  void tendrils(Canvas canvas) {
    final g = art.geometry!;
    final s = g.scale;
    final dot = Paint()..color = tokens.copper.withValues(alpha: .75);
    for (var j = 0; j < g.tendrils.length; j++) {
      final start = LandingIntro.reaches(g.offsets[j + 1] / g.total) + .1;
      final e = LandingIntro.stage(t, start, .55);
      if (e <= 0) continue;
      final m = g.tendrils[j];
      final length = m.length * e;
      for (var d = 0.0; d <= length; d += 3.2 * s) {
        final p = m.getTangentForOffset(d)?.position;
        if (p != null) canvas.drawCircle(p, .75 * s, dot);
      }
      final pop = LandingIntro.stage(t, start + .45, .3);
      if (pop <= 0) continue;
      final end = m.getTangentForOffset(m.length)?.position;
      if (end == null) continue;
      canvas.drawCircle(end, 2.4 * s * pop, Paint()..color = tokens.copper);
      canvas.drawCircle(
        end - Offset(.6 * s, .6 * s),
        .9 * s * pop,
        Paint()..color = tokens.copperLight.withValues(alpha: .8),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = art.geometry;
    if (g == null) return;
    this.size = size;
    final t = this.t;
    final s = g.scale;

    // The planes above the page, top first.
    for (var i = 4; i >= 1; i--) {
      field(canvas, i);
    }
    // The path above the first field, its tendrils under it, its nodes on
    // it, and the glint running it.
    tendrils(canvas);
    path(canvas, 1, g.segments.length);
    node(canvas, 1, 4.6);
    node(canvas, 2, 6);
    node(canvas, 3, 4.6);
    glint(canvas, 1, g.segments.length);

    // The top: the head resting at the end, a flash as the stack is whole,
    // then the flare and the star, whose glow swells and lingers.
    final top = g.nodes.last;
    if (LandingIntro.growth(t) >= 1 && t < LandingIntro.star + .15) {
      head(canvas, top);
    }
    spark(canvas, top, LandingIntro.posts + .05, .45, .8);
    spark(canvas, top, LandingIntro.star, LandingIntro.flareLength, 2.6);
    final starP = LandingIntro.stage(t, LandingIntro.star, .5);
    if (starP > 0) {
      final swell = ((t - LandingIntro.star) / 1.4).clamp(0.0, 1.0);
      final glow =
          starP *
          (swell < .4
              ? .55 + .45 * (swell / .4)
              : 1 - .45 * ((swell - .4) / .6));
      final r = 26 * s;
      canvas.drawCircle(
        top,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            top,
            r,
            [
              tokens.spill.withValues(alpha: tokens.spill.a * 2.2 * glow),
              tokens.spill.withValues(alpha: tokens.spill.a * .6 * glow),
              tokens.spill.withValues(alpha: 0),
            ],
            const [0, .45, 1],
          ),
      );
      canvas.save();
      canvas.translate(top.dx, top.dy - 2 * s);
      canvas.scale(.7 + .3 * starP);
      canvas.drawPath(
        _star(10 * s, 3.8 * s, 8),
        Paint()..color = tokens.star.withValues(alpha: starP),
      );
      canvas.restore();
    }
  }

  static Path _star(double outer, double inner, int points) {
    final path = Path();
    for (var k = 0; k < points * 2; k++) {
      final angle = math.pi / points * k - math.pi / 2;
      final r = k.isEven ? outer : inner;
      final p = Offset(math.cos(angle) * r, math.sin(angle) * r);
      if (k == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }
}

/// The page: the bottom field sliding in with the kickoff coin, the coin's
/// spark, and the path's first stretch, which turns with it.
class _PagePainter extends _StackLayer {
  _PagePainter(super.clock, super.tokens, super.art);

  @override
  void extra(Canvas canvas, int i, _Field f) {
    if (i != 0) return;
    final g = art.geometry!;
    disc(canvas, g.nodes.first, 9 * g.scale, 1, coin: true);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = art.geometry;
    if (g == null) return;
    this.size = size;
    field(canvas, 0);
    // The path's first stretch rides in with its field.
    final (dx, alpha) = slideOf(LandingIntro.solid[0]);
    if (alpha <= 0) return;
    canvas.save();
    canvas.translate(dx, 0);
    path(canvas, 0, 1);
    glint(canvas, 0, 1);
    spark(canvas, g.nodes.first, LandingIntro.spark, .5, 1);
    canvas.restore();
  }
}
