import 'package:flutter/material.dart';

import 'game_horizon.dart';

/// One sky as the scene board draws it: a top, a middle at [stop] and a
/// horizon, in each theme. "Weather scenes: dark mode + every condition"
/// (5b) mixes them only from the site's own palette, so a dark scene sits on
/// carbon and a light scene on bone; neither retunes the page.
@immutable
class SceneRamp {
  const SceneRamp(this.top, this.bottom, {this.middle, this.stop = .5});
  final Color top, bottom;
  final Color? middle;
  final double stop;

  /// The board's six conditions. Wind is drawn on the sky it blows across
  /// and fog on the overcast sky, so neither needs a seventh ramp.
  static SceneRamp? of(HorizonScene scene, {required bool dark}) =>
      switch (scene) {
        HorizonScene.clear || HorizonScene.wind => dark ? _clearDark : _clear,
        HorizonScene.overcast ||
        HorizonScene.fog => dark ? _cloudyDark : _cloudy,
        HorizonScene.rain => dark ? _rainDark : _rain,
        HorizonScene.snow => dark ? _snowDark : _snow,
        HorizonScene.night => dark ? _nightDark : _night,
        HorizonScene.dome => dark ? _domeDark : _dome,
        HorizonScene.neutral => null,
      };

  static const _clear = SceneRamp(
    Color(0xff9fc0c9),
    Color(0xffecdcc3),
    middle: Color(0xffc9d8d3),
    stop: .55,
  );

  /// Clear sky in the dark theme is dusk: the low sun turns to a clay glow.
  static const _clearDark = SceneRamp(
    Color(0xff1d2a30),
    Color(0xff6b4a3a),
    middle: Color(0xff34484c),
    stop: .55,
  );
  static const _cloudy = SceneRamp(
    Color(0xffb9c0bd),
    Color(0xffe2dccf),
    middle: Color(0xffd4d2ca),
    stop: .6,
  );
  static const _cloudyDark = SceneRamp(
    Color(0xff2d3032),
    Color(0xff423e37),
    middle: Color(0xff393836),
    stop: .6,
  );
  static const _rain = SceneRamp(
    Color(0xff7f9196),
    Color(0xffc2c4bd),
    middle: Color(0xffa6b1b0),
    stop: .7,
  );
  static const _rainDark = SceneRamp(
    Color(0xff1b2224),
    Color(0xff34393a),
    middle: Color(0xff2a3133),
    stop: .7,
  );
  static const _snow = SceneRamp(
    Color(0xffbfcbcd),
    Color(0xfff0ebe3),
    middle: Color(0xffdfe2dc),
    stop: .7,
  );
  static const _snowDark = SceneRamp(
    Color(0xff232b2f),
    Color(0xff4a4f4c),
    middle: Color(0xff36403f),
    stop: .7,
  );

  /// Night is a night sky in both themes, with light type over it.
  static const _night = SceneRamp(
    Color(0xff25343a),
    Color(0xff4b6f6b),
    middle: Color(0xff345863),
    stop: .75,
  );
  static const _nightDark = SceneRamp(
    Color(0xff121617),
    Color(0xff25343a),
    middle: Color(0xff1d2a30),
    stop: .7,
  );

  /// A closed roof: its underside in shade at the top, the bowl lit warm
  /// below it.
  static const _dome = SceneRamp(
    Color(0xffd6cdc0),
    Color(0xffeee7dc),
    middle: Color(0xffe0d8cc),
    stop: .55,
  );
  static const _domeDark = SceneRamp(
    Color(0xff1f1d1a),
    Color(0xff3e3730),
    middle: Color(0xff2a2723),
    stop: .55,
  );

  /// Weather after dark keeps its own marks over the night sky.
  SceneRamp toward(SceneRamp other, double t) => SceneRamp(
    Color.lerp(top, other.top, t)!,
    Color.lerp(bottom, other.bottom, t)!,
    middle: Color.lerp(middleColor, other.middleColor, t),
    stop: stop + (other.stop - stop) * t,
  );

  Color get middleColor => middle ?? Color.lerp(top, bottom, stop)!;
}
