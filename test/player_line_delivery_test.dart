import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/players/player_line_delivery.dart';
import 'package:quantlay/features/state/state_words.dart';

void main() {
  final roster = {for (var i = 0; i < 15; i++) 'DEN:$i'};
  PlayerLineDelivery decode(Map value) => PlayerLineDelivery.decode(
    {
      'object': 'QuantlayPlayerLineDeliveryV1',
      'gameId': '2026_03_LA_DEN',
      'forecastDigest': 'a' * 64,
      'rosterKeys': roster.toList(),
      ...value,
    },
    gameId: '2026_03_LA_DEN',
    forecastDigest: 'a' * 64,
    roster: roster,
  );

  test('only declared active work with a real target earns a counter', () {
    final building = decode({'status': 'building', 'count': 6, 'target': 15});
    expect(building.readout, 'Player lines  6 / 15');
    // The count is on the readout, so the foot says lines are being saved.
    expect(
      building.message(players: 15, withLines: 6, withPrices: 0),
      'Lines are being saved for this game.',
    );
    final waiting = decode({'status': 'waiting'});
    expect(waiting.active, true);
    expect(waiting.readout, isNull);
    expect(
      waiting.message(players: 15, withLines: 0, withPrices: 0),
      'Lines are being saved for this game.',
    );
    // Without a readout the foot counts the lines already saved.
    expect(
      waiting.message(players: 15, withLines: 6, withPrices: 0),
      'Six lines saved so far. The rest are still coming.',
    );
    expect(
      PlayerLineWords.partial(1),
      'One line saved so far. The rest are still coming.',
    );
    for (final status in ['complete', 'unpublished', 'none', 'error']) {
      expect(
        decode({'status': status, 'count': 0, 'target': 15}).readout,
        isNull,
      );
    }
  });
  test('complete lines without prices are distinct from no saved lines', () {
    final complete = decode({'status': 'complete', 'count': 15, 'target': 15});
    expect(complete.readout, isNull);
    expect(
      complete.message(players: 15, withLines: 15, withPrices: 0),
      'Every player has a saved line. No book price to check them against yet.',
    );
    expect(
      complete.message(players: 15, withLines: 15, withPrices: 15),
      isNull,
    );
    final none = decode({'status': 'none', 'count': 0});
    expect(none.active, false);
    expect(
      none.message(players: 15, withLines: 0, withPrices: 0),
      'No player lines were saved for this game.',
    );
    expect(
      const PlayerLineDelivery().message(
        players: 15,
        withLines: 0,
        withPrices: 0,
      ),
      'No player lines were saved for this game.',
    );
  });

  test('nothing is coming unless the publisher says so', () {
    // Unpublished or finished with some lines: the rest are not coming, and
    // not every player has a line, so the board has no words for the foot.
    for (final delivery in [
      const PlayerLineDelivery(),
      decode({'status': 'complete', 'count': 6, 'target': 15}),
      decode({'status': 'error'}),
    ]) {
      expect(
        delivery.message(players: 15, withLines: 6, withPrices: 0),
        isNull,
      );
      expect(
        delivery.message(players: 15, withLines: 6, withPrices: 6),
        isNull,
      );
    }
    // A publisher's error says what the lines are, never "unavailable".
    expect(
      decode({'status': 'error'}).message(
        players: 15,
        withLines: 0,
        withPrices: 0,
      ),
      'No player lines were saved for this game.',
    );
  });
  test('status receipt cannot cross games, snapshots, rosters or counts', () {
    for (final bad in [
      {'gameId': '2026_01_DEN_KC'},
      {'forecastDigest': 'b' * 64},
      {
        'rosterKeys': ['DEN:0'],
      },
      {'count': 16},
      {'count': -1},
      {'target': 16, 'count': 6},
      {'target': 15},
      {'count': true},
    ]) {
      expect(
        () => decode({'status': 'building', ...bad}),
        throwsFormatException,
      );
    }
  });
}
