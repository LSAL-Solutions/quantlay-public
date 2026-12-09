import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';
import 'package:quantlay/features/workspace/workspace_chat_dock.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

void main() {
  testWidgets(
    'closing a working dock keeps the answer, draft and page in place',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1366, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final explorer = ExplorerController(repository: testExplorerRepository());
      await explorer.load('2026_01_NE_SEA');
      final pending = Completer<AnswerSelection>();
      final analyst = WorkspaceAnalyst(
        explorer,
        resolver: (_, _) => pending.future,
      );
      final dock = GlobalKey<WorkspaceChatDockState>();
      final outsideFocus = FocusNode();
      var active = true;
      late StateSetter update;
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.dark,
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Scaffold(
                appBar: AppBar(title: const Text('Page navigation')),
                body: Stack(
                  children: [
                    const Positioned(
                      top: 40,
                      left: 20,
                      child: Text(
                        'Reading position',
                        key: ValueKey('page-marker'),
                      ),
                    ),
                    Positioned(
                      top: 80,
                      left: 20,
                      child: TextButton(
                        focusNode: outsideFocus,
                        onPressed: () {},
                        child: const Text('Page action'),
                      ),
                    ),
                    Positioned.fill(
                      child: TickerMode(
                        enabled: active,
                        child: WorkspaceChatDock(
                          key: dock,
                          analyst: analyst,
                          onExplore: () {},
                          onBuilds: () {},
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      final marker = t.getRect(find.byKey(const ValueKey('page-marker')));
      expect(find.byKey(const ValueKey('workspace-composer')), findsNothing);
      expect(find.text('Ask about NE at SEA…'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('game-tool-chat')));
      await t.pumpAndSettle();
      expect(
        t.getSize(find.byKey(const ValueKey('game-chat-sheet'))).height,
        lessThan(450),
      );
      expect(t.getRect(find.byKey(const ValueKey('page-marker'))), marker);
      // Scrolling the page beneath leaves the open Desk open: only its ✕,
      // Escape or a tap outside closes it.
      final mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(const Offset(20, 130));
      await t.sendEventToBinding(mouse.scroll(const Offset(0, 240)));
      await t.pump();
      expect(
        find.byKey(const ValueKey('workspace-composer')),
        findsOneWidget,
        reason: 'A scroll outside must not collapse the open Desk',
      );
      outsideFocus.requestFocus();
      await t.pump();
      expect(
        find.byKey(const ValueKey('workspace-composer')),
        findsOneWidget,
        reason: 'Blur alone must not collapse the answer',
      );

      final task = analyst.submit('Show Seattle wins');
      await t.pump(const Duration(milliseconds: 400));
      expect(analyst.loading, isTrue);
      analyst.draft.text = 'My next question';
      await t.tapAt(const Offset(20, 130));
      // The panel morphs back into the floating composer.
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('workspace-composer')), findsNothing);
      expect(find.text('Working · Open chat'), findsOneWidget);
      expect(analyst.loading, isTrue);
      expect(analyst.stopped, isFalse);
      pending.complete(
        const AnswerSelection(AnswerKind.outcome, 'outcome:homeWin'),
      );
      await task;
      await t.pumpAndSettle();
      expect(analyst.history, hasLength(1));
      expect(find.byKey(const ValueKey('chat-trace')), findsNothing);
      expect(find.text('Working · Open chat'), findsNothing);
      await t.tap(find.byKey(const ValueKey('game-tool-chat')));
      await t.pumpAndSettle();
      final input = find.byKey(const ValueKey('workspace-composer'));
      expect(t.widget<TextField>(input).controller!.text, 'My next question');
      expect(
        t.getSize(find.byKey(const ValueKey('game-chat-sheet'))).height,
        lessThanOrEqualTo(450),
      );
      expect(t.getRect(find.byKey(const ValueKey('page-marker'))), marker);
      await t.tap(find.byTooltip('Expand chat'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.byKey(const ValueKey('game-chat-sheet'))).dy,
        greaterThanOrEqualTo(t.getBottomLeft(find.byType(AppBar)).dy),
      );
      update(() => active = false);
      await t.pumpAndSettle();
      expect(
        input,
        findsNothing,
        reason: 'Changing pages collapses the surface',
      );
      update(() => active = true);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('game-tool-chat')));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(input).controller!.text, 'My next question');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(input, findsNothing);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      outsideFocus.dispose();
      analyst.dispose();
      explorer.dispose();
    },
  );

  testWidgets(
    'small phone and large text retain scope, utilities and keyboard room',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 740);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final explorer = ExplorerController(repository: testExplorerRepository());
      await explorer.load('2026_01_NE_SEA');
      final analyst = WorkspaceAnalyst(explorer);
      final dock = GlobalKey<WorkspaceChatDockState>();
      await t.pumpWidget(
        MaterialApp(
          theme: QuantlayTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: WorkspaceChatDock(
              key: dock,
              analyst: analyst,
              onExplore: () {},
              onBuilds: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      // Compact navigation owns Ask; the shared dock must not duplicate it.
      expect(find.byKey(const ValueKey('game-tools-bar')), findsNothing);
      dock.currentState!.show();
      await t.pumpAndSettle();
      final sheet = t.getRect(find.byKey(const ValueKey('game-chat-sheet')));
      expect(sheet.left, 0);
      expect(sheet.width, 320);
      // The page's one question names the game; no chip repeats it.
      expect(
        find.text('What do you want to know about NE at SEA?'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('composer-context')), findsNothing);
      expect(find.byTooltip('Conversation tools'), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('workspace-composer')),
        'Draft',
      );
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await t.pumpAndSettle();
      expect(
        t.getBottomLeft(find.byTooltip('Send question')).dy,
        lessThanOrEqualTo(480),
      );
      expect(t.takeException(), isNull);
      t.view.resetViewInsets();
      await t.pumpWidget(const SizedBox());
      analyst.dispose();
      explorer.dispose();
    },
  );
}
