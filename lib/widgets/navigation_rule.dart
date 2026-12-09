import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../model/navigation_destinations.dart';
import 'navigation_shapes.dart';

/// The row's one line, the tail that ties the navigation to the wordmark.
/// It runs the full width of the row at the marks' own height, tapering to
/// nothing at both ends. Every mark sits in front of it; the current one
/// interrupts it, the line stopping a small gap short of the mark and
/// resuming past it, and it lifts into that mark and flattens out as the
/// wordmark's tails leave the Q. Selection changes which mark breaks the
/// line, never where the line is. The row behind it is plain: at navigation
/// height a lattice does not read as a field, and it competed with the line.
///
/// Each mark in the row draws its own destination's share of the line, in
/// its own coordinates, so the line meets the marks' centres whatever the
/// row's layout; this scope tells them the row.
class NavigationField extends StatelessWidget {
  const NavigationField({
    super.key,
    required this.selected,
    required this.child,
    this.enabled = true,
  });
  final int selected;
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => !box.maxWidth.isFinite || quantlayDestinations.isEmpty
        ? child
        : NavigationLineScope(
            enabled: enabled,
            selected: selected,
            cell: box.maxWidth / quantlayDestinations.length,
            child: child,
          ),
  );
}

/// The row a mark belongs to: which destination is current and how wide
/// each destination's share of the row is.
class NavigationLineScope extends InheritedWidget {
  const NavigationLineScope({
    super.key,
    required this.selected,
    required this.cell,
    required super.child,
    this.enabled = true,
  });
  final int selected;
  final double cell;
  final bool enabled;
  static NavigationLineScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NavigationLineScope>();
  @override
  bool updateShouldNotify(NavigationLineScope old) =>
      selected != old.selected || cell != old.cell || enabled != old.enabled;
}

/// One destination's share of the row's line, painted about its mark: the
/// canvas is the mark's box, and the share runs the full width of its cell.
class NavigationLineSegment extends CustomPainter {
  const NavigationLineSegment({
    required this.index,
    required this.selected,
    required this.cell,
    required this.shape,
    required this.markSize,
    required this.activeHalfWidth,
    required this.color,
    this.rtl = false,
  });
  final int index, selected;
  final double cell, activeHalfWidth;
  final QuantlayShape shape;
  final Size markSize;
  final Color color;
  final bool rtl;

  /// The line's full weight, the gap it keeps from the current mark, and
  /// the clearance it keeps from the marks it passes behind.
  static const weight = 1.5, gap = 5.0, clearance = 2.0;

  /// How far below the marks' centres the line settles, and how far from
  /// the current mark it flattens: never steeper than a few degrees.
  static const settle = 2.5, flatten = 36.0;

  /// The share of the row over which each end tapers to nothing.
  static const taperRun = .12;

  @override
  void paint(Canvas canvas, Size size) {
    final count = quantlayDestinations.length;
    if (selected < 0 || selected >= count || cell <= 0) return;
    final row = cell * count;
    double start(int i) => (rtl ? count - 1 - i : i) * cell;
    final left = start(index), active = start(selected) + cell / 2;
    final centre = size.center(Offset.zero);
    // Along the row, then into this mark's own coordinates.
    double local(double x) => centre.dx + x - (left + cell / 2);
    double lift(double x) {
      final away = math.max(0.0, (x - active).abs() - activeHalfWidth - gap);
      return settle * (1 - math.exp(-away / flatten));
    }

    double ease(double t) {
      final c = t.clamp(0.0, 1.0);
      return c * c * (3 - 2 * c);
    }

    final run = row * taperRun;
    final top = <Offset>[], bottom = <Offset>[];
    for (var x = left; ; x += 2) {
      final at = math.min(x, left + cell);
      final half = weight * ease(at / run) * ease((row - at) / run) / 2;
      final y = centre.dy + lift(at);
      top.add(Offset(local(at), y - half));
      bottom.add(Offset(local(at), y + half));
      if (at >= left + cell) break;
    }
    final band = Path()..addPolygon([...top, ...bottom.reversed], true);
    // The mark sits in front of the line: the line keeps clear of it, and
    // stops a visible gap short of the current one.
    final mark = quantlayShapeBorder(shape).getOuterPath(
      Rect.fromCenter(
        center: centre,
        width: markSize.width,
        height: markSize.height,
      ).inflate(index == selected ? gap : clearance),
    );
    canvas.drawPath(
      Path.combine(PathOperation.difference, band, mark),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(NavigationLineSegment old) =>
      index != old.index ||
      selected != old.selected ||
      cell != old.cell ||
      shape != old.shape ||
      markSize != old.markSize ||
      activeHalfWidth != old.activeHalfWidth ||
      color != old.color ||
      rtl != old.rtl;
}
