import '../../widgets/reveal_expansion.dart';
import '../walkthrough/reading_guide.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/editorial_value.dart';
import '../../widgets/tactile_finish.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/finding_threshold_ladder.dart' show bookPrice;
import '../explorer/odds.dart';
import '../live/live_feed.dart';
import '../state/state_words.dart';
import 'analyst_controller.dart';

/// The compact answer to "what chance does Quantlay assign, and what does the
/// available price imply?". The selected outcome and its model chance lead;
/// the equivalent odds translate it beneath; one 0–100% scale carries the
/// model's point and, when an exactly matching quote exists, the quote's
/// unadjusted implied chance beside it, with the difference in words.
///
/// The chance is the retained population's own count for this exact
/// question over its full size, unrounded until it is shown. No quote is
/// ever substituted from a nearby line. The book's price is the one the
/// threshold curve reads; without one the panel says nothing about a price,
/// since the curve's overlay words that state.
class WorkspaceMarket extends StatelessWidget {
  const WorkspaceMarket({
    super.key,
    required this.controller,
    this.interactive = true,
    this.answer,
    this.onReadout,
    this.onBuild,
  });
  final ExplorerController controller;
  final bool interactive;
  final WorkspaceAnswer? answer;

  /// Opens the shared market brief on this exact selection.
  final VoidCallback? onReadout, onBuild;

  static String percent(double value) => '${(value * 100).toStringAsFixed(1)}%';

  /// Whether [quote], perhaps pinned to an answer, is still the book's price
  /// as the curve reads it now.
  static bool _isBook(ExplorerPrice quote, ExplorerPrice? book) =>
      book != null &&
      quote.gameId == book.gameId &&
      quote.forecastDigest == book.forecastDigest &&
      quote.question == book.question &&
      quote.source == book.source &&
      quote.american == book.american &&
      quote.quotedAt == book.quotedAt;

  /// The outcome, named as the quick outcomes name it, in full, at the
  /// game's own lines: "Total over 42.5", "Kansas City by 3+".
  static String outcomeTitle(ExplorerBundle b, ExplorerQuestion q) =>
      switch (q) {
        ExplorerQuestion.over => b.questionLabel(q),
        ExplorerQuestion.awayWin => '${b.away} wins',
        ExplorerQuestion.homeWin => '${b.home} wins',
        _ => switch (b.lines.margin) {
          final m? => '${m.home ? b.home : b.away} by ${m.by}+',
          null => b.questionLabel(q),
        },
      };

  /// The offered line and its scope: `KC −2.5 · Full game · Includes OT`.
  static String scopeLine(ExplorerBundle b, ExplorerMarketDefinition d) {
    String number(num v) =>
        v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    final line = switch (d.outcome) {
      'home_margin_at_least' => '${b.homeCode} −${number(d.line!.abs())}',
      'away_margin_at_least' => '${b.awayCode} −${number(d.line!.abs())}',
      'total_over' => 'Over ${number(d.line!)}',
      'home_win' => '${b.homeCode} to win',
      _ => '${b.awayCode} to win',
    };
    return [
      line,
      if (d.period == 'full_game') 'Full game',
      if (d.includesOvertime) 'Includes OT',
    ].join(' · ');
  }

  /// The one factual sentence under the scale. The difference is model
  /// percentage minus unadjusted implied percentage, in percentage points,
  /// from unrounded values; a quote that is no longer current keeps its
  /// date and gets no comparison. Without a quote there is no sentence.
  static String? status({
    required bool selected,
    required double chance,
    required ExplorerPrice? quote,
    required bool stale,
  }) {
    if (!selected) return 'Select an outcome to see its chance.';
    if (quote == null) return null;
    final who = quote.hypothetical ? 'Your example' : quote.source;
    final price = americanLabel(quote.american);
    if (stale) {
      return '$who quoted $price on ${feedTime(quote.quotedAt!)}; that quote '
          'is not current. Quantlay’s estimate stands on its own.';
    }
    final implied = quote.impliedChance;
    final gap = (chance - implied) * 100;
    final compared = gap.abs() < .05
        ? 'the same'
        : '${gap.abs().toStringAsFixed(1)} percentage points '
              '${gap > 0 ? 'above' : 'below'} that';
    return '$who $price implies ${percent(implied)} before the bookmaker’s '
        'margin. Quantlay is $compared.';
  }

