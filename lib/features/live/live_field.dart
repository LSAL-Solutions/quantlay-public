import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../theme.dart';
import '../../widgets/pigment_game_card.dart' show GameCardPigment;
import '../../widgets/quantlay_carousel.dart' show QLivePip;
import '../../widgets/scene_motion.dart';

/// Where the ball is on a game in play's field, in yards from the away
/// team's goal line: the away team defends the left end zone and attacks the
/// home one on the right, as the team split sets the two sides. A schematic:
/// the ends the teams really defend change by quarter; the down and
/// distance's words say the true spot.
@immutable
class LiveSpot {
  const LiveSpot({
    required this.away,
    required this.home,
    this.offense,
    this.yardline100,
    this.toGo,
    this.driveYards,
  });
  final String away, home;

  /// The team with the ball, as a code.
  final String? offense;

  /// Yards from the ball to the end zone the offense attacks.
  final int? yardline100;
  final int? toGo;

  /// The drive's yards so far, net: where it began, behind the ball.
  final int? driveYards;

  /// Which way the offense goes: toward the home end zone for the away
  /// side, toward the away one for the home side.
  double get attack => offense == home ? -1 : 1;

  /// The ball, in yards from the away goal line; null without a spot.
  double? get ball {
    final yards = yardline100;
    if (offense == null || yards == null) return null;
    return offense == home ? yards.toDouble() : 100.0 - yards;
  }

  /// The line to gain; none when the goal line is it.
  double? get gain {
    final at = ball, distance = toGo, yards = yardline100;
    if (at == null || distance == null || yards == null || distance >= yards) {
      return null;
    }
    return at + attack * distance;
  }

  /// Where the drive began.
  double? get start {
    final at = ball, yards = driveYards;
    if (at == null || yards == null || yards == 0) return null;
    return (at - attack * yards).clamp(0.0, 100.0);
  }
}

/// What lies on a game in play's turf, from its sky.
enum LiveSurface { dry, wet, snow }

/// One page of a stadium video board: a line over what it shows, the thing
/// itself, and a line under it; [live] puts the in-play pip by its eyebrow.
@immutable
class LiveBoardPage {
  const LiveBoardPage({
    required this.eyebrow,
    required this.title,
    this.line,
    this.accent,
    this.live = false,
  });
  final String eyebrow, title;
  final String? line;
  final Color? accent;
  final bool live;
}

/// A game in play from a seat in the stands (owner 2026-10-21: "something
/// like this … the camera moves as they move down field, no need to show a
/// whole field all the time"; and, with a line drawing's video boards,
/// "shows the leader stats in the background so there is useful information
/// in the hero … a side profile view with the yard sticks and the line of
/// scrimmage stick"). Low behind the near sideline, looking across: the turf
/// at the foot of the frame with its numbers big, the far side's whole bowl
/// rising behind it (its front wall, lower bowl, concourse, upper deck under
/// its roof, the home crowd in its team's colours), the game's own sky over
/// the roof. The camera follows the ball down the field, the near numbers
/// sliding faster than the far stands; an end zone, its name and its goal
/// post come into view near a goal line. On the turf the broadcast's line of
/// scrimmage and line to gain and the drive's light; on the near sideline
/// the chain crew's down marker and sticks rise in front of the glass rail
/// and the front row's seats. The video boards on the roof ([boards], each
/// a list of pages it turns through) carry what the game holds now. By day
/// the stands throw their shadow; under the lights the roof's lamps bloom,
/// the turf is lit and cameras flash in the crowd. Still for anyone who
/// asked for less motion.
class LiveField extends StatefulWidget {
  const LiveField({
    super.key,
    required this.spot,
    this.boards = const [],
    this.down,
    this.night = false,
    this.indoors = false,
    this.surface = LiveSurface.dry,
    this.haze,
  });
  final LiveSpot spot;

  /// The three boards over the roof, left to right, each the pages it
  /// turns through; one with none stands empty, its place kept.
  final List<List<LiveBoardPage>> boards;

  /// The down on the chain crew's marker.
  final int? down;
  final bool night, indoors;
  final LiveSurface surface;

  /// The air the stadium stands in (the scene's sky at its horizon): the far
  /// stands fade toward it.
  final Color? haze;

  /// The boards' height, over the roof's line.
  static const boardHeight = 46.0;

  @override
  State<LiveField> createState() => _LiveFieldState();
}

