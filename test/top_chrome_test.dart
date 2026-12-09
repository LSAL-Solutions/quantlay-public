import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/platform/quantlay_config.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/quantlay_header.dart';
import 'package:quantlay/widgets/scene_sky.dart';

/// The app's top chrome (owner 2026-10-16: black "looks good in dark", "flip it for light theme"): the header and the
/// status bar above it on the far end of the ground's ladder, apart from the page beneath.
void main() {
  test('the chrome is the palette\'s far end, warm: deeper than the dark ground, brighter than the light paper', () {
    final dark = QuantlayTheme.dark.extension<QuantlaySurfaces>()!;
    final light = QuantlayTheme.light.extension<QuantlaySurfaces>()!;
    double lum(Color c) => c.computeLuminance();
    // Not the void or the glare ("its to dark and the light is to white").
    expect(dark.chrome, isNot(const Color(0xff000000)));
    expect(light.chrome, isNot(const Color(0xffffffff)));
    expect(lum(dark.chrome), lessThan(lum(dark.ground)));
    expect(lum(light.chrome), greaterThan(lum(light.sheet)));
    // Still warm: red over blue, as the paper is.
    expect(light.chrome.r, greaterThan(light.chrome.b));
  });

  for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
    testWidgets('${theme.brightness.name}: the header and the status bar wear it, the page does not', (tester) async {
      tester.view.physicalSize = const Size(390, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final chrome = theme.extension<QuantlaySurfaces>()!.chrome;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 600), viewPadding: EdgeInsets.only(top: 47), padding: EdgeInsets.only(top: 47)),
            child: Scaffold(
              body: QStatusChrome(
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    children: [QuantlayHeader(expanded: false, selected: 0, onSelect: (_) {})],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final strip = find.descendant(
        of: find.byType(QStatusChrome),
        matching: find.byWidgetPredicate(
          (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == chrome,
        ),
      );
      expect(strip, findsOneWidget);
      expect(tester.getRect(strip), const Rect.fromLTWH(0, 0, 390, 47));
      // The status bar's ink reads on it.
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(
        region.value,
        theme.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      );
      final header = tester.widget<Material>(
        find.descendant(of: find.byType(QuantlayHeader), matching: find.byType(Material)).first,
      );
      expect(header.color, chrome);
      expect(theme.scaffoldBackgroundColor, isNot(chrome));
      // Its own ground sets it apart: no rule at its foot (owner 2026-10-16: "remove the border").
      expect(
        find.descendant(
          of: find.byType(QuantlayHeader),
          matching: find.byWidgetPredicate(
            (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).border != null,
          ),
        ),
        findsNothing,
      );
    });
  }

  testWidgets('the nav bar on the chrome, the week\'s strip under it on the well', (tester) async {
    final theme = QuantlayTheme.dark;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Column(
            children: [
              QCompactCollapsingChrome(
                hidden: ValueNotifier(0),
                extent: ValueNotifier(0),
                active: false,
                nav: const SizedBox(height: 56, key: ValueKey('nav')),
                strip: const SizedBox(height: 80, key: ValueKey('strip')),
              ),
            ],
          ),
        ),
      ),
    );
    final surfaces = theme.extension<QuantlaySurfaces>()!;
    ColoredBox behind(String key) => tester.widget<ColoredBox>(
      find.ancestor(of: find.byKey(ValueKey(key)), matching: find.byType(ColoredBox)).first,
    );
    final ground = tester.widget<DecoratedBox>(
      find.ancestor(of: find.byKey(const ValueKey('nav')), matching: find.byType(DecoratedBox)).first,
    );
    expect((ground.decoration as BoxDecoration).color, surfaces.chrome);
    expect((ground.decoration as BoxDecoration).gradient, isNull);
    expect(behind('strip').color, surfaces.well);
    // Three tones, no two alike: the chrome, the strip, the page.
    expect({surfaces.chrome, surfaces.well, surfaces.ground}, hasLength(3));
    expect(
      tester.getRect(find.byWidget(behind('strip'))),
      tester.getRect(find.byKey(const ValueKey('strip'))),
    );
  });

  testWidgets('no status bar, no strip', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: QStatusChrome(child: SizedBox())));
    expect(find.descendant(of: find.byType(QStatusChrome), matching: find.byType(DecoratedBox)), findsNothing);
  });

  testWidgets('over a game\'s sky the chrome wears it: its ground the sky, the tray clear, the nav bar in the '
      'appearance that reads on it, the status bar\'s ink too', (tester) async {
    final theme = QuantlayTheme.light;
    const dusk = [Color(0xff2b3a44), Color(0xff31414b), Color(0xff36464f), Color(0xff3a4a53), Color(0xff3e4e57)];
    final sky = ValueNotifier<SceneSky?>(null);
    addTearDown(sky.dispose);
    late BuildContext nav;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 600), viewPadding: EdgeInsets.only(top: 47), padding: EdgeInsets.only(top: 47)),
          child: Scaffold(
            body: QStatusChrome(
              sky: sky,
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    QCompactCollapsingChrome(
                      hidden: ValueNotifier(0),
                      extent: ValueNotifier(0),
                      active: true,
                      sky: sky,
                      nav: Builder(
                        builder: (context) {
                          nav = context;
                          return const SizedBox(height: 56, key: ValueKey('nav'));
                        },
                      ),
                      strip: const SizedBox(height: 80, key: ValueKey('strip')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    sky.value = const SceneSky(top: dusk, shown: 1);
    await tester.pumpAndSettle();
    final ground = tester.widget<DecoratedBox>(
      find.ancestor(of: find.byKey(const ValueKey('nav')), matching: find.byType(DecoratedBox)).first,
    );
    expect(((ground.decoration as BoxDecoration).gradient! as LinearGradient).colors, dusk);
    final tray = tester.widget<ColoredBox>(
      find.ancestor(of: find.byKey(const ValueKey('strip')), matching: find.byType(ColoredBox)).first,
    );
    expect(tray.color.a, 0);
    // Its ground runs a pixel under the page's top, so a scroll that leaves
    // the two on a fractional pixel never parts them on a line of the page.
    final strip = tester.getRect(find.byKey(const ValueKey('strip')));
    final seam = tester.getRect(find.byKey(const ValueKey('chrome-seam')));
    expect(seam.top, strip.bottom);
    expect(seam.height, 1);
    // A dusk sky: the nav bar takes the dark appearance, the status bar light ink.
    expect(Theme.of(nav).brightness, Brightness.dark);
    expect(QOnSky.of(nav), isTrue);
    expect(
      tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first).value,
      SystemUiOverlayStyle.light,
    );
    // Whole, the status bar wears the sky's top, not the miniature.
    expect(find.byKey(const ValueKey('mini')), findsNothing);
    // Closed into its band, the scene takes its sky back with it, and the
    // status bar keeps the scene in miniature.
    sky.value = const SceneSky(
      top: dusk,
      shown: 0,
      mini: SizedBox(key: ValueKey('mini')),
      drawn: 'dusk',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mini')), findsOneWidget);
    // The whole strip behind the status bar.
    expect(
      tester.getSize(find.byKey(const ValueKey('mini'))),
      Size(tester.getSize(find.byType(QStatusChrome)).width, 47),
    );
    expect(find.byKey(const ValueKey('chrome-seam')), findsNothing);
    final closed = tester.widget<DecoratedBox>(
      find.ancestor(of: find.byKey(const ValueKey('nav')), matching: find.byType(DecoratedBox)).first,
    );
    expect((closed.decoration as BoxDecoration).gradient, isNull);
    expect(Theme.of(nav).brightness, Brightness.light);
  });

  testWidgets('a page with no scene pins its band once its head has gone: the status bar and the title on one '
      'field, what is on it reading on it, its line through the row\'s middle', (tester) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final band = SceneBand(
      field: QuantlayColors.dark.primaryContainer,
      line: const SizedBox.expand(key: ValueKey('line')),
      says: 'next',
    );
    final sky = ValueNotifier<SceneSky?>(null);
    addTearDown(sky.dispose);
    late BuildContext title;
    Widget page(SceneBand? band) => MaterialApp(
      theme: QuantlayTheme.light,
      home: MediaQuery(
        data: const MediaQueryData(size: Size(390, 600), viewPadding: EdgeInsets.only(top: 47), padding: EdgeInsets.only(top: 47)),
        child: Scaffold(
          body: QStatusChrome(
            sky: sky,
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  QCompactCollapsedTitle(title: 'Week 7', visible: true, progress: 1, band: band, onHelp: () {}),
                  Builder(
                    builder: (context) {
                      title = context;
                      return const SizedBox();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(band));
    // The head still showing, the status bar is the page's.
    sky.value = SceneSky(top: const [Color(0xffe8e6e0), Color(0xffe8e6e0)], shown: 1, band: band, drawn: 'week');
    await tester.pumpAndSettle();
    Finder field(Finder within) => find.descendant(
      of: within,
      matching: find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient == band.gradient,
      ),
    );
    expect(field(find.byKey(const ValueKey('compact-collapsed-title'))), findsOneWidget);
    expect(
      tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first).value,
      SystemUiOverlayStyle.dark,
    );
    // Gone, the band's field runs behind the status bar, in light ink.
    sky.value = sky.value!.showing(0);
    await tester.pumpAndSettle();
    // Behind the status bar, and under the title, one field.
    expect(
      [for (final e in field(find.byType(QStatusChrome)).evaluate()) tester.getRect(find.byWidget(e.widget))],
      containsAll([const Rect.fromLTWH(0, 0, 390, 47), const Rect.fromLTWH(0, 47, 390, QCompactCollapsedTitle.height)]),
    );
    expect(
      tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first).value,
      SystemUiOverlayStyle.light,
    );
    // The title's bar: the field its ground, the dark appearance on it, the
    // state at its end beside the help, the line along it.
    final bar = find.byKey(const ValueKey('compact-collapsed-title'));
    expect(tester.widget<Material>(bar).type, MaterialType.transparency);
    expect(tester.getRect(bar), const Rect.fromLTWH(0, 47, 390, QCompactCollapsedTitle.height));
    expect(Theme.of(tester.element(find.text('Week 7'))).brightness, Brightness.dark);
    // Its line through the middle of the row, centred on the bar, clear of
    // the title and the help, the bar's height.
    final line = tester.getRect(find.byKey(const ValueKey('line')));
    final help = tester.getRect(find.byType(QCompactInfoButton));
    expect(line.center.dx, closeTo(195, .5));
    expect(line.left, greaterThan(tester.getRect(find.text('Week 7')).right));
    expect(line.right, lessThan(help.left));
    expect(line.height, QCompactCollapsedTitle.height);
    expect(Theme.of(title).brightness, Brightness.light, reason: 'the page beneath keeps its own');
    // No band, the bar keeps the page's surface.
    await tester.pumpWidget(page(null));
    expect(tester.widget<Material>(bar).color, QuantlayTheme.light.colorScheme.surface);
    expect(find.byKey(const ValueKey('line')), findsNothing);
  });


  testWidgets('the strip keeps where it was scrolled as the chrome sets it in glass over a sky and back '
      '(owner 2026-10-21: "when I scroll down it moves to beginning")', (tester) async {
    final sky = ValueNotifier<SceneSky?>(null);
    addTearDown(sky.dispose);
    final strip = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light.copyWith(platform: TargetPlatform.iOS),
        home: Scaffold(
          body: Column(
            children: [
              QCompactCollapsingChrome(
                hidden: ValueNotifier(0),
                extent: ValueNotifier(0),
                active: true,
                sky: sky,
                nav: const SizedBox(height: 56),
                strip: SizedBox(
                  key: strip,
                  height: 80,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [for (var i = 0; i < 20; i++) SizedBox(width: 120, child: Text('game $i'))],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    ScrollPosition position() => tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    position().jumpTo(600);
    await tester.pump();
    // Over a sky: the strip's tiles turn to glass in a layer of their own.
    sky.value = const SceneSky(top: [Color(0xff2b3a44), Color(0xff3e4e57)], shown: 1);
    await tester.pumpAndSettle();
    expect(find.byType(QSkyGlass), findsOneWidget);
    expect(position().pixels, 600, reason: 'the same strip, where it was');
    sky.value = null;
    await tester.pumpAndSettle();
    expect(find.byType(QSkyGlass), findsNothing);
    expect(position().pixels, 600);
  });


  testWidgets('held back in the phone app: no account in the header', (tester) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => QuantlayConfig.debugHeldBack = null);
    Future<void> header() => tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(body: QuantlayHeader(expanded: false, selected: 0, onSelect: (_) {})),
      ),
    );
    QuantlayConfig.debugHeldBack = false;
    await header();
    expect(find.byKey(const ValueKey('account-entry')), findsOneWidget);
    QuantlayConfig.debugHeldBack = true;
    await header();
    expect(find.byKey(const ValueKey('account-entry')), findsNothing);
  });
}
