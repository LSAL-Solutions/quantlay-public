import 'package:flutter/material.dart';

import '../layout/compact_layout.dart';
import '../theme.dart';
import 'sticky_header.dart';
import 'surface.dart';

/// A compact card: the sheet surface with the compact radius, its heading
/// seated through the theme's collapse mechanics so it pins beneath the
/// page's chrome while the card is in view, compacts to the instrument and
/// leaves with the card's end, as every desktop card heading does. The body
/// keeps the card padding beneath the heading at [gap]. Without a heading it
/// is the plain padded card. A tappable card takes the whole surface.
class QCompactCard extends StatelessWidget {
  const QCompactCard({
    super.key,
    this.heading,
    required this.child,
    this.onTap,
    this.padding,
    this.gap = QSpace.base,
    this.joinsScene = false,
  });
  final Widget? heading;

  /// The card sits directly beneath a scene header and continues it: its top
  /// corners are square so the header and the card read as one surface.
  final bool joinsScene;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets? padding;
  final QSpace gap;

  @override
  Widget build(BuildContext context) {
    final sheet = QuantlaySurfaces.of(context).sheet;
    final pad = padding ?? context.qlSpacing.cardPadding;
    final body = heading == null
        ? Padding(padding: pad, child: child)
        : QPinnedHeading(
            heading: heading!,
            role: QSurfaceRole.sheet,
            surface: sheet,
            padding: pad,
            gap: gap,
            child: child,
          );
    final corner = Radius.circular(QCompact.radius);
    final radius = BorderRadius.vertical(
      top: joinsScene ? Radius.zero : corner,
      bottom: corner,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: QuantlaySurfaces.of(context).shadowOf(QSurfaceRole.sheet),
      ),
      child: Material(
        color: sheet,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        // A tappable card is one target; a reading card's text selects.
        child: onTap == null
            ? QSelectableCard(child: body)
            : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}
