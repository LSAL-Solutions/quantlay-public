import 'package:flutter/material.dart';

import '../../design_system.dart';
import '../../layout/compact_layout.dart';
import '../explorer/explorer_controller.dart';
import '../navigation/section_router.dart';
import '../reading/reading_marks.dart';
import '../reading/reading_rules.dart';
import '../reading/reading_sections.dart';

/// The model page's rooms: how the numbers are made, and how to read them.
const modelRooms = ['How it works', 'How to read'];

String _slug(String room) => room.toLowerCase().replaceAll(' ', '-');

/// The model, for readers (owner 2026-09-29: "project the tensor hypervolume
/// and sim engine, not science, something that matches the site theme"):
/// what one simulated game is, what it starts from, the map of usual shapes
/// the model builds beside it, and how the data reaches a game page; then
/// the translation layer's rules. Every figure is the pipeline's own
/// (the drive sim's receipt, the niche receipts); nothing here claims
/// accuracy. The old rooms (a frozen mechanical world, its calibration,
/// methodology and backtest) are in the translation port's archive.
class ModelPage extends StatefulWidget {
  const ModelPage({
    super.key,
    this.explorer,
    this.navigation,
    required this.onBack,
    this.initialRoom = 0,
  });
  final ExplorerController? explorer;
  final SectionNavigation? navigation;
  final VoidCallback onBack;
  final int initialRoom;
  @override
  State<ModelPage> createState() => _ModelPageState();
}

class _ModelPageState extends State<ModelPage> {
  final scroll = ScrollController();
  late int room = widget.initialRoom.clamp(0, modelRooms.length - 1);

  @override
  void initState() {
    super.initState();
    widget.navigation?.addListener(routeChanged);
    routeChanged();
  }

  void routeChanged() {
    final nav = widget.navigation;
    if (nav?.uri.path != '/model') return;
    final name = nav!.uri.queryParameters['room'];
    final index = modelRooms.indexWhere((r) => _slug(r) == name);
    if (index >= 0 && room != index) setState(() => room = index);
  }

  void chooseRoom(int value) {
    setState(() => room = value);
    widget.navigation?.modelRoom(_slug(modelRooms[value]));
  }

  @override
  void didUpdateWidget(covariant ModelPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new navigation takes the listener; the one handed back is let go.
    if (oldWidget.navigation != widget.navigation) {
      oldWidget.navigation?.removeListener(routeChanged);
      widget.navigation?.addListener(routeChanged);
    }
  }

  @override
  void dispose() {
    widget.navigation?.removeListener(routeChanged);
    scroll.dispose();
    super.dispose();
  }

  String get returnLabel => switch (widget.navigation?.modelReturn.path) {
    '/' => 'Back to The week',
    '/games' => 'Back to Games',
    '/support' => 'Back to Support',
    _ => 'Back',
  };

