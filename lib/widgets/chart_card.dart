import 'package:flutter/material.dart';

import '../theme.dart';
import '../layout/page_format.dart';
import 'surface.dart';

/// A single tonal surface. A scene attaches at a square top edge; only the
/// outside corners round. No nested floating card, overlap or drop shadow.
class QChartCard extends StatelessWidget {
  const QChartCard({
    super.key,
    required this.child,
    this.joinsScene = false,
    this.fitViewport = false,
    this.footer,
    this.contentPadding,
  });
  final Widget child;
  final EdgeInsets? contentPadding;
  final Widget? footer;
  final bool joinsScene, fitViewport;
  @override
  Widget build(BuildContext context) {
    final chart = QuantlayChartTheme.of(context);
    final radius = Radius.circular(QuantlaySurfaces.cardRadius);
    final viewport = fitViewport ? QViewportBudget.maybeOf(context) : null;
    final padding = contentPadding ?? context.qlSpacing.cardPadding;
    final footerGap = context.qlSpacing.vertical(QSpace.base);
    // The footer sits inside the card's own shape and takes its own room:
    // the chart keeps its full viewport budget, so the lower row is never
    // squeezed for it.
    return Material(
      key: const ValueKey('game-chart-paper'),
      // The paper around the whole explorer: the hero cards inside it are
      // the theme's band step, their evidence recessed into wells.
      color: chart.paper,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.vertical(
        top: joinsScene ? Radius.zero : radius,
        bottom: radius,
      ),
      child: Padding(
        padding: padding,
        child: QSelectableCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (viewport != null)
                QViewportBudget(
                  height: viewport - padding.vertical,
                  child: child,
                )
              else
                child,
              if (footer != null)
                Padding(
                  padding: EdgeInsets.only(top: footerGap),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
