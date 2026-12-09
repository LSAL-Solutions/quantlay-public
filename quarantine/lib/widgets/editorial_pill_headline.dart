import 'package:flutter/material.dart';

import '../theme.dart';

/// A quiet editorial accent: the words keep their reading axis while the
/// plaster pill leans behind them. One paragraph preserves wrapping, text
/// scaling and a single accessible heading.
class EditorialPillHeadline extends StatelessWidget {
  const EditorialPillHeadline({
    super.key,
    required this.leading,
    required this.emphasis,
    required this.style,
  });
  final String leading, emphasis;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final span = TextSpan(
        style: style,
        children: [
          TextSpan(text: leading),
          TextSpan(
            text: emphasis,
            style: TextStyle(color: context.qlScheme.onSecondary),
          ),
        ],
      );
      final scaler = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      final paragraph = TextPainter(
        text: span,
        textDirection: direction,
        textScaler: scaler,
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: bounds.maxWidth);
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(
          baseOffset: leading.length,
          extentOffset: leading.length + emphasis.length,
        ),
      );
      final accents = boxes.map((box) => box.toRect()).toList();
      paragraph.dispose();
      return Semantics(
        header: true,
        child: CustomPaint(
          painter: _PillAccent(
            accents,
            context.qlScheme.secondary,
            context.qlTactile,
          ),
          child: Text.rich(span, textScaler: scaler, textDirection: direction),
        ),
      );
    },
  );
}

class _PillAccent extends CustomPainter {
  const _PillAccent(this.accents, this.fill, this.palette);
  final List<Rect> accents;
  final Color fill;
  final QuantlayTactile palette;

  @override
  void paint(Canvas canvas, Size size) {
    for (final text in accents) {
      if (text.isEmpty) continue;
      final pill = Rect.fromLTRB(
        text.left - 12,
        text.top - 2,
        text.right + 18,
        text.bottom + 2,
      );
      canvas.save();
      canvas.translate(pill.center.dx, pill.center.dy);
      canvas.rotate(-.045);
      canvas.translate(-pill.width / 2, -pill.height / 2);
      final outline = RRect.fromRectAndRadius(
        Offset.zero & pill.size,
        Radius.circular(pill.height / 2),
      );
      canvas.clipRRect(outline);
      canvas.drawRRect(outline, Paint()..color = fill);
      paintQuantlayTactile(
        canvas,
        pill.size,
        palette,
        scale: QuantlayTactile.mediaStrength,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PillAccent old) =>
      old.fill != fill ||
      old.palette != palette ||
      old.accents.toString() != accents.toString();
}
