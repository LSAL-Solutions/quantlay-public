import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/venue/game_horizon.dart';
import 'package:quantlay/features/venue/scene_turns.dart';

/// The turning heroes' order (owner 2026-10-05: "try not to show the same
/// scene more than twice, and the first card should not be a roof closed
/// one; it can be in there, just not first").
void main() {
  List<String> order(Map<String, HorizonScene?> games) =>
      SceneTurns.order(games.keys.toList(), (g) => games[g]);

  test('a sky first; the closed roof keeps its place after it', () {
    expect(
      order({
        'ATL_NO': HorizonScene.dome,
        'KC_LV': HorizonScene.dome,
        'SF_DEN': HorizonScene.clear,
        'SEA_LAC': HorizonScene.night,
      }),
      ['SF_DEN', 'ATL_NO', 'KC_LV', 'SEA_LAC'],
    );
  });

  test('no scene more than twice', () {
    expect(
      order({
        'A': HorizonScene.clear,
        'B': HorizonScene.dome,
        'C': HorizonScene.clear,
        'D': HorizonScene.dome,
        'E': HorizonScene.clear,
        'F': HorizonScene.dome,
        'G': HorizonScene.rain,
      }),
      ['A', 'B', 'C', 'D', 'G'],
    );
  });

  test('no weather to draw is not first either; unknown scenes stay', () {
    expect(
      order({'A': HorizonScene.neutral, 'B': null, 'C': HorizonScene.clear}),
      ['B', 'A', 'C'],
    );
    // Every game under a roof: the order stands.
    expect(order({'A': HorizonScene.dome, 'B': HorizonScene.dome}), ['A', 'B']);
  });

  test(
    'roofs and unconfirmed roofs leave the turning; with no sky, all stay',
    () {
      List<String> skies(Map<String, HorizonScene?> games) =>
          SceneTurns.skies(games.keys.toList(), (g) => games[g]);
      expect(
        skies({
          'TB_DAL': HorizonScene.neutral,
          'ATL_NO': HorizonScene.dome,
          'PHI_JAX': HorizonScene.rain,
          'CHI_GB': null,
        }),
        ['PHI_JAX', 'CHI_GB'],
      );
      expect(skies({'A': HorizonScene.dome, 'B': HorizonScene.neutral}), [
        'A',
        'B',
      ]);
    },
  );
}
