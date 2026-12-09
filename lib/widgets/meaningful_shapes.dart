import 'package:flutter/material.dart';

import '../theme.dart';

enum QShapeFamily { container, identity }

/// A page may narrow its two-family budget. A disallowed expression falls back
/// to an ordinary rectangle/circle; content and its meaning stay present.
class QShapeBudget extends InheritedWidget {
  const QShapeBudget({
    super.key,
    required super.child,
    this.families = const {QShapeFamily.container, QShapeFamily.identity},
  });
  final Set<QShapeFamily> families;
  static bool permits(BuildContext context, QShapeFamily family) {
    final available =
        context.dependOnInheritedWidgetOfExactType<QShapeBudget>()?.families ??
        QShapeFamily.values.toSet();
    final ordered = QShapeFamily.values.where(available.contains);
    return ordered
        .take(QuantlayShapeLibrary.of(context).maximumFamilies)
        .contains(family);
  }

  @override
  bool updateShouldNotify(QShapeBudget old) => families != old.families;
}

/// Background geometry only. The silhouette is painted behind the child,
/// which keeps its full rectangular plot: data may extend past the shape,
/// and no clip can remove a bar, point, tail or axis label. Every chart
/// takes its container from here: paths in a fan, a distribution under an
/// arch, everything else in a rectangle. The silhouette is the theme's well,
/// one step below the reader it sits in.
class QPlotFrame extends StatelessWidget {
  const QPlotFrame({
    super.key,
    required this.child,
    this.shape = QPlotShape.rectangle,
    this.height,
    this.silhouetteInsets = EdgeInsets.zero,
    this.tone,
  });
  final Widget child;
  final QPlotShape shape;

  /// The fill: the recessed well unless the card names its own tone, as a
  /// hero card does when the paths sit on the card itself.
  final Color? tone;

  /// Null fills the bounded height the frame is given.
  final double? height;

  /// Where the silhouette stops short of the child's rectangle: an axis
  /// gutter stays outside the shape, so the plot sits centred within it.
  final EdgeInsets silhouetteInsets;

  static QPlotShape permitted(BuildContext context, QPlotShape shape) =>
      QShapeBudget.permits(context, QShapeFamily.container)
      ? shape
      : QPlotShape.rectangle;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: height,
    child: LayoutBuilder(
      builder: (context, box) {
        final library = QuantlayShapeLibrary.of(context);
        final extent = height ?? (box.hasBoundedHeight ? box.maxHeight : 240);
        return CustomPaint(
          painter: _RoleShapePainter(
            library.plotPath(
              permitted(context, shape),
              silhouetteInsets.deflateRect(
                Offset.zero & Size(box.maxWidth, extent),
              ),
            ),
            tone ?? QuantlaySurfaces.of(context).well,
          ),
          child: child,
        );
      },
    ),
  );
}

/// A mask is reserved for an identity without a photo. It never masks data.
class QIdentityMark extends StatelessWidget {
  const QIdentityMark({
    super.key,
    required this.label,
    required this.initials,
    this.role,
    this.size = 40,
  });
  final String label, initials;
  final String? role;
  final double size;
  @override
  Widget build(BuildContext context) {
    final library = QuantlayShapeLibrary.of(context),
        layers = QuantlayVisualLayers.of(context);
    return Semantics(
      label: label,
      image: true,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RoleShapePainter(
            library.identityPath(
              library.identity(role),
              Rect.fromLTWH(0, 0, size, size),
              depth: QShapeBudget.permits(context, QShapeFamily.identity)
                  ? 1
                  : 0,
            ),
            layers.contextData.withValues(alpha: .18),
          ),
          child: Center(
            child: Text(
              initials,
              style: context.qlType.teamAbbreviation.copyWith(
                color: layers.answer,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One state change drives the entire outline. No idle animation is started.
class QStateShape extends StatelessWidget {
  const QStateShape({
    super.key,
    required this.child,
    required this.active,
    this.transition = QShapeTransition.pillToArch,
    this.size = const Size(80, 44),
  });
  final Widget child;
  final bool active;
  final QShapeTransition transition;
  final Size size;
  @override
  Widget build(BuildContext context) {
    final library = QuantlayShapeLibrary.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: active ? 1 : 0, end: active ? 1 : 0),
      duration: QuantlayCarouselTheme.reducedMotion(context)
          ? Duration.zero
          : library.duration,
      curve: QuantlayCarouselTheme.of(context).mechanics.curve,
      builder: (context, value, child) => SizedBox.fromSize(
        size: size,
        child: CustomPaint(
          painter: _RoleShapePainter(
            library.momentPath(
              transition,
              Offset.zero & size,
              QShapeBudget.permits(
                    context,
                    transition == QShapeTransition.pillToArch
                        ? QShapeFamily.container
                        : QShapeFamily.identity,
                  )
                  ? value
                  : 0,
            ),
            QuantlaySurfaces.of(context).control,
          ),
          child: Center(child: child),
        ),
      ),
      child: child,
    );
  }
}

class _RoleShapePainter extends CustomPainter {
  const _RoleShapePainter(this.path, this.color);
  final Path path;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPath(path, Paint()..color = color);
  @override
  bool shouldRepaint(_RoleShapePainter old) =>
      old.path != path || old.color != color;
}
