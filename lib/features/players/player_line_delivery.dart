import '../state/state_words.dart';

/// Publication status is independent of a player's probability, a bookmaker
/// quote, and a comparison band. Only the publisher can declare active work.
class PlayerLineDelivery {
  const PlayerLineDelivery({
    this.status = 'unpublished',
    this.count,
    this.target,
  });
  final String status;
  final int? count, target;
  bool get active => status == 'building' || status == 'waiting';
  bool get hasReadout =>
      active && count != null && target != null && count! < target!;
  String? get readout => hasReadout
      ? '${PlayerLineWords.readoutWord}  $count / $target'
      : null;

  static PlayerLineDelivery decode(
    Map? value, {
    required String gameId,
    required String forecastDigest,
    required Set<String> roster,
  }) {
    if (value == null) return const PlayerLineDelivery();
    final keys = value['rosterKeys'];
    final status = value['status'],
        count = value['count'],
        target = value['target'];
    if (value['object'] != 'QuantlayPlayerLineDeliveryV1' ||
        value['gameId'] != gameId ||
        value['forecastDigest'] != forecastDigest ||
        !const {
          'unpublished',
          'building',
          'waiting',
          'complete',
          'none',
          'error',
        }.contains(status) ||
        keys is! List ||
        keys.length != roster.length ||
        keys.toSet().length != roster.length ||
        !roster.containsAll(keys) ||
        (count != null &&
            (count is! int || count < 0 || count > roster.length)) ||
        (target != null &&
            (target is! int ||
                target <= 0 ||
                target != roster.length ||
                count is! int ||
                count > target)) ||
        (status == 'none' && count != null && count != 0)) {
      throw const FormatException(
        'Player-line delivery identity or counts changed.',
      );
    }
    return PlayerLineDelivery(
      status: status as String,
      count: count as int?,
      target: target as int?,
    );
  }

  /// The players block's foot, the one decider for player lines. Only the
  /// publisher's active work may say more lines are coming: with its count
  /// on the readout the foot says lines are being saved, and without one it
  /// counts the lines already saved. Every other foot is a fact about the
  /// lines the page holds, and a state the board has no words for says
  /// nothing.
  String? message({
    required int players,
    required int withLines,
    required int withPrices,
  }) {
    if (active && withLines < players) {
      return hasReadout || withLines == 0
          ? PlayerLineWords.coming
          : PlayerLineWords.partial(withLines);
    }
    if (withLines == 0) return PlayerLineWords.nothingSaved;
    if (withLines == players && withPrices == 0) {
      return PlayerLineWords.noPrices;
    }
    return null;
  }
}
