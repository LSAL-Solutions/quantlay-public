import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
    await (FontLoader(
      'Newsreader',
    )..addFont(rootBundle.load('assets/fonts/Newsreader.ttf'))).load();
  });
  for (final width in [390.0, 1440.0]) {
    for (final dark in [false, true]) {
      testWidgets('shared mechanics specimen $width dark=$dark', (t) async {
        t.view.physicalSize = Size(width, width < 768 ? 2160 : 1260);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final boundary = GlobalKey();
        await t.pumpWidget(
          MaterialApp(
            theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
            scrollBehavior: const QuantlayScrollBehavior(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: QuantlayTypographyScope(
                child: QActionExperienceScope(child: child!),
              ),
            ),
            home: RepaintBoundary(
              key: boundary,
              child: const Scaffold(body: _Specimen()),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(t.binding.transientCallbackCount, 0);
        final out = Platform.environment['QUANTLAY_MECHANICS_SPECIMENS'];
        if (out != null) {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          await t.runAsync(() async {
            final image = await render.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              '$out/mechanics-${width.toInt()}-${dark ? 'dark' : 'light'}.png',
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
    final type = context.qlType, layers = QuantlayVisualLayers.of(context);
    Widget card(String label, Widget child) => Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: QuantlaySurfaces.of(context).band,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Text(label.toUpperCase(), style: type.kicker),
          child,
        ],
      ),
    );
    Widget rail(QCarouselLayout layout) => SizedBox(
      height: 92,
      child: QCarousel(
        layout: layout,
        itemCount: 8,
        itemExtent: mobile ? 230 : 200,
        itemExtents: const [240, 120, 200, 150, 240, 120, 200, 150],
        itemBuilder: (_, i) => QCarouselSurface(
          label: 'Saved game ${i + 1}',
          onTap: () {},
          live: i == 2,
          builder: (_, ink) => Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i == 0 ? 'Open game' : 'Saved game ${i + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.label.copyWith(color: ink),
                ),
                Text(
                  i == 0 ? '2,500 of 8,192' : 'Open to explore',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.caption.copyWith(color: ink),
                ),
              ],
            ),
          ),
          previewBuilder: (_, ink) =>
              Text('${i + 1}', style: type.data.copyWith(color: ink)),
        ),
      ),
    );
    Widget pair(Widget a, Widget b) => mobile
        ? Column(spacing: 16, children: [a, b])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(child: a),
              Expanded(child: b),
            ],
          );
    return Padding(
      padding: EdgeInsets.all(mobile ? 16 : 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text('SHARED MECHANICS · SITE COLORS', style: type.kicker),
          Text(
            'One theme. Every matching component.',
            style: type.displayMedium,
          ),
          Text(
            'Real widgets · ${mobile ? 'mobile' : 'desktop'} · ${context.qlScheme.brightness.name} · reduced motion',
            style: type.caption,
          ),
          card(
            'Neutral answer · selected population · identity caps',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  '2,500',
                  style: type.dataLarge.copyWith(color: layers.answer),
                ),
                Text(
                  'of 8,192 saved games — specimen data',
                  style: type.caption,
                ),
                QWinChanceTrack(
                  away: 54,
                  home: 45,
                  ties: 1,
                  awayLabel: 'DEN',
                  homeLabel: 'KC',
                  awayColor: QuantlayTeams.table.values.first.primary,
                  homeColor: QuantlayTeams.table.values.last.primary,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    QSiteAction(verb: QVerb.ask, onPressed: () {}),
                    QSiteAction(
                      verb: QVerb.builds,
                      destination: true,
                      onPressed: () {},
                    ),
                    QSiteAction(
                      verb: QVerb.saved,
                      destination: true,
                      onPressed: () {},
                    ),
                    QSiteAction(verb: QVerb.search, onPressed: () {}),
                  ],
                ),
              ],
            ),
          ),
          pair(
            card('Hero', rail(QCarouselLayout.hero)),
            card('Centre hero', rail(QCarouselLayout.centerHero)),
          ),
          pair(
            card('Uncontained', rail(QCarouselLayout.uncontained)),
            card('Multi-aspect', rail(QCarouselLayout.multiAspect)),
          ),
          pair(
            card(
              'Vertical · three rows and a peek',
              SizedBox(
                height: 180,
                child: Row(
                  spacing: 16,
                  children: [
                    SizedBox(
                      width: mobile ? 135 : 200,
                      child: QCarousel(
                        axis: Axis.vertical,
                        itemCount: 8,
                        itemBuilder: (_, i) => QCarouselSurface(
                          label: 'Market ${i + 1}',
                          onTap: () {},
                          builder: (_, ink) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Market ${i + 1}',
                                style: type.label.copyWith(color: ink),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: QPlotFrame(
                        shape: QPlotShape.arch,
                        height: 180,
                        child: CustomPaint(painter: _Bars(layers)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            card(
              'Shapes carry identity; the plot stays rectangular',
              Column(
                spacing: 12,
                children: [
                  QPlotFrame(
                    shape: QPlotShape.fan,
                    height: 116,
                    child: CustomPaint(painter: _Fan(layers)),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final v in [
                        ('Kelce', 'TK', 'TE'),
                        ('Rice', 'RR', 'WR'),
                        ('Sutton', 'CS', 'WR'),
                      ])
                        Column(
                          spacing: 4,
                          children: [
                            QIdentityMark(
                              label: v.$1,
                              initials: v.$2,
                              role: v.$3,
                            ),
                            Text(v.$1, style: type.caption),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          card(
            'Measured scroll · beginning, middle, end',
            mobile
                ? Column(
                    spacing: 12,
                    children: [
                      for (final fraction in [0.0, .5, 1.0])
                        _ScrollSample(fraction: fraction),
                    ],
                  )
                : Row(
                    spacing: 16,
                    children: [
                      for (final fraction in [0.0, .5, 1.0])
                        Expanded(child: _ScrollSample(fraction: fraction)),
                    ],
                  ),
          ),
          Text(
            'No palette copied from the boards. No hover scaling or shadows. Counts, labels and keyboard input stay available.',
            style: type.caption,
          ),
        ],
      ),
    );
  }
}

class _ScrollSample extends StatefulWidget {
  const _ScrollSample({required this.fraction});
  final double fraction;
  @override
  State<_ScrollSample> createState() => _ScrollSampleState();
}

class _ScrollSampleState extends State<_ScrollSample> {
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) {
        scroll.jumpTo(scroll.position.maxScrollExtent * widget.fraction);
      }
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 100,
    child: QScrollPolicy(
      kind: QScrollKind.panel,
      child: SingleChildScrollView(
        controller: scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 10; i++)
              SizedBox(
                height: 32,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Section ${i + 1} · measured content',
                    style: context.qlType.body,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Bars extends CustomPainter {
  _Bars(this.layers);
  final QuantlayVisualLayers layers;
  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / 24;
    for (var i = 0; i < 24; i++) {
      final h = math.exp(-math.pow((i - 12) / 5, 2)) * size.height * .9;
      canvas.drawRect(
        Rect.fromLTWH(i * step, size.height - h, math.max(1, step - 2), h),
        Paint()
          ..color = i > 12
              ? layers.litData
              : layers.contextData.withValues(alpha: .35),
      );
    }
  }

  @override
  bool shouldRepaint(_Bars old) => old.layers != layers;
}

class _Fan extends CustomPainter {
  _Fan(this.layers);
  final QuantlayVisualLayers layers;
  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 14; i++) {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, i * size.height / 13),
        Paint()
          ..color = i < 7
              ? layers.litData
              : layers.contextData.withValues(alpha: .35)
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(
      Offset(0, size.height / 2),
      2.5,
      Paint()..color = layers.answer,
    );
  }

  @override
  bool shouldRepaint(_Fan old) => old.layers != layers;
}
