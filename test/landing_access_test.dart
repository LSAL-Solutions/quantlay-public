import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_readings.dart';
import 'package:quantlay/features/landing/hero_call_card.dart';
import 'package:quantlay/features/landing/hero_card.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/surface.dart';

import 'support/backend_datastore.dart';

/// Keyboard and assistive access on the landing (audit 2026-10-12).
///
/// - The primary button's focus was a .10 state layer on its ink fill
///   (1.2 to 1.3:1): it now wears the brand's focus ring, as the outlined
///   button does.
/// - Every card's selection region was a Tab stop with no name and no ring
///   (twelve on the landing): a card is not a control.
/// - The call card's dots were unnamed gesture detectors, 13 by 27 px: they
///   are named, focusable, 48 dp buttons.
void main() {
  for (final (name, theme) in [
    ('light', QuantlayTheme.light),
    ('dark', QuantlayTheme.dark),
  ]) {
    test('$name: a focused filled button wears the focus ring', () {
      final side = theme.filledButtonTheme.style!.side!;
      final focus = QuantlaySurfaces.fromScheme(theme.colorScheme).focus;
      expect(
        side.resolve({WidgetState.focused}),
        BorderSide(color: focus, width: 2),
      );
      expect(side.resolve(<WidgetState>{}), isNull);
    });
  }

  testWidgets('a card is not a stop for Tab; its text can still be focused', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              const QSurface(role: QSurfaceRole.sheet, child: Text('Card text')),
              FilledButton(onPressed: () {}, child: const Text('Open')),
            ],
          ),
        ),
      ),
    );
    final labelled = FocusManager.instance.rootScope.descendants.where(
      (n) => n.debugLabel == 'QSelectableCard',
    );
    expect(labelled, hasLength(1));
    // Focusable (a click puts it there, so Ctrl+C copies the selection) ...
    expect(labelled.single.canRequestFocus, isTrue);
    // ... but not in the order Tab walks.
    expect(
      FocusManager.instance.rootScope.traversalDescendants.where(
        (n) => n.debugLabel == 'QSelectableCard',
      ),
      isEmpty,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus!;
    expect(focused.context!.findAncestorWidgetOfExactType<FilledButton>(), isNotNull);
  });

  group('the call card\'s dots', () {
    // A backend reading with its rows: its calls are its strongest leans (a binary prop is never a call).
    Future<GameReading> reading(WidgetTester tester) async {
      late GameReading r;
      await tester.runAsync(() async {
        final readings = BackendGameReadings(
          datastore: BackendStandIn.fixture('2026_05_BAL_ATL').datastore,
        );
        r = await readings.loadProps(await readings.load('2026_05_BAL_ATL'));
      });
      expect(HeroGameCard.calls(r), hasLength(3));
      return r;
    }

    Future<void> pump(WidgetTester tester, GameReading r) => tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(child: HeroCallCard(reading: r)),
        ),
      ),
    );

    String counter(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const ValueKey('hero-call-count')))
        .data!;

    testWidgets('each is a named, focusable 48 dp button; one is selected', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, await reading(tester));
      final first = find.bySemanticsLabel('Show call 1 of 3');
      final second = find.bySemanticsLabel('Show call 2 of 3');
      expect(
        tester.getSemantics(first),
        isSemantics(
          label: 'Show call 1 of 3',
          isButton: true,
          isSelected: true,
          isFocusable: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(second),
        isSemantics(
          label: 'Show call 2 of 3',
          isButton: true,
          isFocusable: true,
          hasTapAction: true,
        ),
      );
      for (final dot in [first, second]) {
        final size = tester.getSemantics(dot).rect.size;
        expect(size.width, greaterThanOrEqualTo(kMinInteractiveDimension));
        expect(size.height, greaterThanOrEqualTo(kMinInteractiveDimension));
      }
      semantics.dispose();
    });

    testWidgets('a tap chooses the call', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, await reading(tester));
      expect(counter(tester), 'The call · 1 of 3');
      await tester.tap(find.bySemanticsLabel('Show call 2 of 3'));
      await tester.pump(const Duration(seconds: 1));
      expect(counter(tester), 'The call · 2 of 3');
      semantics.dispose();
    });

    testWidgets('Tab reaches a dot, Enter chooses it, and the ring shows', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, await reading(tester));
      final focus = QuantlaySurfaces.fromScheme(
        QuantlayTheme.light.colorScheme,
      ).focus;
      bool ringShown() => tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .any((d) {
            final decoration = d.decoration;
            return decoration is ShapeDecoration &&
                decoration.shape is StadiumBorder &&
                (decoration.shape as StadiumBorder).side.color == focus;
          });
      expect(ringShown(), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab); // the first dot
      await tester.sendKeyEvent(LogicalKeyboardKey.tab); // the second
      await tester.pump();
      expect(ringShown(), isTrue, reason: 'keyboard focus shows a ring');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(seconds: 1));
      expect(counter(tester), 'The call · 2 of 3');
      semantics.dispose();
    });
  });
}
