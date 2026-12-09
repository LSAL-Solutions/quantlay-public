import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/widgets/player_portrait.dart';
import 'package:quantlay/features/workspace/players_panel.dart';

import 'player_cards_test.dart' show loadedPlayers;

void main() {
  const policy = QuantlayTeamColorTheme();
  test(
    'OKLCH agrees with reference colors and round trips the brand table',
    () {
      final red = QIdentityColorSpace.fromColor(const Color(0xffff0000));
      expect(red.lightness, closeTo(.627955, .000001));
      expect(red.chroma, closeTo(.257683, .000001));
      expect(red.hue, closeTo(29.233885, .00001));
      final white = QIdentityColorSpace.fromColor(Colors.white);
      expect(white.lightness, closeTo(1, .000001));
      expect(white.chroma, lessThan(.000001));
      for (final team in QuantlayTeams.table.values) {
        for (final source in [team.primary, team.secondary]) {
          final result = QIdentityColorSpace.fromColor(source).toColor();
          expect(result.r, closeTo(source.r, .00001));
          expect(result.g, closeTo(source.g, .00001));
          expect(result.b, closeTo(source.b, .00001));
          expect(
            QIdentityColorSpace.distance(source, source),
            closeTo(0, 1e-8),
          );
        }
      }
      expect(QuantlayTeams.byCode('la'), QuantlayTeams.byCode('LAR'));
      expect(QuantlayTeams.byCode('missing'), isNull);
    },
  );

  test('32 clubs hold their hue and mark contrast on every site ground', () {
    final rows = <Map<String, Object>>[];
    expect(QuantlayTeams.table.length, 32);
    for (final dark in [false, true]) {
      final theme = dark ? QuantlayTheme.dark : QuantlayTheme.light;
      final surfaces = theme.extension<QuantlaySurfaces>()!;
      expect(theme.extension<QuantlayTeamColorTheme>(), isNotNull);
      for (final role in QSurfaceRole.values) {
        final ground = surfaces.color(role);
        for (final team in QuantlayTeams.table.values) {
          final ink = policy.resolve([
            team.abbreviation,
          ], ground)[team.abbreviation]!;
          final before = QIdentityColorSpace.fromColor(ink.source);
          final after = QIdentityColorSpace.fromColor(ink.color);
          final ratio = QuantlayTeamColorTheme.contrast(ink.color, ground);
          expect(
            ratio,
            greaterThanOrEqualTo(3.2),
            reason: '${team.abbreviation} $dark $role',
          );
          expect(
            after.chroma,
            lessThanOrEqualTo(policy.chromaCeiling + .000001),
          );
          if (before.chroma >= policy.achromaticThreshold) {
            expect(
              QIdentityColorSpace.hueDistance(before.hue, after.hue),
              lessThan(.001),
            );
            expect(
              after.chroma,
              greaterThanOrEqualTo(policy.chromaFloor - .000001),
            );
          } else {
            expect(after.chroma, lessThan(.000001));
          }
          rows.add({
            'team': team.abbreviation,
            'theme': dark ? 'dark' : 'light',
            'surface': role.name,
            'source': ink.source.toARGB32().toRadixString(16),
            'mark': ink.color.toARGB32().toRadixString(16),
            'secondary': ink.secondary,
            'contrast': ratio,
            'chroma': after.chroma,
            'hueDrift': before.chroma < policy.achromaticThreshold
                ? 0
                : QIdentityColorSpace.hueDistance(before.hue, after.hue),
          });
        }
      }
    }
    final out = Platform.environment['QUANTLAY_IDENTITY_EVIDENCE'];
    if (out != null) {
      File(out).parent.createSync(recursive: true);
      File(out).writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(rows)}\n',
      );
    }
  });

  test('LA/DEN separation is per card and uses a published secondary', () {
    for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
      final ground = theme.extension<QuantlaySurfaces>()!.sheet;
      final den = QuantlayTeams.byCode('DEN')!;
      final la = QuantlayTeams.byCode('LA')!;
      final alone = policy.resolve(['DEN'], ground)['DEN']!;
      expect(alone.source, den.primary);
      expect(alone.secondary, isFalse);
      final pair = policy.resolve(['LA', 'LAR', 'DEN'], ground);
      expect(pair.length, 2);
      expect(pair['LAR']!.source, la.primary);
      expect(pair['DEN']!.source, den.secondary);
      expect(pair['DEN']!.secondary, isTrue);
      expect(pair['DEN']!.separated, isTrue);
      expect(policy.separated(pair['LAR']!.color, pair['DEN']!.color), isTrue);
      expect(policy.resolve(['DEN'], ground)['DEN']!.source, den.primary);
      expect(policy.resolve(['LV'], ground)['LV']!.secondary, isFalse);
      expect(
        policy.resolve(['PIT'], ground)['PIT']!.source,
        QuantlayTeams.byCode('PIT')!.secondary,
      );
    }
  });

  Future<void> host(
    WidgetTester tester,
    Widget child, {
    ThemeData? theme,
    double width = 390,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? QuantlayTheme.light,
        builder: (context, child) => QuantlayTypographyScope(child: child!),
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'matching components inherit the policy and surface without local colors',
    (t) async {
      const custom = QuantlayTeamColorTheme(
        ringWidth: 3.5,
        barWidth: 4,
        barHeight: 24,
        chromaCeiling: .10,
      );
      final theme = QuantlayTheme.build(
        QuantlayColors.light,
        teamColor: custom,
      );
      late Color ink;
      final ground = theme.extension<QuantlaySurfaces>()!.sheet;
      await host(
        t,
        QSurface(
          role: QSurfaceRole.sheet,
          child: QTeamIdentityScope(
            teams: const ['LA', 'DEN'],
            child: Builder(
              builder: (context) {
                ink = QTeamIdentityScope.ink(context, 'DEN');
                return const Row(
                  children: [
                    QTeamAvatar(teamCode: 'DEN', child: Text('CS')),
                    QTeamIdentityLabel(
                      teamCode: 'DEN',
                      child: Text('Courtland Sutton'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        theme: theme,
      );
      expect(ink, custom.adapt(QuantlayTeams.byCode('DEN')!.secondary, ground));
      final avatar = find.byType(QTeamAvatar);
      final decoration =
          t
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: avatar,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, theme.extension<QuantlaySurfaces>()!.well);
      expect(decoration.border!.top.width, 3.5);
      expect(t.getSize(find.byType(QTeamIdentityBar)), const Size(4, 24));
      final layers = theme.extension<QuantlayVisualLayers>()!;
      expect(layers.identityPolicy, custom);
      expect(
        layers.identity(QuantlayTeams.byCode('LA')!.primary),
        custom.adapt(QuantlayTeams.byCode('LA')!.primary, layers.surface),
      );
      expect(find.byType(ColorFiltered), findsNothing);
    },
  );

  testWidgets(
    'an embedded dark surface adapts by its ground, not the page brightness',
    (t) async {
      final lightGround = QuantlayTheme.light
          .extension<QuantlaySurfaces>()!
          .sheet;
      final darkGround = QuantlayTheme.dark
          .extension<QuantlaySurfaces>()!
          .sheet;
      late Color ink;
      await host(
        t,
        Material(
          color: darkGround,
          child: Builder(
            builder: (context) {
              ink = QTeamIdentityScope.ink(context, 'LA');
              return const QTeamIdentityBar(teamCode: 'LA');
            },
          ),
        ),
      );
      final brand = QuantlayTeams.byCode('LA')!.primary;
      expect(ink, policy.adapt(brand, darkGround));
      expect(
        QIdentityColorSpace.fromColor(ink).lightness,
        greaterThan(
          QIdentityColorSpace.fromColor(policy.adapt(brand, lightGround))
              .lightness,
        ),
      );
      expect(
        QuantlayTeamColorTheme.contrast(ink, darkGround),
        greaterThanOrEqualTo(3.2),
      );
    },
  );

  testWidgets('filtering a mixed card back to one team restores its primary', (
    t,
  ) async {
    late Color ink;
    Widget card(List<String> teams) => QSurface(
      role: QSurfaceRole.sheet,
      child: QTeamIdentityScope(
        teams: teams,
        child: Builder(
          builder: (context) {
            ink = QTeamIdentityScope.ink(context, 'DEN');
            return const QTeamIdentityBar(teamCode: 'DEN');
          },
        ),
      ),
    );
    final ground = QuantlayTheme.light.extension<QuantlaySurfaces>()!.sheet;
    await host(t, card(['LA', 'DEN']));
    expect(ink, policy.adapt(QuantlayTeams.byCode('DEN')!.secondary, ground));
    await host(t, card(['DEN']));
    expect(ink, policy.adapt(QuantlayTeams.byCode('DEN')!.primary, ground));
  });

  for (final dark in [false, true]) {
    for (final width in [390.0, 1440.0]) {
      testWidgets(
        'portraits keep photos neutral and data separate $width dark=$dark',
        (t) async {
          final theme = dark ? QuantlayTheme.dark : QuantlayTheme.light;
          await host(
            t,
            QTeamIdentityScope(
              teams: const ['LA', 'DEN'],
              child: Row(
                children: [
                  for (final code in ['LA', 'DEN'])
                    SizedBox(
                      width: 112,
                      height: 128,
                      child: PlayerPortrait(
                        name: code,
                        teamCode: code,
                        chance: .45,
                      ),
                    ),
                ],
              ),
            ),
            theme: theme,
            width: width,
          );
          final grounds = t
              .widgetList<ColoredBox>(
                find.descendant(
                  of: find.byType(PlayerPortrait),
                  matching: find.byType(ColoredBox),
                ),
              )
              .map((b) => b.color)
              .toList();
          expect(grounds, [
            theme.extension<QuantlaySurfaces>()!.well,
            theme.extension<QuantlaySurfaces>()!.well,
          ]);
          final arcs = t
              .widgetList<CustomPaint>(find.byType(CustomPaint))
              .map((p) => p.foregroundPainter)
              .whereType<PortraitProbabilityArc>();
          expect(arcs.length, 2);
          for (final arc in arcs) {
            expect(arc.color, theme.extension<QuantlayChartTheme>()!.accent);
          }
          expect(find.byType(QTeamIdentityBar), findsNWidgets(2));
          expect(find.byType(ColorFiltered), findsNothing);
          expect(t.binding.transientCallbackCount, 0);
        },
      );
    }
  }

  testWidgets(
    'probability track keeps neutral data and only two small identity caps',
    (t) async {
      await host(
        t,
        SizedBox(
          width: 300,
          child: QWinChanceTrack(
            away: 54,
            home: 45,
            ties: 1,
            awayLabel: 'LA',
            homeLabel: 'DEN',
            awayColor: QuantlayTeams.byCode('LA')!.primary,
            homeColor: QuantlayTeams.byCode('DEN')!.primary,
          ),
        ),
      );
      final layers = QuantlayTheme.light.extension<QuantlayVisualLayers>()!;
      final ground = QuantlayTheme.light.scaffoldBackgroundColor;
      final pair = policy.resolve(['LA', 'DEN'], ground);
      for (final side in ['away', 'home']) {
        final cap = find.byKey(ValueKey('win-chance-$side-cap'));
        expect(t.getSize(cap).width, 4);
        expect(
          t.widget<ColoredBox>(cap).color,
          pair[side == 'away' ? 'LAR' : 'DEN']!.color,
        );
      }
      final boxes = t
          .widgetList<ColoredBox>(find.byType(ColoredBox))
          .map((b) => b.color);
      expect(
        boxes,
        contains(layers.contextData.withValues(alpha: layers.contextOpacity)),
      );
      expect(boxes, isNot(contains(QuantlayTeams.byCode('DEN')!.primary)));
      expect(find.text('LA 54.0% · Tie 1.0% · DEN 45.0%'), findsOneWidget);
    },
  );
  testWidgets(
    'the actual player panel inherits neutral portraits on phone and desktop',
    (t) async {
      final analyst = await loadedPlayers();
      addTearDown(analyst.dispose);
      addTearDown(analyst.explorer.dispose);
      for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
        for (final width in [390.0, 1440.0]) {
          await host(
            t,
            SingleChildScrollView(
              child: PlayersPanel(analyst: analyst, onSelect: (_) {}),
            ),
            theme: theme,
            width: width,
          );
          final portraits = find.byType(PlayerPortrait);
          expect(portraits, findsWidgets);
          expect(find.byType(QTeamIdentityScope), findsWidgets);
          for (final portrait in t.widgetList<PlayerPortrait>(portraits)) {
            expect(
              portrait.background,
              theme.extension<QuantlaySurfaces>()!.well,
            );
          }
          for (final arc
              in t
                  .widgetList<CustomPaint>(find.byType(CustomPaint))
                  .map((p) => p.foregroundPainter)
                  .whereType<PortraitProbabilityArc>()) {
            expect(arc.color, theme.extension<QuantlayChartTheme>()!.accent);
          }
          if (width < 800) {
            expect(find.byType(QTeamAvatar), findsNWidgets(6));
          } else {
            expect(find.byType(PlayerReadingCard), findsNWidgets(6));
          }
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        }
      }
    },
  );
}
