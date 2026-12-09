import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Deterministic visual fixtures, not Quantmodel output or a forecast.
class GamePathFixture {
  const GamePathFixture(this.id, this.awayScore, this.homeScore, this.bend);
  final String id;
  final int awayScore, homeScore;
  final double bend;
  bool get awayWins => awayScore > homeScore;
  bool get over => awayScore + homeScore > 47.5;
  List<Offset> get points => List.generate(17, (i) {
    final t = i / 16;
    return Offset(
      t,
      (.5 +
              (homeScore - awayScore) * t / 70 +
              math.sin(t * math.pi) * bend +
              math.sin(t * math.pi * 3) * bend * .18)
          .clamp(.06, .94),
    );
  });
}

const gamePathFixtures = [
  GamePathFixture('0142', 27, 21, .14),
  GamePathFixture('0286', 20, 24, -.08),
  GamePathFixture('0611', 24, 31, .07),
  GamePathFixture('0824', 17, 21, -.19),
  GamePathFixture('1053', 31, 24, .20),
  GamePathFixture('1288', 14, 28, -.04),
  GamePathFixture('1640', 28, 24, -.24),
  GamePathFixture('2031', 21, 17, .12),
  GamePathFixture('2604', 17, 34, .02),
  GamePathFixture('3022', 24, 20, -.12),
  GamePathFixture('3661', 10, 24, -.20),
  GamePathFixture('4008', 35, 31, .06),
  GamePathFixture('4210', 20, 27, .22),
  GamePathFixture('5001', 13, 20, -.02),
  GamePathFixture('5832', 28, 17, -.11),
  GamePathFixture('6614', 21, 28, .16),
];

enum GameRead { all, away, total, joint }

extension GameReadDescription on GameRead {
  String label(String away) => switch (this) {
    GameRead.all => 'All paths',
    GameRead.away => '$away wins',
    GameRead.total => 'Total over 47.5',
    GameRead.joint => 'Both conditions',
  };
  bool matches(GamePathFixture path) => switch (this) {
    GameRead.all => true,
    GameRead.away => path.awayWins,
    GameRead.total => path.over,
    GameRead.joint => path.awayWins && path.over,
  };
}
