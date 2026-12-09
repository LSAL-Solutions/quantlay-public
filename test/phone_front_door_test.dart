import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/navigation/section_router.dart';

void main() {
  group('the phone app has no front door', () {
    test('it starts on the week', () {
      final n = SectionNavigation(phone: true);
      expect(n.uri.path, '/week');
      expect(n.selected, 0);
    });

    test('the platform\'s first route, `/`, is the week', () {
      final n = SectionNavigation(phone: true)..restore(Uri.parse('/'));
      expect(n.uri.path, '/week');
    });

    test('the landing section and the guild\'s old address open the week', () {
      final n = SectionNavigation(phone: true)..show(1);
      n.show(SectionNavigation.landing);
      expect(n.uri.path, '/week');
      n.show(1);
      n.restore(Uri.parse('/guild'));
      expect(n.uri.path, '/week');
    });

    test('an address that names nothing opens the week, and games stay games', () {
      final n = SectionNavigation(phone: true)..restore(Uri.parse('/nowhere'));
      expect(n.uri.path, '/week');
      n.restore(Uri.parse('/games?game=saved-game'));
      expect(n.uri.path, '/games');
      expect(n.uri.queryParameters['game'], 'saved-game');
    });
  });

  group('the site and the tests keep the front door', () {
    test('it starts on the landing', () {
      final n = SectionNavigation(phone: false);
      expect(n.uri.path, '/');
      expect(n.selected, SectionNavigation.landing);
    });

    test('the landing section is the landing', () {
      final n = SectionNavigation(phone: false)..show(1);
      n.show(SectionNavigation.landing);
      expect(n.uri.path, '/');
    });

    test('a build with no say is not the phone app', () {
      // The tests run on a desktop, where [phoneBuild] is false.
      expect(SectionNavigation().phone, isFalse);
      expect(SectionNavigation().uri.path, '/');
    });
  });
}
