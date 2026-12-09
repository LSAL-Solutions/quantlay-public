import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/layout/compact_layout.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/ask_composer_bar.dart';
import 'package:quantlay/widgets/conversation_composer.dart';
import 'package:quantlay/widgets/conversation_dock.dart';
import 'package:quantlay/widgets/morph_clip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The app's own faces, so a line is the height it is on a phone.
  setUpAll(() async {
    for (final font in [
      ('Archivo', 'assets/fonts/Archivo.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load();
    }
  });

  // The chat grows out of the Ask bar, which the shell sets aside while it is
  // open (owner 2026-10-15: "it feels like another window … not connected to
  // the original chat"): the bar's own face travels in the transform.
  testWidgets('the sheet grows from the bar: its face is where the bar stood', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1600);
    // A phone's home indicator: the bar stands above it, the sheet runs under.
    tester.view.padding = const FakeViewPadding(top: 100, bottom: 68);
    tester.view.viewPadding = const FakeViewPadding(top: 100, bottom: 68);
    addTearDown(tester.view.reset);
    final open = ValueNotifier(false);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: ValueListenableBuilder<bool>(
          valueListenable: open,
          builder: (context, isOpen, _) => Scaffold(
            body: Stack(
              children: [
                if (!isOpen)
                  // The shell's own bar, as it stands above the safe area.
                  Positioned(
                    key: const ValueKey('bar'),
                    left: QCompact.margin,
                    right: QCompact.margin,
                    bottom:
                        QCompact.dockInset + MediaQuery.paddingOf(context).bottom,
                    child: AskComposerBar(
                      hint: 'Ask Quantlay',
                      onAsk: () => open.value = true,
                      height: QCompact.askSize,
                      elevation: 6,
                    ),
                  ),
                Positioned.fill(
                  key: const ValueKey('dock'),
                  child: ConversationDock(
                    open: isOpen,
                    scope: 'SEA at DEN',
                    onOpen: () => open.value = true,
                    onClose: () => open.value = false,
                    inputFocus: focus,
                    builder: (context, full, resize) =>
                        const Center(child: Text('the chat')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Finder face() => find.byKey(
      const ValueKey('ask-morph-bar'),
      skipOffstage: false,
    );
    // Closed: the bar stands; the face is not built.
    final rest = tester.getRect(find.byKey(const ValueKey('ask-composer-bar')));
    expect(face(), findsNothing);

    open.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 24));
    // Under way: the bar's face is where the bar stood, not below it (the
    // sheet runs to the screen's foot, the bar stands above the inset).
    expect(face(), findsOneWidget);
    final moving = tester.getRect(face());
    expect(moving.left, closeTo(rest.left, 1));
    expect(moving.right, closeTo(rest.right, 1));
    expect(moving.top, closeTo(rest.top, 1));
    expect(moving.height, closeTo(rest.height, 1));

    // Open: the face has handed over and is gone.
    await tester.pumpAndSettle();
    expect(face(), findsNothing);
    expect(find.text('the chat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // And what it opens to carries on from there: the chat's composer is the
  // bar's pill, standing where the bar stood (owner 2026-10-15: "chats input
  // still differs").
  testWidgets('the chat\'s composer stands where the bar stood', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(780, 1600);
    tester.view.padding = const FakeViewPadding(top: 100, bottom: 68);
    tester.view.viewPadding = const FakeViewPadding(top: 100, bottom: 68);
    addTearDown(tester.view.reset);
    final draft = TextEditingController(), focus = FocusNode();
    addTearDown(draft.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                left: QCompact.margin,
                right: QCompact.margin,
                bottom: QCompact.dockInset + 34,
                child: AskComposerBar(
                  hint: 'Ask Quantlay',
                  onAsk: () {},
                  height: QCompact.askSize,
                  elevation: 6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final bar = tester.getRect(find.byKey(const ValueKey('ask-composer-bar')));
    // The chat's composer, placed as the chat panel places it: the page's
    // margins either side, 12 above the safe area.
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(QCompact.margin, 6, QCompact.margin, 12),
              child: SafeArea(
                top: false,
                child: ConversationComposer(
                  controller: draft,
                  focus: focus,
                  returnSends: true,
                  onAttach: () {},
                  onSubmit: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final pill = tester.getRect(
      find
          .ancestor(
            of: find.byKey(const ValueKey('composer-send')),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.shape is RoundedRectangleBorder,
            ),
          )
          .first,
    );
    expect(pill.left, closeTo(bar.left, 1));
    expect(pill.right, closeTo(bar.right, 1));
    expect(pill.height, closeTo(bar.height, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a launcher\'s face shows only while it hands over', (
    tester,
  ) async {
    final clock = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 200),
    );
    addTearDown(clock.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 300,
          height: 400,
          child: QMorphClip(
            progress: clock,
            from: (size) => Rect.fromLTWH(10, size.height - 70, size.width - 20, 56),
            fromRadius: BorderRadius.circular(28),
            toRadius: BorderRadius.zero,
            fromColor: const Color(0xfff5f1e8),
            launcher: const Text('face'),
            fade: clock,
            handover: .4,
            child: const ColoredBox(color: Color(0xfff5f1e8)),
          ),
        ),
      ),
    );
    // At rest, closed: no face.
    expect(find.text('face'), findsNothing);
    clock.forward();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('face'), findsOneWidget);
    // Past the handover it is gone, and stays gone.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('face'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('face'), findsNothing);
    // And it returns as the surface closes back into the launcher.
    clock.reverse();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('face'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('face'), findsNothing);
  });
}
