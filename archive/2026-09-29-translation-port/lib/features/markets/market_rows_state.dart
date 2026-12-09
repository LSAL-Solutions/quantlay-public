import 'package:flutter/material.dart';

import '../loading/loading_surface.dart';
import 'market_controller.dart';

/// What a market view shows in place of rows it does not have.
///
/// The saved population is still on its way: a skeleton in the rows' own
/// footprint. It did not come: the reason and a retry, in that same place,
/// with nothing else moving. It came, and this group has nothing: [empty] at
/// full strength, because that is an answer, not a wait.
class MarketRowsState extends StatelessWidget {
  const MarketRowsState({
    super.key,
    required this.market,
    required this.empty,
    this.height,
    this.style,
  });
  final MarketFilterController market;
  final String empty;

  /// The rows' footprint. Null fills the space the view gives it.
  final double? height;
  final TextStyle? style;

  /// Rows the skeleton stands in for when the view gives no bound.
  static const fallbackHeight = 50.0 + 4 * 44;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // The read's own state: the wait, and why it did not come.
    listenable: market.loadPopulation,
    builder: (context, _) {
      if (market.population != null) return Text(empty, style: style);
      Widget surface(double extent) => LoadingSurface(
        label: 'Saved market readings',
        height: extent,
        layout: SkeletonLayout.rows,
        error: market.loadPopulation.message,
        onRetry: market.load,
      );
      if (height != null) return surface(height!);
      return LayoutBuilder(
        builder: (context, bounds) => surface(
          bounds.maxHeight.isFinite ? bounds.maxHeight : fallbackHeight,
        ),
      );
    },
  );
}
