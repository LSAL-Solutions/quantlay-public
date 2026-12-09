import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../layout/compact_layout.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/quantlay_footer.dart';
import '../../widgets/surface.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../markets/market_contract.dart';
import '../published_week/published_week.dart';
import 'landing_field_stack.dart';
import 'landing_partner.dart';
import 'landing_scripts.dart';
import 'landing_translation.dart';
import '../reading/game_reading.dart';
import '../reading/game_reading_repository.dart';

/// The site's front door (`/`): five fields stacked in depth, one path
/// threading them and turning at the middle field, then the history the
/// bottom field turns into, the Game of the week's scripts and the builder.
/// Read from the Game of the week where the site has the data, labelled as
/// examples where it does not (Home — mobile 390, and the review after it).
class LandingPage extends StatefulWidget {
  const LandingPage({
    super.key,
    required this.explorer,
    required this.week,
    required this.onOpenGame,
    required this.onQuestion,
    required this.onScenario,
    required this.onBuilder,
    this.onExplorer,
    this.readings,
  });
  final ExplorerController explorer;

  /// The week's published readings: the featured game's feeds the
  /// translation-layer sections (the difference, tonight on the field).
  final GameReadingRepository? readings;
  final PublishedWeekController? week;

  /// Games, on the given game (the Game of the week), or on its own.
  final ValueChanged<String?> onOpenGame;

  /// Games on the given game with the question [pick] chooses for it.
  final void Function(
    String gameId,
    ExplorerQuestion Function(ExplorerBundle game) pick,
  )
  onQuestion;

  /// Games on the given game, its paths narrowed to the script [build]
  /// names.
  final void Function(
    String gameId,
    MarketDefinition Function(ExplorerBundle game) build,
  )
  onScenario;

