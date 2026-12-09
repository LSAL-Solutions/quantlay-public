import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/surface.dart';
import '../explorer/explorer_bundle.dart';
import '../markets/market_contract.dart';
import 'landing_scrub.dart';

/// The checkpoints a script is read at, as the bundle's paths hold them:
/// Q1, the half, Q3 and the final (regulation shares the final's row).
const _rows = [0, 1, 2, 4];
const _rowNames = ['Q1', 'HALF', 'Q3', 'FINAL'];

/// One way the Game of the week goes, counted over the paths its forecast
/// publishes: where it turns (a checkpoint and what is true there) and how
/// those paths end.
@immutable
class LandingScript {
  const LandingScript({
    required this.title,
    required this.turn,
    required this.at,
    required this.count,
    required this.of,
    required this.ending,
    required this.detail,
    required this.median,
    required this.samples,
    required this.explore,
  });

  /// The script's name and what is true at its turn ("LA up 10+ after Q1").
  final String title, turn;

  /// The turn's row: 0 Q1, 1 the half, 2 Q3.
  final int at;
  final int count, of;

  /// How these paths end: the median final ("LA +11 · median final") and
  /// one more count from the same paths ("LA wins 92 of 116").
  final String ending, detail;

  /// The median home-minus-away margin at Q1, the half, Q3 and the final
  /// over the script's paths: the path drawn for it.
  final List<int> median;

  /// A few of the script's own paths, drawn faintly around it.
  final List<List<int>> samples;

  /// The question that narrows the Game of the week to this script.
  final MarketDefinition Function(ExplorerBundle game) explore;
}

/// The three scripts, from the forecast's published paths (the first
/// `paths.length` of its N): a 10-point lead after the first quarter, level
/// at the half, and a side down 14 after three quarters. Each is counted
/// where it turns and read again at the final.
List<LandingScript> landingScripts(ExplorerBundle b) =>
    _scriptsOf[b] ??= _landingScripts(b);

/// Counted once per bundle: the sections that read it rebuild as the page
/// scrolls, and the count sorts every path.
final _scriptsOf = Expando<List<LandingScript>>('landingScripts');

