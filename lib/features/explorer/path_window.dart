import 'dart:math' as math;

import '../markets/market_contract.dart';
import 'explorer_bundle.dart';

/// An inclusive margin range at an actual cumulative score checkpoint.
/// A drawn segment between checkpoints is never admitted as a game state.
class PathWindow {
  const PathWindow({
    required this.checkpoint,
    required this.low,
    required this.high,
  });
  final int checkpoint, low, high;
  static const limit = 2;
  static const labels = ['Q1', 'Half', 'Q3', 'Regulation', 'Final'];
  MarketPeriod get period => switch (checkpoint) {
    0 => MarketPeriod.q1,
    1 => MarketPeriod.firstHalf,
    2 => MarketPeriod.throughQ3,
    3 => MarketPeriod.regulation,
    4 => MarketPeriod.fullGame,
    _ => throw const FormatException('Choose a recorded checkpoint.'),
  };
  void validate() {
    if (checkpoint < 0 || checkpoint > 4 || low > high) {
      throw const FormatException('Invalid checkpoint range.');
    }
  }

  String sentence(ExplorerBundle b) {
    final time = switch (checkpoint) {
      0 => 'after Q1',
      1 => 'at halftime',
      2 => 'after Q3',
      3 => 'at the end of regulation',
      _ => 'at the final whistle',
    };
    if (low == 0 && high == 0) return 'the score is tied $time';
    if (low > 0) return '${b.home} leads by ${_range(low, high)} $time';
    if (high < 0) return '${b.away} leads by ${_range(-high, -low)} $time';
    return 'the margin is between ${low == 0 ? 'a tie' : '${b.away} by ${-low}'} and ${high == 0 ? 'a tie' : '${b.home} by $high'} $time';
  }

  static String _range(int a, int b) => a == b ? '$a' : '$a to $b';
  List<MarketClause> clauses(ExplorerBundle b, int index) {
    validate();
    MarketDefinition definition(int value, MarketComparator comparator) =>
        MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.spread,
          period: period,
          entity: 'H',
          subject: b.home,
          species: 'SPREAD',
          comparator: comparator,
          line: value.toDouble(),
        );
    return [
      MarketClause(
        id: 'window-$index-low',
        definition: definition(low, MarketComparator.atLeast),
      ),
      MarketClause(
        id: 'window-$index-high',
        definition: definition(high, MarketComparator.atMost),
      ),
    ];
  }

  PathWindow normalized() => PathWindow(
    checkpoint: checkpoint,
    low: math.min(low, high),
    high: math.max(low, high),
  );
  Map<String, dynamic> toJson() => {
    'checkpoint': checkpoint,
    'low': low,
    'high': high,
  };
  factory PathWindow.fromJson(Map<String, dynamic> j) {
    final value = PathWindow(
      checkpoint: j['checkpoint'] as int,
      low: j['low'] as int,
      high: j['high'] as int,
    );
    value.validate();
    return value;
  }
}
