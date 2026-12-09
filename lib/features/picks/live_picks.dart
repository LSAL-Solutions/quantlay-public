import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../live/live_counts.dart';
import '../live/live_game.dart';
import '../loading/loading_surface.dart';
import '../reading/reading_sections.dart';
import 'picks.dart';

/// A count in 100 set large with a small "/100" after it (owner
/// 2026-09-30), so it never reads as a score. A count not in yet is a dash.
class OutOfHundred extends StatelessWidget {
  const OutOfHundred(this.value, {super.key, this.style, this.color});
  final int? value;
  final TextStyle? style;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final ink = color ?? context.qlScheme.onSurface;
    return Semantics(
      label: value == null ? 'not counted yet' : '$value in 100',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: value == null ? '—' : '$value',
              style: (style ?? type.dataStrong).copyWith(color: ink),
            ),
            TextSpan(
              text: '/100',
              style: type.caption.copyWith(color: ink),
            ),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

/// A band's ink: Strong wears the over's, At risk the under's, Even the
/// close call's. Shape and word travel with it, so it reads without colour.
Color bandInk(BuildContext context, LiveBand? band) {
  final ink = QuantlayReadingColors.of(context);
  return switch (band) {
    LiveBand.strong => ink.over,
    LiveBand.atRisk => ink.under,
    _ => ink.close,
  };
}

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// How a pick stands on the field so far, in words: "touchdown passes: 1
/// so far", "Saints up 7", "27 points so far". Null when the state does not
/// say.
String? legSoFarWords(
  Pick pick,
  LiveSummary s, {
  required String Function(String code) name,
}) {
  final state = s.state;
  switch (pick.market) {
    case PickMarket.prop:
      final v = propSoFar(pick, s);
      if (v == null) return null;
      if (pick.binary) return v >= 1 ? 'Scored' : 'No score yet';
      return '${pick.words}: ${_fmt(v)} so far';
    case PickMarket.total:
      if (state.home == null || state.away == null) return null;
      return '${state.home! + state.away!} points so far';
    case PickMarket.spread:
    case PickMarket.moneyline:
      final team = pick.team;
      if (team == null || state.home == null || state.away == null) {
        return null;
      }
      final m = team == pick.home
          ? state.home! - state.away!
          : state.away! - state.home!;
      return m == 0
          ? 'Level'
          : '${name(team)} ${m > 0 ? 'up' : 'down'} ${m.abs()}';
  }
}

/// A live count as a bar: filled to the count now in its band's ink, with a
/// tick where it stood at the pick.
class LiveCountBar extends StatelessWidget {
  const LiveCountBar({super.key, required this.now, this.atPick});
  final int? now;
  final int? atPick;
  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    final fill = bandInk(context, now == null ? null : LiveBand.of(now!));
    return ExcludeSemantics(
      child: SizedBox(
        height: 12,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 3,
                  height: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink.dotRest.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                if (now != null)
                  Positioned(
                    left: 0,
                    top: 3,
                    height: 6,
                    width: w * now!.clamp(0, 100) / 100,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                if (atPick != null)
                  Positioned(
                    left: (w * atPick!.clamp(0, 100) / 100 - 1).clamp(0, w - 2),
                    top: 0,
                    width: 2,
                    height: 12,
                    child: ColoredBox(color: ink.line),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// One saved pick in a live game: its words, its count now in 100 live
/// sims, the bar with the count at the pick, and how it stands so far with
/// its band (At risk under 40, Even 40–59, Strong 60 or more).
class LivePickRow extends StatelessWidget {
  const LivePickRow({
    super.key,
    required this.leg,
    this.soFar,
    this.sentence = false,
  });
  final LiveLeg leg;
  final String? soFar;

  /// The saved picks' form: a sentence of what the sims see from here.
  final bool sentence;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final band = leg.band;
    final ink = bandInk(context, band);
    final pick = leg.pick;
    final caption = [
      pick.atWords,
      // The sentence form says how it stands in words of its own.
      if (!sentence) ?soFar,
      if (band != null) band.label,
      if (leg.now == null && leg.counting) 'counting',
      if (leg.now == null && !leg.counting) 'not counted live',
    ].join(' · ');
    return Semantics(
      label:
          '${pick.label}: ${leg.now == null ? 'not counted yet' : leg.isMarginal ? '${leg.now}/100' : '${leg.now} in 100 live sims'}, $caption',
      excludeSemantics: true,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.hair,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 12,
            children: [
              Expanded(child: Text(pick.label, style: type.label)),
              OutOfHundred(leg.now, style: type.dataMedium, color: ink),
            ],
          ),
          LiveCountBar(now: leg.now, atPick: pick.chance),
          Text(caption, style: type.caption),
          if (sentence && leg.now != null)
            Text(
              '${soFar == null ? '' : '${soFar![0].toUpperCase()}${soFar!.substring(1)}. '}'
              '${leg.isMarginal ? '${leg.now}/100.' : 'The live sims see it win in ${leg.now} of 100 games from here.'}',
              style: type.body,
            ),
        ],
      ),
    );
  }
}

/// The reader's picks in one game counted as one ticket on the same live
/// sims: each leg's count, then the whole ticket's.
class LiveTicketCard extends StatelessWidget {
  const LiveTicketCard({super.key, required this.ticket});
  final LiveTicket ticket;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final t = ticket;
    return ReadingCard(
      role: QSurfaceRole.well,
      child: QColumn(
        key: const ValueKey('live-ticket'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Text(
            'Ticket · ${t.legs.length} legs · Same game',
            style: type.kicker,
          ),
          for (final l in t.legs)
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: QColumn(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    gap: QSpace.hair,
                    children: [
                      Text(l.pick.label, style: type.body),
                      // Each leg's own count at its pick: before kickoff,
                      // or live when it was picked during the game.
                      Text(l.pick.atWords, style: type.caption),
                    ],
                  ),
                ),
                OutOfHundred(l.now, color: bandInk(context, l.band)),
              ],
            ),
          const Divider(height: 1),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 12,
            children: [
              Expanded(child: Text('The whole ticket', style: type.label)),
              OutOfHundred(
                t.now,
                style: type.dataMedium,
                color: bandInk(context, t.band),
              ),
            ],
          ),
          if (t.now == null && t.counting)
            LoadingLine(label: t.isMarginal ? 'Reading the ticket' : 'Counting the ticket on the live sims')
          else
            Text(
              t.isMarginal ? 'A combined live value is unavailable.' : 'Counted on the same live sims, so legs that move together '
              'count together.'
              '${t.atPick == null ? '' : ' ${t.atPick}/100 when you made it.'}',
              style: type.caption,
            ),
        ],
      ),
    );
  }
}