List<LandingScript> _landingScripts(ExplorerBundle b) {
  final paths = b.paths;
  final n = paths.length;
  if (n == 0) return const [];
  String code(bool home) => home ? b.homeCode : b.awayCode;
  int medianOf(List<int> values) {
    if (values.isEmpty) return 0;
    final sorted = [...values]..sort();
    return sorted[sorted.length ~/ 2];
  }

  List<int> medianPath(List<ExplorerPath> set) => [
    for (final c in _rows) medianOf([for (final p in set) p.margin[c]]),
  ];
  List<List<int>> sample(List<ExplorerPath> set) {
    if (set.isEmpty) return const [];
    final step = math.max(1, set.length ~/ 14);
    return [
      for (var i = 0; i < set.length; i += step)
        [for (final c in _rows) set[i].margin[c]],
    ];
  }

  String final_(int margin) => margin > 0
      ? '${b.homeCode} +$margin'
      : margin < 0
      ? '${b.awayCode} +${-margin}'
      : 'Level';

  MarketDefinition definition({
    required MarketPeriod period,
    required bool home,
    required String subject,
    required MarketComparator comparator,
    required double line,
  }) => MarketDefinition(
    gameId: b.member.gameId,
    family: MarketFamily.spread,
    period: period,
    entity: home ? 'H' : 'A',
    subject: subject,
    species: 'SPREAD',
    comparator: comparator,
    line: line,
  );

  // An early lead: the side more often up 10 or more after the first
  // quarter; how often it wins.
  final homeUp = [
    for (final p in paths)
      if (p.margin[0] >= 10) p,
  ];
  final awayUp = [
    for (final p in paths)
      if (p.margin[0] <= -10) p,
  ];
  final leaderHome = homeUp.length >= awayUp.length;
  final led = leaderHome ? homeUp : awayUp;
  final leader = code(leaderHome);
  final leaderWins = led
      .where((p) => leaderHome ? p.margin[4] > 0 : p.margin[4] < 0)
      .length;
  final early = medianPath(led);
  // Level at the half; how many finish within a field goal.
  final level = [
    for (final p in paths)
      if (p.margin[1] == 0) p,
  ];
  final close = level.where((p) => p.margin[4].abs() <= 3).length;
  final tied = medianPath(level);
  // Down 14 or more after three quarters: the side more often behind; how
  // many of those get back within one score, and how many win.
  final homeDown = [
    for (final p in paths)
      if (p.margin[2] <= -14) p,
  ];
  final awayDown = [
    for (final p in paths)
      if (p.margin[2] >= 14) p,
  ];
  final trailerHome = homeDown.length >= awayDown.length;
  final behind = trailerHome ? homeDown : awayDown;
  final trailer = code(trailerHome);
  final back = behind.where((p) => p.margin[4].abs() <= 8).length;
  final late = medianPath(behind);
  return [
    LandingScript(
      title: 'Early lead',
      turn: '$leader up 10+ after Q1',
      at: 0,
      count: led.length,
      of: n,
      ending: led.isEmpty
          ? 'None in these paths'
          : '${final_(early.last)} · median final',
      detail: '$leader wins $leaderWins of ${led.length}',
      median: early,
      samples: sample(led),
      explore: (_) => definition(
        period: MarketPeriod.q1,
        home: leaderHome,
        subject: leader,
        comparator: MarketComparator.over,
        line: 9.5,
      ),
    ),
    LandingScript(
      title: 'Tied at half',
      turn: 'Level at the half',
      at: 1,
      count: level.length,
      of: n,
      ending: level.isEmpty
          ? 'None in these paths'
          : '${final_(tied.last)} · median final',
      detail: '$close of ${level.length} finish within 3',
      median: tied,
      samples: sample(level),
      explore: (_) => definition(
        period: MarketPeriod.firstHalf,
        home: true,
        subject: 'Tie',
        comparator: MarketComparator.equals,
        line: 0,
      ),
    ),
    LandingScript(
      title: 'Late comeback',
      turn: '$trailer down 14+ after Q3',
      at: 2,
      count: behind.length,
      of: n,
      ending: behind.isEmpty
          ? 'None in these paths'
          : '${final_(late.last)} · median final',
      detail: '$trailer gets within one score in $back of ${behind.length}',
      median: late,
      samples: sample(behind),
      explore: (_) => definition(
        period: MarketPeriod.throughQ3,
        home: trailerHome,
        subject: trailer,
        comparator: MarketComparator.under,
        line: -13.5,
      ),
    ),
  ];
}

/// How the whole game's margin spreads at each checkpoint: the middle half
/// and the middle 80% of the published paths, and the scale the figure
/// reads margins on.
@immutable
class LandingSpread {
  const LandingSpread(this.inner, this.outer, this.reach);
  final List<(int, int)> inner, outer;
  final double reach;

  factory LandingSpread.of(List<ExplorerPath> paths) {
    if (paths.isEmpty) {
      return const LandingSpread([], [], 14);
    }
    (int, int) band(int c, double low, double high) {
      final v = [for (final p in paths) p.margin[c]]..sort();
      int at(double q) => v[(q * (v.length - 1)).round()];
      return (at(low), at(high));
    }

    final finals = [for (final p in paths) p.margin[4].abs()]..sort();
    return LandingSpread(
      [for (final c in _rows) band(c, .25, .75)],
      [for (final c in _rows) band(c, .10, .90)],
      math
          .max(
            14,
            finals[(finals.length * .95).floor().clamp(0, finals.length - 1)],
          )
          .toDouble(),
    );
  }
}

/// "One game. Many ways it unfolds.", one script at a time. Its words and
/// choices stand at rest; its figure plays by scroll ([LandingScrub]) as the
/// section passes up the screen: the game's spread fills in, and the chosen
/// script's path draws from kickoff to the final, where its ending lands.
/// Its card sits beside the turn; the other two scripts wait underneath, and
/// choosing one moves the path to it. Under reduced motion it rests
/// finished.
class LandingUnfold extends StatefulWidget {
  const LandingUnfold({
    super.key,
    required this.kicker,
    required this.title,
    required this.scripts,
    this.note,
    this.waiting,
    this.fan = const [],
    this.away,
    this.home,
    this.onExplore,
  });
  final String kicker, title;
  final List<LandingScript> scripts;
  final String? note;
  final Widget? waiting;

