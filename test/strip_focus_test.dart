import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme/quantlay_carousel_theme.dart';

void main() {
  // The week's strip gives the large share to the game the reader tapped
  // where it stands, and the others give way.
  List<int> focus(List<int> w, int slot) =>
      QuantlayCarouselTheme.stripFocus(w, slot);

  test('slot 0 is the strip as it was', () {
    expect(focus([4, 2, 1], 0), [4, 2, 1]);
  });

  test('a phone: the large share moves to the tapped slot, nearest first', () {
    // Left of the slot takes the larger share left over on a tie.
    expect(focus([4, 2, 1], 1), [2, 4, 1]);
    expect(focus([4, 2, 1], 2), [1, 2, 4]);
  });

  test('the same shares in any order: the line is as wide', () {
    for (final w in [
      [4, 2, 1],
      [4, 4, 2, 1],
      [4, 4, 2, 2, 1],
      [4, 4, 4, 2, 2, 2, 1],
    ]) {
      for (var slot = 0; slot < w.length; slot++) {
        final out = focus(w, slot);
        expect(out.length, w.length);
        expect([...out]..sort(), [...w]..sort(), reason: '$w at $slot');
      }
    }
  });

  test('the slot is the first of the largest, which the carousel anchors on', () {
    for (final w in [
      [4, 2, 1],
      [4, 4, 2, 1],
      [4, 4, 2, 2, 1],
    ]) {
      for (var slot = 0; slot < w.length; slot++) {
        final out = focus(w, slot);
        // Where it can be (enough smaller shares ahead of it) the large share
        // is there; where not, the strip stays as it was.
        final top = out.reduce((a, b) => a > b ? a : b);
        final ahead = w.where((x) => x < top).length;
        if (slot <= ahead) {
          expect(out.indexOf(top), slot, reason: '$w at $slot -> $out');
        } else {
          expect(out, w, reason: '$w at $slot -> $out');
        }
      }
    }
  });

  test('several large games: the next large one goes after the slot', () {
    expect(focus([4, 4, 2, 1], 2), [1, 2, 4, 4]);
  });

  test('a slot off the line leaves it alone', () {
    expect(focus([4, 2, 1], 3), [4, 2, 1]);
    expect(focus([4, 2, 1], -1), [4, 2, 1]);
  });
}
