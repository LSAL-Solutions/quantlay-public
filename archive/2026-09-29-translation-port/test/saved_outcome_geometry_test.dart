import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/saved_outcome_geometry.dart';
import 'package:quantlay/features/published_week/partial_card_summary.dart';

import 'partial_card_delivery_test.dart' show PartialDeliveryFixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('chart uses margin extremes and retains the original weighted density', () {
    final f = PartialDeliveryFixture();
    final source = PartialCardSummary.decode(
      f.files[f.summary['path']]!, f.summary['sha256']!, '2026_03_LA_DEN',
    );
    final before = jsonEncode(source.data);
    final geometry = SavedOutcomeGeometry.of(source);
    expect(geometry.domain, (-2.0, 7.0));
    expect(geometry.massRange, (-2.0, 7.0));
    final full = geometry.density(48);
    final selected = geometry.density(48, matches: (a, h) => h - a >= 7);
    expect(full.fold(0.0, (a, b) => a + b), closeTo(.2, 1e-12));
    expect(selected.fold(0.0, (a, b) => a + b), closeTo(.05, 1e-12));
    expect(source.unresolved, closeTo(.8, 1e-12));
    expect(jsonEncode(source.data), before);
    expect(SavedOutcomeGeometry.of(source), same(geometry));
  });
  test('an intermediate lead beyond the final range remains inside the chart', () {
    final f = PartialDeliveryFixture();
    final entry = f.entry('ready', 2);
    final source = PartialCardSummary.decode(
      f.files[f.summary['path']]!, f.summary['sha256']!, '2026_03_LA_DEN',
    );
    final paths = jsonDecode(utf8.decode(f.files[entry['paths']['path']]!)) as Map<String, dynamic>;
    // Denver leads 10-0, then loses 10-12. The final mass does not change.
    paths['paths'][1]['margin'][1] = 10;
    paths['paths'][1]['total'][1] = 10;
    final withPaths = source.withPaths(paths);
    final geometry = SavedOutcomeGeometry.of(withPaths);
    expect(geometry.domain, (-2.0, 10.0));
    expect(geometry.massRange, (-2.0, 7.0));
    expect(geometry.density(48), SavedOutcomeGeometry.of(source).density(48));
    expect(geometry.summary.populationCount, source.populationCount);
  });
}
