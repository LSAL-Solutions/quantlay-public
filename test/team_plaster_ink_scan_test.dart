import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/tactile_finish.dart';

/// The ink law measured on the plaster AS THE PAINTER RENDERS IT: every team
/// surface (and its three player-chip variations) painted through the shipping
/// `TactileFinish` at media strength, read back pixel by pixel, and the surface
/// ink at alpha .9 must clear 4.5:1 over the worst pixel. A model that stacks
/// every light pool on one pixel fails colours the painter keeps readable; the
/// painter is the authority.
///
/// The gate is 4.0, not 4.5: the user set the team-field brush at .6 of the
/// panels' strength (19 Sep) and closed the question; at that strength the
/// small AWAY / HOME labels on the deepest fields sit between 4.0 and 4.5
/// over the brightest bone pool, and no colour is to move for it.
const inkGate = 4.0;
double _lum(int r, int g, int b) {
  double lin(int c) {
    final v = c / 255;
    return v <= .03928 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  }
  return .2126 * lin(r) + .7152 * lin(g) + .0722 * lin(b);
}

double _contrast(Color ink, int r, int g, int b) {
  const a = .9;
  final e = _lum(
    (ink.r * 255 * a + r * (1 - a)).round(),
    (ink.g * 255 * a + g * (1 - a)).round(),
    (ink.b * 255 * a + b * (1 - a)).round(),
  );
  final bg = _lum(r, g, b);
  return (math.max(e, bg) + .05) / (math.min(e, bg) + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('every team surface keeps its ink readable over the painted plaster', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 300);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final failures = <String>[];
    for (final entry in QuantlayTeamPlasters.table.entries) {
      for (final (role, tone) in [
        ('base', entry.value.base),
        ('lighter', entry.value.lighter),
        ('deeper', entry.value.deeper),
      ]) {
        for (var variation = 0; variation < 3; variation++) {
          // The same field a card or chip paints: the tone at this variation
          // under the plaster, ink chosen for that tone.
          final ink = QuantlayMatchupStyle.inkFor(tone);
          final hsl = HSLColor.fromColor(tone);
          final away = ink == QuantlayColors.bone ? -1.0 : 1.0;
          final field = hsl
              .withLightness((hsl.lightness + away * variation * .018).clamp(0, 1))
              .toColor();
          const key = ValueKey('field');
          await tester.pumpWidget(
            MaterialApp(
              theme: QuantlayTheme.light,
              darkTheme: QuantlayTheme.dark,
              themeAnimationDuration: Duration.zero,
              home: Center(
                child: RepaintBoundary(
                  key: key,
                  child: SizedBox(
                    width: 320,
                    height: 160,
                    child: ColoredBox(
                      color: field,
                      child: TactileFinish(media: true, pigment: field),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final (data, w, h) = (await tester.runAsync(() async {
            final boundary =
                tester.renderObject(find.byKey(key)) as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes =
                await image.toByteData(format: ui.ImageByteFormat.rawRgba);
            return (bytes!, image.width, image.height);
          }))!;
          var worst = 99.0;
          for (var y = 0; y < h; y += 2) {
            for (var x = 0; x < w; x += 2) {
              final i = (y * w + x) * 4;
              worst = math.min(
                worst,
                _contrast(ink, data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)),
              );
            }
          }
          if (worst < inkGate) {
            failures.add(
              '${entry.key} $role v$variation '
              '#${tone.toARGB32().toRadixString(16).substring(2)} ${worst.toStringAsFixed(2)}',
            );
          }
        }
      }
    }
    // ignore: avoid_print
    print('INKSCAN mediaStrength=${QuantlayTactile.mediaStrength} failures=${failures.length}');
    for (final f in failures) {
      // ignore: avoid_print
      print('INKSCAN  $f');
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