/// "up from 16", "down from 16", "the same as the 16"; empty without a
/// count at the pick.
String _from(int now, int? at) => at == null
    ? ''
    : now > at
    ? ', up from $at when you made it'
    : now < at
    ? ', down from $at when you made it'
    : ', the same as when you made it';

/// Hold or cash out: two ways to say where the ticket stands. A (the
/// default, win-only): the live count, its band and the leg that decides
/// it. B (owner 2026-09-30): the reader's own cash-out offer as a share of
/// the payout, beside the sims' count, said as above, about the same as
/// (within 3 in 100) or below. What is typed stays on this device, is never
/// sent and never kept; the Desk never says what to do with money.
class HoldOrCashOut extends StatefulWidget {
  const HoldOrCashOut({super.key, required this.ticket});
  final LiveTicket ticket;
  @override
  State<HoldOrCashOut> createState() => _HoldOrCashOutState();
}

class _HoldOrCashOutState extends State<HoldOrCashOut> {
  var withOffer = false;
  final offer = TextEditingController(), payout = TextEditingController();

  @override
  void initState() {
    super.initState();
    offer.addListener(_typed);
    payout.addListener(_typed);
  }

  void _typed() => setState(() {});

  @override
  void dispose() {
    offer
      ..removeListener(_typed)
      ..dispose();
    payout
      ..removeListener(_typed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final t = widget.ticket;
    final noun = t.legs.length > 1 ? 'ticket' : 'pick';
    return QColumn(
      key: const ValueKey('hold-or-cash-out'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        Text('Hold or cash out?', style: type.kicker),
        QuantlayComponentThemes.readingSelection(
          child: SegmentedButton<bool>(
            key: const ValueKey('cash-out-way'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Win-only')),
              ButtonSegment(value: true, label: Text('With your offer')),
            ],
            selected: {withOffer},
            onSelectionChanged: (v) => setState(() => withOffer = v.first),
          ),
        ),
        if (t.now == null)
          t.counting
              ? LoadingLine(label: t.isMarginal ? 'Reading your $noun' : 'Counting your $noun on the live sims')
              : Text(
                  t.isMarginal ? 'A live value for this $noun is unavailable.' : 'The live sims cannot count this $noun yet.',
                  style: type.body,
                )
        else if (!withOffer)
          ..._winOnly(context, t, noun)
        else
          ..._withOffer(context, t, noun),
      ],
    );
  }

  List<Widget> _winOnly(BuildContext context, LiveTicket t, String noun) {
    final type = context.qlType, now = t.now!;
    final band = LiveBand.of(now);
    final weakest = t.legs.length > 1 ? t.weakest : null;
    return [
      Text(
        t.isMarginal ? '$now/100${_from(now, t.atPick)}.' : 'Your $noun wins in $now of 100 live sims${_from(now, t.atPick)}.',
        style: type.bodyLarge,
      ),
      Semantics(
        label: 'Band: ${band.label}',
        excludeSemantics: true,
        child: Row(
          spacing: 4,
          children: [
            for (final b in LiveBand.values)
              Expanded(
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  gap: QSpace.hair,
                  children: [
                    SizedBox(
                      height: 6,
                      width: double.infinity,
                      child: ColoredBox(
                        color: b == band
                            ? bandInk(context, b)
                            : QuantlayReadingColors.of(context).dotRest
                                  .withValues(alpha: .35),
                      ),
                    ),
                    Text(
                      b.label,
                      style: b == band
                          ? type.label.copyWith(color: bandInk(context, b))
                          : type.caption,
                    ),
                    Text(b.range, style: type.caption),
                  ],
                ),
              ),
          ],
        ),
      ),
      Text(
        [
          if (weakest != null)
            'What decides it: ${weakest.pick.label}, ${weakest.now} in 100 on its own.',
          'The Desk says what would have to happen, and never what to do with money.',
        ].join(' '),
        style: type.caption,
      ),
    ];
  }

