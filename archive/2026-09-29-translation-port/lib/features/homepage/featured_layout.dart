import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../layout/page_format.dart';

typedef FeaturedLayout = QuantlayPageFormat;

/// The loading slot and populated hero spend the same page-grid budget.
/// Large text may grow naturally; it is never clipped to the loading estimate.
class FeaturedSlot extends StatelessWidget {
  const FeaturedSlot({super.key, required this.child});
  final Widget child;
  static double height(BuildContext context, double width) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final fit = FeaturedLayout.of(context);
    final scene =
        context.qlHeroHeader.resolved(width, scale).fullHeight * scale;
    return scene + fit.plotHeight + (width / scale < 650 ? 440 : 302) * scale;
  }

  /// The card ends where its content does: the slot's ground runs under the
  /// card and no further. ([height] still sizes the loading placeholder;
  /// holding the card to it left a band of ground below the content.)
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Stack(
      children: [
        Positioned.fill(
          top:
              context.qlHeroHeader
                  .resolved(
                    box.maxWidth,
                    MediaQuery.textScalerOf(context).scale(1),
                  )
                  .fullHeight *
              MediaQuery.textScalerOf(context).scale(1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.qlScheme.surfaceContainerLow,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(QuantlaySurfaces.cardRadius),
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}
