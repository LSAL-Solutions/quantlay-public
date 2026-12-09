import 'package:flutter/material.dart';

/// A game in play's stadium (owner 2026-10-21: the live scene "looks like a
/// kid drew the 2D thing … make something truly unique", "we need a wow
/// factor"): the field and the bowl around it as a broadcast's high camera
/// sees them, by day in either theme and under the lights at night. The turf
/// and its mown stripe, the paint, the apron between the field and the
/// stands, the broadcast's line of scrimmage and line to gain, the ball and
/// its laces; the stands in shade and where the light falls on them, their
/// front wall, the crowd's own clothes; the light banks along the rim, their
/// lamps, the bloom a lit bank gives the air and the pool it lays on the
/// turf; the stands' shadow across the turf by day; a camera's flash in the
/// crowd; and a video board's screen.
@immutable
class QuantlayLiveFieldTokens {
  const QuantlayLiveFieldTokens({
    required this.turf,
    required this.stripe,
    required this.marking,
    required this.apron,
    required this.scrimmage,
    required this.toGain,
    required this.ball,
    required this.laces,
    required this.stands,
    required this.standsLit,
    required this.wall,
    required this.crowd,
    required this.bank,
    required this.lamp,
    required this.bloom,
    required this.pool,
    required this.shade,
    required this.flash,
    required this.screen,
  });
  final Color turf, stripe, marking, apron, scrimmage, toGain, ball, laces;
  final Color stands, standsLit, wall, crowd;
  final Color bank, lamp, bloom, pool, shade, flash;

  /// A video board's screen, dark, its words lit on it.
  final Color screen;

  /// A day game in the light theme.
  static const light = QuantlayLiveFieldTokens(
    turf: Color(0xff5b7344),
    stripe: Color(0xff657e4c),
    marking: Color(0xf0f6f3ec),
    apron: Color(0xff4b5f3a),
    scrimmage: Color(0xff7cb8e4),
    toGain: Color(0xfff0c94c),
    ball: Color(0xff8a4b2d),
    laces: Color(0xfff3efe6),
    stands: Color(0xff464a4c),
    standsLit: Color(0xff7a766d),
    wall: Color(0xff2f3436),
    crowd: Color(0xff9a9284),
    bank: Color(0xff2a2d2f),
    lamp: Color(0xffc9c4ba),
    bloom: Color(0x00fff3dc),
    pool: Color(0x14fff8e8),
    shade: Color(0x3a14200f),
    flash: Color(0xffffffff),
    screen: Color(0xff15191b),
  );

  /// A day game in the dark theme: the same light, a step deeper.
  static const dark = QuantlayLiveFieldTokens(
    turf: Color(0xff4a5e39),
    stripe: Color(0xff536841),
    marking: Color(0xe0ebe6dc),
    apron: Color(0xff3c4c30),
    scrimmage: Color(0xff6aa6d2),
    toGain: Color(0xffdcb444),
    ball: Color(0xff9a5634),
    laces: Color(0xffeee8de),
    stands: Color(0xff2f3335),
    standsLit: Color(0xff57544d),
    wall: Color(0xff202426),
    crowd: Color(0xff7a7469),
    bank: Color(0xff1e2123),
    lamp: Color(0xffa8a399),
    bloom: Color(0x00fff3dc),
    pool: Color(0x10fff8e8),
    shade: Color(0x4410180c),
    flash: Color(0xffffffff),
    screen: Color(0xff111416),
  );

  /// A game under the lights, in either theme: the turf lit greener than the
  /// night around it, the bowl dark but for its lower rows, the banks lit.
  static const night = QuantlayLiveFieldTokens(
    turf: Color(0xff4d6a3a),
    stripe: Color(0xff587745),
    marking: Color(0xfff7f4ec),
    apron: Color(0xff2b3825),
    scrimmage: Color(0xff86c4ee),
    toGain: Color(0xffffd458),
    ball: Color(0xff9a5634),
    laces: Color(0xfff3efe6),
    stands: Color(0xff181b1e),
    standsLit: Color(0xff3a3c3b),
    wall: Color(0xff101214),
    crowd: Color(0xff5a564e),
    bank: Color(0xff121416),
    lamp: Color(0xfffff8e6),
    bloom: Color(0x8cfff1d6),
    pool: Color(0x26fff6e0),
    shade: Color(0x00000000),
    flash: Color(0xffffffff),
    screen: Color(0xff111416),
  );

  /// The stadium for a game [night], or by day in the reader's theme.
  static QuantlayLiveFieldTokens of(BuildContext context, {bool night = false}) =>
      night
      ? QuantlayLiveFieldTokens.night
      : Theme.of(context).brightness == Brightness.dark
      ? dark
      : light;
}