  List<Widget> _withOffer(BuildContext context, LiveTicket t, String noun) {
    final type = context.qlType;
    final compare = CashOutComparison.of(
      offer: offer.text,
      payout: payout.text,
      sims: t.now!,
    );
    InputDecoration money(String label) => InputDecoration(
      labelText: label,
      prefixText: r'$ ',
      border: const OutlineInputBorder(),
      isDense: true,
    );
    final formatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));
    return [
      Row(
        spacing: 12,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('cash-out-offer'),
              controller: offer,
              decoration: money('Cash-out offer'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [formatter],
              autocorrect: false,
              enableSuggestions: false,
            ),
          ),
          Expanded(
            child: TextField(
              key: const ValueKey('cash-out-payout'),
              controller: payout,
              decoration: money('Pays if it wins'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [formatter],
              autocorrect: false,
              enableSuggestions: false,
            ),
          ),
        ],
      ),
      Row(
        spacing: 12,
        children: [
          Expanded(child: Text('The offer, of the payout', style: type.body)),
          OutOfHundred(compare?.share),
        ],
      ),
      Row(
        spacing: 12,
        children: [
          Expanded(child: Text(t.isMarginal ? '$noun now' : 'The sims, for the $noun', style: type.body)),
          OutOfHundred(t.now, color: bandInk(context, t.band)),
        ],
      ),
      Text(
        compare == null
            ? 'Type your book’s offer and what the $noun pays if it wins.'
            : t.isMarginal
              ? compare.sentence.replaceFirst('what the sims give this ticket', '${t.now}/100')
              : compare.sentence.replaceFirst('ticket', noun),
        key: const ValueKey('cash-out-words'),
        style: type.bodyLarge,
      ),
      Text(
        'Worked out on this device: nothing you type is sent or kept. The '
        'Desk never says what to do with money.',
        style: type.caption,
      ),
    ];
  }
}
