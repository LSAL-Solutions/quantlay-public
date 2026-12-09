import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/adaptation.dart';
import 'package:quantlay/features/account/account_flow.dart';
import 'package:quantlay/features/account/account_provider.dart';
import 'package:quantlay/features/account/account_controller.dart';
import 'package:quantlay/features/account/account_scope.dart';
import 'package:quantlay/theme.dart';

import 'support/game_lines_fixture.dart';

const fixtures = [
  Size(320, 568),
  Size(568, 320),
  Size(360, 800),
  Size(800, 360),
  Size(390, 844),
  Size(844, 390),
  Size(430, 932),
  Size(932, 430),
  Size(744, 1133),
  Size(1133, 744),
  Size(768, 1024),
  Size(1024, 768),
  Size(600, 800),
  Size(540, 900),
  Size(1280, 800),
  Size(1182, 1026),
];
Future<void> mount(
  WidgetTester t,
  Widget page, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  await t.pumpWidget(
    MaterialApp(
      theme: dark ? QuantlayTheme.dark : QuantlayTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: page,
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pumpAndSettle();
  await t.tap(f.first);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The quick questions ask at the game's own lines (support/game_lines_fixture.dart).
  setUpAll(rememberPulledLines);
  setUpAll(() async {
    await (FontLoader(
      'Archivo',
    )..addFont(rootBundle.load('assets/fonts/Archivo.ttf'))).load();
  });
  tearDown(() {
    final t = TestWidgetsFlutterBinding.instance;
    t.platformDispatcher.clearAccessibilityFeaturesTestValue();
  });
  testWidgets(
    'window facts distinguish a short workspace from keyboard editing',
    (t) async {
      QuantlayPresentation? p;
      await mount(
        t,
        Builder(
          builder: (context) {
            p = QuantlayPresentation.of(context);
            return const SizedBox();
          },
        ),
        size: const Size(844, 390),
      );
      expect(p!.profile, QuantlayProfile.wideShort);
      expect(p!.showHeaderFeed, isFalse);
      expect(p!.focusedDetail, isTrue);
      t.view.physicalSize = const Size(844, 900);
      t.view.viewInsets = const FakeViewPadding(bottom: 500);
      await t.pumpAndSettle();
      expect(p!.profile, QuantlayProfile.roomy);
      expect(p!.editing, isTrue);
      expect(p!.compressedHeader, isTrue);
      expect(p!.shortWindow, isFalse);
      t.view.resetViewInsets();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    },
  );


  testWidgets(
    'account text and controls survive landscape, 200 percent text and keyboard',
    (t) async {
      final a = AccountController(provider: PreviewAccountProvider());
      await a.start();
      await mount(
        t,
        QuantlayAccountScope(
          controller: a,
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showAccountEntry(context),
                child: const Text('Open account'),
              ),
            ),
          ),
        ),
        scale: 2,
        size: const Size(320, 568),
      );
      await tap(t, find.text('Open account'));
      final input = find.byType(TextField).first;
      await t.enterText(input, 'reader@example.org');
      t.view.viewInsets = const FakeViewPadding(bottom: 240);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      t.view.physicalSize = const Size(568, 320);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(t.widget<TextField>(input).controller!.text, 'reader@example.org');
      await tap(t, find.byKey(const ValueKey('account-close')));
      expect(find.byType(AccountForm), findsNothing);
      await t.pumpWidget(const SizedBox());
      a.dispose();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    },
  );

}
