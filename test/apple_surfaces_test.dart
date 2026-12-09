import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/espn_game_sheet.dart';
import 'package:quantlay/features/live/game_live_activities.dart';
import 'package:quantlay/features/reading/live_game_sheet.dart';
import 'package:quantlay/features/week/week_board.dart';
import 'package:quantlay/features/week/week_page.dart' show WeekOnPage;
import 'package:quantlay/features/week/week_widget_snapshot.dart';
import 'package:quantlay/platform/apple_surfaces.dart';
import 'package:quantlay/theme.dart';

/// The iOS app's Lock Screen game and Home Screen week (owner 2026-10-16), over the `quantlay/apple` channel the
/// Swift side answers (ios/Runner/AppleSurfaces.swift), in the shapes it decodes (ios/Shared/QuantlayShared.swift).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('quantlay/apple');
  late List<MethodCall> calls;
  var answer = true;
  var followed = <String>[];

  EspnGameSheet sheet({String state = 'in'}) {
    final j = jsonDecode(File('test/fixtures/live/espn_summary_live.json').readAsStringSync()) as Map<String, dynamic>;
    ((((j['header'] as Map)['competitions'] as List).first as Map)['status'] as Map)['type']['state'] = state;
    return EspnGameSheet.parse('401872995', j)!;
  }

  Map<String, dynamic> sent(int i) => jsonDecode(calls[i].arguments as String) as Map<String, dynamic>;

  setUp(() {
    calls = [];
    answer = true;
    followed = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'followed' ? followed : answer;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('a followed game goes over in the team fields and the theme, with the live count', () async {
    final live = GameLiveActivities(read: (_) async => sheet())..count = (id) => id == '2026_06_SEA_DEN' ? 61 : null;
    expect(await live.follow('2026_06_SEA_DEN', sheet()), isTrue);
    expect(live.following('2026_06_SEA_DEN'), isTrue);
    expect(calls.single.method, 'follow');
    final json = sent(0);
    final attributes = json['attributes'] as Map;
    expect(attributes['gameId'], '2026_06_SEA_DEN');
    final den = QuantlayTeamFields.forCode('DEN');
    expect(attributes['home'], {'code': 'DEN', 'name': 'DEN', 'field': den.field.toARGB32(), 'ink': den.ink.toARGB32()});
    final dark = (attributes['palette'] as Map)['dark'] as Map;
    expect(dark['ink'], QuantlayTheme.dark.colorScheme.onSurface.toARGB32());
    expect(json['state'], {
      'awayScore': 3,
      'homeScore': 14,
      'detail': '1:43 - 2nd',
      'state': 'in',
      'possession': 'SEA',
      'homeWin': 61,
      'lastPlay': sheet().lastPlay,
    });
    live.dispose();
  });

  test('every read moves the activity; the final ends it; a game swiped away is let go', () async {
    var state = 'in';
    final live = GameLiveActivities(read: (_) async => sheet(state: state));
    await live.follow('2026_06_SEA_DEN', sheet());
    await live.tick();
    expect(calls.last.method, 'update');
    expect(live.following('2026_06_SEA_DEN'), isTrue);

    state = 'post';
    await live.tick();
    expect(calls.last.method, 'end');
    expect((sent(calls.length - 1)['state'] as Map)['state'], 'post');
    expect(live.following('2026_06_SEA_DEN'), isFalse);

    // Swiped off the Lock Screen: the update finds nothing to move.
    state = 'in';
    await live.follow('2026_06_SEA_DEN', sheet());
    answer = false;
    await live.tick();
    expect(live.following('2026_06_SEA_DEN'), isFalse);
    live.dispose();
  });

  test('unfollow takes the game off at once; restore picks up what is still on', () async {
    final live = GameLiveActivities(read: (_) async => sheet());
    await live.follow('2026_06_SEA_DEN', sheet());
    await live.unfollow('2026_06_SEA_DEN');
    expect(calls.last.method, 'unfollow');
    expect(sent(calls.length - 1), {'gameId': '2026_06_SEA_DEN'});
    expect(live.following('2026_06_SEA_DEN'), isFalse);

    followed = ['2026_06_PIT_TB'];
    await live.restore();
    expect(live.following('2026_06_PIT_TB'), isTrue);
    live.dispose();
  });

  test('Live Activities off: nothing is followed', () async {
    answer = false;
    final live = GameLiveActivities(read: (_) async => sheet());
    expect(await live.follow('2026_06_SEA_DEN', sheet()), isFalse);
    expect(live.following('2026_06_SEA_DEN'), isFalse);
    live.dispose();
  });

  test('not iOS: nothing is sent', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(AppleSurfaces.available, isFalse);
    expect(await AppleSurfaces.call('follow', {}), isFalse);
    expect(calls, isEmpty);
  });

  test('the week: each game\'s kickoff, sides and favourite, sent once while it holds', () async {
    WeekWidgetSnapshot.forget();
    final kickoff = DateTime.utc(2026, 10, 18, 17);
    final week = WeekOnPage(
      season: 2026,
      week: 6,
      featured: '2026_06_BAL_CLE',
      members: [
        ExplorerMember.scheduled(
          ScheduleGame.fromJson({
            'gameId': '2026_06_BAL_CLE',
            'season': 2026,
            'week': 6,
            'kickoff': kickoff.toIso8601String(),
            'home': {'name': 'Cleveland Browns', 'code': 'CLE'},
            'away': {'name': 'Baltimore Ravens', 'code': 'BAL'},
          }),
          currentMatchup: true,
        ),
      ],
    );
    const summary = WeekGameSummary(
      gameId: '2026_06_BAL_CLE',
      away: 'BAL',
      home: 'CLE',
      win: {'BAL': 68, 'CLE': 32},
      tie: 0,
      total: 41,
      lines: 12,
    );
    await WeekWidgetSnapshot.publish(week, (_) => summary);
    await WeekWidgetSnapshot.publish(week, (_) => summary);
    expect(calls, hasLength(1));
    expect(calls.single.method, 'week');
    final json = sent(0);
    expect(json['week'], 6);
    final game = (json['games'] as List).single as Map;
    expect(game['id'], '2026_06_BAL_CLE');
    expect(game['kickoff'], kickoff.millisecondsSinceEpoch);
    expect((game['away'] as Map)['name'], 'Baltimore Ravens');
    expect(game['leader'], 'BAL');
    expect(game['win'], 68);
    expect((json['palette'] as Map).keys, ['light', 'dark']);
  });

  testWidgets('the live box score offers the Lock Screen in the iOS app, until the final', (tester) async {
    Future<void> show(EspnGameSheet s) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(child: LiveGameSheet(gameId: '2026_06_SEA_DEN', sheet: s)),
          ),
        ),
      );
    }

    await show(sheet());
    final toggle = find.byKey(const ValueKey('live-game-lock-screen'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await tester.pump();
    expect(calls.last.method, 'follow');
    expect(tester.widget<IconButton>(toggle).isSelected, isTrue);
    await tester.tap(toggle);
    await tester.pump();
    expect(calls.last.method, 'unfollow');

    await show(sheet(state: 'post'));
    expect(toggle, findsNothing);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await show(sheet());
    expect(toggle, findsNothing);
    // A widget test hands the platform back before it ends.
    debugDefaultTargetPlatformOverride = null;
  });
}
