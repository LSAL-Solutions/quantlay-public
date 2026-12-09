import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../explorer/explorer_bundle.dart';
import 'landing_scrub.dart';

double _ease(double t) {
  final c = t.clamp(0.0, 1.0);
  return c * c * (3 - 2 * c);
}

double _stage(double p, double a, double b) => _ease((p - a) / (b - a));

/// A script the reader might bring, read in the game's own published
/// paths: the favourite down seven or more at the half. Whether the
/// favourite wins, path by path; the paths that fit the script; and how
/// often the favourite wins over every path, then over a third of the
/// script's paths, two thirds, and all of them: the number a rerun settles
/// on.
@immutable
class LandingRead {
  const LandingRead({
    required this.favourite,
    required this.won,
    required this.kept,
    required this.base,
    required this.runs,
  });
  final String favourite;

  /// Whether the favourite wins, over every published path in order.
  final List<bool> won;

  /// The paths that fit the script, in the order the game publishes them.
  final List<int> kept;

  /// The favourite's win share over every path, and after each of the three
  /// passes over the script's paths, in percent.
  final int base;
  final List<int> runs;

  /// How many paths the game publishes.
  int get of => won.length;

  /// Read once per bundle: the section rebuilds as the page scrolls, and
  /// the read walks every path.
  static final _of = Expando<LandingRead>('landingRead');
  static LandingRead? from(ExplorerBundle b) {
    final kept = _of[b];
    if (kept != null) return kept;
    final made = _from(b);
    if (made != null) _of[b] = made;
    return made;
  }

  static LandingRead? _from(ExplorerBundle b) {
    final all = b.paths;
    if (all.isEmpty) return null;
    final claim = b.marginClaim;
    final home = claim == null || claim.$1 == b.homeCode;
    final sign = home ? 1 : -1;
    final won = [for (final p in all) p.margin[4] * sign > 0];
    final kept = [
      for (var i = 0; i < all.length; i++)
        if (all[i].margin[1] * sign <= -7) i,
    ];
    int share(int n) {
      final take = kept.take(n).toList();
      if (take.isEmpty) return 0;
      return (take.where((i) => won[i]).length * 100 / take.length).round();
    }

    final (a, c) = passes(kept.length);
    return LandingRead(
      favourite: home ? b.homeCode : b.awayCode,
      won: won,
      kept: kept,
      base: (won.where((w) => w).length * 100 / won.length).round(),
      runs: [share(a), share(c), share(kept.length)],
    );
  }

  /// Where the three passes over [k] paths end: a third, two thirds, all;
  /// each at least one path once there is one.
  static (int, int) passes(int k) {
    final a = math.min(k, math.max(1, k ~/ 3));
    return (a, math.min(k, math.max(a, k * 2 ~/ 3)));
  }
}

/// "Know something the model doesn't? Tell it.": the reader's read and the
/// model's math, told in the game's own simulated paths, one dot each. Its
/// words and its button stand at rest; its figure plays by scroll as the
/// section passes. The reads drop in; a scan runs down from them through
/// every path, keeping the ones that fit; those gather into the reader's
/// script and are rerun pass by pass while the scoreboard flips toward the
/// number that stops moving.
class LandingPartner extends StatefulWidget {
  const LandingPartner({super.key, required this.read, required this.onRun});
  final LandingRead? read;
  final VoidCallback onRun;

  static const steps = [
    (0.0, 'It starts wide: every way this game could go.'),
    (
      .24,
      'You add what you know. A banged-up QB, a windy night, a slow start.',
    ),
    (.42, 'It keeps only the paths that fit your script.'),
    (
      .66,
      'Then it reruns the sim inside your script until the number stops moving.',
    ),
    (.93, 'Your read. Its math. Your number.'),
  ];

  @override
  State<LandingPartner> createState() => _LandingPartnerState();
}

class _LandingPartnerState extends State<LandingPartner> {
  /// The figure's laid-out text: the scoreboard's glyphs, its lines.
  final texts = _Texts();

