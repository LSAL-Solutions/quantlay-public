import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'ask_composer_bar.dart';
import 'lean_room.dart';

class ConversationComposer extends StatelessWidget {
  const ConversationComposer({
    super.key,
    required this.controller,
    this.loading = false,
    this.canSubmit = true,
    this.onStop,
    this.onAttach,
    this.label = 'Ask about this game',
    this.hint = 'Ask about this game…',
    this.inputKey = const ValueKey('workspace-composer'),
    this.lean,
    this.returnSends = false,
    this.voice,
    required this.focus,
    required this.onSubmit,
  });
  final TextEditingController controller;
  final bool loading;

  /// Whether chat can answer here. False while the saved context cannot
  /// answer yet (a game with a partial forecast): the field still keeps a
  /// draft, but the send stays inert, quiet and never clay, whatever the
  /// text.
  final bool canSubmit;
  final VoidCallback? onStop, onAttach;
  final String label, hint;
  final Key inputKey;

  /// A lean to wear instead of the rounded corners: the game tools' form,
  /// for when the composer stands where the tools stood. The room the lean
  /// takes at the ends stays clear of the text.
  final SlantBorder? lean;

  /// The phone's form (assistant-ui's mobile composer): the add button, the
  /// field and the send stand apart, the keyboard's return key reads Send
  /// and sends, and the text still wraps to its line limit. Elsewhere the
  /// pill holds all three, return starts a new line and Enter sends.
  final bool returnSends;

  /// The phone form's mic (the chat's `VoiceButton`), inside the field's end
  /// while the field is empty; none where speech cannot be heard.
  final Widget? voice;
  final FocusNode focus;
  final ValueChanged<String> onSubmit;

  /// The text's room inside the field. The send is the field's own end,
  /// so the text keeps clear of it on the right.
  static const _room = EdgeInsets.fromLTRB(
    16,
    14,
    12 + QuantlayChatTheme.sendWidth,
    14,
  );

  /// A single line's field: the send it ends in is a full touch target.
  static const _minHeight = 52.0;

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < 760 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    // Nothing to send, or an answer still coming: Enter and return do
    // nothing (the phone's return and a paired keyboard's Enter can both
    // land on one press).
    void submit() {
      if (canSubmit && !loading && controller.text.trim().isNotEmpty) {
        onSubmit(controller.text);
      }
    }

