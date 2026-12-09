// Cut from lib/widgets/navigation_rule.dart on 2026-09-24 (stale-code quarantine).
// Symbols: NavigationDrawerField, NavigationDrawerFieldPainter, _clearNavigationField.
// Why stale: The drawer's field; only the quarantined navigation drawer used it.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/widgets/navigation_rule.dart lines 154-376 (NavigationDrawerField, NavigationDrawerFieldPainter, _clearNavigationField) ----
/// The same field expressed vertically for a drawer. Rows can grow with text;
/// selection and clearings are anchored to their actual measured positions.
class NavigationDrawerField extends StatelessWidget {
  const NavigationDrawerField({
    super.key,
    required this.selected,
    required this.rowExtents,
    required this.labelBounds,
    required this.child,
    this.emphasized,
  });
  final int selected;
  final int? emphasized;
  final List<double> rowExtents;
  final List<Rect> labelBounds;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final centers = <double>[];
    var height = 0.0;
    for (final extent in rowExtents) {
      centers.add(height + extent / 2);
      height += extent;
    }
    final active = selected >= 0 && selected < centers.length;
    final current = emphasized ?? (active ? selected : null);
    return TweenAnimationBuilder<Offset>(
      tween: Tween(
        end: Offset(
          current == null ? .5 : centers[current] / height,
          current == null ? 0 : 1,
        ),
      ),
      duration: context.qlMotion,
      curve: Curves.easeOutCubic,
      builder: (context, position, child) => Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: CustomPaint(
                  key: const ValueKey('navigation-drawer-field'),
                  painter: NavigationDrawerFieldPainter(
                    position: position.dx,
                    strength: position.dy,
                    selected: selected,
                    rowExtents: rowExtents,
                    labelBounds: labelBounds,
                    ink: context.qlNav.inactive,
                    accent: context.qlNav.selectedLabel,
                    rtl: Directionality.of(context) == TextDirection.rtl,
                  ),
                ),
              ),
            ),
          ),
          child!,
        ],
      ),
      child: child,
    );
  }
}

class NavigationDrawerFieldPainter extends CustomPainter {
  const NavigationDrawerFieldPainter({
    required this.position,
    required this.strength,
    required this.selected,
    required this.rowExtents,
    required this.labelBounds,
    required this.ink,
    required this.accent,
    required this.rtl,
  });
  final double position, strength;
  final int selected;
  final List<double> rowExtents;
  final List<Rect> labelBounds;
  final Color ink, accent;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.saveLayer(Offset.zero & size, Paint());
    final center = size.height * position;
    final cell = size.height / rowExtents.length;
    double influence(double y) =>
        math.exp(-math.pow((y - center) / (cell * .95), 2));
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // Columns bow towards the selected row's icon rather than staying rigid.
    for (var column = 0; column <= 8; column++) {
      final x = 12 + (size.width - 30) * column / 8;
      final path = Path();
      for (var y = 0.0; y <= size.height + 2; y += 2) {
        final bend =
            math.min(30.0, size.width * .09) *
            influence(y) *
            strength *
            (1 - .35 * x / size.width);
        y == 0 ? path.moveTo(x - bend, y) : path.lineTo(x - bend, y);
      }
      pen
        ..color = ink.withValues(alpha: .16)
        ..strokeWidth = 1;
      canvas.drawPath(path, pen);
    }
    final rows = <double>[];
    var top = 0.0;
    for (final height in rowExtents) {
      rows.add(top + height / 2);
      rows.add(top + height);
      top += height;
    }
    // The two neighbours of the active row carry the strongest neutral ink.
    for (final y in rows) {
      final distance = (y - center).abs() / cell;
      final emphasis = math.exp(-math.pow((distance - .5) * 2.8, 2));
      pen
        ..color = ink.withValues(alpha: .1 + .55 * emphasis * strength)
        ..strokeWidth = 1 + .75 * emphasis * strength;
      final bow =
          (y - center).sign *
          math.min(18.0, cell * .28) *
          math.exp(-math.pow((distance - .5) * 2, 2)) *
          strength;
      canvas.drawPath(
        Path()
          ..moveTo(26, y)
          ..cubicTo(
            size.width * .25,
            y + bow,
            size.width * .6,
            y + bow,
            size.width - 54,
            y,
          ),
        pen,
      );
    }
    for (final bounds in labelBounds) {
      _clearNavigationField(canvas, Offset(26, bounds.center.dy), 26, 24);
      _clearNavigationField(
        canvas,
        bounds.center,
        bounds.width / 2 + 22,
        bounds.height / 2 + 15,
      );
      _clearNavigationField(
        canvas,
        Offset(size.width - 21, bounds.center.dy),
        18,
        18,
      );
    }
    if (selected >= 0 && selected < labelBounds.length) {
      final bounds = labelBounds[selected];
      final start = math.max(size.width * .5, bounds.right + 12);
      final end = size.width - 54;
      if (end - start >= 20) {
        pen
          ..color = accent
          ..strokeWidth = 2
          ..shader =
              LinearGradient(
                colors: [accent.withValues(alpha: 0), accent, accent],
                stops: const [0, .4, 1],
              ).createShader(
                Rect.fromLTRB(
                  start,
                  bounds.center.dy - 1,
                  end,
                  bounds.center.dy + 1,
                ),
              );
        canvas.drawLine(
          Offset(start, bounds.center.dy),
          Offset(end, bounds.center.dy),
          pen,
        );
      }
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(NavigationDrawerFieldPainter old) =>
      position != old.position ||
      strength != old.strength ||
      selected != old.selected ||
      ink != old.ink ||
      accent != old.accent ||
      rtl != old.rtl ||
      rowExtents != old.rowExtents ||
      labelBounds != old.labelBounds;
}

void _clearNavigationField(Canvas canvas, Offset at, double rx, double ry) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(rx, ry);
  const bounds = Rect.fromLTWH(-1, -1, 2, 2);
  canvas.drawOval(
    bounds,
    Paint()
      ..blendMode = BlendMode.dstOut
      ..shader = const RadialGradient(
        colors: [Colors.black, Colors.black, Colors.transparent],
        stops: [0, .65, 1],
      ).createShader(bounds),
  );
  canvas.restore();
}
