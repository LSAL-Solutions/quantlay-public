import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/homepage/home_analysis.dart';
import 'package:quantlay/features/homepage/featured_game.dart';

import 'support/explorer_fixture.dart';

/// Deliberately synthetic ranking metadata, used ONLY to exercise admission.
/// Nothing in this fixture is exported to production assets or called a winner there.
(ExplorerTestAssets, Map<String, dynamic>) fixture() {
  final assets = ExplorerTestAssets();
  final catalog = jsonDecode(
    utf8.decode(assets.values['assets/explorer/index.json']!),
  ) as Map<String, dynamic>;
  final members = List<Map<String, dynamic>>.from(catalog['games'] as List)
      .where((m) => ['2026_01_DEN_KC', '2026_01_BUF_HOU'].contains(m['gameId']))
      .toList();
  final shared = {
    'metric': 'test-only-distance',
    'metricVersion': 'fixture-v1',
    'scale': 'fixture-units',
    'referenceConvention': 'matchup_conditioning',
    'outputScope': 'total',
  };
  final candidates = <Map<String, dynamic>>[];
  for (final m in members) {
    final body = jsonDecode(
      utf8.decode(assets.values['assets/explorer/${m['path']}']!),
    ) as Map<String, dynamic>;
    body['worldRef'] = 'test-only-reference:${m['gameId']}';
    body['generation'] = 'test-only-reference';
    final file = 'test_reference_${m['gameId']}.json';
    assets.json('assets/explorer/$file', body);
    final ref = {
      ...m,
      'path': file,
      'worldRef': body['worldRef'],
      'generation': body['generation'],
      'sha256': sha256
          .convert(assets.values['assets/explorer/$file']!)
          .toString(),
    };
    candidates.add({
      ...shared,
      'gameId': m['gameId'],
      'current': m,
      'reference': ref,
      'score': m['gameId'] == '2026_01_DEN_KC' ? 2 : 4,
      'minimumMeaningfulScore': 1,
    });
  }
  final ranking = {
    'object': 'QuantlayWeeklyDeformationRankingV1',
    ...shared,
    'authorityRef': 'test-only-receipt',
    'authorityDigest': 'a' * 64,
    'season': 2026,
    'week': 1,
    'eligibleGameIds': members.map((m) => m['gameId']).toList(),
    'candidates': candidates,
  };
  return (assets, ranking);
}

Future<FeaturedGame?> select(
  ExplorerTestAssets assets,
  Map<String, dynamic> ranking,
) {
  assets.json('assets/homepage/context.json', {
    'object': 'QuantlayHomepageContextV1',
    'ranking': ranking,
    'contexts': [],
  });
  assets.json('assets/homepage/index.json', {
    'object': 'QuantlayHomepageIndexV1',
    'path': 'context.json',
    'sha256': sha256
        .convert(assets.values['assets/homepage/context.json']!)
        .toString(),
  });
  return loadFeaturedGame(
    HomepageRepository(assets: assets),
    ExplorerRepository(assets: assets),
  );
}

void main() {
  test('selection uses the admitted upstream scalar and preserves both forecast identities', () async {
    final (a, r) = fixture();
    final f = (await select(a, r))!;
    expect(f.current.member.gameId, '2026_01_BUF_HOU');
    expect(f.reference.snapshotKey, isNot(f.current.snapshotKey));
    expect(
      f.reason,
      contains('remains'),
    ); // Same mass: do not invent a scoring shift.
    expect(f.meaningful, isTrue);
    final other = await ExplorerRepository(assets: a).load('2026_01_DEN_KC');
    expect(f.matches(other), isFalse);
  });
  for (final field in [
    'metricVersion',
    'scale',
    'outputScope',
    'referenceConvention',
  ]) {
    test('mixed $field cannot rank a slate', () async {
      final (a, r) = fixture();
      (r['candidates'] as List).first[field] = 'incompatible';
      await expectLater(select(a, r), throwsFormatException);
    });
  }
  test(
    'missing candidates and unadmitted current versions are refused',
    () async {
      final (a, r) = fixture();
      (r['candidates'] as List).removeLast();
      await expectLater(select(a, r), throwsFormatException);
      final (b, s) = fixture();
      ((s['candidates'] as List).first['current'] as Map)['sha256'] = '0' * 64;
      await expectLater(select(b, s), throwsFormatException);
    },
  );
  test(
    'the reference asset is checked and a noise-sized difference stays quiet',
    () async {
      final (a, r) = fixture();
      for (final row in r['candidates'] as List) {
        row['minimumMeaningfulScore'] = 5;
      }
      final f = (await select(a, r))!;
      expect(f.meaningful, isFalse);
      final (b, s) = fixture();
      final winner = (s['candidates'] as List).firstWhere(
        (v) => v['gameId'] == '2026_01_BUF_HOU',
      );
      final path = 'assets/explorer/${winner['reference']['path']}';
      b.values[path] = b.values['assets/explorer/2026_01_DEN_KC.json']!;
      await expectLater(select(b, s), throwsFormatException);
    },
  );
}
