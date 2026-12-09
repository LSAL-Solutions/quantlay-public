import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/week/week_field.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/layout/compact_layout.dart' show QCompactCollapsedTitle;

/// Week 7's kickoffs (the Eastern time the field reads them in): Thursday
/// night, five on Sunday, Monday night.
final _thu = DateTime.utc(2026, 10, 23, 0, 15);
final _sun930 = DateTime.utc(2026, 10, 25, 13, 30);
final _sun1 = DateTime.utc(2026, 10, 25, 17);
final _sun405 = DateTime.utc(2026, 10, 25, 20, 5);
final _sun425 = DateTime.utc(2026, 10, 25, 20, 25);
final _mon = DateTime.utc(2026, 10, 27, 0, 15);

WeekFieldSlot slot(
  DateTime at,
  int games, {
  bool over = false,
  bool live = false,
  bool wet = false,
  bool snow = false,
}) => WeekFieldSlot(
  kickoff: at,
  games: games,
  over: over,
  live: live,
  wet: wet,
  snow: snow,
  rows: [
    for (var i = 0; i < games; i++)
      SizedBox(height: 90, child: Text('row $i of ${at.day} ${at.hour}')),
  ],
);

Future<void> show(
  WidgetTester tester,
  List<WeekFieldSlot> slots, {
  double width = 390,
  double text = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? QuantlayTheme.light
          : QuantlayTheme.dark,
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 3000),
          textScaler: TextScaler.linear(text),
        ),
        child: Scaffold(
          body: SingleChildScrollView(child: WeekField(slots: slots)),
        ),
      ),
    ),
  );
  await tester.pump();
}

List<WeekFieldSlot> week({bool thuOver = false, bool liveAt1 = false}) => [
  slot(_thu, 1, over: thuOver),
  slot(_sun930, 1, over: thuOver),
  slot(_sun1, 7, live: liveAt1),
  slot(_sun405, 1, wet: true),
  slot(_sun425, 2, wet: true, snow: true),
  slot(_mon, 1),
];

