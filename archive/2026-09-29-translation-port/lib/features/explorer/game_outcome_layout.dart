part of 'game_outcome_explorer.dart';

/// The production Games composition. Source authority and live state supply
/// data to the same fan and rail; neither can replace the page treatment.
Widget _gameOutcomeFan(
  BuildContext context, {
  required GameFanLayout layout,
  required GameIdentity game,
  required int pathCount,
  required int populationCount,
  required List<Widget> chartBlock,
  required Widget shape,
}) {
  final type = context.qlType;
  final scale = layout.scale, plotHeight = layout.plot.height;
  final wide = layout.wide;
  final shapePad = QuantlayShapeLibrary.of(context).padding;
  final framedPlotHeight =
      plotHeight + QuantlayChartTheme.fanMetaHeight * scale - shapePad;
  final body = Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 0,
    children: [
      // Compact: the panel opens with its name, in the same role and
      // position as the shape panel's kicker; the run id moves to the
      // scene sheet, where provenance lives on a phone.
      if (QCompact.of(context))
        SizedBox(
          key: const ValueKey('compact-fan-kicker'),
          height: QuantlayChartTheme.fanMetaHeight * scale,
          child: Text(
            'Score margin · ${game.homeCode} − ${game.awayCode}'.toUpperCase(),
            style: type.kicker.copyWith(
              color: QuantlayChartTheme.of(context).accent,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (QCompact.of(context))
        SizedBox(
          height: QuantlayChartTheme.fanMetaHeight * scale,
          child: Text(
            '${grouped(pathCount)} of ${grouped(populationCount)} drawn',
            style: type.caption,
          ),
        ),
      if (QCompact.of(context))
        ...chartBlock
      else
        // The shape covers the chart area whole: the clearance above
        // the margin labels, the paths, and the axis beneath.
        QPlotFrame(
          shape: QPlotShape.rectangle,
          // The hero card is the band: the paths sit on the card's
          // own step, not on a recessed well.
          tone: QuantlayChartTheme.of(context).frame,
          height:
              (QuantlayChartTheme.fanMetaHeight +
                      QuantlayChartTheme.fanAxisHeight) *
                  scale +
              plotHeight,
          child: Padding(
            padding: EdgeInsetsDirectional.only(
              start: shapePad,
              top: shapePad,
            ),
            child: !wide
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: chartBlock,
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: chartBlock,
                        ),
                      ),
                      // One figure, drawn once: the shape is the
                      // fan's right-hand end, turned, on the fan's
                      // own margin axis.
                      SizedBox(
                        width: math.min(132.0, layout.fan.width * .18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(height: framedPlotHeight, child: shape),
                            SizedBox(
                              height:
                                  QuantlayChartTheme.fanAxisHeight * scale,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: EdgeInsets.only(bottom: shapePad),
                                  child: Text(
                                    'THE SHAPE',
                                    style: type.metadata,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      if (!wide && !QCompact.of(context))
        SizedBox(
          height: layout.hintHeight,
          child: Text(GameFanLayout.mobileHint, style: type.caption),
        ),
    ],
  );
  // The chart's reading help sits over its top corner, where the shape's
  // rarest margins leave room: the rows beside it are shorter than a target.
  return Stack(
    children: [
      body,
      const Positioned(
        top: 0,
        right: 0,
        child: ReadingHelp(topic: ReadingTopics.fan),
      ),
    ],
  );
}

Widget _gameOutcomeLayout(
  BuildContext context, {
  required GameFanLayout layout,
  required Widget fan,
  required Widget selectionLine,
  required Widget selection,
  required Widget comparison,
  required Widget marketPanel,
  required Widget Function(double) boundedMarket,
  LiveGameRead? liveRead,
  bool liveQuestionSupported = true,
  bool fanOnly = false,
  List<Widget> leading = const [],
  List<Widget> trailing = const [],
}) {
  Widget rail(double height) => liveRead == null
      ? boundedMarket(height)
      : SingleChildScrollView(
          key: const ValueKey('game-live-rail'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: context.qlSpacing.vertical(QSpace.base),
            children: [
              LiveGameRailReadout(
                read: liveRead,
                showQuestion: liveQuestionSupported,
              ),
              boundedMarket(math.max(220, height)),
            ],
          ),
        );
  if (QCompact.of(context) && fanOnly) {
    return Column(
      key: const ValueKey('game-three-zone-explorer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: QCompact.blockGap,
      children: [
        ...leading,
        fan,
        if (liveRead != null)
          LiveGameRailReadout(
            read: liveRead,
            showQuestion: liveQuestionSupported,
          ),
        ...trailing,
      ],
    );
  }
  return Column(
    key: const ValueKey('game-three-zone-explorer'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: QCompact.of(context) ? QCompact.blockGap : layout.rowGap,
    children: [
      ...leading,
      if (layout.wide)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: layout.columnGap,
          children: [
            Expanded(flex: 3, child: fan),
            SizedBox(
              key: const ValueKey('game-question-rail'),
              width: math.max(layout.selectionWidth, 380 * layout.scale),
              height: layout.fan.height,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  selectionLine,
                  SizedBox(height: context.qlSpacing.vertical(QSpace.snug)),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, box) => rail(box.maxHeight),
                    ),
                  ),
                ],
              ),
            ),
          ],
        )
      else ...[
        fan,
        if (!QCompact.of(context))
          SizedBox(height: layout.selection.height, child: selection),
        if (liveRead != null)
          LiveGameRailReadout(
            read: liveRead,
            showQuestion: liveQuestionSupported,
          ),
        comparison,
        marketPanel,
      ],
      ...trailing,
    ],
  );
}