  @override
  Widget build(BuildContext context) {
    final text = context.qlText;
    if (answer == null && controller.market.hasApplied) {
      final result = controller.market.result!;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text('Market & model', style: text.titleLarge),
          Text(controller.questionLabel, style: text.titleMedium),
          Text(
            result.chance == null
                ? 'Chance unavailable'
                : '${percent(result.chance!)} of eligible retained games match',
            style: text.bodyLarge,
          ),
          Text(
            '${grouped(result.count)} / ${grouped(result.denominator)} · ${result.basis}',
            style: text.labelMedium,
          ),
          Text(
            result.query.clauses.length != 1 || result.query.population != null
                ? 'No verified sportsbook price for this exact combination is connected.'
                : controller.market.quoteStatus(
                    result.query.clauses.single,
                    DateTime.now(),
                  ),
            style: text.bodySmall,
          ),
          if (onReadout != null)
            TextButton(
              onPressed: onReadout,
              child: const Text('View matches and price context'),
            ),
        ],
      );
    }
    final b = answer?.bundle ?? controller.bundle!,
        q = answer?.question ?? controller.question;
    // The book's price as the curve reads it now. The reader's example
    // stands in front of it, and an answer keeps the quote it was given.
    final book = bookPrice(
      controller,
      answer == null ? controller.comparisonQuestion : q,
    );
    final quote = answer == null
        ? controller.comparisonPrice ?? book
        : answer!.quote;
    // The outcome at the game's own line; all games, or a question the game
    // has no line for, selects none.
    final definition = ExplorerMarketDefinition.forQuestion(b, q);
    final selected = definition != null;
    // The authority: this game's retained population, this exact question,
    // unrounded until it is shown.
    final count = b.countFor(q), population = b.populationCount;
    final chance = count / population;
    final odds = equivalentAmericanOdds(chance);
    final feed = QuantlayLiveScope.maybeOf(context);
    // The book's price as the curve reads it now is dated, never stale; any
    // other quote ages by the feed's freshness.
    final stale =
        quote != null &&
        !_isBook(quote, book) &&
        !quote.hypothetical &&
        quote.quotedAt != null &&
        feed != null &&
        feed.clock().difference(quote.quotedAt!) > feed.freshFor;
    final family = q == ExplorerQuestion.over
        ? 2
        : q == ExplorerQuestion.homeBySeven
        ? 1
        : 0;
    final choices = [
      ExplorerQuestion.homeWin,
      ExplorerQuestion.homeBySeven,
      ExplorerQuestion.over,
    ];
    // Where the outcome's line comes from, when it asks at one.
    final lineSource = switch (q) {
      ExplorerQuestion.over => LineWords.source(b.lines.total),
      ExplorerQuestion.homeBySeven => LineWords.source(b.lines.margin),
      _ => null,
    };
    final quiet = text.bodySmall!.copyWith(
      color: context.qlScheme.onSurfaceVariant,
    );
    final statusLine = status(
      selected: selected,
      chance: chance,
      quote: quote,
      stale: stale,
    );
    final summary = selected
        ? '${outcomeTitle(b, q)}: Quantlay chance ${percent(chance)}'
              '${odds == null ? '' : ', equivalent odds ${americanLabel(odds)}'}.'
              '${statusLine == null ? '' : ' $statusLine'}'
        : statusLine!;

    Widget label(String value) => Text(value, style: text.bodySmall);

    return ReadingRegion(
      topic: ReadingTopics.market,
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 380;
          final bounded = box.hasBoundedHeight;
          final head = <Widget>[
            Semantics(label: summary, child: const SizedBox.shrink()),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 12,
              children: [
                Expanded(child: Text('Market & model', style: text.titleLarge)),
                const ReadingHelp(topic: ReadingTopics.marketAnswer),
                if (selected)
                  Flexible(
                    child: Text(
                      '${b.awayCode} at ${b.homeCode} · ${const ['Win', 'Spread', 'Total'][family]}',
                      textAlign: TextAlign.end,
                      style: text.labelSmall,
                    ),
                  ),
              ],
            ),
            if (interactive) ...[
              const SizedBox(height: 14),
              // The families are the named selection; the two arrows that used
              // to cycle them silently are gone.
              TactileSegmentedButton<int>(
                showSelectedIcon: false,
                // The spread and the total ask at the game's own lines, and
                // are not offered without one.
                segments: [
                  const ButtonSegment(value: 0, label: Text('Win')),
                  if (b.asks(ExplorerQuestion.homeBySeven))
                    const ButtonSegment(value: 1, label: Text('Spread')),
                  if (b.asks(ExplorerQuestion.over))
                    const ButtonSegment(value: 2, label: Text('Total')),
                ],
                selected: {family},
                onSelectionChanged: (v) =>
                    controller.choose(choices[v.single], userInitiated: true),
              ),
              if (family == 0) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final win in [
                      ExplorerQuestion.awayWin,
                      ExplorerQuestion.homeWin,
                    ])
                      ChoiceChip(
                        key: ValueKey('market-side-${win.name}'),
                        label: Text(
                          win == ExplorerQuestion.homeWin
                              ? b.homeCode
                              : b.awayCode,
                        ),
                        selected: q == win,
                        onSelected: (_) =>
                            controller.choose(win, userInitiated: true),
                      ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 18),
            Text(
              selected
                  ? outcomeTitle(b, q)
                  : 'Choose a Win, Spread or Total outcome.',
              key: const ValueKey('market-outcome'),
              style: text.titleMedium,
            ),
            if (selected) ...[
              const SizedBox(height: 4),
              Text(scopeLine(b, definition), style: quiet),
              const SizedBox(height: 18),
              // The chance leads; the odds translate it. Each number sits under
              // its own name, and the names read in that order.
              Flex(
                direction: narrow ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: narrow
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                children: [
                  Expanded(
                    flex: narrow ? 0 : 1,
                    child: MergeSemantics(
                      child: Column(
                        key: const ValueKey('market-chance'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label('Quantlay chance'),
                          EditorialValue(
                            value: percent(chance),
                            style: text.displaySmall!,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (narrow) const SizedBox(height: 12),
                  MergeSemantics(
                    child: Column(
                      key: const ValueKey('market-odds'),
                      crossAxisAlignment: narrow
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.end,
                      children: [
                        label('Equivalent odds'),
                        EditorialValue(
                          value: odds == null ? '—' : americanLabel(odds),
                          style: text.headlineSmall!,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ProbabilityScale(
                chance: chance,
                quote: stale ? null : quote?.impliedChance,
                quoteName: quote == null
                    ? null
                    : quote.hypothetical
                    ? 'Your example'
                    : quote.source,
                summary: summary,
              ),
              const SizedBox(height: 8),
            ] else
              const SizedBox(height: 12),
            if (statusLine != null)
              Text(
                statusLine,
                key: const ValueKey('market-status'),
                style: text.bodySmall,
              ),
            if (onBuild != null && selected)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onBuild,
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('Add to build'),
                ),
              ),
            if (onReadout != null && selected) ...[
              const SizedBox(height: 4),
              // The page's own link form, whose label wraps at large text.
              Align(
                alignment: Alignment.centerLeft,
                child: ActionLink(
                  'Explore this outcome',
                  key: const ValueKey('market-explore'),
                  onTap: onReadout!,
                ),
              ),
            ],
          ];
          final foot = <Widget>[
            const SizedBox(height: 14),
            Text(
              'Forecast saved ${b.dateLabel} · ${b.timeLabel}',
              style: text.labelSmall,
            ),
            if (selected)
              KeyedSubtree(
                // Keep the disclosure's boolean state separate from an enclosing
                // conversation viewport's stored scroll offset.
                key: PageStorageKey(
                  'market-sources:${answer?.id ?? b.snapshotKey}:${q.name}',
                ),
                child: QExpansionTile(
                  key: const ValueKey('market-sources'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  title: Text('Sources & rules', style: text.labelLarge),
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Text(
                          'Outcome · ${definition.scopeLabel}',
                          style: quiet,
                        ),
                        if (lineSource != null)
                          Text('Line · $lineSource', style: quiet),
                        Text(
                          'Chance · ${grouped(count)} of ${grouped(population)} '
                          'retained games · unconditional, fixed personnel',
                          style: quiet,
                        ),
                        Text(
                          'Equivalent odds · the odds corresponding to Quantlay’s '
                          'estimated chance. This is not a sportsbook offer.'
                          '${odds == null ? ' A chance of 0% or 100% has no finite price.' : ''}',
                          style: quiet,
                        ),
                        if (quote != null)
                          Text(
                            quote.hypothetical
                                ? 'Example price · ${americanLabel(quote.american)}, '
                                      'your entry; not a quote from any sportsbook.'
                                : 'Quote · ${quote.source} ${americanLabel(quote.american)}'
                                      ' · ${feedTime(quote.quotedAt!)} · implied chance '
                                      'before the bookmaker’s margin'
                                      '${stale ? ' · not current' : ''}',
                            style: quiet,
                          ),
                        Text(
                          'Forecast · ${b.member.gameId} · '
                          '${b.member.digest.substring(0, math.min(12, b.member.digest.length))}…',
                          style: quiet,
                        ),
                        if (interactive)
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton(
                                key: const ValueKey('market-example'),
                                onPressed: () => _examplePrice(context),
                                child: Text(
                                  quote?.hypothetical == true
                                      ? 'Change the example price'
                                      : 'Try an example price',
                                ),
                              ),
                              if (quote?.hypothetical == true)
                                TextButton(
                                  key: const ValueKey('market-example-clear'),
                                  onPressed: controller.clearExamplePrice,
                                  child: const Text('Remove the example'),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ];
          return Column(
            mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...head,
              // When the row gives this panel more height than it needs, the
              // provenance takes the foot rather than leaving a blank below it.
              if (bounded) const Spacer(),
              ...foot,
            ],
          );
        },
      ),
    );
  }

  /// An example price is a teaching device: it draws the second mark and the
  /// comparison, is named as the reader's own, and never becomes a quote.
  Future<void> _examplePrice(BuildContext context) async {
    final current = controller.comparisonPrice;
    final value = await showDialog<int>(
      context: context,
      builder: (context) => _ExamplePriceDialog(
        initial: current?.hypothetical == true ? current!.american : null,
      ),
    );
    if (value != null && validAmericanOdds(value)) {
      controller.setExamplePrice(value);
    }
  }
}

/// The example price's own dialog, so its field's controller lives and dies
/// with it rather than with the caller.
class _ExamplePriceDialog extends StatefulWidget {
  const _ExamplePriceDialog({this.initial});
  final int? initial;
  @override
  State<_ExamplePriceDialog> createState() => _ExamplePriceDialogState();
}

class _ExamplePriceDialogState extends State<_ExamplePriceDialog> {
  late final input = TextEditingController(
    text: widget.initial == null ? '' : americanLabel(widget.initial!),
  );
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  int? get parsed =>
      int.tryParse(input.text.trim().replaceAll('−', '-').replaceAll('+', ''));

  void submit() {
    final odds = parsed;
    if (odds == null || !validAmericanOdds(odds)) {
      setState(() => error = 'Use +100 or greater, or −100 or lower.');
    } else {
      Navigator.pop(context, odds);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Try an example price'),
    // A dialog measures its content's intrinsic width; a text field has
    // none, so the content is given one.
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Text(
            'American odds, as a sportsbook would list them. The example is '
            'yours: it is compared with Quantlay’s chance and never shown as '
            'a quote.',
            style: context.qlText.bodyMedium,
          ),
          TextField(
            key: const ValueKey('market-example-input'),
            controller: input,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            decoration: InputDecoration(
              labelText: 'Example price',
              hintText: '+200 or −150',
              errorText: error,
            ),
            onSubmitted: (_) => submit(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: submit, child: const Text('Use example')),
    ],
  );
}

/// One shared 0–100% scale: a filled circle for Quantlay's chance and, when
/// there is an exactly matching quote, an outlined diamond for its
/// unadjusted implied chance, each named directly. The domain is fixed so a
/// small difference stays small; the ends are padded so 0% and 100% stay
/// visible; two names that would collide take separate lanes rather than
/// moving a point. Nothing is drawn for a quote that does not exist.
class ProbabilityScale extends StatelessWidget {
  const ProbabilityScale({
    super.key,
    required this.chance,
    this.quote,
    this.quoteName,
    required this.summary,
  });
  final double chance;
  final double? quote;
  final String? quoteName;
  final String summary;

  static const height = 100.0;

  @override
  Widget build(BuildContext context) => Semantics(
    label: summary,
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: chance.clamp(0, 1)),
        duration: context.qlMotion,
        curve: Curves.easeOutCubic,
        builder: (context, shown, _) => CustomPaint(
          key: const ValueKey('market-scale'),
          size: const Size(double.infinity, height),
          painter: _ScalePainter(
            chance: shown,
            quote: quote?.clamp(0, 1),
            quoteName: quoteName,
            model: context.qlColors.simulation,
            quoteColor: context.qlColors.marketQuote,
            axis: context.qlScheme.outlineVariant,
            surface: QuantlayColors.paperOf(context.qlScheme),
            name: context.qlText.labelMedium!,
            tick: context.qlText.labelSmall!,
            direction: Directionality.of(context),
          ),
        ),
      ),
    ),
  );
}

class _ScalePainter extends CustomPainter {
  const _ScalePainter({
    required this.chance,
    required this.quote,
    required this.quoteName,
    required this.model,
    required this.quoteColor,
    required this.axis,
    required this.surface,
    required this.name,
    required this.tick,
    required this.direction,
  });
  final double chance;
  final double? quote;
  final String? quoteName;
  final Color model, quoteColor, axis, surface;
  final TextStyle name, tick;
  final TextDirection direction;

  static const pad = 8.0, axisY = 48.0, radius = 6.0;

  /// Names sit above the axis; a quote name that would collide with the
  /// model's goes beneath it instead, above the ticks, so no leader crosses
  /// a name and no point moves.
  static const nameLane = 18.0, belowLane = 12.0, tickLane = 34.0;

  TextPainter _text(String value, TextStyle style) => TextPainter(
    text: TextSpan(text: value, style: style),
    textDirection: direction,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final left = pad, right = size.width - pad, span = right - left;
    double x(double p) => left + span * p;
    // The axis and its ticks.
    final axisPaint = Paint()
      ..color = axis
      ..strokeWidth = 1;
    canvas.drawLine(Offset(left, axisY), Offset(right, axisY), axisPaint);
    for (final (p, label) in [(0.0, '0%'), (.5, '50%'), (1.0, '100%')]) {
      final tx = x(p);
      canvas.drawLine(Offset(tx, axisY), Offset(tx, axisY + 4), axisPaint);
      final t = _text(label, tick);
      final dx = (tx - t.width / 2).clamp(0.0, size.width - t.width);
      t.paint(canvas, Offset(dx, axisY + tickLane));
      t.dispose();
    }
    // Names above the axis: the model's in the lower lane, the quote's in
    // the same lane when there is room and the upper lane when there is not.
    final modelLabel = _text(
      'Quantlay · ${WorkspaceMarket.percent(chance)}',
      name,
    );
    final mx = x(chance);
    final modelDx = (mx - modelLabel.width / 2).clamp(
      0.0,
      size.width - modelLabel.width,
    );
    modelLabel.paint(canvas, Offset(modelDx, nameLane));
    canvas.drawLine(
      Offset(mx, nameLane + modelLabel.height + 2),
      Offset(mx, axisY - radius - 2),
      axisPaint,
    );
    if (quote != null) {
      final qx = x(quote!);
      final quoteLabel = _text(
        '${quoteName ?? 'Quote'} · ${WorkspaceMarket.percent(quote!)}',
        name,
      );
      final wanted = (qx - quoteLabel.width / 2).clamp(
        0.0,
        size.width - quoteLabel.width,
      );
      final collides =
          (wanted < modelDx + modelLabel.width + 8) &&
          (modelDx < wanted + quoteLabel.width + 8);
      if (collides) {
        final lane = axisY + belowLane;
        quoteLabel.paint(canvas, Offset(wanted, lane));
        canvas.drawLine(
          Offset(qx, axisY + radius + 3),
          Offset(qx, lane - 2),
          axisPaint,
        );
      } else {
        quoteLabel.paint(canvas, Offset(wanted, nameLane));
        canvas.drawLine(
          Offset(qx, nameLane + quoteLabel.height + 2),
          Offset(qx, axisY - radius - 2),
          axisPaint,
        );
      }
      quoteLabel.dispose();
      // An outlined diamond, filled with the surface so it stays legible
      // when it sits on the model's circle.
      final d = radius + 1;
      final diamond = Path()
        ..moveTo(qx, axisY - d)
        ..lineTo(qx + d, axisY)
        ..lineTo(qx, axisY + d)
        ..lineTo(qx - d, axisY)
        ..close();
      canvas.drawPath(diamond, Paint()..color = surface);
      canvas.drawPath(
        diamond,
        Paint()
          ..color = quoteColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    canvas.drawCircle(Offset(mx, axisY), radius, Paint()..color = model);
    modelLabel.dispose();
  }

  @override
  bool shouldRepaint(_ScalePainter old) =>
      old.chance != chance ||
      old.quote != quote ||
      old.quoteName != quoteName ||
      old.model != model ||
      old.quoteColor != quoteColor ||
      old.axis != axis ||
      old.surface != surface ||
      old.name != name ||
      old.tick != tick;
}