  /// The game's published paths: the spread behind the chosen path.
  final List<ExplorerPath> fan;
  final String? away, home;

  /// Games, narrowed to the chosen script.
  final ValueChanged<LandingScript>? onExplore;

  @override
  State<LandingUnfold> createState() => _LandingUnfoldState();
}

class _LandingUnfoldState extends State<LandingUnfold>
    with SingleTickerProviderStateMixin {
  /// The chosen script, and the move from the one before it.
  int chosen = 0;
  List<int>? from;
  late final morph = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    value: 1,
  );
  LandingSpread? spread;
  List<ExplorerPath>? spreadOf;

  /// The figure's still ink, recorded once.
  final guides = LandingGuides();

  /// The figure's laid-out labels, kept across frames.
  final texts = _Labels();

  @override
  void dispose() {
    morph.dispose();
    guides.dispose();
    texts.dispose();
    super.dispose();
  }

  void choose(int i) {
    if (i == chosen || i >= widget.scripts.length) return;
    final current = _lerp(from, widget.scripts[chosen].median, morph.value);
    setState(() {
      from = current;
      chosen = i;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      morph.value = 1;
    } else {
      morph.forward(from: 0);
    }
  }

  static List<int> _lerp(List<int>? a, List<int> b, double t) => [
    for (var i = 0; i < b.length; i++)
      (a == null ? b[i] : (a[i] + (b[i] - a[i]) * t)).round(),
  ];

  static double _ease(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }

  static double stageOf(double p, double a, double b) =>
      _ease((p - a) / (b - a));

  /// [child] fading and rising in between [a] and [b] of the section's
  /// progress: the fade on the layer, never a rebuild or a repaint.
  Widget _fade(
    Animation<double> progress,
    double a,
    double b,
    Widget child, {
    double rise = 10,
  }) {
    final shown = progress.drive(
      CurveTween(curve: Interval(a, b, curve: Curves.easeInOut)),
    );
    return ClipRect(
      clipper: const LandingClipInflated(48),
      child: FadeTransition(
        opacity: shown,
        child: AnimatedBuilder(
          animation: shown,
          child: child,
          builder: (context, child) => IgnorePointer(
            ignoring: shown.value < .5,
            child: Transform.translate(
              offset: Offset(0, (1 - shown.value) * rise),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      LandingScrub(builder: (context, progress) => _stage(context, progress));

  Widget _stage(BuildContext context, Animation<double> progress) {
    final tokens = QuantlayLandingTokens.of(context);
    final type = context.qlType;
    final screen = MediaQuery.sizeOf(context);
    final phone = screen.width < 760;
    if (!identical(spreadOf, widget.fan)) {
      spreadOf = widget.fan;
      spread = LandingSpread.of(widget.fan);
    }
    if (chosen >= widget.scripts.length) chosen = 0;
    final script = widget.scripts.isEmpty ? null : widget.scripts[chosen];
    final heading = QColumn(
      crossAxisAlignment: CrossAxisAlignment.center,
      gap: QSpace.hair,
      children: [
        Text(
          widget.kicker.toUpperCase(),
          textAlign: TextAlign.center,
          style: type.compactKicker.copyWith(color: tokens.copper),
        ),
        Semantics(
          header: true,
          headingLevel: 2,
          child: Text(
            widget.title,
            textAlign: TextAlign.center,
            style: type.headline,
          ),
        ),
      ],
    );
    final figureHeight = phone
        ? math.max(300.0, math.min(380.0, screen.height * .44))
        : 420.0;
    final figure = SizedBox(
      height: figureHeight,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          final geometry = LandingFigure(Size(width, figureHeight), spread!);
          return AnimatedBuilder(
            animation: morph,
            builder: (context, _) {
              final path = script == null
                  ? null
                  : _lerp(
                      from,
                      script.median,
                      Curves.easeInOutCubic.transform(morph.value),
                    );
              final card = script == null
                  ? null
                  : _turnCard(
                      context,
                      script,
                      geometry,
                      path!,
                      width,
                      progress,
                    );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _FigurePainter(
                          progress,
                          tokens,
                          geometry,
                          guides: guides,
                          path: path,
                          samples: script?.samples ?? const [],
                          samplesIn: morph.value,
                          at: script?.at ?? 0,
                          ending: script?.ending,
                          labels: type.metadata,
                          ground: Theme.of(context).scaffoldBackgroundColor,
                          texts: texts,
                          away: widget.away,
                          home: widget.home,
                        ),
                      ),
                    ),
                  ),
                  ?card,
                ],
              );
            },
          );
        },
      ),
    );
    final outcome = script == null
        ? widget.waiting ?? const SizedBox.shrink()
        : QColumn(
            crossAxisAlignment: CrossAxisAlignment.center,
            gap: QSpace.snug,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                child: Text(
                  script.detail,
                  key: ValueKey(script.detail),
                  textAlign: TextAlign.center,
                  style: type.compactBody.copyWith(
                    color: context.qlScheme.onSurface,
                  ),
                ),
              ),
              QAction(
                key: const ValueKey('landing-explore-script'),
                label: 'Explore this script',
                onPressed: widget.onExplore == null
                    ? null
                    : () => widget.onExplore!(script),
              ),
              QWrap(
                alignment: WrapAlignment.center,
                gap: QSpace.tight,
                lineGap: QSpace.tight,
                children: [
                  for (final (i, s) in widget.scripts.indexed)
                    if (i != chosen)
                      QChip(
                        '${s.title} · ${s.count} of ${s.of}',
                        onTap: () => choose(i),
                      ),
                ],
              ),
              if (widget.note != null)
                Text(
                  widget.note!,
                  textAlign: TextAlign.center,
                  style: type.caption,
                ),
            ],
          );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [heading, figure, outcome],
    );
  }

  /// The chosen script's card, beside its turn: on the side of the figure
  /// the path leaves open, level with the checkpoint where it turns.
  Widget _turnCard(
    BuildContext context,
    LandingScript s,
    LandingFigure g,
    List<int> path,
    double width,
    Animation<double> progress,
  ) {
    final type = context.qlType;
    final space = context.qlSpacing;
    final node = g.point(s.at + 1, path[s.at]);
    final left = node.dx >= width / 2;
    final cardWidth = math.min(width * .46, 220.0);
    return Positioned(
      top: (node.dy - 36).clamp(0.0, g.size.height - 96),
      left: left ? 0 : null,
      right: left ? null : 0,
      width: cardWidth,
      child: _fade(
        progress,
        .55,
        .72,
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: QSurface(
            key: ValueKey(s.title),
            role: QSurfaceRole.sheet,
            padding: EdgeInsets.all(space.horizontal(QSpace.snug)),
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.start,
              gap: QSpace.hair,
              children: [
                Text(
                  s.title.toUpperCase(),
                  style: type.compactKicker.copyWith(
                    color: QuantlayLandingTokens.of(context).copper,
                  ),
                ),
                Text(s.turn, style: type.label),
                Text('${s.count} of ${s.of} paths', style: type.metadata),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Where things sit in the figure: kickoff at the top centre, then Q1, the
/// half, Q3 and the final down the figure; a margin's place across it, the
/// away side's leads to the left.
class LandingFigure {
  LandingFigure(this.size, this.spread);
  final Size size;
  final LandingSpread spread;
  double get scale => (size.width / 390).clamp(.9, 1.5);
  double get top => 22 * scale;
  double get bottom => size.height - 30 * scale;

  /// Row 0 is kickoff; rows 1 to 4 are Q1, the half, Q3 and the final.
  double y(int row) => top + (bottom - top) * row / 4;

  /// The spread's two bands, built once.
  late final Path outerBand = band(spread.outer),
      innerBand = band(spread.inner);
  double x(num margin) =>
      size.width / 2 +
      (margin / spread.reach).clamp(-1.0, 1.0) * size.width * .42;
  Offset point(int row, num margin) => Offset(x(margin), y(row));

  /// A path from kickoff (level) through the four checkpoints.
  Path curve(List<num> margins) {
    var from = point(0, 0);
    final path = Path()..moveTo(from.dx, from.dy);
    for (var k = 0; k < margins.length; k++) {
      final to = point(k + 1, margins[k]);
      final mid = (from.dy + to.dy) / 2;
      path.cubicTo(from.dx, mid, to.dx, mid, to.dx, to.dy);
      from = to;
    }
    return path;
  }

  /// A band between two margins per checkpoint, down one side and back up
  /// the other.
  Path band(List<(int, int)> bounds) {
    final left = curve([for (final b in bounds) b.$1]);
    final points = [
      point(0, 0),
      for (var k = 0; k < bounds.length; k++) point(k + 1, bounds[k].$2),
    ];
    final path = Path()..addPath(left, Offset.zero);
    for (var k = points.length - 1; k > 0; k--) {
      final from = points[k], to = points[k - 1];
      final mid = (from.dy + to.dy) / 2;
      path.cubicTo(from.dx, mid, to.dx, mid, to.dx, to.dy);
    }
    return path..close();
  }
}

/// A figure's still ink as one picture, kept for one size, palette and type:
/// the checkpoint rows, dotted, with their names; the level line; the margin
/// axis beneath. The figures fade it in and never redraw it, so scrolling
/// past them costs a picture, not hundreds of strokes and a dozen layouts.
class LandingGuides {
  ui.Picture? _picture;
  Object? _key;

  ui.Picture of(
    LandingFigure g,
    QuantlayLandingTokens tokens,
    TextStyle labels, {
    String? away,
    String? home,
    bool level = true,
  }) {
    final key = (g.size, g.spread.reach, tokens, labels, away, home, level);
    final kept = _picture;
    if (kept != null && key == _key) return kept;
    kept?.dispose();
    _key = key;
    final size = g.size;
    final s = g.scale;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Offset.zero & size);
    Paint dash(double alpha) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .6
      ..color = tokens.trunk.withValues(alpha: alpha);
    final rows = Path();
    for (var k = 1; k <= 4; k++) {
      final y = g.y(k);
      for (var x = 0.0; x < size.width; x += 6) {
        rows
          ..moveTo(x, y)
          ..lineTo(math.min(x + 2, size.width), y);
      }
    }
    canvas.drawPath(rows, dash(.26));
    if (level) {
      final line = Path();
      for (var y = g.top; y < g.bottom; y += 7) {
        line
          ..moveTo(size.width / 2, y)
          ..lineTo(size.width / 2, math.min(y + 2, g.bottom));
      }
      canvas.drawPath(line, dash(.2));
    }
    void text(
      String value,
      Offset at, {
      bool end = false,
      bool centre = false,
      bool above = false,
    }) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: labels.copyWith(color: labels.color ?? tokens.trunk),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = centre
          ? at.dx - painter.width / 2
          : end
          ? at.dx - painter.width
          : at.dx;
      painter.paint(canvas, Offset(x, above ? at.dy - painter.height : at.dy));
      painter.dispose();
    }

    for (var k = 1; k <= 4; k++) {
      text(_rowNames[k - 1], Offset(0, g.y(k) - 3 * s), above: true);
    }
    if (away != null && home != null) {
      final y = g.bottom + 8 * s;
      text('← $away ahead', Offset(0, y));
      text('level', Offset(size.width / 2, y), centre: true);
      text('$home ahead →', Offset(size.width, y), end: true);
    }
    return _picture = recorder.endRecording();
  }

  /// Draws [picture] at [alpha]: whole, then the page [ground] over it at
  /// what remains. The guides are the only ink under what the figure
  /// draws next, on the page ground, so a veil is their fade and costs no
  /// layer.
  static void draw(
    Canvas canvas,
    Size size,
    ui.Picture picture,
    double alpha,
    Color ground,
  ) {
    if (alpha <= 0) return;
    canvas.drawPicture(picture);
    if (alpha >= 1) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = ground.withValues(alpha: 1 - alpha),
    );
  }

  void dispose() {
    _picture?.dispose();
    _picture = null;
  }
}

/// Laid-out labels the figure draws, kept while their text and style hold.
class _Labels {
  final _kept = <(String, TextStyle), TextPainter>{};

  TextPainter of(String text, TextStyle style) => _kept.putIfAbsent(
    (text, style),
    () => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  void dispose() {
    for (final t in _kept.values) {
      t.dispose();
    }
    _kept.clear();
  }
}

/// The spread, the chosen script's own paths faintly, and its path from
/// kickoff to the final in gold, its turn marked and its ending labelled;
/// the checkpoint rows and the margin axis beneath.
class _FigurePainter extends CustomPainter {
  _FigurePainter(
    this.progress,
    this.tokens,
    this.g, {
    required this.guides,
    required this.path,
    required this.samples,
    required this.samplesIn,
    required this.at,
    required this.ending,
    required this.labels,
    required this.ground,
    required this.texts,
    this.away,
    this.home,
  }) : super(repaint: progress);
  final ValueListenable<double> progress;
  final QuantlayLandingTokens tokens;
  final LandingFigure g;
  final LandingGuides guides;

  /// The page ground the figure stands on, for the guides' fade.
  final Color ground;

  /// The figure's laid-out labels, kept by the section across frames.
  final _Labels texts;
  final List<int>? path;
  final List<List<int>> samples;

  /// The chosen script's own paths as one path, and its route, built once
  /// for this painter (a new one comes only with a new choice or size).
  late final Path strands = () {
    final all = Path();
    for (final sample in samples) {
      all.addPath(g.curve(sample), Offset.zero);
    }
    return all;
  }();
  late final ui.PathMetric? route = path == null
      ? null
      : g.curve(path!).computeMetrics().first;
  final double samplesIn;
  final int at;
  final String? ending;
  final TextStyle labels;
  final String? away, home;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.value;
    double stage(double a, double b) => _LandingUnfoldState.stageOf(p, a, b);
    final s = g.scale;
    Paint ink(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width * s
      ..color = color;

    // The checkpoint rows, the level line and the margin axis, kept.
    final rows = stage(.10, .30);
    if (rows > 0) {
      LandingGuides.draw(
        canvas,
        size,
        guides.of(g, tokens, labels, away: away, home: home),
        rows,
        ground,
      );
    }

    // The whole game's spread, filling in from kickoff down.
    final reveal = stage(.14, .46);
    if (reveal > 0 && g.spread.outer.isNotEmpty) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(
          0,
          0,
          size.width,
          g.top + (g.bottom - g.top + 4) * reveal,
        ),
      );
      canvas.drawPath(
        g.outerBand,
        Paint()..color = tokens.trunk.withValues(alpha: .09),
      );
      canvas.drawPath(
        g.innerBand,
        Paint()..color = tokens.trunk.withValues(alpha: .10),
      );
      canvas.restore();
    }

    final margins = path;
    if (margins == null) return;

    // The chosen script's own paths, faint, arriving with it.
    final arrive = stage(.45, .65) * samplesIn;
    if (arrive > 0 && samples.isNotEmpty) {
      canvas.drawPath(
        strands,
        ink(tokens.copper.withValues(alpha: .13 * arrive), .8),
      );
    }

    // Its path in gold, drawing from kickoff to the final.
    final draw = stage(.30, .80);
    final metric = route;
    if (draw > 0 && metric != null) {
      final part = metric.extractPath(0, metric.length * draw);
      canvas.drawPath(part, ink(tokens.copper.withValues(alpha: .16), 6.6));
      canvas.drawPath(part, ink(tokens.copper, 2.2));
      canvas.save();
      canvas.translate(-.5 * s, -.5 * s);
      canvas.drawPath(part, ink(tokens.copperLight.withValues(alpha: .7), .8));
      canvas.restore();
      if (draw < 1) {
        final head = metric.getTangentForOffset(metric.length * draw)?.position;
        if (head != null) {
          canvas.drawCircle(
            head,
            9 * s,
            Paint()
              ..shader = ui.Gradient.radial(
                head,
                9 * s,
                [
                  tokens.glint.withValues(alpha: .9),
                  tokens.copper.withValues(alpha: .25),
                  tokens.copper.withValues(alpha: 0),
                ],
                const [0, .35, 1],
              ),
          );
        }
      }
    }

    void node(Offset c, double r, double t, Color fill, Color edge) {
      if (t <= 0) return;
      final radius = r * s * (.4 + .6 * t);
      canvas.drawCircle(
        c,
        radius,
        Paint()..color = fill.withValues(alpha: fill.a * t),
      );
      canvas.drawCircle(
        c,
        radius,
        ink(edge.withValues(alpha: edge.a * t), 1.4),
      );
    }

    // Kickoff, each checkpoint the path has reached, its turn ringed.
    node(g.point(0, 0), 4.4, stage(.10, .20), tokens.nodeFill, tokens.copper);
    for (var k = 0; k < margins.length - 1; k++) {
      final reached = stage(
        .30 + .125 * (k + 1) - .02,
        .30 + .125 * (k + 1) + .06,
      );
      final c = g.point(k + 1, margins[k]);
      node(c, k == at ? 4.6 : 3.2, reached, tokens.nodeFill, tokens.copper);
      if (k == at) {
        final ring = stage(.55, .72);
        if (ring > 0) {
          canvas.drawCircle(
            c,
            (6 + 5 * ring) * s,
            ink(tokens.copper.withValues(alpha: .5 * ring), 1),
          );
        }
      }
    }

    // The ending: a star at the final and what it says beside it.
    final end = stage(.78, .90);
    if (end > 0) {
      final c = g.point(4, margins.last);
      canvas.drawCircle(
        c,
        14 * s,
        Paint()
          ..shader = ui.Gradient.radial(c, 14 * s, [
            tokens.spill.withValues(alpha: tokens.spill.a * 2 * end),
            tokens.spill.withValues(alpha: 0),
          ]),
      );
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(.4 + .6 * end);
      canvas.drawPath(
        _star(8 * s, 3.2 * s, 8),
        Paint()..color = tokens.star.withValues(alpha: end),
      );
      canvas.restore();
      final text = ending;
      if (text != null) {
        final right = c.dx < size.width / 2;
        _label(
          canvas,
          text,
          Offset(right ? c.dx + 12 * s : c.dx - 12 * s, c.dy - 3 * s),
          end,
          end: !right,
          above: true,
          strong: true,
        );
      }
    }
  }

  void _label(
    Canvas canvas,
    String text,
    Offset at,
    double t, {
    bool end = false,
    bool centre = false,
    bool above = false,
    bool strong = false,
  }) {
    final base = strong
        ? labels.copyWith(
            color: tokens.copperLight,
            fontWeight: FontWeight.w600,
          )
        : labels;
    // The fade in sixteenths: a label is laid out once per step it shows
    // at, never once per scroll frame.
    final step = (t.clamp(0.0, 1.0) * 16).round() / 16;
    final painter = texts.of(
      text,
      base.copyWith(
        color: (base.color ?? tokens.trunk).withValues(
          alpha: (base.color?.a ?? 1) * step,
        ),
      ),
    );
    final x = centre
        ? at.dx - painter.width / 2
        : end
        ? at.dx - painter.width
        : at.dx;
    painter.paint(canvas, Offset(x, above ? at.dy - painter.height : at.dy));
  }

  static Path _star(double outer, double inner, int points) {
    final path = Path();
    for (var k = 0; k < points * 2; k++) {
      final angle = math.pi / points * k - math.pi / 2;
      final r = k.isEven ? outer : inner;
      final p = Offset(math.cos(angle) * r, math.sin(angle) * r);
      if (k == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_FigurePainter old) =>
      old.progress != progress ||
      !identical(old.tokens, tokens) ||
      old.g.size != g.size ||
      !identical(old.g.spread, g.spread) ||
      !identical(old.guides, guides) ||
      !_same(old.path, path) ||
      !identical(old.samples, samples) ||
      old.samplesIn != samplesIn ||
      old.at != at ||
      old.ending != ending ||
      old.labels != labels ||
      old.away != away ||
      old.home != home;

  static bool _same(List<int>? a, List<int>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
