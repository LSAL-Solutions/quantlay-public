// Explicit interface fixtures: not live schedules or model predictions.
class Game {
  const Game(
    this.id,
    this.away,
    this.home,
    this.favorite,
    this.probability,
    this.time, {
    this.retainedCount,
    this.populationCount,
    this.snapshotDigest,
  });
  final String id, away, home, favorite, time;
  final int probability;
  final int? retainedCount, populationCount;
  final String? snapshotDigest;
}

const games = <Game>[
  Game("den-kc", "Denver", "Kansas City", "KC", 58, "Sun 4:25 ET"),
  Game("sf-la", "San Francisco", "Los Angeles", "SF", 51, "Sun 4:25 ET"),
  Game("buf-mia", "Buffalo", "Miami", "BUF", 62, "Sun 1:00 ET"),
  Game("gb-chi", "Green Bay", "Chicago", "GB", 54, "Sun 1:00 ET"),
  Game("bal-cin", "Baltimore", "Cincinnati", "BAL", 57, "Sun 1:00 ET"),
  Game("phi-dal", "Philadelphia", "Dallas", "PHI", 56, "Sun 8:20 ET"),
  Game("det-min", "Detroit", "Minnesota", "DET", 61, "Sun 1:00 ET"),
  Game("nyj-ne", "New York Jets", "New England", "NE", 53, "Sun 1:00 ET"),
  Game("pit-cle", "Pittsburgh", "Cleveland", "PIT", 55, "Sun 1:00 ET"),
  Game("hou-ind", "Houston", "Indianapolis", "HOU", 59, "Sun 1:00 ET"),
  Game("sea-ari", "Seattle", "Arizona", "SEA", 52, "Sun 4:05 ET"),
  Game("tb-atl", "Tampa Bay", "Atlanta", "TB", 54, "Sun 1:00 ET"),
  Game("no-car", "New Orleans", "Carolina", "NO", 57, "Sun 1:00 ET"),
  Game("jax-ten", "Jacksonville", "Tennessee", "JAX", 56, "Sun 1:00 ET"),
  Game("lac-lv", "Los Angeles Chargers", "Las Vegas", "LAC", 63, "Sun 4:05 ET"),
  Game("nyg-was", "New York Giants", "Washington", "WAS", 60, "Mon 8:15 ET"),
];

class SampleQuestion {
  const SampleQuestion(
    this.label,
    this.short,
    this.count,
    this.description,
    this.awayScore,
    this.homeScore,
  );
  final String label, short, count, description;
  final int awayScore, homeScore;
}

const questions = [
  SampleQuestion(
    'Total over 47.5',
    'Over 47.5',
    '3,417',
    'go over 47.5',
    24,
    27,
  ),
  SampleQuestion(
    'Denver wins',
    'Denver wins',
    '4,200',
    'end in a Denver win',
    27,
    21,
  ),
  SampleQuestion(
    'Kansas City by 7+',
    'KC by 7+',
    '2,864',
    'end with Kansas City ahead by 7+',
    17,
    28,
  ),
  SampleQuestion(
    'Both teams 24+',
    'Both 24+',
    '2,190',
    'have both teams score at least 24',
    24,
    31,
  ),
];

class WindowClass {
  const WindowClass(
    this.name,
    this.min,
    this.range,
    this.columns,
    this.margin,
    this.preview,
  );
  final String name, range;
  final int columns;
  final double min, margin, preview;
  double get gutter => min == 0 ? 16 : 24;
  static const values = [
    WindowClass('Compact', 0, '< 600', 4, 16, 390),
    WindowClass('Medium', 600, '600–839', 8, 24, 768),
    WindowClass('Expanded', 840, '840–1199', 12, 32, 1024),
    WindowClass('Large', 1200, '1200–1599', 12, 80, 1440),
    WindowClass('Extra-large', 1600, '≥ 1600', 12, 80, 1920),
  ];
  static WindowClass forWidth(double width) =>
      values.lastWhere((item) => width >= item.min, orElse: () => values.first);
}
