import '../explorer/explorer_bundle.dart' show grouped;

/// Paths for one game (Trajectory rollout).
abstract final class PathWords {
  /// Nothing has landed and paths are coming. Never "unavailable".
  static const converging = 'Paths for this game are still converging.';

  /// The time block's value while paths are converging.
  static const convergingValue = 'converging';

  /// The running readout's word: "Paths  4,820 / 8,192".
  static const buildingWord = 'Paths';

  /// No paths, and none coming: the only path state that may say so. OPEN 7.
  static const unavailable = 'No paths, and none coming for this game.';

  /// The count under the week rail: "Paths saved for 9 of 16 games".
  /// OPEN 8: no "Shadow".
  static String slate(int done, int target, String unit) =>
      '$buildingWord${slateRest(done, target, unit)}';

  /// What follows the running word on the slate line.
  static String slateRest(int done, int target, String unit) =>
      ' saved for ${grouped(done)} of ${grouped(target)} $unit';

  /// "4,820 / 8,192", or the count alone when no target is declared.
  static String count(int count, int? target) => target == null
      ? grouped(count)
      : '${grouped(count)} / ${grouped(target)}';
}