void main() {
  testWidgets(
    'a day opens once, in its end zone, named with its date; its kickoffs are its yard lines',
    (tester) async {
      await show(tester, week());
      for (final day in ['Thursday', 'Sunday', 'Monday']) {
        expect(find.text(day), findsOneWidget, reason: day);
      }
      expect(
        find.text('Oct 22'),
        findsOneWidget,
        reason: 'Thursday night is the 22nd in the east',
      );
      expect(find.text('Oct 25'), findsOneWidget);
      // Each kickoff's time as a yard number, and the games it holds.
      for (final time in [
        '8:15 PM',
        '9:30 AM',
        '1:00 PM',
        '4:05 PM',
        '4:25 PM',
      ]) {
        expect(find.text(time), findsWidgets, reason: time);
      }
      expect(find.text('7 games'), findsOneWidget);
      expect(find.text('2 games'), findsOneWidget);
      expect(find.text('1 game'), findsNWidgets(4));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('every game of a kickoff hangs off its line, in order', (
    tester,
  ) async {
    await show(tester, week());
    final seven = find.byKey(const ValueKey('week-field-2'));
    expect(
      find.descendant(of: seven, matching: find.textContaining('row ')),
      findsNWidgets(7),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('week-field-3'))).dy,
      greaterThan(tester.getTopLeft(seven).dy + 7 * 90),
      reason: 'the next kickoff is below all seven',
    );
  });

  testWidgets('the games hang to the right of the rail, under their kickoff', (
    tester,
  ) async {
    await show(tester, week());
    final row = tester.getTopLeft(find.textContaining('row 0 of 23').first);
    expect(row.dx, WeekField.indent);
    final heading = tester.getTopLeft(find.text('8:15 PM').first);
    expect(heading.dx, WeekField.indent);
    expect(
      row.dy,
      greaterThan(heading.dy),
      reason: 'the game under its kickoff',
    );
  });

  testWidgets(
    'the next kickoff says so; one in play says live and takes it instead; one over says neither',
    (tester) async {
      await show(tester, week());
      expect(find.text('NEXT'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('week-field-0')),
          matching: find.text('NEXT'),
        ),
        findsOneWidget,
      );
      expect(find.text('LIVE'), findsNothing);

      await show(tester, week(liveAt1: true));
      expect(find.text('LIVE'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('week-field-2')),
          matching: find.text('LIVE'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('NEXT'),
        findsNothing,
        reason: 'the week is at the one in play',
      );

      await show(tester, week(thuOver: true));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('week-field-0')),
          matching: find.text('NEXT'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('week-field-2')),
          matching: find.text('NEXT'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('rain and snow are marked on the kickoff they fall at', (
    tester,
  ) async {
    await show(tester, week());
    Finder mark(int i, IconData icon) => find.descendant(
      of: find.byKey(ValueKey('week-field-$i')),
      matching: find.byIcon(icon),
    );
    expect(mark(3, Icons.umbrella_outlined), findsOneWidget);
    expect(mark(4, Icons.ac_unit), findsOneWidget);
    expect(mark(2, Icons.umbrella_outlined), findsNothing);
    expect(mark(2, Icons.ac_unit), findsNothing);
  });

  testWidgets(
    'a screen reader hears each kickoff once: when, how many, where it stands, the weather',
    (tester) async {
      final handle = tester.ensureSemantics();
      await show(tester, week(liveAt1: true));
      final sunday = tester.getSemantics(
        find.byKey(const ValueKey('week-field-2')),
      );
      expect(sunday.label, contains('Sun 1:00 PM'));
      expect(sunday.label, contains('7 games'));
      expect(sunday.label, contains('live'));
      expect(
        tester.getSemantics(find.byKey(const ValueKey('week-field-3'))).label,
        contains('rain in a game'),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('week-field-4'))).label,
        contains('snow in a game'),
      );
      // The turf's painting and the yard numbers add nothing of their own.
      expect(find.bySemanticsLabel('Thursday'), findsNothing);
      handle.dispose();
    },
  );

  group('the band the week pins once its head has scrolled away (owner 2026-10-21: "as it scrolls the '
      'side notches it should move the top pinned header … center that timeline in the header")', () {
    test('dark on either theme, its ruler the field\'s own kickoffs and days', () {
      final band = WeekField.band(week());
      expect(band.field, QuantlayColors.dark.primaryContainer);
      expect(band.dark, isTrue);
      final ruler = band.line! as WeekRuler;
      expect(ruler.phases, WeekField.phasesOf(week()));
      expect(ruler.days, [true, true, false, false, false, true], reason: 'Thursday, Sunday, Monday open');
    });

    test('a band that has moved on is a new one; the same week, the same band', () {
      expect(WeekField.band(week()), WeekField.band(week()));
      expect(WeekField.band(week(liveAt1: true)), isNot(WeekField.band(week())));
    });

    testWidgets('the field reads the reader\'s place where the pinned bar\'s foot crosses its rail', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 600);
      addTearDown(tester.view.reset);
      final place = ValueNotifier<double>(-1);
      addTearDown(place.dispose);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  WeekField(slots: week(), position: place),
                  const SizedBox(height: 600),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(place.value, 0, reason: 'at the top, the first kickoff');
      // The 1:00 kickoff's line to the bar's foot.
      final third = tester.getTopLeft(find.byKey(const ValueKey('week-field-2'))).dy;
      scroll.jumpTo(third + WeekField.heading - QCompactCollapsedTitle.height);
      await tester.pump();
      expect(place.value, closeTo(2, .02));
      // Part way down its seven games, part way to 4:05.
      scroll.jumpTo(scroll.offset + 200);
      await tester.pump();
      expect(place.value, greaterThan(2.1));
      expect(place.value, lessThan(3));
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      expect(place.value, 5, reason: 'past the last, the last');
    });

    testWidgets('a page that ends before its last kickoffs reach the bar still reaches the last at its end '
        '(owner 2026-10-22: "never reaches the 8 o\'clock game on Monday … stops at 4:25")', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 600);
      addTearDown(tester.view.reset);
      final place = ValueNotifier<double>(-1);
      addTearDown(place.dispose);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              // Nothing below the field: Monday's line can't scroll up to the bar.
              child: WeekField(slots: week(), position: place),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(place.value, 0);
      final end = scroll.position.maxScrollExtent;
      var last = 0.0;
      for (var step = 1; step <= 40; step++) {
        scroll.jumpTo(end * step / 40);
        await tester.pump();
        expect(place.value, greaterThanOrEqualTo(last - 1e-9), reason: 'the runner never turns back at $step/40');
        last = place.value;
      }
      expect(place.value, 5, reason: 'at the page\'s end, the last kickoff');
      scroll.jumpTo(end * .2);
      await tester.pump();
      expect(place.value, lessThan(5), reason: 'early on the page, the bar\'s own place');
    });

    testWidgets('the ruler slides under its middle as the place moves, and fits its room', (tester) async {
      final place = ValueNotifier<double>(0);
      addTearDown(place.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 220,
                height: 44,
                child: WeekField.band(week(), at: place).line,
              ),
            ),
          ),
        ),
      );
      final ruler = find.byKey(const ValueKey('week-ruler'));
      expect(ruler, findsOneWidget);
      place.value = 3.5;
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  for (final (width, text, brightness) in [
    (320.0, 1.0, Brightness.light),
    (390.0, 2.0, Brightness.light),
    (320.0, 2.0, Brightness.dark),
    (390.0, 1.0, Brightness.dark),
  ]) {
    testWidgets('fits $width wide at $text× text in ${brightness.name}', (
      tester,
    ) async {
      await show(
        tester,
        week(liveAt1: true),
        width: width,
        text: text,
        brightness: brightness,
      );
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 6; i++) {
        expect(find.byKey(ValueKey('week-field-$i')), findsOneWidget);
      }
    });
  }
}
