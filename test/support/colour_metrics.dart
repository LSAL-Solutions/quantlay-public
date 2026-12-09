import 'dart:math' as math;
import 'dart:ui';

/// CIE Lab and CIEDE2000, so a test can say "these two plasters are distinguishable"
/// in the units perception actually uses rather than in raw channel distance.
({double l, double a, double b}) cieLab(Color c) {
  double lin(double v) =>
      v <= .03928 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  final r = lin(c.r), g = lin(c.g), bl = lin(c.b);
  final x = (.4124564 * r + .3575761 * g + .1804375 * bl) / .95047;
  final y = .2126729 * r + .7151522 * g + .0721750 * bl;
  final z = (.0193339 * r + .1191920 * g + .9503041 * bl) / 1.08883;
  double f(double t) =>
      t > 216 / 24389 ? math.pow(t, 1 / 3).toDouble() : (841 / 108) * t + 4 / 29;
  final fx = f(x), fy = f(y), fz = f(z);
  return (l: 116 * fy - 16, a: 500 * (fx - fy), b: 200 * (fy - fz));
}

/// Perceptual distance. Roughly: 1 is the just-noticeable step for adjacent patches,
/// 3 is "the same colour" for anything separated on screen, 10 reads as a clear change.
double deltaE2000(Color x, Color y) {
  final p = cieLab(x), q = cieLab(y);
  final c1 = math.sqrt(p.a * p.a + p.b * p.b), c2 = math.sqrt(q.a * q.a + q.b * q.b);
  final cb = (c1 + c2) / 2;
  final cb7 = math.pow(cb, 7).toDouble(), p25 = math.pow(25, 7).toDouble();
  final g = .5 * (1 - math.sqrt(cb7 / (cb7 + p25)));
  final a1 = (1 + g) * p.a, a2 = (1 + g) * q.a;
  final c1p = math.sqrt(a1 * a1 + p.b * p.b), c2p = math.sqrt(a2 * a2 + q.b * q.b);
  double deg(double y0, double x0) =>
      (y0 == 0 && x0 == 0) ? 0 : (math.atan2(y0, x0) * 180 / math.pi + 360) % 360;
  final h1 = deg(p.b, a1), h2 = deg(q.b, a2);
  final dl = q.l - p.l, dc = c2p - c1p;
  var dh = h2 - h1;
  if (c1p * c2p == 0) {
    dh = 0;
  } else if (dh > 180) {
    dh -= 360;
  } else if (dh < -180) {
    dh += 360;
  }
  final dhp = 2 * math.sqrt(c1p * c2p) * math.sin(dh * math.pi / 360);
  final lb = (p.l + q.l) / 2, cbp = (c1p + c2p) / 2;
  final sum = h1 + h2, diff = (h1 - h2).abs();
  final hb = c1p * c2p == 0
      ? sum
      : diff > 180
      ? (sum < 360 ? (sum + 360) / 2 : (sum - 360) / 2)
      : sum / 2;
  double cosd(double d) => math.cos((hb + d) * math.pi / 180);
  final t = 1 - .17 * cosd(-30) + .24 * math.cos(2 * hb * math.pi / 180) +
      .32 * math.cos((3 * hb + 6) * math.pi / 180) -
      .20 * math.cos((4 * hb - 63) * math.pi / 180);
  final dtheta = 30 * math.exp(-math.pow((hb - 275) / 25, 2).toDouble());
  final cbp7 = math.pow(cbp, 7).toDouble();
  final rc = 2 * math.sqrt(cbp7 / (cbp7 + p25));
  final sl = 1 + (.015 * math.pow(lb - 50, 2)) / math.sqrt(20 + math.pow(lb - 50, 2));
  final sc = 1 + .045 * cbp, sh = 1 + .015 * cbp * t;
  final rt = -math.sin(2 * dtheta * math.pi / 180) * rc;
  return math.sqrt(
    math.pow(dl / sl, 2) + math.pow(dc / sc, 2) + math.pow(dhp / sh, 2) +
        rt * (dc / sc) * (dhp / sh),
  );
}
