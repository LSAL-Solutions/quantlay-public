import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/design_system.dart';
import 'package:quantlay/features/chat/elements/voice_button.dart';
import 'package:quantlay/features/chat/voice_capture.dart';
import 'package:quantlay/features/chat/voice_input.dart';
import 'package:quantlay/widgets/conversation_composer.dart';

Widget _app(Widget child) => MaterialApp(
  theme: QuantlayTheme.light,
  home: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child)),
);

void main() {
  group('phone composer: return sends', () {
    late TextEditingController draft;
    late FocusNode focus;
    late List<String> sent;
    setUp(() {
      draft = TextEditingController();
      focus = FocusNode();
      sent = [];
    });
    tearDown(() {
      draft.dispose();
      focus.dispose();
    });

    Future<void> pump(WidgetTester tester, {bool loading = false}) => tester.pumpWidget(_app(ConversationComposer(
      controller: draft,
      focus: focus,
      loading: loading,
      returnSends: true,
      onSubmit: sent.add,
    )));

    testWidgets('the keyboard offers Send and return sends once', (tester) async {
      await pump(tester);
      final field = tester.widget<TextField>(find.byKey(const ValueKey('workspace-composer')));
      expect(field.textInputAction, TextInputAction.send);
      await tester.enterText(find.byKey(const ValueKey('workspace-composer')), 'Who wins?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(sent, ['Who wins?']);
    });

    testWidgets('an empty field or a running answer sends nothing', (tester) async {
      await pump(tester);
      await tester.showKeyboard(find.byKey(const ValueKey('workspace-composer')));
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(sent, isEmpty);
      await pump(tester, loading: true);
      await tester.enterText(find.byKey(const ValueKey('workspace-composer')), 'Who wins?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(sent, isEmpty);
    });
  });

  testWidgets('phone form: the Ask bar\'s pill, add, field and send in it; the mic shows only while empty', (tester) async {
    final draft = TextEditingController(), focus = FocusNode();
    addTearDown(draft.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app(ConversationComposer(
      controller: draft,
      focus: focus,
      returnSends: true,
      voice: VoiceButton(onText: (_) {}, start: () async => null),
      onAttach: () {},
      onSubmit: (_) {},
    )));
    expect(find.byKey(const ValueKey('composer-mic')), findsOneWidget);
    final add = tester.getRect(find.byKey(const ValueKey('composer-attach')));
    final field = tester.getRect(find.byKey(const ValueKey('workspace-composer')));
    final send = tester.getRect(find.byKey(const ValueKey('composer-send')));
    expect(add.right, lessThanOrEqualTo(field.left));
    expect(send.left, greaterThanOrEqualTo(field.right));
    // One pill, as the Ask bar the reader tapped (owner 2026-10-15: "chats
    // input still differs"): 56 tall, fully rounded, holding all three.
    final pill = find.ancestor(
      of: find.byKey(const ValueKey('composer-send')),
      matching: find.byWidgetPredicate(
        (w) => w is Material && w.shape is RoundedRectangleBorder,
      ),
    );
    final box = tester.getRect(pill.first);
    expect(box.height, 56);
    expect(box.contains(add.center), isTrue);
    expect(box.contains(field.center), isTrue);
    expect(box.contains(send.center), isTrue);
    expect(
      (tester.widget<Material>(pill.first).shape! as RoundedRectangleBorder)
          .borderRadius,
      BorderRadius.circular(28),
    );
    // Marks on M3's 48 targets.
    expect(add.width, 48);
    expect(send.width, 48);
    // the plus and the arrow sit at their circles' centres
    for (final key in ['composer-attach', 'composer-send']) {
      final button = tester.getCenter(find.byKey(ValueKey(key)));
      final icon = tester.getCenter(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Icon)));
      expect((button - icon).distance, lessThan(0.5), reason: key);
    }
    // Empty, it is the Ask bar exactly: the clay voice action at its end.
    expect(find.descendant(of: pill.first, matching: find.byIcon(Icons.graphic_eq)), findsOneWidget);
    expect(find.text('Ask Quantlay'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('workspace-composer')), 'Who wins?');
    await tester.pump();
    expect(find.byKey(const ValueKey('composer-mic')), findsNothing);
    // With text the action sends.
    expect(find.byIcon(Icons.graphic_eq), findsNothing);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.byTooltip('Send question'), findsOneWidget);
  });

  testWidgets('elsewhere return still starts a new line', (tester) async {
    final draft = TextEditingController(), focus = FocusNode();
    addTearDown(draft.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app(ConversationComposer(controller: draft, focus: focus, onSubmit: (_) {})));
    final field = tester.widget<TextField>(find.byKey(const ValueKey('workspace-composer')));
    expect(field.textInputAction, TextInputAction.newline);
  });

  testWidgets('where this build cannot hear, the bar\'s mic opens the keyboard and its dictation', (tester) async {
    final draft = TextEditingController(), focus = FocusNode();
    addTearDown(draft.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(_app(ConversationComposer(controller: draft, focus: focus, returnSends: true, onSubmit: (_) {})));
    // No voice capture of its own, but the bar's mic, as the bar has it.
    expect(find.byKey(const ValueKey('composer-mic')), findsNothing);
    expect(find.byKey(const ValueKey('ask-composer-mic')), findsOneWidget);
    expect(focus.hasFocus, isFalse);
    await tester.tap(find.byKey(const ValueKey('ask-composer-mic')));
    await tester.pump();
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('the mic: tap to speak, tap to stop, the words go into the field', (tester) async {
    final heard = <String>[];
    final recording = _FakeRecording();
    VoiceClip? sent;
    await tester.pumpWidget(_app(VoiceButton(
      onText: heard.add,
      start: () async => recording,
      transcribe: (clip) async {
        sent = clip;
        return 'who wins tonight';
      },
    )));
    await tester.tap(find.byKey(const ValueKey('composer-mic')));
    await tester.pump();
    expect(find.byKey(const ValueKey('composer-mic-stop')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('0:02'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('composer-mic-stop')));
    await tester.pumpAndSettle();
    expect(heard, ['who wins tonight']);
    expect(sent?.mime, 'audio/webm');
    expect(find.byKey(const ValueKey('composer-mic')), findsOneWidget);
  });

  testWidgets('a refused mic or an unheard clip is said, never sent', (tester) async {
    final heard = <String>[];
    await tester.pumpWidget(_app(Builder(builder: (context) => VoiceButton(onText: heard.add, start: () async => null))));
    await tester.tap(find.byKey(const ValueKey('composer-mic')));
    await tester.pump();
    expect(find.text(VoiceFailure.noMic.words), findsOneWidget);
    await tester.pumpWidget(_app(VoiceButton(
      onText: heard.add,
      start: () async => _FakeRecording(),
      transcribe: (_) async => throw VoiceFailure.unheard,
    )));
    await tester.tap(find.byKey(const ValueKey('composer-mic')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-mic-stop')));
    await tester.pumpAndSettle();
    expect(heard, isEmpty);
    expect(find.text(VoiceFailure.unheard.words), findsOneWidget);
  });
}

class _FakeRecording implements VoiceRecording {
  bool cancelled = false;
  @override
  Future<VoiceClip?> stop() async => (bytes: Uint8List.fromList([1, 2, 3]), mime: 'audio/webm');
  @override
  void cancel() => cancelled = true;
}
