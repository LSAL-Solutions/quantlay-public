import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/what_if/user_dataset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'CSV handles quoted commas/newlines and rejects ambiguous structure',
    () {
      final d = UserDataset.parse(
        'a.csv',
        'team,note,value\r\nKC,"first, second",2\r\nDEN,"two\nlines",3',
      );
      expect(d.rows[0]['note'], 'first, second');
      expect(d.rows[1]['note'], 'two\nlines');
      expect(d.digest, hasLength(64));
      for (final raw in [
        'a,a\n1,2',
        'a,b\n1',
        'a\n"unfinished',
        '[{"x":{"nested":1}}]',
      ]) {
        expect(() => UserDataset.parse('bad', raw), throwsFormatException);
      }
    },
  );
}