class _LiveFieldState extends State<LiveField>
    with SingleTickerProviderStateMixin {
  /// A play's end: from where the marks were to where they are now, the
  /// camera travelling with the ball.
  late final AnimationController travel = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late _Marks from = _Marks.of(widget.spot), to = from;

  /// Apple's default spring, critically damped, its response a little under
  /// a second for a camera panning down the field: no overshoot, and a new
  /// spot arriving mid-glide starts from where the camera is.
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: math.pow(2 * math.pi / .8, 2).toDouble(),
    ratio: 1,
  );

  _Marks get now => _Marks.lerp(from, to, travel.value);

  /// The crowd, placed once: where each fan sits in the bowl.
  late final _Crowd crowd = _Crowd(
    Object.hash(widget.spot.away, widget.spot.home) & 0x7fffffff,
  );

  @override
  void didUpdateWidget(LiveField old) {
    super.didUpdateWidget(old);
    final next = _Marks.of(widget.spot);
    if (next == to) return;
    from = now;
    to = next;
    if (MediaQuery.disableAnimationsOf(context)) {
      travel.value = 1;
      return;
    }
    travel
      ..value = 0
      ..animateWith(SpringSimulation(_spring, 0, 1, 0));
  }

  @override
  void dispose() {
    travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spot = widget.spot;
    final lights = widget.night && !widget.indoors;
    final tokens = QuantlayLiveFieldTokens.of(context, night: lights);
    final fields = GameCardPigment.pair(spot.away, spot.home);
    final still = MediaQuery.disableAnimationsOf(context);
    final offense = switch (spot.offense) {
      final team? when team == spot.home => fields.home.field,
      final team? when team == spot.away => fields.away.field,
      _ => null,
    };
    final boards = widget.boards;
    final field = SceneMotion(
      enabled: !still,
      minimumHeight: 48,
      builder: (context, clock) => Stack(
        key: const ValueKey('live-field'),
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _StadiumPainter(
                  tokens: tokens,
                  away: fields.away,
                  home: fields.home,
                  awayName: _name(spot.away),
                  homeName: _name(spot.home),
                  homeCode: spot.home,
                  homeColours: _colours(spot.home, tokens),
                  awayColour: _colours(spot.away, tokens).first,
                  letters: context.qlType.teamAbbreviation,
                  surface: widget.surface,
                  lights: lights,
                  indoors: widget.indoors,
                  haze: widget.haze,
                  crowd: crowd,
                  from: from,
                  to: to,
                  travel: travel,
                  offense: offense,
                  attack: spot.attack,
                  down: widget.down,
                  boards: [for (final pages in boards) pages.isNotEmpty],
                ),
              ),
            ),
          ),
          // What lives between plays: the ball's light, the crowd's
          // cameras going off after dark.
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _AirPainter(
                  tokens: tokens,
                  clock: clock,
                  travel: travel,
                  from: from,
                  to: to,
                  crowd: crowd,
                  flashes: lights && !still,
                  breathe: !still,
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: _Boards.inset,
            right: _Boards.inset,
            height: LiveField.boardHeight,
            child: Row(
              spacing: _Boards.gap,
              children: [
                for (final (i, pages) in boards.indexed)
                  Expanded(
                    child: pages.isEmpty
                        ? const SizedBox.shrink()
                        : _Board(
                            key: ValueKey('live-board-$i'),
                            pages: pages,
                            clock: clock,
                            tokens: tokens,
                            lights: lights,
                            offset: i * 2.0,
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    // Wider than the stadium fills ([_Camera.stage]), it stands centred, its
    // sides falling away into the scene's sky.
    return LayoutBuilder(
      builder: (context, box) {
        final widest = box.maxHeight * _Camera.stage;
        if (!box.hasBoundedHeight || box.maxWidth <= widest) return field;
        return Center(
          child: SizedBox(
            width: widest,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              // A mask reads only alpha: any opaque ink, faded to nothing at
              // the stage's sides.
              shaderCallback: (rect) => LinearGradient(
                colors: [
                  tokens.stands.withValues(alpha: 0),
                  tokens.stands.withValues(alpha: 1),
                  tokens.stands.withValues(alpha: 1),
                  tokens.stands.withValues(alpha: 0),
                ],
                stops: const [0, .14, .86, 1],
              ).createShader(rect),
              child: field,
            ),
          ),
        );
      },
    );
  }

  /// The name an end zone carries: the team's place, else its code.
  static String _name(String code) =>
      (QuantlayTeams.nameOf(code) ?? code).toUpperCase();

  /// A side's colours as its fans wear them.
  static List<Color> _colours(String code, QuantlayLiveFieldTokens tokens) {
    final team = QuantlayTeams.byCode(code);
    if (team == null) return [tokens.crowd, tokens.crowd];
    return [team.primary, team.secondary];
  }
}

/// The boards' row over the roof.
abstract final class _Boards {
  static const inset = 12.0, gap = 10.0;

  static double width(int count, double frame) =>
      (frame - inset * 2 - gap * (count - 1)) / count;

  /// The middles of [count] boards across a frame [frame] wide.
  static List<double> middles(int count, double frame) {
    final each = width(count, frame);
    return [for (var i = 0; i < count; i++) inset + each * (i + .5) + gap * i];
  }
}

/// A stadium video board: a dark screen in its frame, its pages turning
/// every six seconds (still under reduced motion: its first page).
class _Board extends StatefulWidget {
  const _Board({
    super.key,
    required this.pages,
    required this.clock,
    required this.tokens,
    required this.lights,
    required this.offset,
  });
  final List<LiveBoardPage> pages;
  final ValueListenable<double> clock;
  final QuantlayLiveFieldTokens tokens;
  final bool lights;

  /// Seconds this board runs ahead of the clock, so the boards don't turn
  /// together.
  final double offset;

  static const every = 6.0;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  int page = 0;

  void tick() {
    final n = widget.pages.length;
    final t = widget.clock.value;
    final next = n < 2 || t == 0
        ? 0
        : ((t + widget.offset) / _Board.every).floor() % n;
    if (next != page && mounted) setState(() => page = next);
  }

  @override
  void initState() {
    super.initState();
    widget.clock.addListener(tick);
  }

  @override
  void didUpdateWidget(_Board old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(tick);
      widget.clock.addListener(tick);
    }
    if (page >= widget.pages.length) page = 0;
  }

  @override
  void dispose() {
    widget.clock.removeListener(tick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final type = context.qlType;
    final shown = widget.pages.isEmpty ? null : widget.pages[page];
    final ink = tokens.laces;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.screen,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: tokens.bank, width: 2),
        boxShadow: [
          if (widget.lights)
            BoxShadow(
              color: tokens.bloom.withValues(alpha: .35),
              blurRadius: 14,
            ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(7, 3, 7, 3),
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : QuantlayMotion.peer,
          child: shown == null
              ? const SizedBox.expand()
              : SizedBox.expand(
                  key: ValueKey(page),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 5,
                          children: [
                            if (shown.live) const QLivePip(size: 5),
                            Text(
                              shown.eyebrow,
                              maxLines: 1,
                              style: type.kicker.copyWith(
                                color: shown.accent ?? tokens.toGain,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          shown.title,
                          maxLines: 1,
                          style: type.label.copyWith(color: ink),
                        ),
                        if (shown.line case final line?)
                          Text(
                            line,
                            maxLines: 1,
                            style: type.caption.copyWith(
                              color: ink.withValues(alpha: .82),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Where the marks stand on the field: the ball, the line to gain and the
/// drive's start, in yards from the away goal line.
@immutable
class _Marks {
  const _Marks({this.ball, this.gain, this.start});
  factory _Marks.of(LiveSpot spot) =>
      _Marks(ball: spot.ball, gain: spot.gain, start: spot.start);
  final double? ball, gain, start;

  /// Where the camera looks: the ball, kept far enough from either end
  /// that its end zone comes into view rather than the stands beyond it.
  double get aim => (ball ?? 50).clamp(24.0, 76.0);

  static _Marks lerp(_Marks a, _Marks b, double t) {
    double? mix(double? x, double? y) =>
        x == null || y == null ? y : x + (y - x) * t;
    return _Marks(
      ball: mix(a.ball, b.ball),
      gain: mix(a.gain, b.gain),
      // A drive beginning starts from the ball.
      start: b.start == null ? null : mix(a.start ?? a.ball, b.start),
    );
  }

  /// The camera's aim part way through a glide: from the old aim to the
  /// new, even when the ball has gone (the half) or just arrived.
  static double aimAt(_Marks a, _Marks b, double t) =>
      a.aim + (b.aim - a.aim) * t;

  @override
  bool operator ==(Object other) =>
      other is _Marks &&
      other.ball == ball &&
      other.gain == gain &&
      other.start == start;

  @override
  int get hashCode => Object.hash(ball, gain, start);
}

/// The camera: low in the stands behind the near sideline, looking across
/// the field at the yard line [aim]. A point is [at] `x` yards from the
/// away goal line, `d` yards in from the far sideline (negative behind it,
/// [width] the near sideline, more toward the camera) and `up` yards above
/// the turf.
class _Camera {
  _Camera(this.size, this.aim) : w = size.width, h = size.height {
    f = (w / 2) * (depth + width) / reachFor(size);
    a = (nearAt - farAt) * h / (1 / depth - 1 / (depth + width));
    horizon = farAt * h - a / (depth + width);
  }
  final Size size;
  final double aim;
  final double w, h;
  late final double f, a, horizon;

  /// The field's width, sideline to sideline; the camera's distance behind
  /// the near sideline; and how far either side of [aim] it sees along the
  /// far sideline, in yards.
  static const width = 160 / 3, depth = 25.0, reach = 52.0;

  /// How far either side of the aim a frame sees: a phone's [reach], however
  /// wide the phone; a wider frame (a desktop's, owner 2026-10-22: the
  /// redesign "was for both mobile and desktop") more of the field, up to
  /// [widest], so its stands keep their height rather than growing with its
  /// width. [tall] is the focal length, in frame heights, past which it
  /// widens: a phone's own, at its widest (a Pro Max's).
  static double reachFor(Size size) =>
      ((size.width / 2) * (depth + width) / (tall * size.height))
          .clamp(reach, widest);
  static const widest = 72.0, tall = 1.25;

  /// The widest frame, in frame heights, the stadium fills: wider than that
  /// it stands on a stage of this width, centred ([LiveField]).
  static const stage = 2 * widest * tall / (depth + width);

  /// Where the far and near sidelines stand down the frame.
  static const farAt = .58, nearAt = .95;

  double z(double d) => depth + width - d;

  Offset at(double x, double d, [double up = 0]) {
    final away = z(d);
    return Offset(w / 2 + f * (x - aim) / away, horizon + (a - f * up) / away);
  }

  /// How the field's own axes run on the screen at a point on the turf (a
  /// yard along it, a yard across it toward the camera): the frame its
  /// painted letters and numbers are set in.
  Matrix4 frame(double x, double d) {
    final away = z(d);
    return Matrix4(
      f / away, 0, 0, 0, //
      f * (x - aim) / (away * away), a / (away * away), 0, 0,
      0, 0, 1, 0,
      0, 0, 0, 1,
    );
  }

  /// A yard along the field at depth [d], in pixels.
  double yard(double d) => f / z(d);

  /// A patch at height [up], [x0] to [x1] along and [d0] to [d1] across.
  Path quad(double x0, double x1, double d0, double d1, [double up = 0]) =>
      Path()..addPolygon([
        at(x0, d0, up),
        at(x1, d0, up),
        at(x1, d1, up),
        at(x0, d1, up),
      ], true);

  /// A wall at depth [d], [x0] to [x1] along, [u0] to [u1] up.
  Path wall(double x0, double x1, double d, double u0, double u1) =>
      Path()..addPolygon([
        at(x0, d, u0),
        at(x1, d, u0),
        at(x1, d, u1),
        at(x0, d, u1),
      ], true);

  /// The roof's front edge, where the boards stand.
  double get roof => at(aim, _Bowl.roofD, _Bowl.roofUp + 1.5).dy;
}

typedef _P = (double, double, double);

/// The bowl, in yards from the field (its far sideline at `d` 0, its away
/// goal line at `x` 0): the far side's front wall, lower bowl, concourse,
/// upper deck and roof, and each end's stands.
abstract final class _Bowl {
  static const wallD = -4.0, wallUp = 1.4;
  static const lower = <_P>[
    (-60, -4.6, 1.8),
    (160, -4.6, 1.8),
    (160, -26, 12),
    (-60, -26, 12),
  ];
  static const upper = <_P>[
    (-50, -28, 15.5),
    (150, -28, 15.5),
    (150, -46, 26),
    (-50, -46, 26),
  ];
  static const roofD = -30.0, roofUp = 29.0;

  /// Each end's stands: their front row behind the end line, rising away.
  static const right = <_P>[
    (113.6, -4.6, 1.8),
    (113.6, _Camera.width + 14, 1.8),
    (136, _Camera.width + 14, 12),
    (136, -4.6, 12),
  ];
  static const left = <_P>[
    (-13.6, _Camera.width + 14, 1.8),
    (-13.6, -4.6, 1.8),
    (-36, -4.6, 12),
    (-36, _Camera.width + 14, 12),
  ];

  static _P mix(_P p, _P q, double t) => (
    p.$1 + (q.$1 - p.$1) * t,
    p.$2 + (q.$2 - p.$2) * t,
    p.$3 + (q.$3 - p.$3) * t,
  );

  /// A point on a bank: [u] along its rows, [s] from its front row up.
  static _P on(List<_P> bank, double u, double s) =>
      mix(mix(bank[0], bank[1], u), mix(bank[3], bank[2], u), s);
}

/// Where each fan sits, placed once for the game, bank by bank, and which
/// colour each wears (0 and 1 the home side's, 2 the visitors', 3 and up
/// the crowd's own); and the crowd's cameras: where each sits, how often it
/// goes off and when.
class _Crowd {
  _Crowd(int seed) {
    final rng = math.Random(seed);
    for (final (bank, count) in [
      (_Bowl.lower, 7000),
      (_Bowl.upper, 5200),
      (_Bowl.right, 2400),
      (_Bowl.left, 2400),
    ]) {
      final fans = seats[bank] = [];
      for (var n = 0; n < count; n++) {
        final p = _Bowl.on(bank, rng.nextDouble(), rng.nextDouble());
        final pick = rng.nextDouble();
        fans.add((
          p,
          pick < .42
              ? 0
              : pick < .55
              ? 1
              : pick < .62
              ? 2
              : 3 + rng.nextInt(3),
        ));
      }
    }
    final flash = math.Random(seed ^ 0x51ed27);
    for (var i = 0; i < 60; i++) {
      final bank = i % 3 == 0 ? _Bowl.upper : _Bowl.lower;
      flashes.add((
        _Bowl.on(bank, flash.nextDouble(), flash.nextDouble()),
        4 + 9 * flash.nextDouble(),
        flash.nextDouble(),
      ));
    }
  }

  final seats = <List<_P>, List<(_P, int)>>{};
  final flashes = <(_P, double, double)>[];
}

class _StadiumPainter extends CustomPainter {
  _StadiumPainter({
    required this.tokens,
    required this.away,
    required this.home,
    required this.awayName,
    required this.homeName,
    required this.homeCode,
    required this.homeColours,
    required this.awayColour,
    required this.letters,
    required this.surface,
    required this.lights,
    required this.indoors,
    required this.haze,
    required this.crowd,
    required this.from,
    required this.to,
    required this.travel,
    required this.offense,
    required this.attack,
    required this.down,
    required this.boards,
  }) : super(repaint: travel);
  final QuantlayLiveFieldTokens tokens;
  final GameCardPigment away, home;
  final String awayName, homeName, homeCode;
  final List<Color> homeColours;
  final Color awayColour;
  final TextStyle letters;
  final LiveSurface surface;
  final bool lights, indoors;
  final Color? haze;
  final _Crowd crowd;
  final _Marks from, to;
  final Animation<double> travel;
  final Color? offense;
  final double attack;
  final int? down;

  /// Which of the boards' places hold a board.
  final List<bool> boards;

  static const _w = _Camera.width;

  /// The hash marks, 70 feet 9 inches in from each sideline.
  static const _hash = 23.58;

  /// The turf as the weather leaves it: darker and glossier wet, under a
  /// skin of white in snow.
  Color _ground(Color c) => switch (surface) {
    LiveSurface.dry => c,
    LiveSurface.wet => Color.lerp(c, tokens.wall, .16)!,
    LiveSurface.snow => Color.lerp(c, tokens.marking, .5)!,
  };

  /// The seats' own colour: the stands' concrete, toned to the home side.
  Color get _seat => Color.lerp(tokens.stands, homeColours.first, .16)!;

  @override
  void paint(Canvas canvas, Size size) {
    final t = travel.value;
    final marks = _Marks.lerp(from, to, t);
    final c = _Camera(size, _Marks.aimAt(from, to, t));
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-1, -40, size.width + 1, size.height));
    _bowl(canvas, size, c);
    _turf(canvas, size, c);
    _play(canvas, c, marks);
    _crew(canvas, c, marks);
    _foreground(canvas, size);
    canvas.restore();
  }

  /// The far side's stands, back to front, and each end's.
  void _bowl(Canvas canvas, Size size, _Camera c) {
    Path poly(List<_P> points) => Path()
      ..addPolygon([for (final p in points) c.at(p.$1, p.$2, p.$3)], true);
    Paint fill(Color colour) => Paint()..color = colour;
    // The press level behind the upper deck, its windows lit after dark.
    canvas.drawPath(c.wall(-50, 150, -46, 26, _Bowl.roofUp), fill(tokens.wall));
    final windows = fill(
      (lights ? tokens.lamp : tokens.standsLit).withValues(
        alpha: lights ? .5 : .4,
      ),
    );
    for (var x = -48.0; x < 150; x += 3.2) {
      canvas.drawPath(c.wall(x, x + 2.2, -46, 26.8, 28.2), windows);
    }
    // The upper deck, in the roof's shade by day.
    _seats(canvas, size, c, _Bowl.upper, upper: true);
    // The roof: its underside, then its front edge, its lamps along it.
    canvas.drawPath(
      poly([
        (-50, _Bowl.roofD, _Bowl.roofUp),
        (150, _Bowl.roofD, _Bowl.roofUp),
        (150, -48, _Bowl.roofUp),
        (-50, -48, _Bowl.roofUp),
      ]),
      fill(Color.lerp(tokens.wall, tokens.stands, .3)!),
    );
    canvas.drawPath(
      c.wall(-50, 150, _Bowl.roofD, _Bowl.roofUp, _Bowl.roofUp + 1.5),
      fill(tokens.standsLit),
    );
    if (!indoors) {
      final lamp = fill(tokens.lamp);
      final side = (c.yard(_Bowl.roofD) * .9).clamp(.8, 1.6);
      for (var x = -46.0; x < 148; x += 3) {
        final p = c.at(x, _Bowl.roofD, _Bowl.roofUp - .2);
        if (p.dx < -20 || p.dx > size.width + 20) continue;
        canvas.drawRect(
          Rect.fromCenter(center: p, width: side * 1.4, height: side),
          lamp,
        );
        if (lights) {
          final glow = Rect.fromCenter(
            center: p,
            width: side * 16,
            height: side * 9,
          );
          canvas.drawOval(
            glow,
            Paint()
              ..shader = RadialGradient(
                colors: [
                  tokens.bloom.withValues(alpha: tokens.bloom.a * .5),
                  tokens.bloom.withValues(alpha: 0),
                ],
              ).createShader(glow),
          );
        }
      }
    }
    // The concourse under the upper deck, its openings dark.
    canvas.drawPath(c.wall(-60, 160, -26, 12, 15.5), fill(tokens.wall));
    final openings = fill(Color.lerp(tokens.wall, tokens.stands, .4)!);
    for (var x = -56.0; x < 160; x += 14) {
      canvas.drawPath(c.wall(x, x + 6, -26, 12.4, 14.6), openings);
    }
    _seats(canvas, size, c, _Bowl.lower, upper: false);
    // The front wall, its pad in the home side's colour.
    canvas.drawPath(
      c.wall(-60, 160, _Bowl.wallD, 0, _Bowl.wallUp),
      fill(tokens.wall),
    );
    canvas.drawPath(
      c.wall(-60, 160, _Bowl.wallD, .45, 1.05),
      fill(Color.lerp(home.field, tokens.wall, .35)!),
    );
    // Each end's stands, where the camera turns to them.
    for (final bank in [_Bowl.right, _Bowl.left]) {
      final front = bank[0].$1;
      canvas.drawPath(
        poly([
          (front, bank[0].$2, 0),
          (front, bank[1].$2, 0),
          (front, bank[1].$2, _Bowl.wallUp),
          (front, bank[0].$2, _Bowl.wallUp),
        ]),
        fill(tokens.wall),
      );
      _seats(canvas, size, c, bank, upper: false);
    }
    // The ground round the field, to the walls.
    canvas.drawPath(
      c.quad(-13.6, 113.6, _Bowl.wallD, _w + 14),
      fill(_ground(tokens.apron)),
    );
  }

  /// A bank of seats: its rows, its stairs, and its crowd.
  void _seats(
    Canvas canvas,
    Size size,
    _Camera c,
    List<_P> bank, {
    required bool upper,
  }) {
    final front = c.at(c.aim, bank[0].$2, bank[0].$3);
    final back = c.at(c.aim, bank[3].$2, bank[3].$3);
    final (near, far) = lights
        ? (upper ? tokens.stands : tokens.standsLit, tokens.stands)
        : upper
        ? (
            Color.lerp(_seat, tokens.wall, .35)!,
            Color.lerp(_seat, tokens.wall, .45)!,
          )
        : (
            Color.lerp(_seat, tokens.standsLit, .2)!,
            Color.lerp(_seat, tokens.standsLit, .5)!,
          );
    final shape = Path()
      ..addPolygon([for (final p in bank) c.at(p.$1, p.$2, p.$3)], true);
    final span = Rect.fromLTRB(0, math.min(front.dy, back.dy), 1, math.max(front.dy, back.dy) + .01);
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [near, far],
        ).createShader(span),
    );
    Offset on(double u, double s) {
      final p = _Bowl.on(bank, u, s);
      return c.at(p.$1, p.$2, p.$3);
    }

    final rows = Paint()
      ..color = tokens.wall.withValues(alpha: .2)
      ..strokeWidth = .5;
    for (var k = 1; k < 18; k++) {
      canvas.drawLine(on(0, k / 18), on(1, k / 18), rows);
    }
    // The stairs up through it.
    final stairs = Paint()..color = Color.lerp(tokens.wall, near, .3)!;
    const flights = 16, gap = .0045;
    for (var k = 1; k < flights; k++) {
      final u = k / flights;
      canvas.drawPath(
        Path()..addPolygon([
          on(u - gap, 0),
          on(u + gap, 0),
          on(u + gap, 1),
          on(u - gap, 1),
        ], true),
        stairs,
      );
    }
    // The crowd, a speck a seat wide at its depth, its colours calmed in
    // the stands' light.
    final palette = [
      homeColours[0],
      homeColours[1],
      awayColour,
      tokens.crowd,
      Color.lerp(tokens.crowd, tokens.laces, .35)!,
      Color.lerp(tokens.crowd, tokens.wall, .5)!,
    ];
    final alpha = lights ? (upper ? .16 : .3) : (upper ? .5 : .66);
    final points = [for (var i = 0; i < palette.length; i++) <double>[]];
    for (final (p, colour) in crowd.seats[bank] ?? const <(_P, int)>[]) {
      final o = c.at(p.$1, p.$2, p.$3);
      if (o.dx < -2 || o.dx > size.width + 2 || o.dy > size.height) continue;
      points[colour].addAll([o.dx, o.dy]);
    }
    final side = (c.yard(bank[3].$2) * .55).clamp(.8, 2.0);
    for (final (i, list) in points.indexed) {
      if (list.isEmpty) continue;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(list),
        Paint()
          ..color = Color.lerp(palette[i], near, .45)!.withValues(alpha: alpha)
          ..strokeWidth = side
          ..strokeCap = StrokeCap.square,
      );
    }
  }

  /// The field: its turf mown in stripes, each end zone in its team's
  /// colour and name, the paint, the goal posts, and the light on it.
  void _turf(Canvas canvas, Size size, _Camera c) {
    canvas.drawPath(
      c.quad(-12, 112, -2, _w + 2),
      Paint()..color = _ground(tokens.marking),
    );
    canvas.drawPath(
      c.quad(-10, 110, 0, _w),
      Paint()..color = _ground(tokens.turf),
    );
    final stripe = Paint()..color = _ground(tokens.stripe);
    for (var x = 0; x < 100; x += 10) {
      canvas.drawPath(c.quad(x.toDouble(), x + 5.0, 0, _w), stripe);
    }
    canvas.drawPath(
      c.quad(-10, 0, 0, _w),
      Paint()..color = _ground(away.field),
    );
    canvas.drawPath(
      c.quad(100, 110, 0, _w),
      Paint()..color = _ground(home.field),
    );
    _paint(canvas, c);
    _letters(canvas, c);
    // The light: the field darkens away from the camera; the lamps' pool on
    // it at night; the stands' shadow across its far side by day.
    canvas.save();
    canvas.clipPath(c.quad(-13.6, 113.6, _Bowl.wallD, _w + 14));
    final far = c.at(c.aim, _Bowl.wallD).dy, near = c.at(c.aim, _w).dy;
    final depth = Rect.fromLTRB(0, far, size.width, near);
    canvas.drawRect(
      depth,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tokens.wall.withValues(alpha: lights ? .3 : .14),
            tokens.wall.withValues(alpha: 0),
          ],
        ).createShader(depth),
    );
    if (lights || indoors) {
      final middle = c.at(c.aim, _w * .5);
      final pool = Rect.fromCenter(
        center: middle,
        width: size.width * 1.6,
        height: (near - far) * 1.4,
      );
      canvas.drawOval(
        pool,
        Paint()
          ..shader = RadialGradient(
            colors: [tokens.pool, tokens.pool.withValues(alpha: 0)],
          ).createShader(pool),
      );
    } else if (tokens.shade.a > 0) {
      final top = c.at(c.aim, _Bowl.wallD).dy, foot = c.at(c.aim, 9).dy;
      final band = Rect.fromLTRB(0, top, size.width, foot);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tokens.shade, tokens.shade.withValues(alpha: 0)],
          ).createShader(band),
      );
    }
    if (surface == LiveSurface.wet && lights) {
      // A wet field holds the roof's lamps: a sheen along its far side.
      final sheen = Rect.fromLTRB(0, far, size.width, c.at(c.aim, 14).dy);
      canvas.drawRect(
        sheen,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tokens.bloom.withValues(alpha: .18),
              tokens.bloom.withValues(alpha: 0),
            ],
          ).createShader(sheen),
      );
    }
    canvas.restore();
    _posts(canvas, c);
    // The air between the camera and the far stands.
    if (haze case final air?) {
      final top = c.roof - 8, foot = c.at(c.aim, _Bowl.wallD).dy;
      final band = Rect.fromLTRB(0, top, size.width, foot);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [air.withValues(alpha: .26), air.withValues(alpha: .08)],
          ).createShader(band),
      );
    }
  }

  /// The paint: goal lines, a line every five yards, the hash marks at
  /// every yard along the sidelines and at the inbounds lines, and the
  /// try's mark at the two.
  void _paint(Canvas canvas, _Camera c) {
    final lines = Path()
      ..addPath(c.quad(-.25, .25, 0, _w), Offset.zero)
      ..addPath(c.quad(99.75, 100.25, 0, _w), Offset.zero);
    for (var x = 5; x < 100; x += 5) {
      lines.addPath(c.quad(x - .13, x + .13, .3, _w - .3), Offset.zero);
    }
    for (var x = 1; x < 100; x++) {
      if (x % 5 == 0) continue;
      for (final (d0, d1) in const [
        (.3, 1.0),
        (_hash - .33, _hash + .33),
        (_w - _hash - .33, _w - _hash + .33),
        (_w - 1.0, _w - .3),
      ]) {
        lines.addPath(c.quad(x - .07, x + .07, d0, d1), Offset.zero);
      }
    }
    for (final x in const [2.0, 98.0]) {
      lines.addPath(
        c.quad(x - .1, x + .1, _w / 2 - .5, _w / 2 + .5),
        Offset.zero,
      );
    }
    canvas.drawPath(lines, Paint()..color = _ground(tokens.marking));
  }

  /// The numbers, their feet twelve yards in from each sideline (upright
  /// to the camera on the near side, upside down on the far side, as they
  /// face their own sidelines), each with its arrow to its goal line; each
  /// end zone's name; and the home side's code at midfield in a ring.
  void _letters(Canvas canvas, _Camera c) {
    final em = letters.fontSize ?? 14;
    TextPainter laid(String text, Color colour) => TextPainter(
      text: TextSpan(text: text, style: letters.copyWith(color: colour)),
      textDirection: TextDirection.ltr,
    )..layout();
    void set(
      TextPainter glyph,
      double x,
      double d,
      double yards, {
      double turn = 0,
    }) {
      final p = c.at(x, d);
      if (p.dx < -80 || p.dx > c.w + 80) return;
      canvas
        ..save()
        ..translate(p.dx, p.dy)
        ..transform(
          (c.frame(x, d)
                ..multiply(Matrix4.rotationZ(turn))
                ..scaleByDouble(yards / em, yards / em, 1, 1))
              .storage,
        );
      glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
      canvas.restore();
    }

    final digits = <String, TextPainter>{};
    TextPainter digit(String d) => digits[d] ??= laid(d, tokens.marking);
    final arrow = Paint()..color = tokens.marking;
    for (var x = 10; x < 100; x += 10) {
      final n = (x <= 50 ? x : 100 - x).toString();
      for (final (d, turn, size) in const [
        (_w - 10.5, 0.0, 3.0),
        (10.5, math.pi, 2.4),
      ]) {
        final side = turn == 0 ? 1.0 : -1.0;
        set(digit(n[0]), x - 1.05 * side, d, size, turn: turn);
        set(digit(n[1]), x + 1.05 * side, d, size, turn: turn);
        if (x == 50) continue;
        final toward = x < 50 ? -1.0 : 1.0;
        final ax = x + toward * 2.6, ad = d - side * .8;
        canvas.drawPath(
          Path()..addPolygon([
            c.at(ax + toward * .8, ad),
            c.at(ax - toward * .2, ad - .55),
            c.at(ax - toward * .2, ad + .55),
          ], true),
          arrow,
        );
      }
    }
    for (final (name, ink, x, turn) in [
      (awayName, away.ink, -5.0, -math.pi / 2),
      (homeName, home.ink, 105.0, math.pi / 2),
    ]) {
      final glyphs = [
        for (final ch in name.characters) laid(ch, ink.withValues(alpha: .92)),
      ];
      final widths = [for (final g in glyphs) g.width / em];
      final run = widths.fold(0.0, (a, b) => a + b);
      final size = math.min(6.5, (_w - 10) / run);
      var along = -run * size / 2;
      for (final (i, g) in glyphs.indexed) {
        final middle = along + widths[i] * size / 2;
        final d = turn < 0 ? _w / 2 - middle : _w / 2 + middle;
        set(g, x, d, size, turn: turn);
        along += widths[i] * size;
      }
    }
    final ring = Path();
    for (var i = 0; i <= 48; i++) {
      final a = i / 48 * 2 * math.pi;
      final p = c.at(50 + 5 * math.cos(a), _w / 2 + 5 * math.sin(a));
      i == 0 ? ring.moveTo(p.dx, p.dy) : ring.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = tokens.marking.withValues(alpha: .55),
    );
    set(laid(homeCode, home.field), 50, _w / 2, 4);
  }

  /// The goal posts on each end line (the gooseneck up to a crossbar ten
  /// feet above the turf, uprights eighteen and a half feet apart rising
  /// thirty-five feet over it) and the orange pylons at each end zone's
  /// corners.
  void _posts(Canvas canvas, _Camera c) {
    const bar = 10 / 3, half = 18.5 / 6, top = bar + 35 / 3;
    final post = Paint()
      ..color = tokens.toGain
      ..strokeCap = StrokeCap.round;
    final width = (c.yard(_w / 2) * .28).clamp(1.0, 3.0);
    for (final x in const [-10.0, 110.0]) {
      final behind = x < 50 ? x - 2 : x + 2;
      canvas
        ..drawLine(
          c.at(behind, _w / 2),
          c.at(behind, _w / 2, 1.8),
          post..strokeWidth = width * 1.3,
        )
        ..drawLine(c.at(behind, _w / 2, 1.8), c.at(x, _w / 2, bar), post)
        ..drawLine(
          c.at(x, _w / 2 - half, bar),
          c.at(x, _w / 2 + half, bar),
          post..strokeWidth = width,
        )
        ..drawLine(
          c.at(x, _w / 2 - half, bar),
          c.at(x, _w / 2 - half, top),
          post..strokeWidth = width * .8,
        )
        ..drawLine(c.at(x, _w / 2 + half, bar), c.at(x, _w / 2 + half, top), post);
    }
    final pylon = Paint()..color = tokens.toGain;
    for (final x in const [-10.0, 0.0, 100.0, 110.0]) {
      for (final d in const [0.0, _w]) {
        final foot = c.at(x, d), head = c.at(x, d, .5);
        final half = (c.yard(d) * .2).clamp(.8, 3.0);
        canvas.drawRect(
          Rect.fromLTRB(foot.dx - half, head.dy, foot.dx + half, foot.dy),
          pylon,
        );
      }
    }
  }

  /// The play on the turf: the drive's light from where it began, the line
  /// to gain, the line of scrimmage over it, and the ball.
  void _play(Canvas canvas, _Camera c, _Marks marks) {
    final ball = marks.ball;
    if (ball == null) return;
    if (marks.start case final start? when (start - ball).abs() > .5) {
      final trail = Color.lerp(offense ?? tokens.laces, tokens.laces, .45)!;
      final a = c.at(start, _w / 2), b = c.at(ball, _w / 2);
      final lo = math.min(start, ball), hi = math.max(start, ball);
      Paint glow(double alpha) => Paint()
        ..shader = LinearGradient(
          colors: [trail.withValues(alpha: 0), trail.withValues(alpha: alpha)],
        ).createShader(Rect.fromPoints(a, b));
      canvas
        ..drawPath(c.quad(lo, hi, _w / 2 - 1.8, _w / 2 + 1.8), glow(.45))
        ..drawPath(c.quad(lo, hi, _w / 2 - .2, _w / 2 + .2), glow(.95));
    }
    void line(double x, Color colour) {
      canvas
        ..drawPath(
          c.quad(x - .7, x + .7, 0, _w),
          Paint()..color = colour.withValues(alpha: .2),
        )
        ..drawPath(
          c.quad(x - .22, x + .22, 0, _w),
          Paint()..color = colour.withValues(alpha: .95),
        );
    }

    if (marks.gain case final gain?) line(gain, tokens.toGain);
    line(ball, tokens.scrimmage);
    final spot = c.at(ball, _w / 2, .35);
    final ground = c.at(ball + .5, _w / 2 + .5);
    final length = (c.yard(_w / 2) * 2.2).clamp(9.0, 16.0);
    canvas
      ..drawOval(
        Rect.fromCenter(
          center: ground,
          width: length * 1.1,
          height: length * .28,
        ),
        Paint()
          ..color = tokens.wall.withValues(alpha: .45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      )
      ..save()
      ..translate(spot.dx, spot.dy)
      ..rotate(-.18);
    final body = Rect.fromCenter(
      center: Offset.zero,
      width: length,
      height: length * .58,
    );
    canvas
      ..drawOval(
        body,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.35, -.5),
            colors: [
              Color.lerp(tokens.ball, tokens.laces, .3)!,
              tokens.ball,
            ],
          ).createShader(body),
      )
      ..drawLine(
        Offset(-length * .16, -length * .03),
        Offset(length * .16, -length * .03),
        Paint()
          ..color = tokens.laces
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  /// The chain crew on the near sideline, in front of the camera: the down
  /// marker at the line of scrimmage showing the down, the two sticks ten
  /// yards apart, the front one at the line to gain.
  void _crew(Canvas canvas, _Camera c, _Marks marks) {
    final ball = marks.ball;
    if (ball == null) return;
    const d = _w + 2.2, tall = 2.7;
    final orange = tokens.toGain;
    final pole = Paint()
      ..color = tokens.wall
      ..strokeWidth = (c.yard(d) * .12).clamp(1.2, 3.0)
      ..strokeCap = StrokeCap.round;
    void stick(double x) {
      final foot = c.at(x, d), top = c.at(x, d, tall);
      canvas.drawLine(foot, top, pole);
      final flag = c.yard(d) * .55;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: top, width: flag, height: flag * 1.3),
          Radius.circular(flag * .2),
        ),
        Paint()..color = orange,
      );
    }

    if (marks.gain case final gain?) {
      stick(gain - attack * 10);
      stick(gain);
    }
    // The down marker: its flip card on top of its pole.
    final foot = c.at(ball, d), top = c.at(ball, d, tall + .4);
    canvas.drawLine(foot, top, pole);
    final card = c.yard(d) * 1.25;
    final face = Rect.fromCenter(
      center: top,
      width: card,
      height: card * .82,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(face, Radius.circular(card * .1)),
      Paint()..color = orange,
    );
    if (down case final n?) {
      final number = TextPainter(
        text: TextSpan(
          text: '$n',
          style: letters.copyWith(color: tokens.wall),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final scale = face.height * .82 / number.height;
      canvas
        ..save()
        ..translate(face.center.dx, face.center.dy)
        ..scale(scale);
      number.paint(canvas, Offset(-number.width / 2, -number.height / 2));
      canvas.restore();
    }
  }

  /// The boards' posts on the roof; the near rail's glass and the front
  /// row's seat backs, at the foot of the frame.
  void _foreground(Canvas canvas, Size size) {
    final h = size.height, w = size.width;
    if (boards.isNotEmpty) {
      final roof = _Camera(size, 50).roof;
      final post = Paint()
        ..color = tokens.bank
        ..strokeWidth = 2;
      final width = _Boards.width(boards.length, w);
      for (final (i, middle) in _Boards.middles(boards.length, w).indexed) {
        if (!boards[i]) continue;
        for (final x in [middle - width * .28, middle + width * .28]) {
          canvas.drawLine(
            Offset(x, LiveField.boardHeight - 2),
            Offset(x, roof + 1),
            post,
          );
        }
      }
    }
    final rail = h * .875;
    final glass = Rect.fromLTRB(0, rail, w, h * .94);
    canvas
      ..drawRect(
        glass,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              tokens.laces.withValues(alpha: .1),
              tokens.laces.withValues(alpha: .2),
            ],
          ).createShader(glass),
      )
      ..drawRect(
        Rect.fromLTRB(0, rail - 1.5, w, rail + .5),
        Paint()..color = tokens.standsLit,
      )
      ..drawLine(
        Offset(0, rail - 1.5),
        Offset(w, rail - 1.5),
        Paint()
          ..color = tokens.laces.withValues(alpha: .6)
          ..strokeWidth = .6,
      );
    // The front row's seat backs, in the home side's colour.
    final seat = Color.lerp(home.field, tokens.wall, .45)!;
    final back = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(seat, tokens.laces, .12)!, seat],
      ).createShader(Rect.fromLTRB(0, h * .92, w, h));
    const across = 7;
    final each = w / across;
    for (var i = -1; i <= across; i++) {
      final x = i * each + each * .5;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x + each * .06, h * .925, each * .88, h * .1),
          topLeft: Radius.circular(each * .18),
          topRight: Radius.circular(each * .18),
        ),
        back,
      );
    }
  }

  @override
  bool shouldRepaint(_StadiumPainter old) =>
      old.tokens != tokens ||
      old.away.field != away.field ||
      old.home.field != home.field ||
      old.awayName != awayName ||
      old.homeName != homeName ||
      old.letters != letters ||
      old.surface != surface ||
      old.lights != lights ||
      old.indoors != indoors ||
      old.haze != haze ||
      old.from != from ||
      old.to != to ||
      old.offense != offense ||
      old.down != down ||
      !listEquals(old.boards, boards);
}