  /// The given game's page (the Game of the week) with its What if… sheet
  /// open: the reader's own script.
  final ValueChanged<String?> onBuilder;
  final VoidCallback? onExplorer;

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage>
    with TickerProviderStateMixin {
  late final intro = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (LandingIntro.seconds * 1000).round()),
  );
  final scroll = ScrollController();

  /// The page turn: the bottom field swinging down into the history below
  /// as the page scrolls on, 0 to 1.
  late final turn = AnimationController(vsync: this);
  double artHeight = 360;

  /// The one huge field drawn behind the whole page.
  final depth = _DepthArt();
  String? featuredId;
  Future<ExplorerBundle?>? featured;

  /// The featured game's reading, read once with its bundle.
  Future<GameReading?>? reading;

  /// The sections below read the Game of the week's saved bundle; the read
  /// (a fetch and a decode on the main thread) waits until the intro has
  /// done its moving, or until the reader scrolls toward them.
  final sections = Completer<void>();
  Timer? sectionsTimer;
  bool introQueued = false;

  @override
  void initState() {
    super.initState();
    widget.week?.addListener(weekChanged);
    scroll.addListener(scrolled);
    read(widget.week?.value?.featured.gameId);
    sectionsTimer = Timer(
      Duration(milliseconds: (LandingIntro.words * 1000).round()),
      wantSections,
    );
  }

  void wantSections() {
    if (!sections.isCompleted) sections.complete();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      intro.value = 1;
      wantSections();
    } else if (intro.value == 0 && !intro.isAnimating && !introQueued) {
      // The stack records its pictures on its first frame: the intro starts
      // two frames later, so no frame of the motion pays for them.
      introQueued = true;
      WidgetsBinding.instance.endOfFrame.then((_) async {
        await WidgetsBinding.instance.endOfFrame;
        if (mounted && intro.value == 0 && !intro.isAnimating) {
          intro.forward();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant LandingPage old) {
    super.didUpdateWidget(old);
    if (old.week != widget.week) {
      old.week?.removeListener(weekChanged);
      widget.week?.addListener(weekChanged);
      weekChanged();
    }
  }

  @override
  void dispose() {
    widget.week?.removeListener(weekChanged);
    scroll.removeListener(scrolled);
    intro.dispose();
    scroll.dispose();
    turn.dispose();
    depth.dispose();
    sectionsTimer?.cancel();
    super.dispose();
  }

  void scrolled() {
    if (scroll.hasClients && scroll.offset > 24) wantSections();
    if (!scroll.hasClients || MediaQuery.disableAnimationsOf(context)) return;
    final q = ((scroll.offset - artHeight * .08) / (artHeight * .9)).clamp(
      0.0,
      1.0,
    );
    if ((q - turn.value).abs() > .002) turn.value = q;
  }

  /// The Game of the week, as the week publishes it; its saved bundle (the
  /// summary and the paths it publishes, never the population) is read
  /// once.
  void weekChanged() {
    final id = widget.week?.value?.featured.gameId;
    if (id == featuredId || !mounted) return;
    setState(() => read(id));
  }

  void read(String? id) {
    featuredId = id;
    featured = id == null
        ? null
        : sections.future.then(
            (_) => widget.explorer.repository
                .load(id)
                .then<ExplorerBundle?>((b) => b, onError: (_) => null),
          );
    final readings = widget.readings;
    reading = id == null || readings == null
        ? null
        : sections.future.then(
            (_) => readings
                .load(id)
                .then<GameReading?>((r) => r, onError: (_) => null),
          );
  }

  /// The side the line makes the underdog, or without a line the side this
  /// game's own paths favour less.
  static ExplorerQuestion upset(ExplorerBundle b) {
    final claim = b.marginClaim;
    if (claim != null) {
      return claim.$1 == b.homeCode
          ? ExplorerQuestion.awayWin
          : ExplorerQuestion.homeWin;
    }
    var home = 0, away = 0;
    for (final m
        in b.distributions[ExplorerMetric.margin] ?? const <OutcomeMass>[]) {
      if (m.value > 0) home += m.count;
      if (m.value < 0) away += m.count;
    }
    return home >= away ? ExplorerQuestion.awayWin : ExplorerQuestion.homeWin;
  }

  /// A script to start from: the favourite, by the line (else the home
  /// side), down seven or more at the half.
  static MarketDefinition downAtHalf(ExplorerBundle b) {
    final claim = b.marginClaim;
    final home = claim == null || claim.$1 == b.homeCode;
    return MarketDefinition(
      gameId: b.member.gameId,
      family: MarketFamily.spread,
      period: MarketPeriod.firstHalf,
      entity: home ? 'H' : 'A',
      subject: home ? b.homeCode : b.awayCode,
      species: 'SPREAD',
      comparator: MarketComparator.under,
      line: -6.5,
    );
  }

  void ask(ExplorerQuestion Function(ExplorerBundle b) pick) {
    final id = featuredId;
    id == null ? widget.onOpenGame(null) : widget.onQuestion(id, pick);
  }

  void script(MarketDefinition Function(ExplorerBundle b) build) {
    final id = featuredId;
    id == null ? widget.onOpenGame(null) : widget.onScenario(id, build);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < 760;
    final space = context.qlSpacing;
    final sectionGap = SizedBox(height: space.vertical(QSpace.section));
    void open() => widget.onOpenGame(featuredId);
    final starters = [
      ('Who wins by a TD?', () => ask((b) => b.leadQuestion)),
      ('Down 7 at halftime', () => script(downAtHalf)),
      ('Show me an upset', () => ask(upset)),
    ];
    // Where there is room, the words on the left and the stack on the
    // right, the subheading, the action and the starters under the headline
    // on its one left edge. Narrower, the stack and then the words beneath
    // it on that same left edge; never centred.
    final hero = LayoutBuilder(
      builder: (context, box) {
        final stack = LandingFieldStack(clock: intro, turn: turn);
        if (phone) {
          artHeight = math.min(box.maxWidth * .95, size.height * .46);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: artHeight, child: stack),
              QPageFrame(
                bottom: space.vertical(QSpace.roomy),
                child: _HeroWords(
                  clock: intro,
                  grow: turn,
                  phone: true,
                  largest: 0,
                  onOpen: open,
                  starters: starters,
                ),
              ),
            ],
          );
        }
        return QPageFrame(
          top: space.vertical(QSpace.roomy),
          bottom: space.vertical(QSpace.section),
          child: LayoutBuilder(
            builder: (context, frame) {
              final gutter = space.horizontal(QSpace.section);
              if (frame.maxWidth < 900) {
                artHeight = math.min(520, frame.maxWidth * .6);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: artHeight, child: stack),
                    SizedBox(height: space.vertical(QSpace.roomy)),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: _HeroWords(
                          clock: intro,
                          grow: turn,
                          phone: false,
                          largest: 56,
                          onOpen: open,
                          starters: starters,
                        ),
                      ),
                    ),
                  ],
                );
              }
              final wordsWidth = ((frame.maxWidth - gutter) * .42).clamp(
                340.0,
                540.0,
              );
              final artWidth = frame.maxWidth - gutter - wordsWidth;
              artHeight = (artWidth * .86).clamp(360.0, 600.0);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: wordsWidth,
                    child: _HeroWords(
                      clock: intro,
                      grow: turn,
                      phone: false,
                      largest: 80,
                      onOpen: open,
                      starters: starters,
                    ),
                  ),
                  SizedBox(width: gutter),
                  Expanded(
                    child: SizedBox(height: artHeight, child: stack),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
    final tokens = QuantlayLandingTokens.of(context);
    final ground = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      children: [
        // Behind everything: the page ground, and the one huge field
        // drifting at a third of the page's speed. It is painted once and
        // moved as a layer, so scrolling never repaints it.
        Positioned.fill(child: ColoredBox(color: ground)),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: scroll,
            builder: (context, child) => Transform.translate(
              offset: Offset(
                0,
                -(scroll.hasClients ? scroll.offset : 0.0) * .35,
              ),
              child: child,
            ),
            child: RepaintBoundary(
              child: CustomPaint(painter: _Depth(depth, tokens)),
            ),
          ),
        ),
        QCompactScrollViewport(
          child: CustomScrollView(
            key: const ValueKey('landing-scroll'),
            controller: scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The hero on its matte stage, which repaints alone.
                    Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: _HeroStage(turn, tokens, ground),
                            ),
                          ),
                        ),
                        hero,
                      ],
                    ),
                    QPageFrame(
                      child: _Sections(
                        featured: featured,
                        reading: reading,
                        onOpenGame: () => widget.onOpenGame(featuredId),
                        onBuilder: () => widget.onBuilder(featuredId),
                        onExplore: (s) => script(s.explore),
                      ),
                    ),
                    sectionGap,
                    QuantlayFooter(onExplorer: widget.onExplorer),
                    SizedBox(height: QCompactScrollViewport.tail(context)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One football field seen down its length, drawn huge behind the whole
/// page and barely there: its near end far below the screen, its lines
/// converging toward the top, its numbers enormous at the bottom. Kept as
/// one picture for a size and palette.
class _DepthArt {
  Size? size;
  QuantlayLandingTokens? tokens;
  ui.Picture? picture;
  void dispose() {
    picture?.dispose();
    picture = null;
  }

  ui.Picture of(Size s, QuantlayLandingTokens t) {
    if (picture != null && s == size && identical(t, tokens)) return picture!;
    dispose();
    size = s;
    tokens = t;
    final w = s.width, h = s.height;
    // Perspective down the field: depth z in yards from the near end line.
    const d = 6.1;
    double y(double z) => h * .05 + h * 8.8 / (z + d);
    double half(double z) => w * 11 / (z + d);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(-w, -h, w * 3, h * 4));
    Paint ink(double width, double alpha) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = t.depth.withValues(alpha: t.depth.a * alpha);
    final cx = w / 2;
    // The sidelines, then a yard line every five, the goal lines firmer.
    for (final side in [-1.0, 1.0]) {
      canvas.drawLine(
        Offset(cx + side * half(0), y(0)),
        Offset(cx + side * half(120), y(120)),
        ink(2, 1),
      );
    }
    for (var z = 0.0; z <= 120; z += 5) {
      final goal = z == 10 || z == 110;
      final scale = d / (z + d);
      canvas.drawLine(
        Offset(cx - half(z), y(z)),
        Offset(cx + half(z), y(z)),
        ink(math.max(.4, (goal ? 3.2 : 2) * scale * 2.2), goal ? 1 : .8),
      );
    }
    // The numbers along both sides, lying flat on the turf.
    for (var m = 1; m <= 9; m++) {
      final z = 10.0 + 10 * m;
      final label = m <= 5 ? 10 * m : 100 - 10 * m;
      final size = 240 * d / (z + d);
      final text = TextPainter(
        text: TextSpan(
          text: '$label',
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: t.depth.withValues(alpha: t.depth.a * .9),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      for (final side in [-1.0, 1.0]) {
        final at = Offset(cx + side * half(z) * .72, y(z) - size * .08);
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.scale(1, .42);
        text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
        canvas.restore();
      }
      text.dispose();
    }
    // The overbleed: faint light spilling across the sections below the
    // hero, recorded with the field so it drifts with it (a third of the
    // page's speed) and costs nothing per frame.
    for (final (x, yy, glow) in [
      (w * .85, h * 1.15, t.stageGlow),
      (w * .12, h * 1.9, t.spill.withValues(alpha: t.spill.a * .5)),
      (w * .8, h * 2.6, t.stageGlow),
    ]) {
      final r = w * .9;
      canvas.drawCircle(
        Offset(x, yy),
        r,
        Paint()
          ..shader = ui.Gradient.radial(Offset(x, yy), r, [
            glow,
            glow.withValues(alpha: 0),
          ]),
      );
    }
    return picture = recorder.endRecording();
  }
}

/// The one huge field behind the page, as it was recorded.
class _Depth extends CustomPainter {
  _Depth(this.depth, this.tokens);
  final _DepthArt depth;
  final QuantlayLandingTokens tokens;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPicture(depth.of(size, tokens));

  @override
  bool shouldRepaint(_Depth old) =>
      old.depth != depth || !identical(old.tokens, tokens);
}

/// Behind the hero: its matte stage, warming toward ink-brown as the bottom
/// field turns, settling into the page ground at its foot.
class _HeroStage extends CustomPainter {
  _HeroStage(this.turn, this.tokens, this.ground) : super(repaint: turn);
  final ValueListenable<double> turn;
  final QuantlayLandingTokens tokens;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Color.lerp(tokens.stage, tokens.stageWarm, turn.value * .8)!;
    final foot = math.min(80.0, size.height * .16);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height - foot),
      Paint()..color = base,
    );
    final rect = Rect.fromLTWH(0, size.height - foot, size.width, foot);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
          base,
          ground,
        ]),
    );
  }

  @override
  bool shouldRepaint(_HeroStage old) =>
      old.turn != turn ||
      !identical(old.tokens, tokens) ||
      old.ground != ground;
}

