import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';

import '../../theme.dart';
import 'reading_topics.dart';
export 'reading_topics.dart';

/// A card's reading region: the card itself, with its ⓘ overlaid in the
/// corner when the card does not seat one of its own.
class ReadingRegion extends StatelessWidget {
  const ReadingRegion({
    super.key,
    required this.topic,
    required this.child,
    this.overlayHelp = false,
  });
  final ReadingTopic topic;
  final Widget child;
  final bool overlayHelp;
  @override
  Widget build(BuildContext context) => overlayHelp
      ? Stack(
          children: [
            child,
            Positioned(bottom: 4, right: 4, child: ReadingHelp(topic: topic)),
          ],
        )
      : child;
}

class ReadingHelp extends StatelessWidget {
  const ReadingHelp({super.key, required this.topic, this.extra = const []});
  final ReadingTopic topic;

  /// Rows this card reads from its own data (a range with its numbers),
  /// after the topic's own.
  final List<QCompactGuideRow> extra;
  @override
  Widget build(BuildContext context) {
    return QInfoButton(
      title: topic.title,
      // The card's own guide, part by part. A topic without one keeps the
      // general pair.
      rows: [
        ...readingGuideRows[topic.id] ??
            [
              QCompactGuideRow(
                figure: QFlowFigure.count,
                title: 'Read the evidence',
                copy: topic.meaning,
              ),
              QCompactGuideRow(
                figure: QFlowFigure.claim,
                title: 'Explore the question',
                copy: topic.action,
              ),
            ],
        ...extra,
      ],
    );
  }
}

class ReadingReplay extends StatelessWidget {
  const ReadingReplay({super.key});
  @override
  Widget build(BuildContext context) => TextButton.icon(
    // The page's top-level guide: one modal shared across the pages, the
    // same steps the compact sheet shows.
    onPressed: () => showQuantlayGuide(context),
    icon: const Icon(Icons.info_outline, size: QuantlayInfoTokens.inlineIconSize),
    label: Text('$quantlayGuideLabel · ${quantlayGuideRows.length} steps'),
  );
}

/// The sky's rows, shared by the desktop header's ⓘ and the phone band's:
/// the same sky, the same words. Only the chips are the header's alone.
const _skyTime = QCompactGuideRow(
  figure: QFlowFigure.skyStages,
  title: 'Left to right is time',
  copy:
      'Each stage of the forecast window, from kickoff on, takes its share of the width.',
);
const _skyChips = QCompactGuideRow(
  figure: QFlowFigure.stageChips,
  title: 'The chips are the stages',
  copy:
      'The current stage is filled and later ones are dashed. Tap a chip, or use the arrow keys, to hold a stage.',
);
const _skyMarks = QCompactGuideRow(
  figure: QFlowFigure.skyMarks,
  title: 'Marks and seam draw the weather',
  copy:
      'Sun, cloud, rain, snow, wind and fog appear in their stage; the seam’s wave grows with severity.',
);
const _skyWords = QCompactGuideRow(
  figure: QFlowFigure.skyWords,
  title: 'The words are the reading',
  copy:
      'Roof state and kickoff temperature, then whether the weather holds: one word when it does, the moment when it changes, both ends when it drifts.',
);
const _skyNotScore = QCompactGuideRow(
  figure: QFlowFigure.skyNotScore,
  title: 'Conditions, not a score',
  copy:
      'The sky describes the venue’s weather. It does not predict the result.',
);

