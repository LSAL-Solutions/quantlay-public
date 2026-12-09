import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/adaptation.dart';
import 'package:quantlay/layout/visible_chart.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_page.dart';
import 'package:quantlay/features/explorer/explorer_carousel.dart';
import 'package:quantlay/features/workspace/workspace_panels.dart';
import 'package:quantlay/features/guild/guild_page.dart';
import 'package:quantlay/features/guild/guild_controller.dart';
import 'package:quantlay/features/what_if/what_if_page.dart';
import 'package:quantlay/features/what_if/what_if_controller.dart';
import 'package:quantlay/features/workspace/game_brief.dart';
import 'package:quantlay/features/account/account_flow.dart';
import 'package:quantlay/features/account/account_provider.dart';
import 'package:quantlay/features/account/account_controller.dart';
import 'package:quantlay/features/account/account_scope.dart';
import 'package:quantlay/widgets/quantlay_header.dart';
import 'package:quantlay/features/workspace/game_chat_sheet.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';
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
    'game layout matrix keeps query, path and checkpoints through reflow',
    (t) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      c.choose(ExplorerQuestion.homeBySeven);
      c.nextPath();
      c.checkpoint(2);
      c.pin();
      final selected = c.selectedOrdinal,
          snapshot = c.bundle!.snapshotKey,
          pinned = c.pinnedOrdinal;
      await mount(t, ExplorerPage(controller: c));
      for (final size in fixtures) {
        t.view.physicalSize = size;
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$size');
        expect(c.selectedOrdinal, selected);
        expect(c.pinnedOrdinal, pinned);
        expect(c.bundle!.snapshotKey, snapshot);
        expect(c.question, ExplorerQuestion.homeBySeven);
        if (size.width >= 600 && size.width <= 1133 && size.height >= 600) {
          Rect panelFor(Type type) => t.getRect(
            find
                .ancestor(
                  of: find.byType(type),
                  matching: find.byType(WorkspacePanel),
                )
                .first,
          );
          final chart = panelFor(ExplorerCarousel);
          final market = panelFor(WorkspaceMarket);
          // Tablet portrait and landscape keep one continuous reading track.
          expect(market.left, chart.left, reason: '$size');
          expect(market.width, chart.width, reason: '$size');
          expect(market.top - chart.bottom, closeTo(24, .01), reason: '$size');
        }
        if (size.width < 760) {
          final bar = find.byKey(const ValueKey('game-tools-bar'));
          final bounds = t.getRect(bar);
          expect(bounds.left, 0, reason: '$size');
          expect(bounds.width, size.width, reason: '$size');
          expect(bounds.bottom, size.height, reason: '$size');
          expect(find.byKey(const ValueKey('game-tool-chat')), findsOneWidget);
          await t.drag(
            find.byKey(const ValueKey('workspace-scroll')),
            const Offset(0, -400),
          );
          await t.pumpAndSettle();
          expect(
            t.getRect(bar),
            bounds,
            reason: 'Chat remains pinned at $size',
          );
          final scroll = t
              .widget<SingleChildScrollView>(
                find.byKey(const ValueKey('workspace-scroll')),
              )
              .controller!;
          scroll.jumpTo(0);
          await t.pumpAndSettle();
        }
        if (size.width < 760 || size.height < 540) {
          expect(find.byKey(const ValueKey('latest-strip')), findsNothing);
          expect(
            t.getSize(find.byType(QuantlayHeader)).height,
            lessThanOrEqualTo(size.height < 540 ? 57 : 73),
          );
        }
        if (size.height < 540) {
          expect(
            t.getSize(find.byType(QuantlayHeader)).height,
            lessThanOrEqualTo(57),
          );
        }
      }
      await t.pumpWidget(const SizedBox());
      c.dispose();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    },
  );
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'compact chat preserves draft, explicit dismissal and keyboard at $scale text',
      (t) async {
        final c = ExplorerController(repository: testExplorerRepository());
        await c.load(leadGameId);
        await mount(t, ExplorerPage(controller: c), scale: scale, dark: true);
        await tap(t, find.byKey(const ValueKey('game-tool-chat')));
        final input = find.byKey(const ValueKey('workspace-composer'));
        await t.enterText(input, 'Unsent follow-up');
        await t.pumpAndSettle();
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          t.getBottomLeft(find.byTooltip('Send question')).dy,
          lessThan(544),
        );
        expect(t.widget<TextField>(input).controller!.text, 'Unsent follow-up');
        t.view.resetViewInsets();
        t.view.physicalSize = const Size(844, 390);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(input, findsNothing);
        await tap(t, find.byKey(const ValueKey('game-tool-chat')));
        expect(t.widget<TextField>(input).controller!.text, 'Unsent follow-up');
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(input, findsNothing);
        await t.pumpWidget(const SizedBox());
        c.dispose();
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
      },
    );
  }
  testWidgets(
    'open market detail becomes full screen on resize and keeps the tab',
    (t) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      c.choose(ExplorerQuestion.homeBySeven);
      await mount(t, ExplorerPage(controller: c), size: const Size(1280, 800));
      await tap(t, find.text('View matches'));
      await tap(t, find.text('Charts'));
      final world = c.bundle!.snapshotKey;
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(
        t.getSize(find.byKey(const ValueKey('game-brief-sheet'))).width,
        568,
      );
      expect(
        t.getTopLeft(find.byKey(const ValueKey('game-brief-sheet'))).dy,
        0,
      );
      final brief = t.widget<GameBriefSheet>(find.byType(GameBriefSheet));
      expect(brief.controller.marketTab, 1);
      expect(c.bundle!.snapshotKey, world);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(GameBriefSheet), findsNothing);
      expect(c.hasFilter, isTrue);
      await t.pumpWidget(const SizedBox());
      c.dispose();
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
  testWidgets('Guild and What if fit compact, short, split and enlarged type', (
    t,
  ) async {
    final guild = GuildController(),
        whatIf = WhatIfController(repository: testExplorerRepository());
    for (final page in [
      GuildPage(controller: guild),
      WhatIfPage(controller: whatIf),
    ]) {
      for (final item in [
        (const Size(320, 568), 1.0),
        (const Size(844, 390), 1.0),
        (const Size(600, 800), 1.0),
        (const Size(390, 844), 2.0),
      ]) {
        await mount(t, page, size: item.$1, scale: item.$2);
        expect(t.takeException(), isNull, reason: '${page.runtimeType} $item');
      }
      await t.pumpWidget(const SizedBox());
    }
    guild.dispose();
    whatIf.dispose();
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  });
  testWidgets(
    'offscreen chart work is unmounted and resumes after page scroll',
    (t) async {
      final scroll = ScrollController();
      await mount(
        t,
        Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                const SizedBox(height: 1000),
                SizedBox(
                  height: 220,
                  child: PageView(
                    children: [
                      VisibleChart(builder: (_) => const Text('Mounted plot')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Mounted plot'), findsNothing);
      scroll.jumpTo(600);
      await t.pumpAndSettle();
      expect(find.text('Mounted plot'), findsOneWidget);
      scroll.jumpTo(0);
      await t.pumpAndSettle();
      expect(find.text('Mounted plot'), findsNothing);
      await t.pumpWidget(const SizedBox());
      scroll.dispose();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    },
  );
  testWidgets(
    'enlarged game text, safe edges and main actions remain reachable',
    (t) async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      c.choose(ExplorerQuestion.homeBySeven);
      for (final size in [const Size(320, 568), const Size(844, 390)]) {
        t.view.viewPadding = const FakeViewPadding(
          left: 24,
          right: 24,
          bottom: 20,
        );
        t.view.padding = const FakeViewPadding(left: 24, right: 24, bottom: 20);
        await mount(
          t,
          ExplorerPage(controller: c),
          size: size,
          scale: 2,
          dark: true,
        );
        for (final finder in [
          find.byKey(const ValueKey('compact-game-actions')),
          find.textContaining('Market filters'),
          find.byTooltip('Expand chart'),
          find.text('View matches'),
        ]) {
          expect(finder, findsWidgets, reason: "$size $finder");
          await t.ensureVisible(finder.first);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$size $finder');
        }
        final world = c.bundle!.snapshotKey;
        await tap(t, find.text('View matches'));
        final sheet = t.getRect(find.byKey(const ValueKey('game-brief-sheet')));
        expect(sheet.left, 0);
        expect(sheet.right, size.width);
        expect(
          t.getRect(find.byTooltip('Close brief')).right,
          lessThanOrEqualTo(size.width - 24),
        );
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(c.bundle!.snapshotKey, world);
      }
      await t.pumpWidget(const SizedBox());
      c.dispose();
      t.view.resetViewPadding();
      t.view.resetPadding();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    },
  );
  testWidgets(
    'compact navigation and game actions have labeled 48 pixel targets',
    (t) async {
      final semantics = t.ensureSemantics();
      await mount(
        t,
        Scaffold(
          body: Column(
            children: [
              QuantlayHeader(
                expanded: false,
                selected: 1,
                animate: false,
                onSelect: (_) {},
              ),
              CompactGameActions(
                onCompare: () {},
                onChat: () {},
                onSaved: () {},
              ),
            ],
          ),
        ),
        size: const Size(320, 568),
      );
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      semantics.dispose();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    },
  );
}
