import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/path_draw.dart';

void main() {
  testWidgets(
    'questions recolor the existing field; only a new run replays its draw',
    (tester) async {
      double reveal = 0, color = 0;
      Widget field(String snapshot, String selection, {bool reduce = false}) =>
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: PathDraw(
                snapshot: snapshot,
                count: 512,
                selection: selection,
                builder: (_, progress, ink) {
                  reveal = progress;
                  color = ink;
                  return const SizedBox();
                },
              ),
            ),
          );
      await tester.pumpWidget(field('a', 'all'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(reveal, inExclusiveRange(0, 1));
      final progress = reveal;
      await tester.pumpWidget(field('a', 'wins'));
      expect(reveal, progress);
      expect(color, 0);
      await tester.pumpAndSettle();
      expect(reveal, 1);
      expect(color, 1);
      await tester.pumpWidget(field('b', 'wins'));
      expect(reveal, 0);
      await tester.pumpWidget(field('b', 'all', reduce: true));
      expect(reveal, 1);
      expect(color, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
