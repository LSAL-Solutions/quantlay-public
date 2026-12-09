import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/homepage/featured_game_hero.dart';
import 'package:quantlay/features/published_week/game_card_read.dart';
import 'package:quantlay/features/published_week/game_path_delivery.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/model/team_media.dart';
import 'package:quantlay/widgets/win_chance_track.dart';

import 'partial_card_summary_test.dart' as source;
import 'support/explorer_fixture.dart';

class PartialDeliveryFixture {
  final files = <String, Uint8List>{};
  late final summary = seal(source.fixture());
  Map<String, String> seal(Map value) {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(value)));
    final digest = sha256.convert(bytes).toString();
    final path = 'current_week/data/$digest.json';
    files[path] = bytes;
    return {'path': path, 'sha256': digest};
  }

  Future<Uint8List> read(String path) async => files[path]!;
  Map<String, dynamic> entry(String status, int count, {bool changed = false}) {
    final ref = count == 0
        ? null
        : seal({
            'object': 'QuantlayPartialCardPathsV1',
            'gameId': '2026_03_LA_DEN',
            'N': 4,
            'summarySha256': summary['sha256'],
            'sourcePopulationSha256': 'b' * 64,
            'displayOnly': true,
            'displayRule': 'FIRST_64_COMPLETE_GLOBAL_IDS_FOR_GEOMETRY_ONLY_V1',
            'paths': [
              for (var i = 0; i < count; i++)
                {
                  'ordinal': i == 0 ? 1 : 3,
                  'margin': i == 0
                      ? [0, changed ? 7 : 0, 7, 7, 7]
                      : [0, 0, -2, -2, -2],
                  'total': i == 0
                      ? [0, changed ? 7 : 0, 7, 7, 7]
                      : [0, 0, 22, 22, 22],
                  'overtime': false,
                  'originalWeight': .25,
                  'remainingFraction': i == 0 ? .2 : .6,
                  'representedWeight': i == 0 ? .05 : .15,
                  'pathSignature': 'c' * 64,
                  'sourcePacketSha256': 'e' * 64,
                },
            ],
          });
    return {
      'gameId': '2026_03_LA_DEN',
      'summary': null,
      'partialSummary': summary,
      'paths': {
        'status': status,
        'count': count,
        'target': 2,
        'digest': ref?['sha256'],
        'path': ref?['path'],
      },
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'team strip uses recorded colors and the full denominator including unresolved mass',
    (tester) async {
      final media = await TeamMedia.load();
      final colors = media.probabilityColors('LA', 'DEN')!;
      expect(colors.$1, const Color(0xff003594));
      expect(
        media.teams['DEN']!['colors'],
        contains(
          '#${(colors.$2.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: QWinChanceTrack(
                away: 15,
                home: 5,
                ties: 0,
                unresolved: 80,
                awayLabel: 'LA',
                homeLabel: 'DEN',
                awayColor: colors.$1,
                homeColor: colors.$2,
                showLabels: false,
              ),
            ),
          ),
        ),
      );
      final gap = find.byKey(const ValueKey('win-chance-seam'));
      expect(tester.getSize(gap).width, closeTo(320, .01));
      expect(find.byType(QWinChanceTrack), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'existing answer and graph remain mounted as weighted paths arrive',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final f = PartialDeliveryFixture();
      final c = ExplorerController(repository: testExplorerRepository());
      addTearDown(c.dispose);
      c.registerDeliveries({'2026_03_LA_DEN': f.entry('building', 0)}, f.read);
      await c.load('2026_03_LA_DEN');
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: c,
                builder: (context, _) => FeaturedOutcomeField(controller: c),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final plot = find.byKey(const ValueKey('featured-outcome-field'));
      final answer = find.byKey(const ValueKey('featured-answer-column'));
      final initial = tester.renderObject(plot);
      expect(
        tester.getRect(answer).right,
        lessThanOrEqualTo(tester.getRect(plot).left),
      );
      List<String> printed() => tester
          .widgetList<Text>(
            find.descendant(of: answer, matching: find.byType(Text)),
          )
          .map((w) => w.data ?? '')
          .toList();
      final before = printed();
      expect(
        before,
        containsAll([
          'Every saved way this game could go',
          '4',
          'simulated games',
        ]),
      );
      await c.pathDelivery!.accept(f.entry('building', 1));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      await c.pathDelivery!.accept(f.entry('ready', 2));
      await tester.pump();
      expect(tester.renderObject(plot), same(initial));
      expect(printed(), before);
      expect(c.bundle, isNull);
      expect(c.partialSummary!.paths.map((p) => p.ordinal), [1, 3]);
      c.choose(ExplorerQuestion.homeWin);
      await tester.pump();
      expect(printed(), contains('5.00–85.00%'));
      expect(c.matching, [1]);
      final read = GameCardRead(c.cardIdentity!);
      expect(
        read.home + read.away + read.ties + read.unresolved,
        closeTo(4, 1e-12),
      );
      expect(read.percentile(ExplorerMetric.total, .5), isNull);
      expect(
        c.partialSummary!.checkpointReadout(3, 7, ExplorerMetric.margin),
        '—',
      );
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'held growth and cold replay preserve summary, weights and prefix',
    () async {
      final f = PartialDeliveryFixture(), memory = <String, String>{};
      GamePathDelivery state() => GamePathDelivery(
        '2026_03_LA_DEN',
        f.read,
        restore: (k) => memory[k],
        persist: (k, v) {
          memory[k] = v;
          return true;
        },
      );
      final d = state();
      addTearDown(d.dispose);
      await d.accept(f.entry('building', 1));
      final summary = d.partialSummary!.data;
      d.interaction(onScreen: true, gesture: true);
      await d.accept(f.entry('ready', 2));
      expect(d.count, 1);
      expect(d.held, true);
      d.interaction(gesture: false);
      expect(d.count, 2);
      expect(d.partialSummary!.data, same(summary));
      final cold = state();
      addTearDown(cold.dispose);
      await cold.accept(f.entry('ready', 2));
      expect(cold.error, isNull);
      expect(cold.partialSummary!.pathRecords, d.partialSummary!.pathRecords);
      await cold.accept(f.entry('ready', 2, changed: true));
      expect(cold.status, 'error');
      expect(cold.partialSummary!.pathRecords, d.partialSummary!.pathRecords);
      await d.accept(f.entry('building', 1));
      expect(d.status, 'error');
      expect(d.count, 2);
    },
  );
}