/// What lives between plays: a soft light on the ball as it waits for the
/// snap, and after dark the crowd's cameras going off here and there.
class _AirPainter extends CustomPainter {
  _AirPainter({
    required this.tokens,
    required this.clock,
    required this.travel,
    required this.from,
    required this.to,
    required this.crowd,
    required this.flashes,
    required this.breathe,
  }) : super(repaint: Listenable.merge([clock, travel]));
  final QuantlayLiveFieldTokens tokens;
  final ValueListenable<double> clock;
  final Animation<double> travel;
  final _Marks from, to;
  final _Crowd crowd;
  final bool flashes, breathe;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final c = _Camera(size, _Marks.aimAt(from, to, travel.value));
    if (flashes) {
      for (final (p, period, phase) in crowd.flashes) {
        final k = (t + phase * period) % period;
        if (k > .14) continue;
        final o = c.at(p.$1, p.$2, p.$3);
        if (o.dx < 0 || o.dx > size.width) continue;
        final fade = 1 - k / .14;
        canvas
          ..drawCircle(
            o,
            3,
            Paint()..color = tokens.flash.withValues(alpha: .25 * fade),
          )
          ..drawCircle(
            o,
            1,
            Paint()..color = tokens.flash.withValues(alpha: fade),
          );
      }
    }
    final ball = _Marks.lerp(from, to, travel.value).ball;
    if (ball == null || !breathe) return;
    final spot = c.at(ball, _Camera.width / 2, .35);
    final r =
        (c.yard(_Camera.width / 2) * 2.4).clamp(10.0, 18.0) *
        (1 + .12 * math.sin(t * 2 * math.pi / 2.6));
    canvas.drawCircle(
      spot,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            tokens.laces.withValues(alpha: .22),
            tokens.laces.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: spot, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_AirPainter old) =>
      old.tokens != tokens ||
      old.from != from ||
      old.to != to ||
      old.flashes != flashes ||
      old.breathe != breathe;
}
