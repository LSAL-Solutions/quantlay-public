import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../theme.dart';
import '../reading/game_reading.dart';
import '../reading/player_avatar.dart';
import '../reading/reading_charts.dart' show DotStrip, MarginalRangePlot;
import '../reading/reading_marks.dart' show InHundred, LeanMark;
import 'hero_card.dart' show HeroGameCard, HeroRotation;

/// The call, one prop at a time ("The call: one prop at a time, rotating",
/// 4c; its team band taken off, owner 2026-10-05): one of tonight's
/// strongest calls, the player, his line, the lean and its
/// twenty dots, turning to the next every few seconds. The dots say which
/// of the calls it is and choose one. Under reduced motion it stands on
/// the one chosen.
class HeroCallCard extends StatefulWidget {
  const HeroCallCard({super.key, required this.reading, this.follow});
  final GameReading reading;

  /// The game the landing's hero card is on (owner 2026-10-05: "match the
  /// players from the hero above, two per turn"): the card follows it, two
  /// of that game's calls in each of the hero's turns. Without it, or with
  /// nothing shown yet, the card keeps to [reading].
  final ValueListenable<GameReading?>? follow;

  /// How long each call stands on its own; following the hero, half its turn.
  static const every = Duration(seconds: 5);
  static Duration get followed =>
      Duration(milliseconds: HeroRotation.every.inMilliseconds ~/ 2);

  @override
  State<HeroCallCard> createState() => _HeroCallCardState();
}

class _HeroCallCardState extends State<HeroCallCard> {
  Timer? turn;
  int index = 0;
  String? _game;

  GameReading get shown => widget.follow?.value ?? widget.reading;
  bool get following => widget.follow?.value != null;

  /// Following the hero, its game's two strongest calls; alone, three.
  List<ReadingProp> get calls {
    final all = HeroGameCard.calls(shown);
    return following ? all.take(2).toList() : all;
  }

  @override
  void initState() {
    super.initState();
    widget.follow?.addListener(_followed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _arm();
  }

  @override
  void didUpdateWidget(covariant HeroCallCard old) {
    super.didUpdateWidget(old);
    if (old.follow != widget.follow) {
      old.follow?.removeListener(_followed);
      widget.follow?.addListener(_followed);
    }
    if (old.reading.gameId != widget.reading.gameId) index = 0;
    _arm();
  }

  /// The hero turned: its game's first call, the second halfway through.
  void _followed() {
    if (!mounted || shown.gameId == _game) return;
    setState(() => index = 0);
    _arm();
  }

  void _arm() {
    turn?.cancel();
    turn = null;
    _game = shown.gameId;
    if (MediaQuery.disableAnimationsOf(context) || calls.length < 2) return;
    if (following) {
      // One step a turn: the hero's next turn brings the next game.
      turn = Timer(HeroCallCard.followed, () {
        if (mounted && index == 0) setState(() => index = 1);
      });
      return;
    }
    turn = Timer.periodic(HeroCallCard.every, (_) {
      if (mounted) setState(() => index = (index + 1) % calls.length);
    });
  }

  void _choose(int i) {
    setState(() => index = i);
    if (!following) _arm(); // the chosen call gets its full turn
  }

  @override
  void dispose() {
    widget.follow?.removeListener(_followed);
    turn?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final scheme = context.qlScheme;
    final dark = scheme.brightness == Brightness.dark;
    final list = calls;
    if (list.isEmpty) return const SizedBox.shrink();
    final at = index.clamp(0, list.length - 1);
    final paper = dark
        ? QuantlayColors.darkCard
        : QuantlaySurfaces.of(context).sheet;
    final straight = QCompact.of(context);
    final corner = straight
        ? BorderRadius.zero
        : BorderRadius.circular(QuantlaySurfaces.cardRadius);
    final still = MediaQuery.disableAnimationsOf(context);

    Widget dot(int i) => _CallDot(
      index: i,
      count: list.length,
      selected: i == at,
      still: still,
      onChoose: () => _choose(i),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: HeroGameCard.width + 30),
        child: DecoratedBox(
          key: const ValueKey('hero-call-card'),
          decoration: BoxDecoration(
            color: paper,
            borderRadius: corner,
          ),
          child: ClipRRect(
            borderRadius: corner,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  // The dots are 48 dp targets, so the row is 48 tall and
                  // the dots own the space above and below their marks.
                  padding: const EdgeInsets.only(left: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          following
                              ? 'The call · ${shown.away} @ ${shown.home} · '
                                    '${at + 1} of ${list.length}'
                              : 'The call · ${at + 1} of ${list.length}',
                          key: const ValueKey('hero-call-count'),
                          style: type.kicker.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      for (var i = 0; i < list.length; i++) dot(i),
                    ],
                  ),
                ),
                // Under reduced motion the call simply changes: no size or
                // slide (an AnimatedSize may not run at zero).
                if (still)
                  _Call(key: ValueKey(list[at].id), prop: list[at])
                else
                  AnimatedSize(
                    duration: const Duration(milliseconds: 240),
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 360),
                      switchInCurve: Easing.emphasizedDecelerate,
                      transitionBuilder: (child, t) => FadeTransition(
                        opacity: t,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(.06, 0),
                            end: Offset.zero,
                          ).animate(t),
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, ?current],
                      ),
                      child: _Call(key: ValueKey(list[at].id), prop: list[at]),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One dot of the call card. It names the call it shows ("Show call 2 of 3"),
/// takes focus, answers Enter and Space, and is a 48 dp target around its 7 px
/// mark; the call on view is the long mark. A ring shows when focus came from
/// the keyboard. The unselected mark is the outline ink, 3:1 or more on the
/// card, as an interactive control's indicator must be.
class _CallDot extends StatefulWidget {
  const _CallDot({
    required this.index,
    required this.count,
    required this.selected,
    required this.still,
    required this.onChoose,
  });
  final int index, count;
  final bool selected, still;
  final VoidCallback onChoose;

