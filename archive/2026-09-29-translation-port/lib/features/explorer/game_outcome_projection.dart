part of 'game_outcome_explorer.dart';

/// A weighted saved source supplies the original Games frame without being
/// coerced into the uniform-population market kernel.
class _PublishedGameOutcome extends StatelessWidget {
  const _PublishedGameOutcome({required this.controller, this.liveRead});
  final ExplorerController controller;
  final LiveGameRead? liveRead;

  @override
  Widget build(BuildContext context) {
    final read = GameCardRead(controller.partialSummary!);
    final game = read.identity, question = controller.question;
    final definition = controller.summarySelection;
    final selectedBounds = definition == null ? null : controller.summaryReader!.bounds(definition);
    final all = definition == null && question == ExplorerQuestion.all;
    final quickQuestion = definition == null ? question : SummaryMarketRead.questionFor(definition, game);
    final live = liveRead?.forQuestion(quickQuestion ?? question);
    // The quick questions at the game's own lines, read once for the loop.
    final lines = game.lines;
    bool matches(int away, int home) => definition != null
        ? controller.summaryReader!.matches(definition, away: away, home: home)
        : game.finalMeets(
            question,
            margin: home - away,
            total: home + away,
            at: lines,
          );
    // A summary weights its games, so its read is a range of shares, never a
    // count with decimals ("1265.80 of 8,192" claimed a precision it lacks).
    // Exact reads keep their count of the saved games.
    final bounds = selectedBounds ?? read.partial?.bounds(question);
    final exact =
        bounds == null ||
        (bounds.$1 == bounds.$2 && (bounds.$1 == 0 || bounds.$1 == 1));
    String shares((double, double) b) {
      final low = (b.$1 * 100).toStringAsFixed(2);
      final high = (b.$2 * 100).toStringAsFixed(2);
      return b.$1 == b.$2 ? '$low%' : '$low–$high%';
    }

    String count() {
      if (selectedBounds == null) return read.count(question);
      String value(double mass) => mass == 0 || mass == 1
          ? grouped((mass * read.populationCount).round())
          : (mass * read.populationCount).toStringAsFixed(2);
      final (lower, upper) = selectedBounds;
      return lower == upper ? value(lower) : '${value(lower)}–${value(upper)}';
    }
    final type = context.qlType, chart = QuantlayChartTheme.of(context);
    final palette = QuantlayRenderPalette.chart(context);
    final paths = controller.pathDelivery?.state == PathState.error
        ? const <ExplorerPath>[]
        : read.paths;
    final selected = {
      for (final p in paths)
        if (definition == null ? read.matches(p, question)
            : controller.summaryReader!.matchesPath(definition, p)) p.ordinal,
    };
    final geometry = SavedOutcomeGeometry.of(read.partial!);
    var (low, high) = geometry.domain;
    if (live != null) {
      low = math.min(low, live.marginNow);
      high = math.max(high, live.marginNow);
    }
    final domain = (low, high);
    final threshold = definition != null
        ? switch (definition.species) {
          'MONEYLINE' => 0.0,
          'SPREAD' => (definition.line ?? 0) * (definition.entity == 'A' ? -1 : 1),
          _ => null,
        }
        : switch (question) {
          ExplorerQuestion.homeBySeven => lines.margin?.homeMargin,
          ExplorerQuestion.awayWin || ExplorerQuestion.homeWin => 0.0,
          _ => null,
        };
    const bins = GameOutcomeData.shapeBins;
    final full = geometry.density(bins);
    final picked = geometry.density(bins, matches: matches);
    Widget shape() => Semantics(
      image: true,
      label: 'The shape of the final margins from the saved original-weight summary.',
      child: CustomPaint(
        key: const ValueKey('game-shape-end'),
        painter: _ShapeEndPainter(
          full: full,
          selected: all ? null : picked,
          range: geometry.massRange,
          domain: domain,
          threshold: threshold,
          stone: palette.pathDefault,
          teal: palette.pathSelected,
          rule: chart.rule,
          claim: chart.accent,
        ),
        child: const SizedBox.expand(),
      ),
    );
    // A question from the list that this summary cannot count still takes
    // the chart: the line names it and, in its count's place, says there is
    // no read. The paths stay unsorted; none is coloured by a guess.
    final unread = controller.unreadLabel;
    // Once the game is over the line reads its question settled, as the
    // list does, where the count stood; when no drawn path ends near the
    // result, a second line says why the chart lights none.
    final ended = MarketFinal.read(context, game.member.gameId);
    final asked =
        controller.unreadQuestion ??
        definition ??
        MarketDefinition.forQuestion(game, question);
    final settled = ended == null || asked == null
        ? null
        : settleQuestion(controller, asked, ended);
    final pathNear =
        settled == null ||
        !settled.decided ||
        settledPath(asked!, ended!, paths) != null;
    final selectionRow = Row(
      key: const ValueKey('game-selection-line'),
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 8,
      children: [
        Flexible(
          flex: unread == null && settled == null ? 1 : 3,
          child: Text(
            unread ?? controller.questionLabel,
            style: QuantlayTypography.editorial(context.qlText.headlineSmall!),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (settled != null)
          Flexible(
            flex: 2,
            child: SettledRead(
              settlement: settled,
              style: type.dataMedium,
              pathNear: pathNear,
            ),
          )
        else if (unread != null)
          Flexible(
            flex: 2,
            child: Text(
              'No saved model read for this question',
              key: const ValueKey('game-selection-unread'),
              style: type.caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          )
        else ...[
          Flexible(
            child: Tooltip(
              message: exact
                  ? '${count()} of ${grouped(read.populationCount)}'
                  : '${shares(bounds)} of the saved games',
              child: Text(
                exact ? count() : shares(bounds),
                style: type.dataMedium.copyWith(color: chart.accent),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (exact)
            Text('of ${grouped(read.populationCount)}', style: type.caption),
        ],
        PopupMenuButton<ExplorerQuestion>(
          tooltip: 'Selection controls',
          icon: const Icon(Icons.more_horiz, size: 20),
          onSelected: (q) => controller.choose(q, userInitiated: true),
          itemBuilder: (_) => [
            for (final q in ExplorerQuestion.values)
              if (read.partial!.bounds(q) != null)
                PopupMenuItem(value: q, child: Text(read.questionLabel(q))),
          ],
        ),
      ],
    );
    final selectionLine = pathNear
        ? selectionRow
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              selectionRow,
              Text(
                SettlementWords.noPathNear,
                key: const ValueKey('game-selection-no-path'),
                style: type.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          );
    return GamePathActivity(
      controller: controller,
      child: LayoutBuilder(
        builder: (context, box) {
          final layout = GameFanLayout.of(context, box.maxWidth);
          final compact = QCompact.of(context);
          final pad = QuantlayShapeLibrary.of(context).padding;
          final height = compact
              ? layout.plot.height
              : layout.plot.height +
                    QuantlayChartTheme.fanMetaHeight * layout.scale -
                    pad;
          final plot = SizedBox(
            key: const ValueKey('game-outcome-plot'),
            height: height,
            child: _PublishedGamePlot(
              read: read,
              paths: paths,
              domain: domain,
              selected: selected,
              all: all,
              live: live,
              threshold: threshold,
              building: controller.pathDelivery?.state == PathState.building,
              focus: controller.selectedOrdinal,
            ),
          );
          final fan = _gameOutcomeFan(
            context,
            layout: layout,
            game: game,
            pathCount: paths.length,
            populationCount: read.populationCount,
            shape: shape(),
            chartBlock: [
              if (compact)
                Container(
                  decoration: BoxDecoration(
                    color: QuantlaySurfaces.of(context).band,
                    borderRadius: BorderRadius.circular(
                      QuantlaySurfaces.cardRadius,
                    ),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: plot,
                )
              else
                plot,
              Padding(
                padding: EdgeInsets.only(
                  left: compact ? 0 : QuantlayChartTheme.axisInset,
                ),
                child: LayoutBuilder(
                  builder: (context, box) => compact
                      ? _compactAxisBand(context, box.maxWidth, layout.scale)
                      : SizedBox(
                          height:
                              QuantlayChartTheme.fanAxisHeight * layout.scale,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final i in [0, 1, 2, 4])
                                Positioned(
                                  left:
                                      (trajectoryStations[i == 4 ? 4 : i + 1] +
                                              11.6) /
                                          23.2 *
                                          box.maxWidth -
                                      22,
                                  bottom: pad,
                                  width: 44,
                                  child: Text(
                                    PathWindow.labels[i].toUpperCase(),
                                    textAlign: TextAlign.center,
                                    style: type.metadata,
                                  ),
                                ),
                              if (paths.any((p) => p.overtime))
                                Positioned(
                                  left:
                                      (trajectoryStations[5] + 11.6) /
                                          23.2 *
                                          box.maxWidth -
                                      12,
                                  bottom: pad,
                                  width: 24,
                                  child: Text(
                                    'OT',
                                    textAlign: TextAlign.center,
                                    style: type.metadata,
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ),
            ],
          );
          Widget markets(double height) => GameMarketCarousel(
            controller: controller,
            height: height,
            chartNamesUnread: true,
          );
          return _gameOutcomeLayout(
            context,
            layout: layout,
            fan: fan,
            selectionLine: selectionLine,
            selection: Align(
              alignment: Alignment.topLeft,
              child: selectionLine,
            ),
            comparison: SizedBox(height: 200, child: shape()),
            marketPanel: markets(300 * layout.scale),
            boundedMarket: markets,
            liveRead: live,
            liveQuestionSupported: quickQuestion != null,
            trailing: [
              if (controller.pathDelivery case final delivery?)
                PathDeliveryReadout(delivery: delivery, style: type.caption),
            ],
          );
        },
      ),
    );
  }
}

/// The same score axis and recorded checkpoints as the original Games fan.
/// Display paths can be inspected but cannot become population counts.
class _PublishedGamePlot extends StatelessWidget {
  const _PublishedGamePlot({
    required this.read,
    required this.paths,
    required this.domain,
    required this.selected,
    required this.all,
    this.live,
    this.threshold,
    this.building = false,
    this.focus,
  });
  final GameCardRead read;
  final List<ExplorerPath> paths;
  final (double, double) domain;
  final Set<int> selected;
  final bool all, building;
  final LiveGameRead? live;
  final double? threshold;

  /// The one path picked out, as a settled question's result is.
  final int? focus;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = QCompact.of(context), game = read.identity;
      final inset = compact ? 0.0 : QuantlayChartTheme.axisInset;
      final (low, high) = domain;
      double y(num value) => (high - value) / (high - low) * box.maxHeight;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (final value in [high, if (low < 0 && high > 0) 0, low])
            Positioned(
              left: compact ? 8 : 0,
              top: (y(value) - 6).clamp(0.0, box.maxHeight - 14),
              child: Text(
                '${value > 0 ? '+' : ''}${value.round()}',
                style: context.qlType.metadata,
              ),
            ),
          Positioned(
            left: inset,
            right: 0,
            top: 0,
            bottom: 0,
            child: Semantics(
              key: const ValueKey('game-outcome-paths'),
              image: true,
              label:
                  '${paths.length} recorded display paths. ${game.homeCode} ahead above zero; ${game.awayCode} ahead below.',
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final population = RecordedPathPopulation.of(
                    paths,
                    ExplorerMetric.margin,
                  );
                  return RecordedPathField(
                    bundle: game,
                    complete: false,
                    lanes: [
                      RecordedPathLane(
                        population,
                        Rect.fromLTRB(
                          .6 / 23.2 * bounds.maxWidth,
                          0,
                          22.6 / 23.2 * bounds.maxWidth,
                          bounds.maxHeight,
                        ),
                        domain,
                        stations: trajectoryStations,
                      ),
                    ],
                    matching: all ? null : selected,
                    detailFor: (probe) =>
                        'Saved summary: ${read.partial!.checkpointReadout(probe.station, probe.value, ExplorerMetric.margin)}',
                    onOpen: (_) {},
                    child: PathDraw(
                      snapshot: game.snapshotKey,
                      count: paths.length,
                      selection: Object.hash(all, Object.hashAll(selected)),
                      builder: (_, reveal, _) => CustomPaint(
                        painter: _GameReadPathPainter(
                          paths: paths,
                          domain: domain,
                          selected: selected,
                          all: all,
                          palette: QuantlayRenderPalette.chart(context),
                          live: live,
                          reveal: reveal,
                          building: building,
                          focus: focus,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            left: inset, right: 0, top: 0, bottom: 0,
            child: IgnorePointer(child: CustomPaint(
              painter: _OutcomeGuides(
                RecordedPathPopulation.of(paths, ExplorerMetric.margin),
                domain, QuantlayChartTheme.of(context).rule,
                compact ? QuantlayChartTheme.of(context).accent : context.qlScheme.onSurface,
              ),
            )),
          ),
          if (!compact) ...[
            Positioned(
              left: inset + 12,
              top: 0,
              child: Text(
                '${game.home.toUpperCase()} AHEAD',
                style: context.qlType.kicker,
              ),
            ),
            Positioned(
              left: inset + 12,
              bottom: 0,
              child: Text(
                '${game.away.toUpperCase()} AHEAD',
                style: context.qlType.kicker,
              ),
            ),
          ],
          if (threshold != null)
            _outcomeThresholdLabel(context, game: game, threshold: threshold!,
              y: y(threshold!), height: box.maxHeight),
          if (threshold != null)
            Positioned(
              left: inset,
              right: 0,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ThresholdPainter(
                    y(threshold!),
                    QuantlayChartTheme.of(context).accent,
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Uses the original Games stations, including regulation and overtime. Live
/// conditioning changes opacity, never the stored trajectory or its endpoint.
class _GameReadPathPainter extends CustomPainter {
  const _GameReadPathPainter({
    required this.paths,
    required this.domain,
    required this.selected,
    required this.all,
    required this.palette,
    this.live,
    this.reveal = 1,
    this.building = false,
    this.focus,
  });
  final List<ExplorerPath> paths;
  final (double, double) domain;
  final Set<int> selected;
  final bool all, building;
  final QuantlayRenderPalette palette;
  final LiveGameRead? live;
  final double reveal;
  final int? focus;

  @override
  void paint(Canvas canvas, Size size) {
    double x(int station) =>
        (trajectoryStations[station] + 11.6) / 23.2 * size.width;
    double y(num value) =>
        (domain.$2 - value) / (domain.$2 - domain.$1) * size.height;
    final weights = <int, double>{
      if (live != null)
        for (var i = 0; i < live!.paths.length; i++)
          live!.paths[i].ordinal: live!.support.weights[i],
    };
    for (final (index, p) in paths.indexed) {
      final lit = !all && selected.contains(p.ordinal);
      final weight = weights[p.ordinal] ?? 1;
      final fraction = (weight * 5).ceil().clamp(0, 5) / 5;
      final progress = PathDraw.progress(reveal, index, paths.length);
      final path = Path()..moveTo(x(0), y(0));
      var previous = Offset(x(0), y(0));
      for (var station = 1; station <= (p.overtime ? 5 : 4); station++) {
        final portion = (progress * 5 - (station - 1)).clamp(0.0, 1.0);
        if (portion == 0) break;
        final next = Offset(x(station), y(p.margin[station - 1]));
        final end = Offset.lerp(previous, next, portion)!;
        path.lineTo(end.dx, end.dy);
        previous = next;
      }
      final ink = fraction == 0
          ? palette.pathDimmed
          : lit
          ? palette.pathSelected
          : palette.pathDefault;
      final alpha =
          (fraction == 0
              ? .1
              : palette.pathOpacity(lit: lit, all: all) * fraction) *
          (building ? .4 : 1);
      canvas.drawPath(
        path,
        Paint()
          ..color = ink.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = palette.pathWidth(),
      );
    }
    // The focused path over the rest, as the full fan draws its selection:
    // the selection's ink when it meets the question, the context ink when
    // it does not, a dot at each checkpoint. Drawn whole, never behind the
    // draw clock.
    final focused = paths.where((p) => p.ordinal == focus).firstOrNull;
    if (focused != null) {
      final lit = !all && selected.contains(focused.ordinal);
      final ink = lit ? palette.pathSelected : palette.pathDefault;
      final points = [
        Offset(x(0), y(0)),
        for (var station = 1; station <= (focused.overtime ? 5 : 4); station++)
          Offset(x(station), y(focused.margin[station - 1])),
      ];
      canvas.drawPath(
        Path()..addPolygon(points, false),
        Paint()
          ..color = ink.withValues(
            alpha: ink.a * palette.pathOpacity(lit: lit, focus: true),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = palette.pathWidth(focus: lit),
      );
      for (final point in points) {
        canvas.drawCircle(point, 2, Paint()..color = ink);
      }
    }
    final current = live;
    if (current == null || !current.live) return;
    final now = x(0) + (x(4) - x(0)) * current.progress.clamp(0.0, 1.0);
    final actual = Path()..moveTo(x(0), y(0));
    for (var k = 0; k <= current.completed && k < 4; k++) {
      if (x(k + 1) > now) break;
      actual.lineTo(x(k + 1), y(current.game.margin[k]));
    }
    actual.lineTo(now, y(current.marginNow));
    canvas.drawPath(
      actual,
      Paint()
        ..color = palette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      Offset(now, y(current.marginNow)),
      4,
      Paint()..color = palette.ground,
    );
    canvas.drawCircle(
      Offset(now, y(current.marginNow)),
      4,
      Paint()
        ..color = palette.pathSelected
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_GameReadPathPainter old) =>
      old.paths != paths ||
      old.domain != domain ||
      old.selected != selected ||
      old.all != all ||
      old.palette != palette ||
      old.live != live ||
      old.reveal != reveal ||
      old.building != building ||
      old.focus != focus;
}
