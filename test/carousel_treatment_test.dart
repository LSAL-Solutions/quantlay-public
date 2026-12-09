import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/model/team_media.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/pigment_game_card.dart';
import 'package:quantlay/widgets/quantlay_carousel.dart';

import 'support/explorer_fixture.dart';

void main() {
  testWidgets(
    'hover and focus share a faint contour without moving existing cards',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      Widget card(String label, {bool selected = false}) => SizedBox(
        key: ValueKey(label),
        width: 160,
        height: 112,
        child: QCarouselSurface(
          selected: selected,
          focusNode: selected ? focus : null,
          onTap: () {},
          builder: (_, ink) => Center(
            child: Text(label, style: TextStyle(color: ink)),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: Row(
              children: [
                card('First'),
                const SizedBox(width: 12),
                card('Current', selected: true),
              ],
            ),
          ),
        ),
      );
      final first = find.byKey(const ValueKey('First'));
      final current = find.byKey(const ValueKey('Current'));
      final before = (tester.getRect(first), tester.getRect(current));
      AnimatedContainer surface(Finder parent) =>
          tester.widget<AnimatedContainer>(
            find.descendant(
              of: parent,
              matching: find.byKey(const ValueKey('carousel-item-surface')),
            ),
          );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(600, 400));
      await mouse.moveTo(tester.getCenter(first));
      await tester.pumpAndSettle();
      final hovered = surface(first).decoration! as BoxDecoration;
      final hoverEdge = (hovered.border! as Border).top.color;
      focus.requestFocus();
      await tester.pumpAndSettle();
      final focused = surface(current);
      final focusEdge =
          ((focused.foregroundDecoration! as BoxDecoration).border! as Border)
              .top
              .color;
      expect(focusEdge, hoverEdge);
      expect(
        hoverEdge.computeLuminance(),
        lessThan(QuantlayTheme.light.colorScheme.surface.computeLuminance()),
      );
      expect(
        (focused.decoration! as BoxDecoration).boxShadow,
        isNull,
      ); // surfaces own no shadow layer
      expect(
        (focused.decoration! as BoxDecoration).borderRadius,
        isNot(hovered.borderRadius),
      );
      expect((tester.getRect(first), tester.getRect(current)), before);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shrinking previews retain the same team images and pigments', (
    tester,
  ) async {
    final b = await leadBundle();
    await TeamMedia.load();
    double? cardHeight;
    for (final visible in [320.0, 176.0, 84.0, 28.0, 320.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 320,
                child: QCarouselPeek(
                  hiddenLeading: 0,
                  visibleExtent: visible,
                  label: b.title,
                  onTap: () {},
                  child: PigmentGameCard(
                    key: const ValueKey('existing-card'),
                    bundle: b,
                    onOpen: () {},
                    railTreatment: true,
                    preview: visible < 320,
                    captionWidth: 320,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find.byKey(const ValueKey('existing-card'));
      expect(find.byType(PigmentGameCard), findsOneWidget);
      cardHeight ??= tester.getSize(preview).height;
      final media = tester
          .widgetList<CustomPaint>(
            find.descendant(of: preview, matching: find.byType(CustomPaint)),
          )
          .map((w) => w.painter)
          .whereType<BrushedMatchupPainter>()
          .single;
      expect(media.bundle.snapshotKey, b.snapshotKey);
      expect(media.away, GameCardPigment.forCode(b.awayCode).field);
      expect(media.home, GameCardPigment.forCode(b.homeCode).field);
      expect(
        find.descendant(of: preview, matching: find.byType(Image)),
        findsNWidgets(2),
      );
      expect(tester.getSize(preview).height, cardHeight);
      expect(tester.getSize(preview).width, visible);
      expect(
        tester
            .widgetList<Material>(find.byType(Material))
            .every((m) => m.elevation == 0),
        true,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
