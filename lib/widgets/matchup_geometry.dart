import 'dart:math' as math;
import 'dart:ui';

import '../theme/quantlay_matchup_shapes.dart';

/// The readable outer contour a game's card draws with. Version 2 assigned
/// two families; their recipes are strengthened here and the assignment is
/// kept: offset cap becomes the arch cap, opposite corners the asymmetric
/// cap. The soft chamfer is a third recipe, ready for a versioned assignment.
enum MatchupContourFamily { arch, asymmetric, chamfer }

MatchupContourFamily matchupFamilyFor(String gameKey) =>
    switch (QuantlayMatchupShapes.variantFor(gameKey)) {
      MatchupSilhouette.offsetCap => MatchupContourFamily.arch,
      MatchupSilhouette.roundOpposite => MatchupContourFamily.asymmetric,
    };

double smoothstep(double edge0, double edge1, double x) {
  final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// A readable card's corners: radii for round corners and cut depths for
/// chamfered ones, top-left, top-right, bottom-right, bottom-left.
class MatchupContour {
  const MatchupContour({required this.radii, this.cuts = const [0, 0, 0, 0]});
  final List<double> radii, cuts;

  /// How far the contour stands in from the vertical edge at [distance]
  /// from the horizontal edge that [corner] belongs to (0 TL, 1 TR, 2 BR,
  /// 3 BL) in a [size] box: nothing beyond the corner's reach, the arc's or
  /// the cut's depth within it. Content inside a card keeps clear of this.
  double insetAt(int corner, double distance, Size size) {
    final hw = size.width / 2, hh = size.height / 2;
    final cut = cuts[corner];
    if (cut > 0) return math.max(0.0, cut - distance);
    final r = math.min(radii[corner], math.min(hw, hh));
    if (r <= 0 || distance >= r) return 0;
    final dy = r - distance;
    return r - math.sqrt(math.max(0.0, r * r - dy * dy));
  }

  /// The tightest horizontal interior of the contour over the whole vertical
  /// band [y0]…[y1], in a [size] box, with [clearance] kept from the edge.
  ///
  /// A label 24 px from the rectangle can still sit outside a curved corner,
  /// so content is placed from the path, not the box. Within a corner's reach
  /// the inset only shrinks with distance from that corner's horizontal edge
  /// — a circular arc and a straight cut are both monotone there — so the
  /// band's worst case is exact: its top edge against the top corners, its
  /// bottom edge against the bottom ones. A midpoint check would miss both.
  Rect safeRegion(Size size, double y0, double y1, {double clearance = 12}) {
    final top = y0.clamp(0.0, size.height);
    final bottom = (size.height - y1).clamp(0.0, size.height);
    final left = math.max(insetAt(0, top, size), insetAt(3, bottom, size));
    final right = math.max(insetAt(1, top, size), insetAt(2, bottom, size));
    return Rect.fromLTRB(
      left + clearance,
      y0,
      size.width - right - clearance,
      y1,
    );
  }

  /// The brief's recipes, at [size] with a media band [mediaHeight] tall.
  ///
  /// [strength] is the quieter rendition of the same family: 1 is the
  /// readable card, smaller values shrink every corner and cut in
  /// proportion for a list row or a review tile whose whole height is media
  /// and whose marks would otherwise sit under the crown. The family stays
  /// recognisable; only its depth changes.
  static MatchupContour readable(
    MatchupContourFamily family,
    Size size, {
    required double mediaHeight,
    double strength = 1,
  }) {
    final w = size.width;
    final k = strength.clamp(0.0, 1.0);
    final quiet = math.min(16.0, w * .06) * k;
    switch (family) {
      case MatchupContourFamily.arch:
        // Equal top radii up to half the width, never taller than the media.
        final crown = math.min(w / 2, mediaHeight) * k;
        final foot = math.min(20.0, w * .07) * k;
        return MatchupContour(radii: [crown, crown, foot, foot]);
      case MatchupContourFamily.asymmetric:
        return MatchupContour(radii: [w * .32 * k, quiet, w * .18 * k, quiet]);
      case MatchupContourFamily.chamfer:
        final cut = math.min(w * .12, 44.0) * k;
        return MatchupContour(
          radii: [0, quiet, 0, quiet],
          cuts: [cut, 0, cut, 0],
        );
    }
  }
}

/// One item's outline at a moment: the outer contour, the O's hole while it
/// is open, and a combined even-odd fill for clipping.
class MatchupOutline {
  const MatchupOutline({required this.outer, this.hole, required this.frame});
  final Path outer;
  final Path? hole;

  /// The box the shape currently occupies, for laying content into.
  final Rect frame;

  Path get fill {
    if (hole == null) return outer;
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(outer, Offset.zero)
      ..addPath(hole!, Offset.zero);
  }
}

/// The geometry of a matchup item from edge preview to readable card.
///
/// Every contour is star-shaped about its own centre, so each one can be
/// written as a radius at each of a fixed set of angles. Morphing is then a
/// blend of those radii while the centre moves between the glyph's box and
/// the card's — the same thing as blending the two points on each shared
/// ray — which stays star-shaped throughout: no self-intersection, no
/// inside-out frame, at any openness. The X's recesses open first, the O's
/// hole closes first; the card's contour arrives as the frame grows.
abstract final class MatchupGeometry {
  static const samples = 96;

  /// The X: a filled surface, not a letter. Clockwise, normalised.
  static const xPolygon = [
    Offset(.22, 0),
    Offset(.5, .28),
    Offset(.78, 0),
    Offset(1, .22),
    Offset(.72, .5),
    Offset(1, .78),
    Offset(.78, 1),
    Offset(.5, .72),
    Offset(.22, 1),
    Offset(0, .78),
    Offset(.28, .5),
    Offset(0, .22),
  ];

  /// Where each recess moves as the X opens: to the middle of its side.
  static const _recessTargets = {
    1: Offset(.5, 0),
    4: Offset(1, .5),
    7: Offset(.5, 1),
    10: Offset(0, .5),
  };

  /// The O's inner opening as a share of its bound; the ring is the rest.
  static const oHole = .52;

  /// The X with its recesses opened by [travel] (0 closed, 1 flush with the
  /// sides, where the shape is a broad convex octagon).
  static List<Offset> xVertices(double travel) => [
    for (final (i, v) in xPolygon.indexed)
      _recessTargets.containsKey(i)
          ? Offset.lerp(v, _recessTargets[i], travel)!
          : v,
  ];

  /// Distance from the unit square's centre to the polygon along [theta].
  static double _rayPolygon(List<Offset> polygon, double theta) {
    const c = Offset(.5, .5);
    final d = Offset(math.cos(theta), math.sin(theta));
    var best = double.infinity;
    for (var i = 0; i < polygon.length; i++) {
      final p = polygon[i], q = polygon[(i + 1) % polygon.length];
      final e = q - p;
      final denominator = d.dx * e.dy - d.dy * e.dx;
      if (denominator.abs() < 1e-9) continue;
      final w = p - c;
      final t = (w.dx * e.dy - w.dy * e.dx) / denominator;
      final s = (w.dx * d.dy - w.dy * d.dx) / denominator;
      if (t > 0 && s >= -1e-9 && s <= 1 + 1e-9 && t < best) best = t;
    }
    return best.isFinite ? best : .5;
  }

  /// Distance from the centre of a [width] × [height] box to its contour
  /// along [theta]: a side, a corner's arc, or a chamfer's cut.
  static double _rayContour(
    double width,
    double height,
    MatchupContour contour,
    double theta,
  ) {
    final hw = width / 2, hh = height / 2;
    final dx = math.cos(theta), dy = math.sin(theta);
    final tx = dx.abs() < 1e-9 ? double.infinity : hw / dx.abs();
    final ty = dy.abs() < 1e-9 ? double.infinity : hh / dy.abs();
    final tBox = math.min(tx, ty);
    final px = dx * tBox, py = dy * tBox;
    // Which corner, if any, the box hit falls in: 0 TL, 1 TR, 2 BR, 3 BL.
    final corner = py < 0 ? (px < 0 ? 0 : 1) : (px < 0 ? 3 : 2);
    final sx = corner == 1 || corner == 2 ? 1.0 : -1.0;
    final sy = corner == 2 || corner == 3 ? 1.0 : -1.0;
    final cut = contour.cuts[corner];
    if (cut > 0 && (hw - px.abs()) < cut && (hh - py.abs()) < cut) {
      // A straight cut from (hw - cut, hh) to (hw, hh - cut), in the
      // corner's own orientation.
      final a = Offset(sx * (hw - cut), sy * hh),
          b = Offset(sx * hw, sy * (hh - cut));
      final e = b - a;
      final denominator = dx * e.dy - dy * e.dx;
      if (denominator.abs() > 1e-9) {
        final t = (a.dx * e.dy - a.dy * e.dx) / denominator;
        if (t > 0) return t;
      }
      return tBox;
    }
    final r = math.min(contour.radii[corner], math.min(hw, hh));
    if (r <= 0 || (hw - px.abs()) >= r || (hh - py.abs()) >= r) return tBox;
    // The ray leaves through the corner's arc: the far root of the circle.
    final cx = sx * (hw - r), cy = sy * (hh - r);
    final b = -2 * (dx * cx + dy * cy);
    final c = cx * cx + cy * cy - r * r;
    final disc = b * b - 4 * c;
    if (disc < 0) return tBox;
    return (-b + math.sqrt(disc)) / 2;
  }

  /// A closed smooth curve through radial samples about [centre].
  static Path _curve(Offset centre, List<double> radii) {
    final n = radii.length;
    Offset point(int k) {
      final i = ((k % n) + n) % n;
      final theta = 2 * math.pi * i / n;
      return centre + Offset(math.cos(theta), math.sin(theta)) * radii[i];
    }

    final path = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 0; i < n; i++) {
      final p0 = point(i), p1 = point(i + 1);
      // Catmull-Rom tangents, a third of the way to the neighbours.
      final m0 = (point(i + 1) - point(i - 1)) / 6;
      final m1 = (point(i + 2) - point(i)) / 6;
      final c0 = p0 + m0, c1 = p1 - m1;
      path.cubicTo(c0.dx, c0.dy, c1.dx, c1.dy, p1.dx, p1.dy);
    }
    return path..close();
  }

  /// Rounded joins: a short circular smoothing of the radii, about
  /// 0.045 of the glyph's bound at this sample count.
  static List<double> _rounded(List<double> radii, {int passes = 2}) {
    var current = radii;
    for (var pass = 0; pass < passes; pass++) {
      final n = current.length;
      current = [
        for (var i = 0; i < n; i++)
          (current[(i - 1 + n) % n] + 2 * current[i] + current[(i + 1) % n]) /
              4,
      ];
    }
    return current;
  }

  /// The outline of an item [box] tall and wide, whose edge glyph of bound
  /// [glyphSize] sits at [glyphCentre], at [openness] — 0 the glyph, 1 the
  /// readable card in [family]'s contour.
  static MatchupOutline outline({
    required Size box,
    required double glyphSize,
    required Offset glyphCentre,
    required MatchupEdgeGlyph glyph,
    required MatchupContourFamily family,
    required double openness,
    required double mediaHeight,
    double strength = 1,
  }) {
    final o = openness.clamp(0.0, 1.0);
    // Stage one: recesses open, hole closes. Stage two: the frame grows to
    // the whole slot and the contour becomes the card's. Both are done by
    // the compact anchor (.55): from there the slot itself widens, and only
    // the content changes — codes, then marks, then the caption.
    final travel = smoothstep(0, .45, o);
    final grow = smoothstep(.10, .55, o);
    final glyphRect = Rect.fromCenter(
      center: glyphCentre,
      width: glyphSize,
      height: glyphSize,
    );
    final frame = Rect.lerp(glyphRect, Offset.zero & box, grow)!;
    final contour = MatchupContour.readable(
      family,
      box,
      mediaHeight: mediaHeight,
      strength: strength,
    );
    final xShape = glyph == MatchupEdgeGlyph.x ? xVertices(travel) : null;
    final glyphRadii = _rounded([
      for (var k = 0; k < samples; k++)
        glyph == MatchupEdgeGlyph.o
            ? glyphSize / 2
            : _rayPolygon(xShape!, 2 * math.pi * k / samples) * glyphSize,
    ], passes: glyph == MatchupEdgeGlyph.o ? 0 : 2);
    final radii = [
      for (var k = 0; k < samples; k++)
        lerpDouble(
          glyphRadii[k],
          _rayContour(
            box.width,
            box.height,
            contour,
            2 * math.pi * k / samples,
          ),
          grow,
        )!,
    ];
    final outer = _curve(frame.center, radii);
    Path? hole;
    if (glyph == MatchupEdgeGlyph.o && travel < 1) {
      final radius = glyphSize * oHole / 2 * (1 - travel);
      if (radius > .5) {
        hole = Path()
          ..addOval(Rect.fromCircle(center: frame.center, radius: radius));
      }
    }
    return MatchupOutline(outer: outer, hole: hole, frame: frame);
  }
}
