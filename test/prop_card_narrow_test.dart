import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/reading_charts.dart';
import 'package:quantlay/features/reading/reading_marks.dart';
import 'package:quantlay/features/reading/reading_sections.dart';
import 'package:quantlay/theme.dart';

/// A prop card in the wide Overview's narrow props column (owner
/// 2026-10-05, the screenshot of "Jalon Daniel / s"): the lean steps under
/// the words and the twenty dots fit the card.
void main() {
  late ReadingProp prop;
  setUpAll(() {
    final r = GameReading.decode(
      jsonDecode(File('assets/reading/2026_04_KC_LV.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    prop = r.props.firstWhere((p) => !p.binary);
  });

  Future<void> show(WidgetTester t, double width) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 800);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(1200, 800),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: PropCard(prop: prop, onOpen: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('narrow: the lean under the name, the dots inside the card', (
    t,
  ) async {
    await show(t, 260);
    expect(t.takeException(), isNull);
    final name = t.getRect(find.text(prop.player.name));
    final lean = t.getRect(find.byType(LeanMark));
    expect(lean.top, greaterThanOrEqualTo(name.bottom));
    final card = t.getRect(find.byType(PropCard));
    final dots = t.getRect(find.byType(DotStrip));
    expect(dots.right, lessThanOrEqualTo(card.right));
  });

  testWidgets('wide enough: the lean beside the name', (t) async {
    await show(t, 420);
    expect(t.takeException(), isNull);
    final name = t.getRect(find.text(prop.player.name));
    final lean = t.getRect(find.byType(LeanMark));
    expect(lean.left, greaterThan(name.left));
    expect(lean.top, lessThan(name.bottom));
  });
}
