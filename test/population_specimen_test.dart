import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/common.dart';

/// An inspectable specimen of the real shared widgets, not a parallel mockup.
void main() {
  setUpAll(() async {
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
    await (FontLoader(
      'Newsreader',
    )..addFont(rootBundle.load('assets/fonts/Newsreader.ttf'))).load();
  });
  for (final width in [390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets('real population specimen $width / dark=$dark', (t) async {
        t.view.physicalSize = Size(width, width < 600 ? 1260 : 740);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final key = GlobalKey();
        await t.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            builder: (context, child) => QuantlayTypographyScope(child: child!),
            home: RepaintBoundary(
              key: key,
              child: Scaffold(
                body: Builder(
                  builder: (context) {
                    final type = context.qlType, scheme = context.qlScheme;
                    Widget card(Widget content) => Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: content,
                    );
                    final samples = <Widget>[
                      for (final entry in [
                        ('Rare', 487),
                        ('Uncommon', 2398),
                        ('Common', 4441),
                        ('Dominant', 6636),
                      ])
                        SizedBox(
                          width: width < 600 ? width - 32 : (width - 80) / 4,
                          child: card(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              spacing: 12,
                              children: [
                                Text(
                                  entry.$1.toUpperCase(),
                                  style: type.kicker,
                                ),
                                QPopulationText(
                                  label: 'Denver wins',
                                  count: entry.$2,
                                  total: 8192,
                                  role: QPopulationRole.statement,
                                ),
                                Text(
                                  '${grouped(entry.$2)} of 8,192',
                                  style: type.dataMedium,
                                ),
                                LinearProgressIndicator(
                                  value: entry.$2 / 8192,
                                  color: scheme.onSurface,
                                  backgroundColor: scheme.outlineVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ];
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 16,
                        children: [
                          Text(
                            'Shared population type',
                            style: type.displayLarge,
                          ),
                          Text(
                            'Headers stay fixed. Only the count changes the label.',
                            style: type.body,
                          ),
                          Wrap(spacing: 16, runSpacing: 12, children: samples),
                          card(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 8,
                              children: [
                                Text('COMMON CONTROLS', style: type.kicker),
                                for (final entry in [
                                  ('All games', 8192),
                                  ('Denver wins', 4441),
                                  ('Total over 42.5', 3370),
                                ])
                                  QAction(
                                    role: QActionRole.ask,
                                    label: entry.$1,
                                    count: entry.$2,
                                    total: 8192,
                                    onPressed: () {},
                                    selected: entry.$2 == 3370,
                                  ),
                              ],
                            ),
                          ),
                          card(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 8,
                              children: [
                                Text('MEASURED WORK', style: type.kicker),
                                const QPopulationProgress(
                                  completed: 1475,
                                  total: 8192,
                                ),
                                const QPopulationProgress(
                                  completed: 8192,
                                  total: 8192,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final out = Platform.environment['QUANTLAY_POPULATION_SPECIMENS'];
        if (out != null) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await t.runAsync(() async {
            final picture = await boundary.toImage(pixelRatio: 1);
            final bytes = await picture.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              '$out/population-${width.toInt()}-${dark ? 'dark' : 'light'}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            picture.dispose();
          });
        }
      });
    }
  }
}

String grouped(int n) => n.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
  (m) => '${m[1]},',
);