  @override
  void dispose() {
    texts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final read = widget.read;
    final tokens = QuantlayLandingTokens.of(context);
    final type = context.qlType;
    final phone = MediaQuery.sizeOf(context).width < 760;
    final favourite = read?.favourite ?? 'The favourite';
    final inputs = ['$favourite starts slow', 'Wind 20 mph', 'QB playing hurt'];
    final number = type.compactNumber.copyWith(
      fontSize: phone ? 30 : 38,
      height: 1,
      color: tokens.sign,
    );
    final labels = type.metadata;
    final strong = type.metadata.copyWith(
      color: tokens.copper,
      fontWeight: FontWeight.w600,
    );
    final digits = read == null
        ? 2
        : math.max(
            2,
            [read.base, ...read.runs].map((v) => '$v'.length).reduce(math.max),
          );
    return LandingScrub(
      builder: (context, progress) => QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          QColumn(
            crossAxisAlignment: CrossAxisAlignment.center,
            gap: QSpace.hair,
            children: [
              Text(
                'YOUR READ · THE MODEL’S MATH',
                textAlign: TextAlign.center,
                style: type.compactKicker.copyWith(color: tokens.copper),
              ),
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  'Know something the model doesn’t? Tell it.',
                  textAlign: TextAlign.center,
                  style: type.headline,
                ),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) {
              final glyph = texts.of('0', number);
              final worlds = _Worlds(
                box.maxWidth,
                read?.of ?? 512,
                read?.kept.length ?? 0,
                digits: digits,
                card: Size(glyph.width + 12, glyph.height * 1.18 + 6),
              );
              // The reader's read, dropping in above the paths: one from
              // the left, one from above, one from the right.
              final chips = [
                for (final (i, label) in inputs.indexed)
                  () {
                    final shown = progress.drive(
                      CurveTween(
                        curve: Interval(
                          .24 + .04 * i,
                          .34 + .04 * i,
                          curve: Curves.easeInOut,
                        ),
                      ),
                    );
                    final from = const [
                      Offset(-40, 0),
                      Offset(0, -24),
                      Offset(40, 0),
                    ][i];
                    return ClipRect(
                      clipper: const LandingClipInflated(64),
                      child: FadeTransition(
                        opacity: shown,
                        child: AnimatedBuilder(
                          animation: shown,
                          builder: (context, child) => Transform.translate(
                            offset: from * (1 - shown.value),
                            child: child,
                          ),
                          child: QBadge(label, ink: tokens.copper),
                        ),
                      ),
                    );
                  }(),
              ];
              return SizedBox(
                height: worlds.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _WorldsPainter(
                            progress,
                            tokens,
                            worlds,
                            read,
                            texts,
                            number: number,
                            labels: labels,
                            strong: strong,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: QRow(
                            gap: QSpace.tight,
                            mainAxisSize: MainAxisSize.min,
                            children: chips,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          // One line at a time, as the story moves on.
          SizedBox(
            height: 44,
            child: ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (context, p, _) {
                var index = 0;
                for (final (i, (at, _)) in LandingPartner.steps.indexed) {
                  if (p >= at) index = i;
                }
                return AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 260),
                  child: Text(
                    LandingPartner.steps[index].$2,
                    key: ValueKey(index),
                    textAlign: TextAlign.center,
                    style: type.compactBody.copyWith(
                      color: context.qlScheme.onSurface,
                    ),
                  ),
                );
              },
            ),
          ),
          QColumn(
            crossAxisAlignment: CrossAxisAlignment.center,
            gap: QSpace.tight,
            children: [
              QAction(
                key: const ValueKey('landing-run-script'),
                label: 'Run your script',
                onPressed: widget.onRun,
              ),
              Text(
                read == null
                    ? 'The read above is an example.'
                    : 'The read above is an example; the paths and the '
                          'number are this game’s own, ${read.kept.length} '
                          'of ${read.of} published paths with '
                          '${read.favourite} down 7+ at the half.',
                textAlign: TextAlign.center,
                style: type.caption,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Where the figure's things sit: every published path as one dot, 32 to a
/// row under the reads; the block the script's paths gather into, a little
/// larger, in the middle of the grid; and the scoreboard beneath.
class _Worlds {
  _Worlds(
    double width,
    this.count,
    this.kept, {
    required this.digits,
    required this.card,
  }) {
    rows = math.max(1, (count / cols).ceil());
    pitch = math.min(width / cols, 16.0);
    left = (width - cols * pitch) / 2;
    gridHeight = rows * pitch;
    final k = math.max(1, kept);
    blockCols = math.min(cols, math.max(8, math.sqrt(k * 2.4).ceil()));
    final blockRows = (k / blockCols).ceil();
    blockPitch = math.min(
      pitch * 1.2,
      math.min(cols * pitch / blockCols, gridHeight / blockRows),
    );
    blockLeft = left + (cols * pitch - blockCols * blockPitch) / 2;
    blockTop = gridTop + (gridHeight - blockRows * blockPitch) / 2;
  }

  static const cols = 32;

  /// Room for the reads above the paths.
  static const gridTop = 44.0;

  final int count, kept, digits;

  /// One scoreboard card.
  final Size card;
  late final int rows, blockCols;
  late final double pitch, left, gridHeight, blockPitch, blockLeft, blockTop;

  double get gridWidth => cols * pitch;
  double get dot => pitch * .56;
  double get boardTop => gridTop + gridHeight + 20;
  double get height => boardTop + card.height + 58;

  Offset cell(int i) => Offset(
    left + (i % cols + .5) * pitch,
    gridTop + (i ~/ cols + .5) * pitch,
  );

  Offset slot(int j) => Offset(
    blockLeft + (j % blockCols + .5) * blockPitch,
    blockTop + (j ~/ blockCols + .5) * blockPitch,
  );

  bool same(_Worlds other) =>
      count == other.count &&
      kept == other.kept &&
      digits == other.digits &&
      card == other.card &&
      pitch == other.pitch &&
      left == other.left;
}

/// Laid-out text the figure draws, kept while its type holds.
class _Texts {
  final _kept = <(String, TextStyle), TextPainter>{};

  TextPainter of(String text, TextStyle style) => _kept.putIfAbsent(
    (text, style),
    () => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(),
  );

  void dispose() {
    for (final t in _kept.values) {
      t.dispose();
    }
    _kept.clear();
  }
}

/// Every path, the scan that keeps the script's, their gathering, the
/// reruns, and the scoreboard flipping to the number that stops moving.
class _WorldsPainter extends CustomPainter {
  _WorldsPainter(
    this.progress,
    this.tokens,
    this.w,
    this.read,
    this.texts, {
    required this.number,
    required this.labels,
    required this.strong,
  }) : super(repaint: progress);
  final ValueListenable<double> progress;
  final QuantlayLandingTokens tokens;
  final _Worlds w;
  final LandingRead? read;
  final _Texts texts;
  final TextStyle number, labels, strong;

  static const scanFrom = .40, scanTo = .55;
  static const gatherFrom = .55, gatherTo = .68;

  /// When each rerun starts, and when its number lands on the board.
  static const passes = [.68, .76, .84];
  static const flips = [.73, .81, .89];
  static const settle = .93;

  /// Each kept path's place in the block.
  late final Map<int, int> slotOf = {
    for (final (j, i) in (read?.kept ?? const <int>[]).indexed) i: j,
  };

  /// The unkept dots' places, split once by outcome, and all of them: the
  /// figure before the scan and after it draws these as they are, and only
  /// the scan itself partitions them per frame.
  late final (Float32List wins, Float32List losses, Float32List all) unkept =
      () {
        final wins = <double>[], losses = <double>[], all = <double>[];
        for (var i = 0; i < w.count; i++) {
          if (slotOf.containsKey(i)) continue;
          final c = w.cell(i);
          (read != null && read!.won[i] ? wins : losses)
            ..add(c.dx)
            ..add(c.dy);
          all
            ..add(c.dx)
            ..add(c.dy);
        }
        return (
          Float32List.fromList(wins),
          Float32List.fromList(losses),
          Float32List.fromList(all),
        );
      }();

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.value;
    final read = this.read;
    final s = (w.pitch / 11).clamp(.8, 1.5);
    final win = tokens.copper, loss = tokens.trunk;
    final d = w.dot;

    // Every path, one dot: copper where the favourite wins. The ones the
    // scan has passed that do not fit the script dim, then fade away.
    final scan = _stage(p, scanFrom, scanTo);
    final scanY = _Worlds.gridTop + w.gridHeight * scan;
    final away = _stage(p, gatherFrom, gatherTo);
    void dots(Float32List xy, Color color, double alpha, double diameter) {
      if (xy.isEmpty) return;
      canvas.drawRawPoints(
        ui.PointMode.points,
        xy,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = diameter
          ..strokeCap = StrokeCap.round,
      );
    }

    final lossAlpha = read == null ? .3 : .45;
    final dimAlpha = .12 * (1 - .75 * away);
    if (scan <= 0) {
      dots(unkept.$1, win, .5, d);
      dots(unkept.$2, loss, lossAlpha, d);
    } else if (scan >= 1) {
      dots(unkept.$3, loss, dimAlpha, d * .8);
    } else {
      final wins = <double>[], losses = <double>[], dim = <double>[];
      for (var i = 0; i < w.count; i++) {
        if (slotOf.containsKey(i)) continue;
        final c = w.cell(i);
        final list = c.dy <= scanY
            ? dim
            : read != null && read.won[i]
            ? wins
            : losses;
        list
          ..add(c.dx)
          ..add(c.dy);
      }
      dots(Float32List.fromList(wins), win, .5, d);
      dots(Float32List.fromList(losses), loss, lossAlpha, d);
      dots(Float32List.fromList(dim), loss, dimAlpha, d * .8);
    }

    // The scan, running down from the reads.
    if (scan > 0 && scan < 1) {
      final band = Rect.fromLTWH(
        w.left - 6,
        scanY - 12 * s,
        w.gridWidth + 12,
        12 * s,
      );
      canvas.drawRect(
        band,
        Paint()
          ..shader = ui.Gradient.linear(band.topCenter, band.bottomCenter, [
            tokens.spill.withValues(alpha: 0),
            tokens.spill.withValues(alpha: tokens.spill.a * 1.6),
          ]),
      );
      canvas.drawLine(
        Offset(w.left - 6, scanY),
        Offset(w.left + w.gridWidth + 6, scanY),
        Paint()
          ..color = tokens.copperLight
          ..strokeWidth = 1.2 * s,
      );
    }

    // The script's paths: ringed as the scan finds them, gathering into
    // the block with their outcomes forgotten, then rerun a third at a time.
    if (read != null) {
      final k = read.kept.length;
      final (a, c) = LandingRead.passes(k);
      final third = [0, a, c, k];
      for (final (j, i) in read.kept.indexed) {
        final from = w.cell(i), to = w.slot(j);
        final found = scan > 0 && from.dy <= scanY;
        final lag = k <= 1 ? 0.0 : j / (k - 1) * .35;
        final raw = (p - gatherFrom) / (gatherTo - gatherFrom) - lag;
        final g = Curves.easeInOutCubic.transform((raw / .65).clamp(0.0, 1.0));
        final at = Offset.lerp(from, to, g)!;
        final q = j < third[1]
            ? 0
            : j < third[2]
            ? 1
            : 2;
        final span = math.max(1, third[q + 1] - third[q]);
        final start = passes[q] + .055 * (j - third[q]) / span;
        final lit = _stage(p, start, start + .015);
        final outcome = read.won[i] ? win : loss;
        final Color color;
        final double alpha;
        if (g <= 0) {
          color = outcome;
          alpha = found ? .95 : (read.won[i] ? .5 : .45);
        } else if (lit <= 0) {
          color = Color.lerp(outcome, loss, g)!;
          alpha = ui.lerpDouble(.95, .22, g)!;
        } else {
          color = outcome;
          alpha = .22 + .73 * lit;
        }
        final pop = lit > 0 && lit < 1 ? 1 + .45 * (1 - lit) : 1.0;
        final radius = d / 2 * (1 + .3 * g) * pop;
        canvas.drawCircle(
          at,
          radius,
          Paint()..color = color.withValues(alpha: alpha),
        );
        if (found && g <= 0) {
          canvas.drawCircle(
            at,
            radius + 1.6 * s,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .8 * s
              ..color = tokens.copperLight.withValues(alpha: .7),
          );
        }
      }
    }

    _board(canvas, size, p, s);
  }

  /// The scoreboard: the favourite's win share on split-flap cards, flipping
  /// as each rerun lands; what it counts; and the run of numbers so far.
  void _board(Canvas canvas, Size size, double p, double s) {
    final read = this.read;
    final some = read != null && read.kept.isNotEmpty;
    final values = <int?>[read?.base, if (some) ...read.runs];
    var index = 0;
    var flip = 1.0;
    for (var q = 0; q < flips.length && q + 1 < values.length; q++) {
      if (p >= flips[q]) {
        index = q + 1;
        flip = ((p - flips[q]) / .03).clamp(0.0, 1.0);
      }
    }
    String pad(int? v) => (v == null ? '–' : '$v').padLeft(w.digits);
    final now = pad(values[index]);
    final before = index > 0 ? pad(values[index - 1]) : null;
    final card = w.card;
    final gap = 4 * s;
    final percent = texts.of('%', number.copyWith(color: tokens.copper));
    final width =
        w.digits * card.width + (w.digits - 1) * gap + gap * 2 + percent.width;
    var x = (size.width - width) / 2;
    final top = w.boardTop;
    for (var c = 0; c < w.digits; c++) {
      final rect = Rect.fromLTWH(x, top, card.width, card.height);
      final to = now[c];
      final from = before?[c];
      _flap(
        canvas,
        rect,
        from == null || from == to || flip >= 1 ? null : from,
        to,
        flip,
        s,
      );
      x += card.width + gap;
    }
    percent.paint(
      canvas,
      Offset(x + gap, top + (card.height - percent.height) / 2),
    );

    // It stops moving: a copper rule settles under the number.
    final rule = _stage(p, settle, 1);
    if (rule > 0 && some) {
      final y = top + card.height + 4 * s;
      final half = width / 2 * rule;
      canvas.drawLine(
        Offset(size.width / 2 - half, y),
        Offset(size.width / 2 + half, y),
        Paint()
          ..color = tokens.copper
          ..strokeWidth = 1.6 * s
          ..strokeCap = StrokeCap.round,
      );
    }

    // What the board counts.
    final favourite = read?.favourite ?? '';
    final run = p >= passes[2]
        ? 3
        : p >= passes[1]
        ? 2
        : 1;
    final label = read == null
        ? 'Waiting for the Game of the week’s paths'
        : p < passes[0]
        ? '$favourite wins · all ${read.of} paths'
        : !some
        ? 'No published path fits this script'
        : p < settle
        ? '$favourite wins · your script · run $run of 3'
        : '$favourite wins · your script · ${read.kept.length} paths';
    final line = texts.of(label, labels);
    final labelTop = top + card.height + 12 * s;
    line.paint(canvas, Offset((size.width - line.width) / 2, labelTop));

    // The run of numbers so far: every path, then each rerun, the last in
    // copper once it stops moving.
    if (!some || p < passes[0]) return;
    final parts = [
      texts.of('all paths ${read.base}%', labels),
      for (final (q, v) in read.runs.indexed)
        texts.of('  →  $v%', q == 2 && p >= settle ? strong : labels),
    ];
    final total = parts.fold<double>(0, (sum, t) => sum + t.width);
    var at = (size.width - total) / 2;
    final y = labelTop + line.height + 6 * s;
    for (final (k, part) in parts.indexed) {
      // Each number joins the run as its pass lands on the board.
      if (p >= (k == 0 ? passes[0] : flips[k - 1])) {
        part.paint(canvas, Offset(at, y));
      }
      at += part.width;
    }
  }

  /// One split-flap card: [to] showing, or, while [f] runs, [from]'s top
  /// half folding down onto [to]'s.
  void _flap(
    Canvas canvas,
    Rect card,
    String? from,
    String to,
    double f,
    double s,
  ) {
    final fill = Paint()..color = tokens.nodeFill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(card, Radius.circular(3 * s)),
      fill,
    );
    final mid = card.center.dy;
    void half(String glyph, {required bool top, double squash = 1}) {
      canvas.save();
      canvas.clipRect(
        top
            ? Rect.fromLTRB(card.left, card.top, card.right, mid)
            : Rect.fromLTRB(card.left, mid, card.right, card.bottom),
      );
      canvas.translate(0, mid);
      canvas.scale(1, squash);
      canvas.translate(0, -mid);
      if (squash < 1) canvas.drawRect(card, fill);
      if (glyph.trim().isNotEmpty) {
        final t = texts.of(glyph, number);
        t.paint(
          canvas,
          Offset(card.center.dx - t.width / 2, mid - t.height / 2),
        );
      }
      canvas.restore();
    }

    if (from == null) {
      half(to, top: true);
      half(to, top: false);
    } else {
      half(to, top: true);
      half(from, top: false);
      if (f < .5) {
        half(from, top: true, squash: 1 - 2 * f);
      } else {
        half(to, top: false, squash: 2 * f - 1);
      }
    }
    canvas.drawLine(
      Offset(card.left, mid),
      Offset(card.right, mid),
      Paint()
        ..color = Colors.black.withValues(alpha: .35)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_WorldsPainter old) =>
      old.progress != progress ||
      !identical(old.tokens, tokens) ||
      !old.w.same(w) ||
      !identical(old.read, read) ||
      !identical(old.texts, texts) ||
      old.number != number ||
      old.labels != labels ||
      old.strong != strong;
}
