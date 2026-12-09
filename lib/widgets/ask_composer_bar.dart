import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass_surface.dart';

/// Chat at rest, on every width (owner 2026-10-15: "remove the chat bubble and add this in the site theme", the
/// composer bar with an add button, the field, a mic and a round voice button). It reads as the field it is: M3's
/// search bar, a full-corner pill in the open conversation's own material ([QuantlayChatTheme.sheet]), set apart
/// by its shadow and tone with no edge at rest (owner 2026-10-17, the polish pass), the add mark at its start, the hint in the bar's quiet ink, the mic, and the Ask
/// clay's round action at its end ([QuantlayChatTheme.askContainer]) carrying the voice mark. Every part opens the
/// conversation: the field and the action as they are, the add and the mic with their own hooks where the page has
/// them. [badge] wraps the action's mark (new work waiting from the Desk). On iOS the bar is Liquid Glass
/// ([QGlassSurface]): the page shows through it, and its edge is the glass's own rim, unless [edge] marks focus.
class AskComposerBar extends StatelessWidget {
  const AskComposerBar({
    super.key,
    required this.hint,
    required this.onAsk,
    this.onAdd,
    this.onVoice,
    this.leading,
    this.height = AskComposerBar.phoneHeight,
    this.badge,
    this.elevation = 3,
    this.barKey = const ValueKey('ask-composer-bar'),
    this.fieldKey = const ValueKey('ask-composer-field'),
    this.actionKey = const ValueKey('ask-composer-action'),
    this.addKey = const ValueKey('ask-composer-add'),
    this.field,
    this.mic,
    this.showMic = true,
    this.showAdd = true,
    this.action,
    this.edge,
  });

  /// M3's search bar: 56 dp, the phone's bar.
  static const phoneHeight = 56.0;

  /// The action's target: M3's minimum.
  static const target = 48.0;

  /// What the bar says, wherever it stands: the phone's dock, the shape the
  /// chat grows out of, and the chat's own field on a phone.
  static const defaultHint = 'Ask Quantlay';

  /// The phone's bar stands at level 3 (6 dp), over the page and in the chat.
  static const phoneElevation = 6.0;

  final String hint;
  final VoidCallback onAsk;
  final VoidCallback? onAdd, onVoice;

  /// A page's own control before the add mark (the wide screen's game tools).
  final Widget? leading;
  final double height, elevation;
  final Widget Function(Widget mark)? badge;

  /// The bar's, the field's, the action's and the add mark's keys: the phone's dock, the wide screen's composer and
  /// the chat's own field keep the ones their pages and tests reach them by.
  final Key barKey, fieldKey, actionKey, addKey;

  /// The chat's live field in the hint's place (owner 2026-10-15: "chats input still differs"): the composer a phone's
  /// chat opens to is this bar, not one drawn to look like it. It grows with the field, the marks at its foot.
  final Widget? field;

  /// The mic's place: the page's own voice control, else the bar's mic; [showMic] false leaves it out (once the field
  /// has text, as a chat's composer does).
  final Widget? mic;
  final bool showMic;

  /// Whether the add mark stands (a chat with nothing to add leaves it out).
  final bool showAdd;

  /// The round action's place: the chat's send or stop once it has them; the bar's own voice action else.
  final Widget? action;

  /// The edge's colour while the field has focus; the bar's own edge else.
  final Color? edge;

  @override
  Widget build(BuildContext context) {
    final chat = context.qlChat;
    final ink = context.qlScheme.onSurface;
    final inset = (height - target) / 2;
    Widget icon(IconData data, String label, VoidCallback onTap, Key key) => Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: IconButton(
        key: key,
        onPressed: onTap,
        icon: Icon(data, size: 24, color: ink),
        constraints: const BoxConstraints.tightFor(width: target, height: target),
        padding: EdgeInsets.zero,
      ),
    );
    final mark = Icon(Icons.graphic_eq, size: 22, color: chat.onAskContainer);
    final glass = QGlassSurface.on(context);
    // At rest the bar is set apart by its shadow and tone, never an edge;
    // the caller's [edge] (the focus ring) is the only line it draws.
    final side = edge == null ? BorderSide.none : BorderSide(color: edge!, width: 2);
    final bar = Material(
      key: barKey,
      // Glass: the surface is the glass beneath, its depth the glass's own shadow.
      color: glass ? Colors.transparent : chat.sheet,
      elevation: glass ? 0 : elevation,
      shadowColor: context.qlScheme.shadow,
      // A full-corner pill; with a live field, the same corner held as it grows a line or two.
      shape: field == null
          ? StadiumBorder(side: side)
          : RoundedRectangleBorder(borderRadius: BorderRadius.circular(height / 2), side: side),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ?leading,
              if (showAdd) icon(Icons.add, 'Add to a question', onAdd ?? onAsk, addKey),
              // The field: a tap anywhere along it opens the conversation with the cursor in its composer.
              if (field case final live?)
                Expanded(child: live)
              else
              Expanded(
                child: Semantics(
                  textField: true,
                  label: hint,
                  excludeSemantics: true,
                  child: InkWell(
                    key: fieldKey,
                    onTap: onAsk,
                    mouseCursor: SystemMouseCursors.text,
                    child: SizedBox(
                      height: target,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
                          child: Text(
                            hint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).inputDecorationTheme.hintStyle ??
                                context.qlText.bodyLarge?.copyWith(color: chat.onPill),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (showMic)
                mic ?? icon(Icons.mic_none, 'Speak a question', onVoice ?? onAsk, const ValueKey('ask-composer-mic')),
              const SizedBox(width: 4),
              // The action: a 40 dp clay circle inside its full 48 dp target.
              if (action case final own?)
                own
              else
              Semantics(
                button: true,
                label: 'Ask',
                excludeSemantics: true,
                child: GestureDetector(
                  key: actionKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: onAsk,
                  child: SizedBox.square(
                    dimension: target,
                    child: Center(
                      child: Material(
                        color: chat.askContainer,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onAsk,
                          child: SizedBox.square(
                            dimension: target - 8,
                            child: Center(child: badge?.call(mark) ?? mark),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Chat',
      child: glass ? QGlassSurface(radius: height / 2, child: bar) : bar,
    );
  }
}
