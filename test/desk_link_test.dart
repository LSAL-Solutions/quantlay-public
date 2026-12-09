import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/chat/desk_link.dart';

void main() {
  test('a link opens the Desk with its question and leaves the address', () {
    final link = DeskLink.from(
      Uri.parse('/games?game=2026_05_PIT_CLE&ask=Who%20covers%3F'),
      Uri.parse('/'),
    )!;
    expect(link.question, 'Who covers?');
    expect(link.send, isFalse);
    expect(link.cleaned.toString(), '/games?game=2026_05_PIT_CLE');
  });

  test('send=1 sends it; the front door opens on Games', () {
    final link = DeskLink.from(
      Uri.parse('/'),
      Uri.parse('/?ask=Who%20covers%3F&send=1'),
    )!;
    expect(link.send, isTrue);
    expect(link.cleaned.toString(), '/games');
  });

  test('no question, no link; a long one is cut', () {
    expect(DeskLink.from(Uri.parse('/games?game=x'), Uri.parse('/')), isNull);
    expect(DeskLink.from(Uri.parse('/games?ask=%20'), Uri.parse('/')), isNull);
    final long = DeskLink.from(
      Uri(path: '/games', queryParameters: {'ask': 'a' * 900}),
      Uri.parse('/'),
    )!;
    expect(long.question.length, DeskLink.maxLength);
  });
}
