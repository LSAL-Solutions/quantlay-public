import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/widgets/player_portrait.dart';

const players = [
  ('Blake Corum', 'LA', 'RB', '00-0039738'),
  ('Davante Adams', 'LA', 'WR', '00-0031381'),
  ('Courtland Sutton', 'DEN', 'WR', '00-0034348'),
];

void main() {
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('Newsreader', 'assets/fonts/Newsreader.ttf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });
  for (final dark in [false, true]) {
    for (final width in [390.0, 1440.0]) {
      testWidgets('real identity widgets $width dark=$dark', (t) async {
        final key = GlobalKey();
        // The phone page is the fixture's own column; M3's display type made it
        // taller than the old 1200.
        t.view.physicalSize = Size(width, width < 768 ? 1280 : 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            builder: (context, child) => QuantlayTypographyScope(child: child!),
            home: RepaintBoundary(
              key: key,
              child: const Scaffold(body: _Specimen()),
            ),
          ),
        );
        for (final p in players) {
          await t.runAsync(
            () => precacheImage(
              AssetImage('assets/homepage/players/${p.$4}.png'),
              key.currentContext!,
            ),
          );
        }
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byType(ColorFiltered), findsNothing);
        expect(t.binding.transientCallbackCount, 0);
        final out = Platform.environment['QUANTLAY_IDENTITY_SPECIMENS'];
        if (out != null) {
          final render =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await t.runAsync(() async {
            final image = await render.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              '$out/team-identity-${width.toInt()}-${dark ? 'dark' : 'light'}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      });
    }
  }
}

class _Specimen extends StatelessWidget {
  const _Specimen();
  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 768;
    final type = context.qlType;
    Widget section(String title, Widget child) => QSurface(
      role: QSurfaceRole.sheet,
      padding: context.qlSpacing.sheetPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Text(title, style: type.kicker),
          child,
        ],
      ),
    );
    final list = section(
      'SMALL IDENTITY MARKS',
      QTeamIdentityScope(
        teams: const ['LA', 'DEN'],
        child: Column(
          spacing: 16,
          children: [
            for (final p in players)
              Row(
                spacing: 12,
                children: [
                  QTeamAvatar(
                    teamCode: p.$2,
                    size: 40,
                    child: Image.asset(
                      'assets/homepage/players/${p.$4}.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(p.$1, style: type.label),
                        Text('${p.$2} · ${p.$3}', style: type.kicker),
                      ],
                    ),
                  ),
                  QTeamIdentityBar(teamCode: p.$2),
                ],
              ),
          ],
        ),
      ),
    );
    final portraits = section(
      'NEUTRAL PORTRAITS · ORIGINAL PHOTOS',
      QTeamIdentityScope(
        teams: const ['LA', 'DEN'],
        child: Wrap(
          spacing: 12,
          runSpacing: 16,
          children: [
            for (final p in players)
              SizedBox(
                width: mobile ? 130 : 148,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    SizedBox(
                      width: 112,
                      height: 128,
                      child: PlayerPortrait(
                        name: p.$1,
                        teamCode: p.$2,
                        image: 'assets/homepage/players/${p.$4}.png',
                        position: p.$3,
                        padding: EdgeInsets.zero,
                      ),
                    ),
                    Text(p.$1, style: type.label),
                    Text('${p.$2} · ${p.$3}', style: type.kicker),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    final comparisons = section(
      'THE PAIR ACTUALLY SHOWN',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Text('Denver on its own', style: type.label),
          const QTeamIdentityLabel(
            teamCode: 'DEN',
            child: Text('Published primary · navy'),
          ),
          Text('Los Angeles and Denver together', style: type.label),
          QTeamIdentityScope(
            teams: const ['LA', 'DEN'],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: const [
                QTeamIdentityLabel(
                  teamCode: 'LA',
                  child: Text('Los Angeles · blue'),
                ),
                QTeamIdentityLabel(
                  teamCode: 'DEN',
                  child: Text('Denver · published orange secondary'),
                ),
              ],
            ),
          ),
          Text(
            'The site owns every background and text color. The club owns only its small identity mark.',
            style: type.caption,
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          Text('TEAM IDENTITY · SHARED THEME', style: type.kicker),
          Text('Hold the hue. Keep the mark small.', style: type.displayMedium),
          Text(
            '${mobile ? 'Mobile' : 'Desktop'} · ${context.qlScheme.brightness.name} · existing site palette',
            style: type.caption,
          ),
          if (mobile) ...[
            list,
            portraits,
            comparisons,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 24,
              children: [
                Expanded(child: list),
                Expanded(flex: 2, child: portraits),
                Expanded(child: comparisons),
              ],
            ),
        ],
      ),
    );
  }
}
