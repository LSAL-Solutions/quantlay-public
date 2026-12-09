import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/margin_density.dart';
import 'package:quantlay/features/markets/market_contract.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(rememberPulledLines);

  test('a line sits between whole margins and claims one side', () {
    const home = MarginLine(6.5);
    expect(home.home, isTrue);
    expect(home.by, 7);
    expect(home.meets(7), isTrue);
    expect(home.meets(6), isFalse);
    const away = MarginLine(-2.5);
    expect(away.home, isFalse);
    expect(away.by, 3);
    expect(away.meets(-3), isTrue);
    expect(away.meets(-2), isFalse);
    // A tie is the one finish neither side's claim takes.
    expect(const MarginLine(.5).meets(0), isFalse);
    expect(const MarginLine(-.5).meets(0), isFalse);
  });

  test('a drag snaps to the nearest line inside the reach', () {
    expect(MarginLine.near(6.9, 20).value, 6.5);
    expect(MarginLine.near(7.1, 20).value, 7.5);
    expect(MarginLine.near(.2, 20).value, .5);
    expect(MarginLine.near(-.2, 20).value, -.5);
    expect(MarginLine.near(40, 20).value, 19.5);
  });

  test('the question on screen draws its own line', () {
    MarketDefinition question(
      String species,
      String entity,
      MarketComparator comparator, [
      double? line,
    ]) => MarketDefinition(
      gameId: 'g',
      family: species == 'SPREAD' ? MarketFamily.spread : MarketFamily.winner,
      period: MarketPeriod.fullGame,
      entity: entity,
      subject: entity,
      species: species,
      comparator: comparator,
      line: line,
    );
    expect(
      MarginLine.of(question('SPREAD', 'H', MarketComparator.over, 6.5)),
      const MarginLine(6.5),
    );
    expect(
      MarginLine.of(question('SPREAD', 'A', MarketComparator.over, 3)),
      const MarginLine(-3.5),
    );
    expect(
      MarginLine.of(question('MONEYLINE', 'A', MarketComparator.wins)),
      const MarginLine(-.5),
    );
    // A line taking the points is not a claim for one side.
    expect(
      MarginLine.of(question('SPREAD', 'H', MarketComparator.over, -3.5)),
      isNull,
    );
  });

  test('the density counts the whole distribution, whatever it draws', () async {
    final b = await leadBundle();
    final density = MarginDensity.of(b);
    // A saved forecast is complete: every share is a point, never a span.
    expect(density.complete, isTrue);
    int count(MarginLine line) {
      final (low, high) = density.meeting(line);
      expect(low, high);
      return (low * b.populationCount).round();
    }

    // The card starts at the game's own spread: KC −2.5, KC by 3 or more.
    final line = MarginLine.forGame(b);
    expect(line, const MarginLine(2.5));
    expect(count(line), b.countFor(ExplorerQuestion.homeBySeven));
    expect(count(const MarginLine(-.5)), b.countFor(ExplorerQuestion.awayWin));
    expect(count(const MarginLine(.5)), b.countFor(ExplorerQuestion.homeWin));
    expect(density.reach, greaterThanOrEqualTo(8));
    // The game's line's event is the page's own quick question.
    expect(
      line.definition(b).identity,
      MarketDefinition.forQuestion(b, ExplorerQuestion.homeBySeven)!.identity,
    );
  });

  test('a game with no spread starts on the home side winning', () async {
    final b = await leadBundle();
    GameLines.forget();
    expect(MarginLine.forGame(b), const MarginLine(.5));
    expect(MarginLine.forGame(b).label(b), 'KC wins');
  });
}
