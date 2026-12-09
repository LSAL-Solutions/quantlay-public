import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/layout/game_fan_layout.dart';
import 'package:quantlay/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in [('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ('Archivo', 'assets/fonts/Archivo.ttf')]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });
  for (final size in [const Size(390, 844), const Size(360, 740), const Size(390, 664)]) {
    testWidgets('compact opening clears its dock and chrome at $size', (tester) async {
      tester.view.physicalSize = size; tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
      var opens = 0;
      await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.light, home: Scaffold(body: Column(children: [
        const SizedBox(height: QCompact.chrome),
        Expanded(child: Stack(children: [QCompactScrollViewport(child: Builder(builder: (context) => SingleChildScrollView(
          padding: EdgeInsets.only(bottom: QCompactScrollViewport.tail(context)), child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: QCompact.margin),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            QCompactPageHeader(title: 'The guild', eyebrow: 'Open questions · Public project briefs', onHelp: () {}),
            const SizedBox(height: QCompact.headerGap),
            QCompactHero(kicker: 'The work, in public', headline: 'The house has infrastructure. We should have ours.',
              body: 'Open questions and the evidence behind them. Anyone can read.', number: '8', meta: 'open questions · 8 briefs',
              action: 'Read the open questions', onPressed: () => opens++),
            const SizedBox(height: QCompact.gap),
            const SizedBox(key: ValueKey('next-section'), height: 1200),
          ]),
        )))), const Positioned(bottom: 0, left: 0, right: 0, child: SizedBox(height: QCompact.dock))])),
      ]))));
      final hero = tester.getRect(find.byKey(const ValueKey('compact-hero')));
      final action = tester.getRect(find.widgetWithText(FilledButton, 'Read the open questions'));
      final header = tester.getRect(find.byKey(const ValueKey('compact-page-header')));
      expect(header.top, QCompact.chrome); expect(header.height, 76);
      expect(hero.left, QCompact.margin); expect(hero.width, size.width-2*QCompact.margin); expect(hero.height, lessThanOrEqualTo(372));
      expect(action.height, QCompact.touch); expect(action.bottom, lessThan(size.height-QCompact.dock));
      expect(tester.getRect(find.byKey(const ValueKey('next-section'))).top, hero.bottom+12);
      expect(tester.getSize(find.byTooltip('How it works')), const Size.square(QCompact.touch));
      await tester.tap(find.widgetWithText(FilledButton, 'Read the open questions')); expect(opens,1);
      // The page runs under the floating dock to the screen's foot.
      final viewport = tester.getRect(find.byType(Scrollable));
      expect(viewport.bottom, size.height);
      // At the end, the last section comes to rest clear of the dock.
      await tester.drag(find.byType(Scrollable), const Offset(0,-4000)); await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(Scrollable)).bottom, size.height);
      expect(tester.getRect(find.byKey(const ValueKey('next-section'))).bottom, size.height-QCompact.miniBar-QCompact.dockInset);
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [767.0,768.0,1440.0]) {
    testWidgets('compact boundary and fan size at $width', (tester) async {
      tester.view.physicalSize=Size(width,900); tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
      late bool compact; late GameFanLayout fan;
      await tester.pumpWidget(MaterialApp(theme: QuantlayTheme.light,home: Builder(builder:(context){
        compact=QCompact.of(context);fan=GameFanLayout.of(context,width-36);return const SizedBox();
      })));
      expect(compact,width<768);
      if (compact) {expect(fan.plot.height,240);expect(fan.shape.height,200);expect(fan.selection.height,44);}
    });
  }
}
