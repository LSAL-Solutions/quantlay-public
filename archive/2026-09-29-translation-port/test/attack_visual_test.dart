import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/workspace/aligned_workspace_row.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/attack_matchup_panel.dart';
import 'package:quantlay/features/workspace/workspace_panels.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final f in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(f.$1)..addFont(rootBundle.load(f.$2))).load();
    }
  });
  for (final dark in [true, false]) {
    for (final phone in [false, true]) {
      testWidgets(
        'attack study ${dark ? 'dark' : 'light'} ${phone ? 'phone' : 'desktop'}',
        (tester) async {
          tester.view.physicalSize = Size(
            phone ? 390 : 1520,
            phone ? 1500 : 1080,
          );
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final c = ExplorerController(repository: testExplorerRepository());
          await c.load(leadGameId);
          final analyst = WorkspaceAnalyst(c);
          await analyst.submit('Explain this matchup');
          const key = ValueKey('attack-golden');
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
                home: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Builder(
                      builder: (context) {
                        final attack = AttackMatchupPanel(
                          facts: analyst.facts,
                          onExplore: (_) {},
                        );
                        final players = PlayersPanel(
                          analyst: analyst,
                          onSelect: (_) {},
                        );
                        return phone
                            ? attack
                            : AlignedWorkspaceRow(
                                spans: const [3, 2],
                                children: [attack, players],
                              );
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.runAsync(() async {
            for (final element in find.byType(Image).evaluate()) {
              await precacheImage((element.widget as Image).image, element);
            }
          });
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(key),
            matchesGoldenFile(
              'goldens/attack_${dark ? 'dark' : 'light'}_${phone ? 'phone' : 'desktop'}.png',
            ),
          );
          await tester.pumpWidget(const SizedBox());
          analyst.dispose();
          c.dispose();
        },
      );
    }
  }
}
