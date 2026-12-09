import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/widgets/conversation_composer.dart';
import 'package:quantlay/widgets/conversation_dock.dart';
import 'package:quantlay/widgets/lean_room.dart';

void main() {
  for (final dark in [false, true]) {
    test('chat matches the deployed neutral surface roles dark=$dark', () {
      final theme = dark ? QuantlayTheme.dark : QuantlayTheme.light;
      final chat = theme.extension<QuantlayChatTheme>()!;
      // The deployed neutral fills: M3's reordered ladder moved the roles, and
      // the product's quiet fill (QuantlayColors.quietOf) keeps each colour.
      final quiet = QuantlayColors.quietOf(theme.colorScheme);
      expect(chat.bar, quiet);
      expect(chat.barSelected, quiet);
      expect(chat.surface, theme.colorScheme.surface);
      expect(chat.userSurface, quiet);
      expect(chat.scrim, theme.colorScheme.scrim.withValues(alpha: .10));
      for (final fill in [chat.bar, chat.barSelected]) {
        expect(
          QuantlayVisualLayers.contrast(chat.onBar, fill),
          greaterThanOrEqualTo(4.5),
        );
      }
      for (final fill in [chat.bar, chat.surface, chat.userSurface]) {
        expect(
          QuantlayVisualLayers.contrast(theme.colorScheme.onSurface, fill),
          greaterThanOrEqualTo(4.5),
        );
      }
      for (final ink in [chat.onPill, chat.pillAction]) {
        expect(
          QuantlayVisualLayers.contrast(ink, chat.pill),
          greaterThanOrEqualTo(4.5),
        );
      }
      // The Ask pill is M3's clay (secondary) container FAB with its ink.
      expect(chat.askContainer, theme.colorScheme.secondaryContainer);
      expect(chat.onAskContainer, theme.colorScheme.onSecondaryContainer);
      expect(
        QuantlayVisualLayers.contrast(chat.onAskContainer, chat.askContainer),
        greaterThanOrEqualTo(4.5),
      );
      final surfaces = theme.extension<QuantlaySurfaces>()!;
      for (final background in [
        surfaces.ground,
        surfaces.band,
        surfaces.sheet,
        surfaces.well,
      ]) {
        expect(
          chat.pill.computeLuminance(),
          lessThan(background.computeLuminance()),
        );
      }
      expect(chat.copyWith(pill: chat.surface).pill, chat.surface);
      expect(
        chat.lerp(chat.copyWith(pill: chat.surface), 1).pill,
        chat.surface,
      );
      expect(chat.copyWith(bar: chat.surface).bar, chat.surface);
      expect(chat.lerp(chat.copyWith(bar: chat.surface), 1).bar, chat.surface);
    });

    for (final width in [390.0, 1440.0]) {
      testWidgets(
        'chat appearance and controls stay shared $width dark=$dark',
        (t) async {
          t.view.physicalSize = Size(width, 844);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          final input = TextEditingController();
          final focus = FocusNode();
          var open = width < 820;
          var builds = 0, saved = 0;
          final theme = dark ? QuantlayTheme.dark : QuantlayTheme.light;
          final chat = theme.extension<QuantlayChatTheme>()!;
          await t.pumpWidget(
            MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: StatefulBuilder(
                builder: (context, update) => Scaffold(
                  body: ConversationDock(
                    open: open,
                    scope: 'DEN at KC',
                    onOpen: () => update(() => open = true),
                    onClose: () => update(() => open = false),
                    onBuilds: () => builds++,
                    onSaved: () => saved++,
                    inputFocus: focus,
                    builder: (context, _, _) => Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: ConversationComposer(
                          controller: input,
                          focus: focus,
                          onSubmit: (_) {},
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          if (width > 820) {
            // At rest: a floating composer in the open panel's own
            // material, never an Ask bar (owner 2026-10-05).
            final bar = t.widget<Material>(
              find.byKey(const ValueKey('game-tools-bar')),
            );
            expect(bar.color, chat.sheet);
            expect(bar.elevation, greaterThan(0));
            // The composer bar, a full-corner pill (owner 2026-10-15: "add this in the site theme").
            // Set apart by its shadow and tone, with no edge at rest (owner
            // 2026-10-17, the polish pass).
            final shape = bar.shape! as StadiumBorder;
            expect(shape.side, BorderSide.none);
            expect(find.text('Ask about DEN at KC…'), findsOneWidget);
            expect(find.text('Ask'), findsNothing);
            expect(find.text('Builds'), findsNothing);
            expect(find.text('Saved'), findsNothing);
            await t.tap(find.byKey(const ValueKey('game-tool-chat')));
            await t.pumpAndSettle();
            await t.tap(find.byTooltip('Builds'));
            await t.tap(find.byTooltip('Saved answers and history'));
            expect(builds, 1);
            expect(saved, 1);
          } else {
            expect(find.byKey(const ValueKey('game-tools-bar')), findsNothing);
            expect(find.byTooltip('Conversation tools'), findsOneWidget);
            await t.tap(find.byTooltip('Conversation tools'));
            await t.pumpAndSettle();
            await t.tap(find.text('Builds'));
            await t.pumpAndSettle();
            expect(builds, 1);
          }
          final sheet = t.widget<Material>(
            find.byKey(const ValueKey('game-chat-sheet')),
          );
          // A sheet rises: the raised sheet on light, the pill on dark.
          expect(sheet.color, chat.sheet);
          expect(
            t
                .widget<ColoredBox>(find.byKey(const ValueKey('chat-scrim')))
                .color,
            chat.scrim,
          );
          await t.enterText(
            find.byKey(const ValueKey('workspace-composer')),
            'Keep my draft',
          );
          focus.requestFocus();
          await t.pumpAndSettle();
          expect(find.byType(LeanRoom), findsNothing);
          final field = t.widget<AnimatedContainer>(
            find.descendant(
              of: find.byType(ConversationComposer),
              matching: find.byType(AnimatedContainer),
            ),
          );
          final fill = field.decoration! as BoxDecoration;
          // M3's chat field: a pill one tonal step above the sheet it sits
          // on, its focus a 2 ring; the round send is its own button.
          expect(
            fill.color,
            Color.alphaBlend(chat.onPill.withValues(alpha: .08), chat.sheet),
          );
          expect(fill.borderRadius, BorderRadius.circular(chat.radius));
          expect((fill.border! as Border).top.color, chat.focus);
          expect((fill.border! as Border).top.width, 2);
          t.view.viewInsets = const FakeViewPadding(bottom: 260);
          await t.pumpAndSettle();
          expect(
            t.getBottomLeft(find.byTooltip('Send question')).dy,
            lessThanOrEqualTo(584),
          );
          expect(input.text, 'Keep my draft');
          expect(t.takeException(), isNull);
          t.view.resetViewInsets();
          await t.pumpWidget(const SizedBox());
          input.dispose();
          focus.dispose();
        },
      );
    }
  }
}
