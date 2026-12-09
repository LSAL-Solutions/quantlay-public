import 'compact_layout.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'page_format.dart';

/// One measured composition for the saved-game fan and its loading surface.
/// Plot heights and table capacity are viewport-fit exceptions; all space
/// between the regions comes from the inherited spacing theme.
@immutable
class GameFanLayout {
  GameFanLayout.of(BuildContext context, double width)
    : scale = MediaQuery.textScalerOf(context).scale(1),
      columnGap = context.qlSpacing.horizontal(QSpace.roomy),
      rowGap = context.qlSpacing.vertical(QSpace.roomy) {
    if (QCompact.of(context)) {
      wide = false; fitted = false; lowerHeight = 140; lowerViewport = 140;
      selectionWidth = width; hintHeight = 0;
      plot = Rect.fromLTWH(0, 2 * QuantlayChartTheme.fanMetaHeight * scale, width, 240);
      fan = Rect.fromLTWH(0, 0, width, plot.bottom + QuantlayChartTheme.fanAxisHeight * scale);
      selection = Rect.fromLTWH(0, fan.bottom + rowGap, width, 44);
      shape = Rect.fromLTWH(0, selection.bottom + rowGap, width, 200);
      markets = Rect.fromLTWH(0, shape.bottom + rowGap, width, 540 * scale);
      height = markets.bottom;
      return;
    }
    wide = width / scale >= 950;
    final viewport = QViewportBudget.maybeOf(context);
    fitted =
        wide &&
        scale <= 1.3 &&
        viewport != null &&
        MediaQuery.sizeOf(context).height >= 720;
    final budget = fitted ? viewport! - 2 : 538.0;
    final meta = QuantlayChartTheme.fanMetaHeight * scale;
    final axis = QuantlayChartTheme.fanAxisHeight * scale;
    final minimumBand = QuantlayChartTheme.fanMinimumHeight + meta + axis;
    lowerHeight = wide
        ? (budget - minimumBand - rowGap).clamp(
            (2 * QuantlayChartTheme.marketHeaderHeight +
                    QuantlayChartTheme.marketRowHeight) *
                scale,
            QuantlayChartTheme.fanLowerHeight * scale,
          )
        : 350 * scale;
    lowerViewport = fitted
        ? (budget - minimumBand - rowGap).clamp(32.0, lowerHeight)
        : lowerHeight;
    final plotHeight = wide
        ? (budget - rowGap - lowerViewport - meta - axis).clamp(
            QuantlayChartTheme.fanMinimumHeight,
            440.0,
          )
        : QuantlayChartTheme.compactPlotHeight;
    selectionWidth = wide ? math.min(300, width * .26) : width;
    final fanWidth = wide ? width - columnGap - selectionWidth : width;
    if (wide) {
      hintHeight = 0;
    } else {
      final hint = TextPainter(
        text: TextSpan(text: mobileHint, style: context.qlType.caption),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: fanWidth);
      hintHeight = hint.height;
      hint.dispose();
    }
    fan = Rect.fromLTWH(0, 0, fanWidth, meta + plotHeight + axis + hintHeight);
    plot = Rect.fromLTWH(0, meta, fanWidth, plotHeight);
    selection = wide
        ? Rect.fromLTWH(fan.right + columnGap, 0, selectionWidth, fan.height)
        : Rect.fromLTWH(0, fan.bottom + rowGap, width, 170 * scale);
    final lowerTop = math.max(fan.bottom, selection.bottom) + rowGap;
    final shapeWidth = wide ? (width - columnGap) * 4 / 9 : width;
    shape = Rect.fromLTWH(0, lowerTop, shapeWidth, lowerHeight);
    markets = wide
        ? Rect.fromLTWH(
            shape.right + columnGap,
            lowerTop,
            width - shapeWidth - columnGap,
            lowerHeight,
          )
        : Rect.fromLTWH(0, shape.bottom + rowGap, width, 500 * scale);
    height = wide ? lowerTop + lowerViewport : markets.bottom;
  }

  static const mobileHint =
      'Drag a range, or open selection controls to enter exact scores.';
  final double scale, columnGap, rowGap;
  late final bool wide, fitted;
  late final double lowerHeight,
      lowerViewport,
      selectionWidth,
      hintHeight,
      height;
  late final Rect fan, plot, selection, shape, markets;
}
