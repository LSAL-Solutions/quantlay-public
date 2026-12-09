import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'game_reading.dart';
import 'game_reading_repository.dart';
import 'player_avatar.dart';
import 'prop_groups.dart';
import 'reading_marks.dart';

/// Words a reader types for a stat that the stat's own words do not carry.
const _also = {
  'yards': 'yds',
  'reception': 'rec catches',
  'touchdown': 'td tds',
  'attempts': 'att',
  'interceptions': 'int ints picks',
  'completions': 'comp cmp',
  'longest': 'long',
};

/// Everything a prop can be found by: the player, his team and position,
/// the stat (and the words a reader types for it), its group, and [extra]
/// (the game's matchup, where the finder spans the week).
String propWords(ReadingProp p, {String extra = ''}) {
  final words = p.words.toLowerCase();
  return [
    p.player.name,
    p.player.team,
    ?p.player.position,
    p.words,
    for (final MapEntry(:key, :value) in _also.entries)
      if (words.contains(key)) value,
    PropGroup.of(p).label,
    extra,
  ].join(' ');
}

/// How well [query] finds [text], fuzzily: every word of the query must be
/// found, best as the start of a word, then inside one, then as its letters
/// in order within a word (a dropped letter still finds "Mahomes"), or as
/// the words' initials ("cmc"). 0 when any word is not found; higher is
/// nearer.
double fuzzyScore(String query, String text) {
  final hay = text.toLowerCase();
  final words = [
    for (final w in hay.split(RegExp(r'[^a-z0-9.+]+')))
      if (w.isNotEmpty) w,
  ];
  final initials = words.map((w) => w[0]).join();
  var total = 0.0;
  for (final q in query.toLowerCase().split(RegExp(r'\s+'))) {
    if (q.isEmpty) continue;
    var best = 0.0;
    for (final w in words) {
      if (w.startsWith(q)) {
        best = math.max(best, 3 + q.length / w.length);
      } else if (w.contains(q)) {
        best = math.max(best, 2);
      } else if (q.length >= 3 && _inOrder(q, w)) {
        best = math.max(best, 1);
      }
    }
    if (best == 0 && q.length >= 2 && initials.contains(q)) best = 1;
    if (best == 0) return 0;
    total += best;
  }
  return total;
}

bool _inOrder(String q, String w) {
  var i = 0;
  for (var j = 0; j < w.length && i < q.length; j++) {
    if (w.codeUnitAt(j) == q.codeUnitAt(i)) i++;
  }
  return i == q.length;
}

/// The week's lines in the week's finder (owner 2026-09-29: "same finder,
/// just add props to the sheet as well, fuzzy match"): every published line
/// of the week, fuzzily matched to the finder's words, nearest first, the
/// stronger lean first among equals. Read once per finder, off the page's
/// own readings ([GameReadingRepository.weekLines]).
class WeekPropResults extends StatefulWidget {
  const WeekPropResults({
    super.key,
    required this.load,
    required this.query,
    required this.onOpen,
  });
  final Future<List<WeekLine>> Function() load;
  final String query;
  final void Function(String gameId, String propId) onOpen;
  @override
  State<WeekPropResults> createState() => _WeekPropResultsState();
}

class _WeekPropResultsState extends State<WeekPropResults> {
  late final lines = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<WeekLine>>(
    future: lines,
    builder: (context, read) {
      final all = read.data;
      if (all == null || widget.query.trim().isEmpty) {
        return const SizedBox.shrink();
      }
      final type = context.qlType, lists = QuantlayListTheme.of(context);
      final ranked = [
        for (final l in all)
          if (fuzzyScore(widget.query, propWords(l.prop, extra: l.matchup))
              case final score when score > 0)
            (line: l, score: score),
      ]..sort(
          (a, b) => b.score != a.score
              ? b.score.compareTo(a.score)
              : (b.line.prop.lean?.per100 ?? b.line.prop.per100 ?? -1).compareTo(a.line.prop.lean?.per100 ?? a.line.prop.per100 ?? -1),
        );
      if (ranked.isEmpty) return const SizedBox.shrink();
      return Column(
        key: const ValueKey('finder-props'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Semantics(
              header: true,
              child: Text(
                'Props · ${ranked.length}',
                style: type.kicker,
              ),
            ),
          ),
          for (final (:line, score: _) in ranked.take(30))
            ListTile(
              key: ValueKey('finder-prop-${line.prop.id}-${line.gameId}'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: lists.twoLine,
              leading: PlayerAvatar(player: line.prop.player, size: lists.avatar),
              title: Text(line.prop.player.name, style: type.label),
              subtitle: Text(
                [
                  line.matchup,
                  line.prop.binary || line.prop.line == null
                      ? line.prop.words
                      : '${line.prop.words} ${lineWords(line.prop.line!)}',
                ].join(' · '),
                style: type.caption,
              ),
              trailing: line.prop.lean != null && line.prop.lean!.words.isNotEmpty
                  ? LeanMark(line.prop.lean!, dense: true)
                  : Text((line.prop.lean?.per100 ?? line.prop.per100) == null ? (line.prop.range?.middle.toStringAsFixed(1) ?? '—') : '${line.prop.lean?.per100 ?? line.prop.per100}/100', style: type.dataStrong),
              onTap: () => widget.onOpen(line.gameId, line.prop.id),
            ),
        ],
      );
    },
  );
}

/// A line's number as the pages write it: whole numbers without a point.
String lineWords(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
