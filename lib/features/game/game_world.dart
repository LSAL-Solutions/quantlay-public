import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'game_fixture.dart';

class GameWorld extends StatelessWidget {
  const GameWorld({
    super.key,
    required this.read,
    required this.active,
    required this.pinned,
    this.onSelect,
    this.height = 350,
  });
  final GameRead read;
  final int active;
  final int? pinned;
  final ValueChanged<int>? onSelect;
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        'Illustrative game paths. ${gamePathFixtures.where(read.matches).length} of 16 match the selected read.',
    child: SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, c) => GestureDetector(
          onTapUp: onSelect == null
              ? null
              : (event) {
                  var closest = active;
                  var distance = double.infinity;
                  for (var i = 0; i < gamePathFixtures.length; i++) {
                    if (!read.matches(gamePathFixtures[i]) && pinned != i) {
                      continue;
                    }
                    for (final p in gamePathFixtures[i].points) {
                      final point = Offset(
                        24 + p.dx * (c.maxWidth - 48),
                        22 + p.dy * (height - 64),
                      );
                      final d = (point - event.localPosition).distanceSquared;
                      if (d < distance) {
                        distance = d;
                        closest = i;
                      }
                    }
                  }
                  if (distance < 36 * 36) onSelect!(closest);
                },
          child: CustomPaint(
            painter: GameWorldPainter(
              palette: QuantlayRenderPalette.of(context),
              read: read,
              active: active,
              pinned: pinned,
            ),
          ),
        ),
      ),
    ),
  );
}

class GameWorldPainter extends CustomPainter {
  const GameWorldPainter({
    required this.palette,
    required this.read,
    required this.active,
    required this.pinned,
  });
  final QuantlayRenderPalette palette;
  final GameRead read;
  final int active;
  final int? pinned;
  @override
  void paint(Canvas canvas, Size size) {
    Offset point(Offset p) =>
        Offset(24 + p.dx * (size.width - 48), 22 + p.dy * (size.height - 64));
    for (var i = 0; i <= 4; i++) {
      final x = 24 + (size.width - 48) * i / 4;
      canvas.drawLine(
        Offset(x, 22),
        Offset(x, size.height - 42),
        Paint()
          ..color = palette.geometrySoft
          ..strokeWidth = 1,
      );
    }
    Path curve(GamePathFixture fixture) =>
        Path()..addPolygon(fixture.points.map(point).toList(), false);
    for (var i = 0; i < gamePathFixtures.length; i++) {
      final matches = read.matches(gamePathFixtures[i]);
      final color = read == GameRead.all
          ? palette.pathDefault
          : matches
          ? palette.pathSelected
          : palette.pathDimmed;
      canvas.drawPath(
        curve(gamePathFixtures[i]),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (read != GameRead.all) {
      canvas.drawPath(
        curve(gamePathFixtures[active]),
        Paint()
          ..color = palette.pathSelected
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }
    if (pinned != null) {
      canvas.drawPath(
        curve(gamePathFixtures[pinned!]),
        Paint()
          ..color = palette.pathPinned
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      canvas.drawPath(
        curve(gamePathFixtures[pinned!]),
        Paint()
          ..color = palette.pathSelected
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(
      point(const Offset(0, .5)),
      3.5,
      Paint()..color = palette.source,
    );
    final selected = gamePathFixtures[active];
    canvas.drawCircle(
      point(selected.points.last),
      read == GameRead.all ? 2 : 4,
      Paint()..color = palette.landing,
    );
  }

  @override
  bool shouldRepaint(GameWorldPainter old) =>
      palette != old.palette ||
      read != old.read ||
      active != old.active ||
      pinned != old.pinned;
}

class PathSignature extends StatelessWidget {
  const PathSignature({super.key, required this.path});
  final GamePathFixture path;
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Path ${path.id} signature. Illustrative score progression.',
    child: SizedBox(
      height: 52,
      width: double.infinity,
      child: CustomPaint(
        painter: _SignaturePainter(path, QuantlayRenderPalette.of(context)),
      ),
    ),
  );
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.path, this.palette);
  final GamePathFixture path;
  final QuantlayRenderPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final values = path.points;
    final width = size.width / values.length;
    for (var i = 0; i < values.length; i++) {
      final delta = values[i].dy - .5;
      final h = math.max(2.0, delta.abs() * size.height * 1.8);
      canvas.drawRect(
        Rect.fromLTWH(
          i * width,
          delta < 0 ? size.height / 2 - h : size.height / 2,
          width * .55,
          h,
        ),
        Paint()
          ..color = delta < 0 ? palette.bodyPrimary : palette.bodySecondary,
      );
    }
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()..color = palette.edge,
    );
  }

  @override
  bool shouldRepaint(_SignaturePainter old) =>
      path != old.path || palette != old.palette;
}
