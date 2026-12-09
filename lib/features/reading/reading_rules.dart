import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'reading_sections.dart';

/// How to read the game pages (the Model page's "How to read" room): the
/// translation layer's rules, its chance words, the words the model's
/// layers take on the page, how much each layer counts, what the model does
/// not know yet, and the held-out record. The words here are the same the
/// pages use.
class ReadingRules extends StatelessWidget {
  const ReadingRules({super.key});

  static const principles = [
    (
      'The lean',
      'Words plus one number, counted in simulated games. Never odds, decimals or “edge”.',
    ),
    (
      'The range',
      'Twenty dots against the line: each dot is 5 of 100 sims. Count the dots past the line.',
    ),
    (
      'The reasons',
      'Three at most. Each names one layer, points one way and carries one real number.',
    ),
    (
      'The what-ifs',
      'What the halftime score does, what would flip the call, and how legs hit together in the same sims.',
    ),
  ];

  static const rules = [
    'Speak in simulated games: “70 in 100 sims.” No decimals, no prices, no edge.',
    'Lead with the lean. The book’s line is the question; the sims give the answer.',
    'Put the future next to the past: tonight’s sims beside his last 12 games. When they disagree, say so and say why.',
    'Three reasons at most, each pointing ▲ over, ▼ under or ● neither, each with one real number.',
    'Show swings, not weights: “the over goes from 6 to 72 in 100 with his carries”, from the same sims.',
    'Two levels: the card, then the detail.',
    'One colour language: the over or better, the under or worse, grey for close; the line in the answer ink. The shape and the word always travel with the colour.',
    'Say what you don’t know: missing data reads “waiting”; small samples say so.',
  ];

  static const vocabulary = [
    ('The population, 8,192 paths', 'Simulated games · “in 100 sims”'),
    ('Niche, hypervolume', 'His usual · their usual'),
    ('Usage volume', 'Workload: targets, carries, dropbacks'),
    ('Yards law, per-play niche', 'Yards per carry, catch or throw'),
    ('Defense-allowed product', 'Matchup · rank of 32'),
    ('Drive composition', 'Touchdown drives per 100'),
    ('Tail events', 'Big plays, sacks, turnovers'),
    ('HC × OC × DC staff product', 'Coaching staffs'),
    ('Game-script hypervolume', 'Game flow · how it might go'),
    ('Layer thresholds', 'Watch list (not in tonight’s numbers)'),
    ('Conditional population', 'Tipping points · what would flip it'),
    ('Joint paths', 'Together · same-game combos'),
    (
      'Conditioned view of tonight’s sims',
      'What if… · a scene from tonight’s sims',
    ),
    (
      'Historical conditioned view',
      'Splits · his past games, never mixed with sims',
    ),
    ('Question boundary, threshold', 'Over / under · the line'),
  ];

  static const layers = [
    ('Finishing drives', 'A lot'),
    ('Big plays, sacks, turnovers', 'A lot'),
    ('Pass and run matchups', 'A lot'),
    ('Quarterbacks', 'Most with backups'),
    ('Workload and pace', 'Some'),
    ('Coaching staffs', 'Some'),
    ('Play-calling', 'A little'),
    ('Penalties and refs', 'A little'),
    ('Game script', 'A little'),
  ];

  static const gaps = [
    'Turnovers and sacks are not tied to the score in the sims, so no tipping point is shown for them.',
    'Coaching has no direction yet: the staff layer places each coach but gives no single-game edge, so the row shows names only.',
    'Refs arrive late: the crew is not in the data before the game, so that row reads “waiting”.',
    'The watch list was found in 2023–24 and did not survive nested cross-validation, so it is never folded into a chance.',
  ];

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    Widget table(
      List<(String, String)> rows, {
      required String left,
      required String right,
    }) => QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        Row(
          children: [
            Expanded(child: Text(left, style: type.kicker)),
            Expanded(child: Text(right, style: type.kicker)),
          ],
        ),
        for (final (a, b) in rows)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(a, style: type.body)),
              Expanded(child: Text(b, style: type.label)),
            ],
          ),
      ],
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.section,
      children: [
        Wrap(
          spacing: context.qlSpacing.horizontal(QSpace.base),
          runSpacing: context.qlSpacing.vertical(QSpace.base),
          children: [
            for (final (title, body) in principles)
              SizedBox(
                width: 280,
                child: ReadingCard(
                  role: QSurfaceRole.sheet,
                  child: QColumn(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    gap: QSpace.tight,
                    children: [
                      Text(title, style: type.kicker),
                      Text(body, style: type.body),
                    ],
                  ),
                ),
              ),
          ],
        ),
        ReadingSection(
          kicker: 'Rules',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.tight,
            children: [for (final r in rules) Text('· $r', style: type.body)],
          ),
        ),
        ReadingSection(
          kicker: 'Chance words',
          note: 'Words alone are read very differently by different people, so the number always travels with them.',
          child: table(
            const [
              ('70 or more in 100', 'Strong lean · “▼ Strong lean under · 70”'),
              ('55 to 69', 'Lean · “▼ Lean under · 58”'),
              ('45 to 54', 'Close call · “● Close call · 54”'),
            ],
            left: 'Chance for the side',
            right: 'Words',
          ),
        ),
        ReadingSection(
          kicker: 'Vocabulary',
          child: table(
            vocabulary,
            left: 'In the model',
            right: 'The reader sees',
          ),
        ),
        ReadingSection(
          kicker: 'Every layer, and how much it counts',
          note: '“Matters” is how well each layer on its own ranked 2023–24 margins: a lot ≥ .25, some .15–.25, a little under .15.',
          child: table(layers, left: 'Layer', right: 'Matters'),
        ),
        ReadingSection(
          kicker: 'What the model does not know yet',
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.tight,
            children: [for (final g in gaps) Text('· $g', style: type.body)],
          ),
        ),
        ReadingSection(
          kicker: 'Track record',
          title: 'Tested on a season it never saw',
          child: Text(
            'All of 2025 was held out of every fit, then checked: 272 games and more than 13,600 player workloads. Scores, player yards and workloads mostly landed where the model said, as often as it said; team touchdowns ran slightly under.',
            style: type.bodyLarge,
          ),
        ),
      ],
    );
  }
}