/// What each card's ⓘ explains, one row per part it draws or does: the part
/// drawn, named and read. Every row was checked against its card; no figure
/// repeats on a page. A topic without rows falls back to its meaning and
/// action.
const readingGuideRows = <String, List<QCompactGuideRow>>{
  // The phone's band is the header's sky without its chips.
  'reading.skyBand': [_skyTime, _skyMarks, _skyWords, _skyNotScore],
  'reading.sky': [_skyTime, _skyChips, _skyMarks, _skyWords, _skyNotScore],
  // The week's hero field and the Games fan: how each chart is read.
  'reading.heroLive': [
    QCompactGuideRow(
      figure: QFlowFigure.savedNow,
      title: 'Saved beside live',
      copy:
          'Saved · At kickoff is the forecast’s share before the game. Live · From this state is the share among the saved games that pass through the game as it stands; a dash means that share can’t be read yet.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.fanLines,
      title: 'The paths from kickoff',
      copy:
          'The saved games run from kickoff to the final. The ones that still match the game are drawn heavier, and the mark is where the game stands now.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.coreBars,
      title: 'What the live read rests on',
      copy:
          'The bars count the saved games shown, those compatible with the score, and the effective sample the live share is drawn from.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.settle,
      title: 'What settles',
      copy:
          'The result settles against the saved share at kickoff, never the live one.',
    ),
  ],
  'reading.heroField': [
    QCompactGuideRow(
      figure: QFlowFigure.fieldSides,
      title: 'Each side is one team’s wins',
      copy:
          'Games a team won run in from its side and meet at the final in the centre; ties sit on the centre line.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.litPaths,
      title: 'Colour is the question',
      copy:
          'The games that answer the chosen question are drawn in colour; the rest stay grey.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.bigShare,
      title: 'The number is their share',
      copy: 'Of all the saved games, with the count beneath it.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.hatchFew,
      title: 'Hatching means few',
      copy: 'Where fewer than 10 saved games pass, the field is hatched.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.pointCount,
      title: 'Point for the count',
      copy:
          'Hover over the field for the exact saved count there, or open a checkpoint to see its games.',
    ),
  ],
  'reading.fan': [
    QCompactGuideRow(
      figure: QFlowFigure.fanLines,
      title: 'One line, one game',
      copy:
          'Each line is a saved game’s score margin from kickoff through Q1, the half and Q3 to the final.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.homeAbove,
      title: 'Above zero, the home side leads',
      copy: 'The home team is ahead above the centre line, the away team below.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.typicalLine,
      title: 'The solid line is the middle',
      copy:
          'It joins the middle of the selected games at each checkpoint; dashed is the baseline when you compare.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.shapeSide,
      title: 'The shape is how it ended',
      copy:
          'Its bars count every saved game’s final margin, with the selection inside them.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.dragWindow,
      title: 'Keep a window',
      copy:
          'Drag a range at a checkpoint to keep only the games that pass through it.',
    ),
  ],
  'reading.density': [
    QCompactGuideRow(
      figure: QFlowFigure.densityCurve,
      title: 'The shape is how games ended',
      copy: 'It counts where every saved game finished, by final margin.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.lineAcross,
      title: 'A question is a line across it',
      copy:
          'Each question settled at the final is a line on the shape; drag it and both columns recount.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.savedNow,
      title: 'Saved beside live',
      copy:
          'Saved is the share of saved games that answer it. Live joins while the game is played: the share among the saved games that pass through the game as it stands.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.clockMark,
      title: 'The clock needs the whole game',
      copy:
          'A question the final shape cannot answer carries the clock; tap it to read it over time.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.rangeShare,
      title: 'A summary reads as ranges',
      copy:
          'For a game published as a summary, each share is a range and the unresolved part is stated.',
    ),
  ],
  'reading.distribution': [
    QCompactGuideRow(
      figure: QFlowFigure.coreBars,
      title: 'The central 90%',
      copy:
          'Bars count the saved games from P5 to P95; the rest wait under Blowouts & ties.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.insideBars,
      title: 'The question sits inside',
      copy: 'The saved games that answer the question are drawn inside the bars.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.medianTick,
      title: 'The long tick is the middle',
      copy: 'Half the saved games fall either side of it.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.weekScale,
      title: 'This game or its week',
      copy:
          'Switch the scale to set this game on the same axis as the rest of its week.',
    ),
  ],
  'reading.timeView': [
    QCompactGuideRow(
      figure: QFlowFigure.fanLines,
      title: 'Time, drawn out',
      copy:
          'The fan full screen: each line is a saved game from kickoff to the final.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.shapeSide,
      title: 'The shape at the edge',
      copy: 'The final margins stay at the right, on the fan’s own axis.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.lineAcross,
      title: 'One line across both',
      copy:
          'The line you set runs across the fan and the shape, so both read the same question.',
    ),
  ],
  'reading.players': [
    QCompactGuideRow(
      figure: QFlowFigure.portraitArc,
      title: 'The arc is the chance',
      copy:
          'Its length is the share of saved games that cleared the line printed with the name; for an under line, the share that stayed below it.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.perHundred,
      title: 'N / 100 is the same count',
      copy: 'Each player’s figure gives that share per 100 simulated games.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.clubColour,
      title: 'Colour names the club',
      copy:
          'The team’s colour marks each portrait’s club. It is not part of the reading.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.playerRange,
      title: 'Open a player',
      copy:
          'Their distribution, threshold and recorded role. Compare players on the same statistic and line.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.roster,
      title: 'Every player',
      copy: 'All players lists the whole roster, grouped by team.',
    ),
  ],
  'reading.attack': [
    QCompactGuideRow(
      figure: QFlowFigure.runLanes,
      title: 'Runs by lane',
      copy:
          'Bars are the team’s share of carries in each lane, left to right. Outlines below are the opponent’s share faced.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.passDepth,
      title: 'Passes by depth',
      copy:
          'Bars to the right are the share of targets at each depth; outlines to the left are the opponent’s share faced.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.attackSample,
      title: 'Recorded, not forecast',
      copy:
          'The rates come from the recorded season named above them. They are context, not a new forecast.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.withBall,
      title: 'Choose the team with the ball',
      copy:
          'The team chips switch sides. Tap a chart to open that lane or depth in the attack brief.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.dottedFigures,
      title: 'Check every figure',
      copy:
          'Figures in The Read are underlined. Tap one to light its bar, or step through them all.',
    ),
  ],
  'reading.attackZones': [
    QCompactGuideRow(
      figure: QFlowFigure.radarShape,
      title: 'Shape against reference',
      copy:
          'The dashed outline is the reference world; the solid shape is the saved world for this question’s games.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.viewChips,
      title: 'One change, four views',
      copy:
          'Shape, Field, Bars and Numbers show the same change: a form, a grid, a bar per axis, or REF, NOW and Δ.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.notPositions,
      title: 'Model space, not the field',
      copy:
          'It does not measure player positions, yards or where a pass rush lands.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.openSource,
      title: 'World mechanics & source',
      copy:
          'How the world behind the field is built, and where it comes from.',
    ),
  ],
  'reading.market': [
    QCompactGuideRow(
      figure: QFlowFigure.aboveCount,
      title: 'The summary',
      copy:
          'How many questions our count puts above the price, and where the widest gap is.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.modelBook,
      title: 'Model and book',
      copy:
          'Model is the share of saved games with that outcome; Book is the price, read as a chance.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.gapBar,
      title: 'The gap',
      copy:
          'The bar grows from the centre rule by the difference, and the signed number gives it.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.labelledPrice,
      title: 'No price, no gap',
      copy:
          'A question without a price leaves Book and Gap blank. Sample prices are flagged above the rows.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.pickQuestion,
      title: 'Open a question',
      copy:
          'Tap a row to read it in the market sheet; All questions lists every one.',
    ),
  ],
  'reading.marketAnswer': [
    QCompactGuideRow(
      figure: QFlowFigure.chanceScale,
      title: 'Two marks, one scale',
      copy:
          'Quantlay’s chance and the quoted price sit on the same 0–100% scale.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.equivalentOdds,
      title: 'Equivalent odds',
      copy: 'Quantlay’s chance restated as odds, to read beside a book.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.datedPrice,
      title: 'Dated on both sides',
      copy:
          'The forecast’s save time sits under the scale; the quote’s time and the count are in Sources & rules.',
    ),
  ],
  'reading.trust': [
    QCompactGuideRow(
      figure: QFlowFigure.calibration,
      title: 'The proof line',
      copy:
          'Once results are verified, it says how often home-win forecasts at a given chance came true.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.smallSample,
      title: 'Read N first',
      copy:
          'The rate rests on N verified forecasts, and a handful proves little. Until then it counts saved forecasts only.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.trackRecord,
      title: 'View track record',
      copy:
          'Every saved forecast with its matchup, save time and run, and how many results are linked.',
    ),
  ],
  'reading.explore': [
    QCompactGuideRow(
      figure: QFlowFigure.highlightOutcomes,
      title: 'Ask a question',
      copy: 'Bars light the saved games that fit it, out of every simulation.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.playerPair,
      title: 'Compare players or teams',
      copy:
          'Bars set recorded targets for players, or each team’s share of rushes up the middle, side by side.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.proposedView,
      title: 'Try a what-if',
      copy:
          'All saved games beside those past a threshold. It opens What if to start your own view.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.forecastBar,
      title: 'Read a forecast',
      copy:
          'The bar spans P10 to P90 of the saved outcomes, darker from P25 to P75.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.sourceLine,
      title: 'Each names its source',
      copy: 'The line under a card names its game or historical sample.',
    ),
  ],
  'reading.updates': [
    QCompactGuideRow(
      figure: QFlowFigure.newsRows,
      title: 'Newest first',
      copy:
          'Each report shows its headline, source and time. Corrected marks one that was revised.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.gameOrLeague,
      title: 'This game or the NFL',
      copy: 'Reports tied to this game, or the league’s latest.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.savedTime,
      title: 'In the forecast or not',
      copy:
          'Open a report to see whether it was in this forecast or is a report only, beside the time the forecast was saved.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.openSource,
      title: 'Read it at the source',
      copy: 'Each report links to where it was published.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.newArrivals,
      title: 'New reports wait',
      copy:
          'Reports that arrive while you read are held until you choose to show them.',
    ),
  ],
  'reading.resolved': [
    QCompactGuideRow(
      figure: QFlowFigure.questionChance,
      title: 'Each row is a published question',
      copy: 'Pregame is the chance it was saved with.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.resultStates,
      title: 'Happened, Did not, Unresolved',
      copy: 'The linked result. A likely question can still read Did not.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.awaitingLink,
      title: 'Rows wait for a verified link',
      copy:
          'Until the game’s result is linked, the card says it is awaiting one.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.expandRows,
      title: 'Sources and settlement rules',
      copy: 'Open them under the rows to see how each question settles.',
    ),
  ],
  'reading.landed': [
    QCompactGuideRow(
      figure: QFlowFigure.pregameBars,
      title: 'Bars are the saved games',
      copy: 'The pregame population, binned, as it was saved.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.actualMarker,
      title: 'The line is the final',
      copy: 'Drawn once the result is linked, with its value.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.percentile,
      title: 'Where it sat',
      copy:
          'Its percentile among the saved games, and how many were that low or lower.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.valuesTable,
      title: 'Distribution and rank values',
      copy: 'The numbers behind the chart, under it.',
    ),
  ],
  'reading.settlements': [
    QCompactGuideRow(
      figure: QFlowFigure.middleBand,
      title: 'The band is the middle 80%',
      copy: 'Of that player’s saved outcomes, from P10 to P90.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.clearedOpen,
      title: 'Line and dot',
      copy:
          'The dashed line is the saved line. A filled dot cleared it; an open one did not.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.pctRank,
      title: 'The percentile ranks it',
      copy:
          'How unusual the actual was among that player’s saved games. Names stay one weight.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.openSource,
      title: 'Tap a name',
      copy:
          'Opens the result’s source once an actual is linked. A dash marks one not linked yet.',
    ),
  ],
  'reading.scope': [
    QCompactGuideRow(
      figure: QFlowFigure.scopeChips,
      title: 'Which results',
      copy: 'Everything, Following, Saved by me or Surprises.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.teamChips,
      title: 'Whose results',
      copy: 'Team chips combine: adding a team includes its games too.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.followSave,
      title: 'Follow and save',
      copy:
          'Follow a team or save this game to fill Following and Saved by me.',
    ),
  ],
  'reading.scopeEmpty': [
    QCompactGuideRow(
      figure: QFlowFigure.emptyScope,
      title: 'Empty, not loading',
      copy: 'No game fits the scope and teams you chose.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.widen,
      title: 'Widen it',
      copy: 'Choose another scope or add a team above.',
    ),
  ],
  'reading.surprises': [
    QCompactGuideRow(
      figure: QFlowFigure.rareTail,
      title: 'Rarest first',
      copy:
          'The results the saved games made least likely lead. A title weighs its share, so a surprise reads light.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.savedCount,
      title: 'The share is the count',
      copy:
          'Each shows how many saved games had it, as a percentage and as N of M.',
    ),
  ],
  'reading.inputs': [
    QCompactGuideRow(
      figure: QFlowFigure.solidSlots,
      title: 'Solid: inherited',
      copy: 'The slot comes from the baseline, unchanged.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.openSlots,
      title: 'Dashed: proposed or empty',
      copy: 'A change you proposed, or a slot with nothing set yet.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.slotEditor,
      title: 'Tap a slot to propose',
      copy:
          'Write the change; Use inherited puts the slot back. Applied claims opens Ask.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.yourVersion,
      title: 'Your draft, not the forecast',
      copy:
          'Changes stay in your draft, not run. The baseline stays read-only.',
    ),
  ],
  'reading.baseline': [
    QCompactGuideRow(
      figure: QFlowFigure.quietField,
      title: 'The baseline’s paths',
      copy:
          'Every recorded path of the saved baseline, drawn quietly. Your inputs do not change it.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.emptyOverlay,
      title: 'Only the baseline draws here',
      copy:
          'Your inputs stay a proposal; nothing on this page runs them or changes this field.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.matchupMarks,
      title: 'Choose a matchup',
      copy: 'Until you do, the field shows a saved game picked for you.',
    ),
  ],
  'reading.run': [
    QCompactGuideRow(
      figure: QFlowFigure.runPanel,
      title: 'Nothing run here',
      copy:
          'The count starts at 0; a new one appears only after a completed run.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.pausedQueue,
      title: 'Runs are scheduled, not requested',
      copy:
          'Runs are shared and scheduled. Nothing on this page starts or queues one.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.compareBaseline,
      title: 'Compare against the baseline',
      copy:
          'Adds the unchanged saved baseline to the conversation. Market waits for a completed run.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.copyRequest,
      title: 'Prepare a run request',
      copy:
          'With a matchup chosen, copy your proposal as a request. It is not submitted.',
    ),
  ],
  'reading.guildState': [
    QCompactGuideRow(
      figure: QFlowFigure.guildTiles,
      title: 'Counts of the listed work',
      copy:
          'Public questions and project briefs, and when the briefs were last updated. Not a measure of accuracy.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.dashTile,
      title: 'A dash is not zero',
      copy:
          'Claims, negative results and contributors show a dash until they are connected or published.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.pickQuestion,
      title: 'Read or draft',
      copy:
          'Read the open questions below, or start a draft kept on this device.',
    ),
  ],
  'reading.queue': [
    QCompactGuideRow(
      figure: QFlowFigure.queueRow,
      title: 'A row is a question',
      copy:
          'Its category and stage, with the date the briefs were last updated.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.queueStates,
      title: 'A stage, not a verdict',
      copy:
          'In development, Research question, Proposed and the rest say where the work stands, not whether it is right.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.openDetail,
      title: 'Open a question',
      copy:
          'Read its standing, evidence and next step. A draft stays on this device.',
    ),
  ],
  'reading.briefs': [
    QCompactGuideRow(
      figure: QFlowFigure.brief,
      title: 'Where the work stands',
      copy: 'Each brief shows its stage, its date and a one-line summary.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.noResult,
      title: 'No results claimed yet',
      copy:
          'The briefs assert no validation or performance numbers. Studies, negative ones included, will be marked when published.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.openSource,
      title: 'Open a brief',
      copy: 'Read its question, standing, evidence, next step and source date.',
    ),
  ],
  'reading.ways': [
    QCompactGuideRow(
      figure: QFlowFigure.doors,
      title: 'A door and its status',
      copy: 'Open now, on this device, or not open yet.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.openReading,
      title: 'Read and draft now',
      copy:
          'Every brief reads without an account. A draft stays on this device.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.closedDoor,
      title: 'Closed doors say why',
      copy:
          'Contributing needs agreed terms first. Support explains what must be published before payments open.',
    ),
  ],
  'reading.terms': [
    QCompactGuideRow(
      figure: QFlowFigure.terms,
      title: 'Credit, compute, data, a verdict',
      copy: 'What any contribution needs agreed before work begins.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.verdictTest,
      title: 'A verdict that can say no',
      copy:
          'A comparison that could disprove the claim, with its limits kept beside the result.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.saveHere,
      title: 'Drafts stay here',
      copy:
          'A draft stays on this device until you copy it. Saving it does not submit it.',
    ),
  ],
  'reading.evidence': [
    QCompactGuideRow(
      figure: QFlowFigure.evidenceTrail,
      title: 'Evidence beside the claim',
      copy:
          'Each brief separates what exists, what is unverified and what would be needed next.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.researchBrief,
      title: 'Read the research brief',
      copy: 'The brief behind the current closer look.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.trackRecord,
      title: 'Read the notebook',
      copy: 'Dated interface notes: what changed and why.',
    ),
  ],
  'reading.support': [
    QCompactGuideRow(
      figure: QFlowFigure.goals,
      title: 'Three goals',
      copy:
          'Tracking data, market history, and compute and storage: what each would fund and its next step.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.emptyTrack,
      title: 'No target, no invented progress',
      copy: 'Targets are not published, so each track stays empty.',
    ),
    QCompactGuideRow(
      figure: QFlowFigure.closedDoor,
      title: 'Donations are not open',
      copy: 'No payment is taken here, and reading stays free.',
    ),
  ],
};