    final chat = context.qlChat;
    final attach = onAttach == null
        ? null
        : IconButton(
            key: const ValueKey('composer-attach'),
            tooltip: 'Add a ticket or your own data',
            onPressed: onAttach,
            icon: const Icon(Icons.add),
          );
    final input = MergeSemantics(
            child: Semantics(
              label: label,
              child: TextField(
                key: inputKey,
                controller: controller,
                focusNode: focus,
                minLines: 1,
                maxLines: compact ? 3 : 4,
                maxLength: 1200,
                style: context.qlText.bodyLarge,
                keyboardType: returnSends
                    ? TextInputType.text
                    : TextInputType.multiline,
                textInputAction: returnSends
                    ? TextInputAction.send
                    : TextInputAction.newline,
                onSubmitted: returnSends ? (_) => submit() : null,
                decoration: InputDecoration(
                  hint: ExcludeSemantics(
                    child: Text(
                      // The phone's field is the Ask bar's, and says what it says.
                      returnSends ? AskComposerBar.defaultHint : hint,
                      style: Theme.of(context).inputDecorationTheme.hintStyle,
                    ),
                  ),
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                ),
              ),
            ),
          );
    // A state, not a colour: clay while it can act, ready while there is
    // nothing to send, and the disabled button only while chat cannot
    // answer. [round] is M3's filled icon button, 40 on a 48 target; the
    // leaning form keeps the send as its end.
    Widget send({required bool round, double size = 40}) => ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => IconButton.filled(
        key: const ValueKey('composer-send'),
        tooltip: loading ? 'Stop answer' : 'Send question',
        style: round
            ? chat.sendButton(available: canSubmit).copyWith(
                shape: const WidgetStatePropertyAll(CircleBorder()),
                fixedSize: WidgetStatePropertyAll(Size.square(size)),
                minimumSize: WidgetStatePropertyAll(Size.square(size)),
                // the phone's 36 mark still answers on M3's 48
                tapTargetSize: size < 40 ? MaterialTapTargetSize.padded : null,
                // centred in its circle whatever the theme's icon padding
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                alignment: Alignment.center,
              )
            : chat.sendButton(available: canSubmit),
        onPressed: loading
            ? onStop
            : !canSubmit || value.text.trim().isEmpty
            ? null
            : () => onSubmit(value.text),
        icon: Icon(loading ? Icons.stop : Icons.arrow_upward),
      ),
    );

    return TextFieldTapRegion(
      child: Listener(
        // Attach the text input connection at pointer-down, before the native
        // web field can deliver its first character after a rapid click/type.
        onPointerDown: (_) => focus.requestFocus(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: focus.requestFocus,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter): submit,
              const SingleActivator(LogicalKeyboardKey.enter, control: true):
                  submit,
              const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                  submit,
            },
            child: AnimatedBuilder(
              animation: focus,
              builder: (context, _) => lean == null
                  ? returnSends
                        ? _mobile(context, input)
                        : _field(context, attach, input, send(round: true))
                  : _surface(
                      context,
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [?attach, Expanded(child: input)],
                      ),
                      send(round: false),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// M3's chat field: a 56 pill one tonal step above the sheet it sits on
  /// (container high over container low), no outline at rest and a 2 focus
  /// ring, the add button at its start and the round send at its end, both
  /// on 48 targets; the text grows up to its line limit between them.
  Widget _field(
    BuildContext context,
    Widget? attach,
    Widget input,
    Widget send,
  ) => AnimatedContainer(
    duration: context.qlMotion,
    constraints: const BoxConstraints(minHeight: 56),
    padding: EdgeInsets.fromLTRB(attach == null ? 16 : 2, 2, 2, 2),
    decoration: BoxDecoration(
      color: Color.alphaBlend(
        context.qlChat.onPill.withValues(alpha: .08),
        context.qlChat.sheet,
      ),
      borderRadius: BorderRadius.circular(context.qlShapes.xl),
      border: Border.all(
        color: focus.hasFocus ? context.qlChat.focus : Colors.transparent,
        width: 2,
      ),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (attach != null) SizedBox.square(dimension: 48, child: attach),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: input,
          ),
        ),
        SizedBox.square(dimension: 48, child: Center(child: send)),
      ],
    ),
  );

  /// The phone's form is the Ask bar itself ([AskComposerBar], owner
  /// 2026-10-15: "chats input still differs … still does not look the
  /// same"): the bar the reader tapped, with the live field in its hint's
  /// place, so the two cannot drift apart. While the field is empty it is the
  /// bar exactly: the add mark, the mic and the clay voice action, the mic
  /// and the action opening the keyboard (its own dictation hears a question
  /// where this build cannot). With text the mic steps aside and the action
  /// sends, live; while an answer comes it stops it; and only while chat
  /// cannot answer is a typed question's send the disabled button.
  Widget _mobile(BuildContext context, Widget input) {
    final chat = context.qlChat;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final typed = value.text.trim().isNotEmpty;
        final empty = value.text.isEmpty;
        Widget? action;
        if (loading || !empty) {
          final live = loading || (canSubmit && typed);
          final back = live ? chat.pillAction : chat.quiet;
          final mark = live ? chat.pill : chat.onQuiet;
          action = SizedBox.square(
            dimension: AskComposerBar.target,
            child: Center(
              child: IconButton.filled(
                key: const ValueKey('composer-send'),
                tooltip: loading ? 'Stop answer' : 'Send question',
                onPressed: loading
                    ? onStop
                    : !canSubmit || !typed
                    ? null
                    : () => onSubmit(value.text),
                style: IconButton.styleFrom(
                  backgroundColor: back,
                  foregroundColor: mark,
                  disabledBackgroundColor: back,
                  disabledForegroundColor: mark,
                  shape: const CircleBorder(),
                  fixedSize: const Size.square(AskComposerBar.target - 8),
                  minimumSize: const Size.square(AskComposerBar.target - 8),
                  padding: EdgeInsets.zero,
                  alignment: Alignment.center,
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                icon: Icon(loading ? Icons.stop : Icons.arrow_upward, size: 22),
              ),
            ),
          );
        }
        return AskComposerBar(
          barKey: const ValueKey('composer-pill'),
          addKey: const ValueKey('composer-attach'),
          actionKey: const ValueKey('composer-send'),
          hint: AskComposerBar.defaultHint,
          onAsk: focus.requestFocus,
          onAdd: onAttach,
          showAdd: onAttach != null,
          onVoice: focus.requestFocus,
          height: AskComposerBar.phoneHeight,
          elevation: AskComposerBar.phoneElevation,
          edge: focus.hasFocus ? chat.focus : null,
          // The text on the bar's own line: a 48 row less a 24 line, split.
          field: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(4, 12, 8, 12),
            child: input,
          ),
          mic: voice,
          showMic: empty,
          action: action,
        );
      },
    );
  }

  /// The leaning form, where the composer stands in the game tools' place:
  /// focus is a Material morph, the box taking the slight lean it was given,
  /// edge and shape moving together, and settling back upright when focus
  /// leaves. The text keeps clear of the leaning ends, and the send fills
  /// the field's end inside the outline.
  Widget _surface(BuildContext context, Widget text, Widget send) {
    Widget field(Widget room) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _minHeight),
      child: Stack(
        children: [
          room,
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            width: QuantlayChatTheme.sendWidth,
            child: send,
          ),
        ],
      ),
    );
    final lean = this.lean!;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: focus.hasFocus ? 1 : 0),
      duration: context.qlMotion,
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final form = lean.copyWith(
          slant: lean.slant * t,
          side: BorderSide(
            color: Color.lerp(
              context.qlChat.pillEdge,
              context.qlChat.focus,
              t,
            )!,
          ),
        );
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(shape: form),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: form),
            child: ColoredBox(
              color: context.qlChat.pill,
              child: field(LeanRoom(lean: form, padding: _room, child: text)),
            ),
          ),
        );
      },
    );
  }
}