  @override
  Widget build(BuildContext context) {
    final compact = QCompact.of(context);
    final back = Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: widget.onBack,
        icon: const Icon(Icons.arrow_back),
        label: Text(returnLabel),
      ),
    );
    return Scaffold(
      body: QScrollField(
        child: SingleChildScrollView(
          key: const PageStorageKey('model-scroll'),
          controller: scroll,
          child: QPageFrame(
            // Compact: the header starts at the page's top edge, as on every
            // other page, and the page ends on the shell dock's own reserve.
            top: compact ? 0 : 12,
            bottom: compact ? QCompactScrollViewport.tail(context) : 36,
            child: Center(
              child: ConstrainedBox(
                // A reading measure: the page is for reading.
                constraints: const BoxConstraints(maxWidth: 760),
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.roomy,
                  children: [
                    // Compact: the page header every page wears at this
                    // width, its eyebrow the room in the tabs' own words.
                    if (compact)
                      QCompactPageHeader(
                        title: 'The model',
                        eyebrow: modelRooms[room],
                        showHelp: false,
                      ),
                    back,
                    QColumn(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      gap: QSpace.snug,
                      children: [
                        if (!compact) const QPageTitle('The model'),
                        Text(
                          'Every number on a game page counts simulated games. '
                          'Here is what one simulated game is, what it starts '
                          'from, and how it reaches the page.',
                          style: context.qlType.bodyLarge.copyWith(
                            color: context.qlScheme.onSurfaceVariant,
                          ),
                        ),
                        SectionTabs(
                          labels: modelRooms,
                          index: room,
                          onChanged: chooseRoom,
                          caption: room == 0
                              ? 'The sims, their inputs and the map beside them.'
                              : 'The words and rules every game page keeps.',
                        ),
                      ],
                    ),
                    if (room == 0)
                      const ModelWorkings()
                    else
                      const ReadingRules(),
                    back,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How the numbers are made, in the page's own words: the sim, the counts,
/// the usuals it starts from, the hypervolume beside it, the path to the
/// page and what it does not do yet. The figures are the pipeline's
/// receipts' (SCORING_COMPOSITION_V1, PLAYER_NICHE_HYPERVOLUME_V1,
/// DISPLACEMENT_V1).
class ModelWorkings extends StatelessWidget {
  const ModelWorkings({super.key});

  /// Every simulated game's drives, league-wide, in 100 (the drive sim's
  /// league rates: touchdown .215, field-goal try .182, the defence's
  /// touchdown .011, safety .003), each with its side of the colour
  /// language for the offence: scoring the better side, the defence's
  /// points the worse, nothing neither.
  static const drives = [
    ('A touchdown', 22, _Side.better),
    ('A field-goal try', 18, _Side.better),
    ('A touchdown for the defence', 1, _Side.worse),
    ('A safety', 0, _Side.worse),
    ('Nothing: a punt, a turnover, the clock', 59, _Side.neither),
  ];

  /// A team's usual shape, measure by measure (73 in all).
  static const measures = [
    ('Passing', 8),
    ('Rushing', 8),
    ('Receiving', 8),
    ('Blocking', 8),
    ('Defence', 8),
    ('Offensive play-calling', 8),
    ('Defensive play-calling', 8),
    ('Game flow', 8),
    ('Head coach', 6),
    ('Penalties', 3),
  ];

  static const steps = [
    (
      'The data',
      'Play-by-play, snaps, rosters, injuries and depth charts are read again every three hours; the books’ lines every five minutes.',
    ),
    (
      'The usuals',
      'Every team’s and player’s usual is rebuilt as of kickoff, from earlier games only.',
    ),
    (
      'The sims',
      '8,192 games for every game with lines posted, drive by drive.',
    ),
    (
      'The page',
      'The sims are counted into the game page: the lean, the dots, the scripts, the tipping points. A game that has kicked off is never rewritten.',
    ),
    (
      'The result',
      'After the final, the box score settles every line: ESPN’s first, then the official record.',
    ),
  ];

  static const gaps = [
    'Overtime is a simple one, not the season’s own rules.',
    'Sacks and interceptions are drawn for players but not tied to the score.',
    'The sims spread final margins wider than real games with the same line: a three-point finish comes up in about 8 of 100 sims, and in 15 of 100 real games.',
    'Kick and punt return touchdowns use one league rate for every team.',
  ];

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final ink = QuantlayReadingColors.of(context);
    Widget prose(String text) =>
        Text(text, style: type.bodyLarge.copyWith(height: 1.5));
    Widget fact(String value, String label) => ReadingCard(
      role: QSurfaceRole.well,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.start,
        gap: QSpace.hair,
        children: [
          Text(value, style: type.dataStrong),
          Text(label, style: type.caption),
        ],
      ),
    );
    final facts = [
      fact('8,192', 'sims of every game'),
      fact('About 11', 'drives a side in each'),
      fact('1,134', 'games of drives behind it'),
      fact('73', 'measures of a team’s usual'),
    ];
    return QColumn(
      key: const ValueKey('model-workings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.section,
      children: [
        // Two across on a phone, four on a wide screen: every row full.
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 600 ? 4 : 2;
            const gap = 8.0;
            final width = (box.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final f in facts) SizedBox(width: width, child: f),
              ],
            );
          },
        ),
        ReadingSection(
          kicker: 'The sim',
          title: 'One game, drive by drive',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              prose(
                'One sim is one whole game. The two teams trade the ball, about 11 drives a side, and each drive ends one of five ways. How often each happens comes from this offence’s usual against that defence’s, home field and the quarter.',
              ),
              ReadingCard(
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.tight,
                  children: [
                    Text('How 100 drives end, league-wide', style: type.kicker),
                    for (final (words, n, side) in drives)
                      Semantics(
                        label: '$words: ${n == 0 ? 'under 1' : n} in 100',
                        excludeSemantics: true,
                        child: Row(
                          spacing: context.qlSpacing.horizontal(QSpace.snug),
                          children: [
                            Expanded(
                              flex: 5,
                              child: Text(words, style: type.body),
                            ),
                            Expanded(
                              flex: 3,
                              child: ReadingBar(
                                value: n / 100,
                                color: switch (side) {
                                  _Side.better => ink.over,
                                  _Side.worse => ink.under,
                                  _Side.neither => ink.dotRest,
                                },
                              ),
                            ),
                            SizedBox(
                              width: 72,
                              child: n == 0
                                  ? Text(
                                      'under 1',
                                      textAlign: TextAlign.end,
                                      style: type.caption,
                                    )
                                  : Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: InHundred(n),
                                    ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              prose(
                'After a touchdown comes the extra point or a two-point try; a field goal gets harder with distance and depends on the kicker. The players are drawn on top of the score: each one’s workload and yards, tied to how many points his team scored in that sim, and the touchdowns handed out by workload, which gives the first and last scorer.',
              ),
            ],
          ),
        ),
        ReadingSection(
          kicker: '8,192 times',
          title: 'Counted in 100',
          child: prose(
            'Each game is played 8,192 times from the same start. A number on the page is how many of every 100 went that way: “70 in 100” is about 5,734 of the 8,192. The twenty dots are the same sims in fives. The sims are counted, never priced: the books’ line says where a number sits, and no page shows odds or an edge.',
          ),
        ),
        ReadingSection(
          kicker: 'What it starts from',
          title: 'Their usual, as of kickoff',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              prose(
                'Every offence, defence and player has a usual: how they have played, career and this season, from earlier games only, so nothing from tonight leaks in.',
              ),
              prose(
                'The players are this week’s depth chart, less anyone ruled out or doubtful. The books’ quarterback lines name tonight’s starter, and his level moves his offence’s touchdowns. How many plays and touches a team gets moves with what its opponent allows.',
              ),
            ],
          ),
        ),
        ReadingSection(
          kicker: 'The hypervolume',
          title: 'Where every team and player usually sits',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              prose(
                'Beside the sims the model keeps a map of shapes. Each player’s game is a point on his unit’s eight measures; a unit’s shape is its players’ points together, and a team’s shape joins its units with its play-calling, coach, penalties and game flow: 73 measures in all.',
              ),
              ReadingCard(
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  gap: QSpace.tight,
                  children: [
                    Text('A team’s usual, 73 measures', style: type.kicker),
                    for (final (name, n) in measures)
                      Semantics(
                        label: '$name: $n measures',
                        excludeSemantics: true,
                        child: Row(
                          spacing: context.qlSpacing.horizontal(QSpace.snug),
                          children: [
                            Expanded(child: Text(name, style: type.body)),
                            _MeasureDots(count: n, ink: ink.over),
                            SizedBox(
                              width: 20,
                              child: Text(
                                '$n',
                                textAlign: TextAlign.end,
                                style: type.data,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              prose(
                'The map says where a team usually sits and how far a game landed from it. Today it describes games; tonight’s sims do not read it yet. On a game page its layers appear by name, with how much each counts, never inside a chance.',
              ),
            ],
          ),
        ),
        ReadingSection(
          kicker: 'From the data to the page',
          title: 'Every three hours',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              for (final (i, (name, body)) in steps.indexed)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: context.qlSpacing.horizontal(QSpace.snug),
                  children: [
                    SizedBox.square(
                      dimension: 28,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            '${i + 1}',
                            style: type.label.copyWith(
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: QColumn(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        gap: QSpace.hair,
                        children: [
                          Text(name, style: type.label),
                          Text(body, style: type.body),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        ReadingSection(
          kicker: 'What it does not do yet',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.tight,
            children: [for (final g in gaps) Text('· $g', style: type.body)],
          ),
        ),
      ],
    );
  }
}

/// Which side of the colour language a drive's end is on, for the offence.
enum _Side { better, worse, neither }

/// A block of a team's measures as dots, one per measure: the site's dot
/// language, counted rather than read off a scale.
class _MeasureDots extends StatelessWidget {
  const _MeasureDots({required this.count, required this.ink});
  final int count;
  final Color ink;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 8 * 10.0,
    child: Wrap(
      spacing: 2,
      children: [
        for (var i = 0; i < count; i++)
          SizedBox.square(
            dimension: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
            ),
          ),
      ],
    ),
  );
}