/// The hero's words, its one action and the three things to start from,
/// all on one left edge, rising in turn once the path has landed. Beside
/// the stack the headline is set as large as its column allows, up to
/// [largest]; as the page scrolls on it grows from its foot, so it never
/// crowds the subheading, and is set narrow enough to grow within the page.
class _HeroWords extends StatelessWidget {
  const _HeroWords({
    required this.clock,
    required this.grow,
    required this.phone,
    required this.largest,
    required this.onOpen,
    required this.starters,
  });
  final Animation<double> clock;

  /// The page turn: the headline grows as the page scrolls on from the top.
  final ValueListenable<double> grow;
  final bool phone;
  final double largest;
  final VoidCallback onOpen;
  final List<(String, VoidCallback)> starters;

  static const headline = 'Explore the possibilities.';

  /// The display face at [size], its optical size following it.
  static TextStyle _display(TextStyle base, double size) => base.copyWith(
    fontSize: size,
    fontVariations: [
      for (final v in base.fontVariations ?? const <FontVariation>[])
        v.axis == 'opsz' ? FontVariation('opsz', math.min(72, size)) : v,
    ],
  );

  /// As large as [room] allows up to [largest], with the longest word
  /// whole on its line.
  static TextStyle _fit(TextStyle base, double room, double largest) {
    var size = math.min(largest, math.max(base.fontSize ?? 32, room * .15));
    final probe = TextPainter(
      text: TextSpan(text: 'possibilities.', style: _display(base, size)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    if (probe.width > room * .98) size *= room * .98 / probe.width;
    probe.dispose();
    return _display(base, math.max(base.fontSize ?? 32, size));
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final scheme = context.qlScheme;
    final space = context.qlSpacing;
    final growBy = phone ? .15 : .25;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth / (1 + growBy);
        final style = phone
            ? type.compactHeadline
            : _fit(type.displayLarge, room, largest);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Rise(
              clock: clock,
              start: LandingIntro.words,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: grow,
                    builder: (context, q, child) => Transform.scale(
                      scale: 1 + growBy * Curves.easeOut.transform(q),
                      alignment: Alignment.bottomLeft,
                      child: child,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: room),
                      child: Semantics(
                        header: true,
                        headingLevel: 1,
                        child: Text(headline, style: style),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: space.vertical(phone ? QSpace.tight : QSpace.snug),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Text(
                      'Every play changes the story. Find similar games, '
                      'build your script, see what follows.',
                      style: (phone ? type.compactBody : type.bodyLarge)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: space.vertical(QSpace.roomy)),
            _Rise(
              clock: clock,
              start: LandingIntro.action,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: phone ? double.infinity : null,
                  child: QAction(
                    key: const ValueKey('landing-open'),
                    label: 'Open tonight’s game',
                    onPressed: onOpen,
                  ),
                ),
              ),
            ),
            SizedBox(height: space.vertical(QSpace.snug)),
            _Rise(
              clock: clock,
              start: LandingIntro.starters,
              child: QWrap(
                alignment: WrapAlignment.start,
                gap: QSpace.tight,
                lineGap: QSpace.tight,
                children: [
                  for (final (label, onTap) in starters)
                    QChip(label, onTap: onTap),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A part of the hero that rises into place at [start] seconds on the
/// intro's clock, and takes no taps until it has mostly arrived.
class _Rise extends StatelessWidget {
  const _Rise({required this.clock, required this.start, required this.child});
  final Animation<double> clock;
  final double start;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final shown = clock.drive(
      CurveTween(
        curve: Interval(
          start / LandingIntro.seconds,
          ((start + LandingIntro.rise) / LandingIntro.seconds).clamp(0.0, 1.0),
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    return FadeTransition(
      opacity: shown,
      child: AnimatedBuilder(
        animation: shown,
        child: child,
        builder: (context, child) => IgnorePointer(
          ignoring: shown.value < .5,
          child: Transform.translate(
            offset: Offset(0, (1 - shown.value) * 10),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Beneath the hero: the history its bottom field turns into, the Game of
/// the week's scripts and the scenario builder.
class _Sections extends StatelessWidget {
  const _Sections({
    required this.featured,
    required this.reading,
    required this.onBuilder,
    required this.onExplore,
    required this.onOpenGame,
  });
  final Future<ExplorerBundle?>? featured;
  final Future<GameReading?>? reading;
  final VoidCallback onBuilder;
  final ValueChanged<LandingScript> onExplore;
  final VoidCallback onOpenGame;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    // One read of the Game of the week feeds both of its sections; its
    // reading feeds the translation-layer sections around them (the
    // Landing boards' order: statement, difference, what you get, how it
    // works, the record, then the page's own history, scripts and partner,
    // then tonight on the field).
    return FutureBuilder<GameReading?>(
      future: reading,
      builder: (context, read) => FutureBuilder<ExplorerBundle?>(
        future: featured,
        builder: (context, snapshot) {
          final b = snapshot.data;
          final r = read.data;
          final scripts = b == null
              ? const <LandingScript>[]
              : landingScripts(b);
          final waiting = snapshot.connectionState == ConnectionState.waiting;
          return QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.section,
            children: [
              LandingStatement(sims: r?.sims ?? 8192),
              if (r != null) LandingDifference(reading: r),
              LandingValue(reading: r),
              LandingSteps(sims: r?.sims ?? 8192),
              LandingRecord(record: r?.record),
              const _History(),
              LandingUnfold(
                kicker: b == null
                    ? 'One matchup, three scripts'
                    : '${b.awayCode} at ${b.homeCode} · one matchup, three scripts',
                title: 'One game. Many ways it unfolds.',
                scripts: scripts,
                fan: b?.paths ?? const [],
                away: b?.awayCode,
                home: b?.homeCode,
                onExplore: onExplore,
                note: b == null
                    ? null
                    : 'Counted over the first ${b.paths.length} of this game’s '
                          '${_thousands(b.populationCount)} simulated paths.',
                waiting: Text(
                  waiting
                      ? 'Reading the Game of the week’s paths…'
                      : 'The Game of the week’s paths are not published yet.',
                  style: type.caption,
                ),
              ),
              // The reader brings the script; the model runs it.
              LandingPartner(
                read: b == null ? null : LandingRead.from(b),
                onRun: onBuilder,
              ),
              if (r != null) LandingField(reading: r, onOpen: onOpenGame),
            ],
          );
        },
      ),
    );
  }

  static String _thousands(int n) {
    final s = '$n';
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.kicker, required this.title});
  final String kicker, title;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        Text(
          kicker.toUpperCase(),
          style: type.compactKicker.copyWith(
            color: QuantlayLandingTokens.of(context).copper,
          ),
        ),
        Semantics(
          header: true,
          headingLevel: 2,
          child: Text(title, style: type.headline),
        ),
      ],
    );
  }
}

/// Matching history, as an example: the site does not compute game
/// likeness yet, so nothing here is read from data. The hero's path runs
/// on down its rail into the first historical game as the section arrives.
class _History extends StatefulWidget {
  const _History();
  static const games = [
    (
      'DEN at KC · 2019',
      '89% alike',
      'Same 14-point spread, same wind call at kickoff.',
    ),
    (
      'CIN at KC · 2021',
      '82% alike',
      'Early KC lead, tied again by half — same shape through two quarters.',
    ),
    (
      'LAC at KC · 2022',
      '77% alike',
      'A fourth-quarter script that finished within one score.',
    ),
  ];
  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  final progress = ValueNotifier<double>(0);

  /// Where the path enters the first historical game, down the section.
  final entry = ValueNotifier<double?>(null);
  final firstCard = GlobalKey();
  ScrollPosition? position;
  bool still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
    final next = Scrollable.maybeOf(context)?.position;
    if (next != position) {
      position?.removeListener(measure);
      position = next?..addListener(measure);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
  }

  @override
  void dispose() {
    position?.removeListener(measure);
    progress.dispose();
    entry.dispose();
    super.dispose();
  }

  void measure() {
    if (!mounted) return;
    final section = context.findRenderObject();
    final card = firstCard.currentContext?.findRenderObject();
    if (section is RenderBox &&
        section.hasSize &&
        card is RenderBox &&
        card.hasSize) {
      entry.value = card
          .localToGlobal(Offset(0, card.size.height / 2), ancestor: section)
          .dy;
    }
    if (still) {
      progress.value = 1;
      return;
    }
    final p = position;
    if (p == null ||
        !p.hasPixels ||
        section is! RenderBox ||
        !section.hasSize) {
      return;
    }
    final viewport = RenderAbstractViewport.maybeOf(section);
    if (viewport == null) return;
    final top = viewport.getOffsetToReveal(section, 0).offset - p.pixels;
    final screen = p.viewportDimension;
    final next = ((screen * .95 - top) / (screen * .5)).clamp(0.0, 1.0);
    if ((next - progress.value).abs() > .002) progress.value = next;
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final space = context.qlSpacing;
    final tokens = QuantlayLandingTokens.of(context);
    final radius = QuantlaySurfaces.of(context).radius(QSurfaceRole.sheet);
    final rail = space.horizontal(QSpace.roomy);
    final cards = [
      for (final (i, (game, alike, note)) in _History.games.indexed)
        () {
          final card = QSurface(
            role: QSurfaceRole.sheet,
            padding: EdgeInsets.symmetric(
              horizontal: space.horizontal(QSpace.snug) + 2,
              vertical: space.vertical(QSpace.snug),
            ),
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.hair,
              children: [
                QRow(
                  gap: QSpace.tight,
                  children: [
                    Expanded(child: Text(game, style: type.label)),
                    QBadge(alike, ink: tokens.copper),
                  ],
                ),
                Text(note, style: type.caption),
              ],
            ),
          );
          if (i > 0) return card;
          // The historical game the path runs into takes its copper edge as
          // the path arrives.
          return KeyedSubtree(
            key: firstCard,
            child: ValueListenableBuilder<double>(
              valueListenable: progress,
              child: card,
              builder: (context, p, child) {
                final lit = ((p - .85) / .15).clamp(0.0, 1.0);
                return DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    border: Border.all(
                      color: tokens.copper.withValues(alpha: .75 * lit),
                    ),
                  ),
                  child: child,
                );
              },
            ),
          );
        }(),
    ];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: EdgeInsets.only(left: rail),
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.snug,
            children: [
              const _SectionHead(
                kicker: 'Matching history · example',
                title: 'We’ve seen this story before.',
              ),
              Text(
                'An illustration: game likeness is not computed from this '
                'week’s games yet.',
                style: type.caption,
              ),
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.tight,
                children: cards,
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: rail,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _Rail(progress, entry, tokens, reach: rail),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The hero's path, carried on down the history's rail and turning into
/// the first historical game.
class _Rail extends CustomPainter {
  _Rail(this.progress, this.entry, this.tokens, {required this.reach})
    : super(repaint: Listenable.merge([progress, entry]));
  final ValueNotifier<double> progress;
  final ValueNotifier<double?> entry;
  final QuantlayLandingTokens tokens;
  final double reach;
  @override
  void paint(Canvas canvas, Size size) {
    final y = entry.value;
    final p = progress.value;
    if (y == null || p <= 0) return;
    final x = size.width * .35;
    final path = Path()
      ..moveTo(x, 0)
      ..lineTo(x, y - 10)
      ..quadraticBezierTo(x, y, x + 10, y)
      ..lineTo(reach, y);
    final metric = path.computeMetrics().first;
    final part = metric.extractPath(
      0,
      metric.length * (p / .85).clamp(0.0, 1.0),
    );
    Paint ink(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color;
    canvas.drawPath(part, ink(tokens.copper.withValues(alpha: .16), 6.6));
    canvas.drawPath(part, ink(tokens.copper, 2.2));
    final node = ((p - .85) / .15).clamp(0.0, 1.0);
    if (node > 0) {
      canvas.drawCircle(
        Offset(reach, y),
        4 * (.4 + .6 * node),
        Paint()..color = tokens.nodeFill.withValues(alpha: node),
      );
      canvas.drawCircle(
        Offset(reach, y),
        4 * (.4 + .6 * node),
        ink(tokens.copper.withValues(alpha: node), 1.4),
      );
    }
  }

  @override
  bool shouldRepaint(_Rail old) =>
      old.progress != progress ||
      old.entry != entry ||
      !identical(old.tokens, tokens) ||
      old.reach != reach;
}