  @override
  State<_CallDot> createState() => _CallDotState();
}

class _CallDotState extends State<_CallDot> {
  bool ring = false;

  Object? _choose(Intent _) {
    widget.onChoose();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: 'Show call ${widget.index + 1} of ${widget.count}',
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (on) => setState(() => ring = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: _choose),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: _choose,
          ),
        },
        child: GestureDetector(
          onTap: widget.onChoose,
          behavior: HitTestBehavior.opaque,
          child: SizedBox.square(
            dimension: kMinInteractiveDimension,
            child: Center(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: ring
                          ? QuantlaySurfaces.of(context).focus
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AnimatedContainer(
                    duration: widget.still
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    width: widget.selected ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: widget.selected
                          ? scheme.onSurface
                          : scheme.outline,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Call extends StatelessWidget {
  const _Call({super.key, required this.prop});
  final ReadingProp prop;

  @override
  Widget build(BuildContext context) {
    final p = prop, type = context.qlType, scheme = context.qlScheme;
    final quiet = scheme.onSurfaceVariant;
    final who = [?p.player.position, p.player.team, p.words].join(' · ');
    final value = p.line ?? p.range?.middle;
    final line = value == null ? '—' : value == value.roundToDouble()
        ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
    final lean = p.lean;
    return Semantics(
      container: true,
      label: '${p.player.name}, ${p.words} $line${p.isMarginal ? '' : ': ${lean?.per100} in 100 sims'}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                spacing: 12,
                children: [
                  PlayerAvatar(player: p.player, size: 48),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          p.player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.label.copyWith(fontSize: 17),
                        ),
                        Text(
                          who,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption.copyWith(color: quiet),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: QuantlaySurfaces.of(context).well,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(line, style: type.dataStrong),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 12,
                children: [
                  if (lean != null && !p.isMarginal) Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: LeanMark(lean),
                    ),
                  ),
                  const Spacer(),
                  if (lean != null || p.per100 != null) InHundred(
                    lean?.per100 ?? p.per100!, style: type.dataLarge,
                    unit: 'in 100',
                  ),
                ],
              ),
              if (!p.isMarginal && lean != null) ...[
                DotStrip(under: lean.under, size: 13),
                Text('Each dot is 5 of 100 simulated games', style: type.caption.copyWith(color: quiet)),
              ] else if (p.range case final range?)
                MarginalRangePlot(range: range, unit: p.words),
            ],
          ),
        ),
      ),
    );
  }
}
