import '../layout/compact_layout.dart';
import '../features/demo/demo_panel.dart' show DemoAnchor;
import '../features/walkthrough/reading_guide.dart';

import 'dart:math' as math;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/picks/picks.dart';
import '../platform/quantlay_config.dart';
import '../theme.dart';
import 'home_screen_tip.dart';
import 'ask_composer_bar.dart';
import 'glass_surface.dart';
import 'morph_clip.dart';

/// One more tool in the open chat's menu.
typedef DockMenuItem = ({String label, VoidCallback onTap});

/// One home for conversation on every page. The page stays put while the dock
/// grows; dismissing it only hides the view, never stops the caller's work.
class ConversationDock extends StatefulWidget {
  const ConversationDock({
    super.key,
    required this.open,
    required this.scope,
    required this.onOpen,
    required this.onClose,
    required this.builder,
    this.busy = false,
    this.hasAnswer = false,
    this.trace,
    this.onBuilds,
    this.onSaved,
    this.onNew,
    this.onTrace,
    this.inputFocus,
    this.leading,
    this.actions = const [],
    this.menu = const [],
    this.tucked,
  });
  final bool open, busy, hasAnswer;

  /// Wide: true while the reader scrolls down a page, when the floating
  /// composer slides below the window's edge; it returns on the way up.
  final ValueListenable<bool>? tucked;

  /// The open chat's own header actions (the inbox), before its size and
  /// close controls.
  final List<Widget> actions;

  /// More of the chat's tools, in its menu (find in this chat, memory,
  /// tasks, past conversations).
  final List<DockMenuItem> menu;
  final String scope;
  final String? trace;
  final VoidCallback onOpen, onClose;
  final VoidCallback? onBuilds, onSaved, onNew, onTrace;
  final FocusNode? inputFocus;
  final Widget? leading;
  final Widget Function(BuildContext, bool, VoidCallback) builder;

  static double footerSpace(BuildContext context) =>
      88 + MediaQuery.textScalerOf(context).scale(16);

  /// Desktop: the dock floats one roomy step of the theme's spacing above
  /// the window's floor, and the same step in from its sides.
  static double desktopBottomInset(BuildContext context) =>
      QuantlaySpacing.of(context).vertical(QSpace.roomy);
  static double desktopSideInset(BuildContext context) =>
      QuantlaySpacing.of(context).horizontal(QSpace.roomy);

  /// Visible collapsed controls, before a caller adds its own breathing room.
  static double collapsedFootprint(BuildContext context) =>
      (QCompact.of(context)
          ? QCompact.miniBar + QCompact.dockInset
          : ConversationDockBar.minimumHeight) +
      math.max(
        MediaQuery.paddingOf(context).bottom,
        QCompact.of(context) ? 0 : desktopBottomInset(context),
      );

  @override
  State<ConversationDock> createState() => _ConversationDockState();
}

class _ConversationDockState extends State<ConversationDock>
    with SingleTickerProviderStateMixin {
  final surfaceFocus = FocusNode(debugLabel: 'Conversation dock');
  bool full = false;

  /// Phone: M3's container transform, the Ask pill growing into the sheet
  /// (emphasized decelerate in, emphasized accelerate back into the pill).
  late final morph = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 240),
    value: widget.open ? 1 : 0,
  )..addStatusListener((status) {
      if (mounted && (status.isDismissed || status.isCompleted)) {
        setState(() {});
      }
    });
  late final morphCurve = CurvedAnimation(
    parent: morph,
    curve: Easing.emphasizedDecelerate,
    reverseCurve: Easing.emphasizedAccelerate,
  );

  /// The Ask bar, where the sheet grows from, in the sheet's own
  /// coordinates: the dock's composer bar between the page's margins above
  /// its inset and the screen's own (the shell stands it at
  /// [QCompact.dockInset] above the safe area, and the sheet runs to the
  /// screen's foot).
  Rect pill(Size size) => Rect.fromLTWH(
    QCompact.margin,
    size.height -
        MediaQuery.viewPaddingOf(context).bottom -
        QCompact.dockInset -
        QCompact.askSize,
    size.width - 2 * QCompact.margin,
    QCompact.askSize,
  );

  /// The bar's face as it stood, carried in the transform: the shell sets the
  /// bar aside while the chat is open, so the sheet grows out of this and not
  /// out of nothing (owner 2026-10-15: "it feels like another window … not
  /// connected to the original chat").
  Widget get askFace => AskComposerBar(
    barKey: const ValueKey('ask-morph-bar'),
    fieldKey: const ValueKey('ask-morph-field'),
    actionKey: const ValueKey('ask-morph-action'),
    hint: AskComposerBar.defaultHint,
    onAsk: () {},
    height: QCompact.askSize,
    elevation: 0,
  );
  final surfaceKey = GlobalKey();

  /// The wide sheet's drag by its handle (owner 2026-10-17, the animation
  /// pass: it judged the drag only on release, by distance): the sheet follows
  /// the finger while [dragging], and on release a flick counts as much as the
  /// distance.
  double drag = 0;
  bool dragging = false;

  /// A flick: faster than 0.11 points a millisecond.
  static const flick = 110.0;

  /// Past where the sheet can go, it moves a third as far as the finger.
  static double rubber(double h, double lo, double hi) => h > hi
      ? hi + (h - hi) * .35
      : h < lo
      ? lo - (lo - h) * .35
      : h;

  /// The open Desk closes only by its ✕, Escape or a tap outside it (owner
  /// 2026-10-06: "when open like this it only the x or loss of focus"):
  /// scrolling the page beneath leaves it open.
  void collapse() {
    widget.inputFocus?.unfocus();
    widget.onClose();
  }

  void resize() => setState(() => full = !full);

  /// The wide screen's floating composer, where its panel grows from, in
  /// the panel's own coordinates: centred at the foot, as wide as the
  /// composer stands.
  Rect composer(Size size) {
    final width = math.min(ConversationDockBar.width, size.width);
    return Rect.fromLTWH(
      (size.width - width) / 2,
      size.height - ConversationDockBar.minimumHeight,
      width,
      ConversationDockBar.minimumHeight,
    );
  }

  /// The sheet inside its container transform: the phone's Ask pill grows
  /// into the full-screen chat; the wide screen's floating composer grows
  /// into its panel (owner 2026-10-05: "a floating composer … when in focus
  /// morph open to a thing for the response").
  Widget morphed(bool mobile, Widget sheet) => mobile
      ? QMorphClip(
          progress: morphCurve,
          from: pill,
          fromRadius: BorderRadius.circular(QCompact.askSize / 2),
          // Phone: the chat is a full-screen page, square to the screen.
          toRadius: BorderRadius.zero,
          // The bar's own material hands over to the sheet's ground as it
          // grows, its face fading out across the first part of the open
          // (the controller itself, not the eased curve, which is past it in
          // a frame or two). A glass bar starts as its glass's tint, so it
          // grows from what it was rather than turning solid at the touch.
          fromColor: QGlassSurface.on(context)
              ? QuantlayGlassTheme.of(context).tint
              : context.qlChat.sheet,
          launcher: askFace,
          fade: morph,
          handover: .4,
          child: sheet,
        )
      : QMorphClip(
          progress: morphCurve,
          from: composer,
          fromRadius: BorderRadius.circular(context.qlShapes.lgInc),
          toRadius: BorderRadius.circular(context.qlShapes.lgInc),
          child: sheet,
        );

  @override
  void didUpdateWidget(covariant ConversationDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) {
      // Reduced motion cuts; so does a page set aside, whose tickers are
      // off and would leave the sheet drawn mid-morph.
      if (MediaQuery.disableAnimationsOf(context) ||
          !TickerMode.valuesOf(context).enabled) {
        morph.value = widget.open ? 1 : 0;
      } else if (widget.open) {
        morph.forward();
      } else {
        morph.reverse();
      }
    }
    if (!widget.open && oldWidget.open) full = false;
    if (widget.open && !oldWidget.open) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open && widget.inputFocus?.hasFocus != true) {
          // Wide: the composer grew into the panel, so the cursor stays in
          // the panel's composer. A phone holds its keyboard until asked.
          final input = widget.inputFocus;
          if (!QCompact.of(context) && input != null) {
            input.requestFocus();
          } else {
            surfaceFocus.requestFocus();
          }
        }
      });
    }
  }

  /// The caller's extra menu tools, as popup items and their dispatch.
  List<PopupMenuEntry<String>> _extraItems() => [
    for (final (i, item) in widget.menu.indexed)
      PopupMenuItem(value: 'x:$i', child: Text(item.label)),
  ];

  void _extra(String value) {
    final i = int.tryParse(value.startsWith('x:') ? value.substring(2) : '');
    if (i != null && i < widget.menu.length) widget.menu[i].onTap();
  }

  @override
  void dispose() {
    morphCurve.dispose();
    morph.dispose();
    surfaceFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final mobile = QCompact.of(context);
      final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final expanded =
          mobile || full || keyboard || scale > 1.4 || room.maxHeight < 420;
      // Compact: the sheet rises to 60% for a fresh question and 90% once a
      // thread exists; the page stays visible beneath either.
      final ceiling = math.min(
        room.maxHeight,
        MediaQuery.sizeOf(context).height *
            (mobile ? (widget.hasAnswer ? .9 : .6) : .5),
      );
      // The sheet stays drawn while it shrinks back into the pill or the
      // composer.
      final shown = widget.open || !morph.isDismissed;
      // Phone: the whole screen (owner 2026-09-30: "mobile screen for chat
      // need full screen for proper visibility with mobile keyboard").
      final height = expanded
          ? room.maxHeight
          : widget.hasAnswer || widget.busy
          ? ceiling
          // A fresh chat holds the prompt library above the composer and
          // its context row: room for both before the first question.
          : math.min(ceiling, 420 * scale.clamp(1.0, 1.4));
      return Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: widget.open ? 1 : 0,
                duration: context.qlMotion,
                child: ColoredBox(
                  key: const ValueKey('chat-scrim'),
                  color: context.qlChat.scrim,
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              // Phone: the sheet runs to the screen's foot and the panel
              // clears the home indicator itself (its grabber's inset), so no
              // safe area is kept under it for the page to show through.
              bottom: !mobile,
              minimum: EdgeInsets.fromLTRB(
                mobile ? 0 : ConversationDock.desktopSideInset(context),
                0,
                mobile ? 0 : ConversationDock.desktopSideInset(context),
                mobile
                    ? 0
                    : MediaQuery.viewPaddingOf(context).bottom +
                          ConversationDock.desktopBottomInset(context),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: mobile
                      ? double.infinity
                      : shown
                      ? 720
                      : ConversationDockBar.width,
                ),
                child: TapRegion(
                  key: surfaceKey,
                  onTapOutside: widget.open ? (_) => collapse() : null,
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape):
                          collapse,
                    },
                    child: Focus(
                        focusNode: surfaceFocus,
                        skipTraversal: true,
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            // Keep the response, composer and its reading position alive
                            // beneath the collapsed trace; no cancel callback is involved.
                            Offstage(
                              offstage: !shown,
                              child: TickerMode(enabled: shown, child: ExcludeFocus(
                                excluding: !widget.open,
                                child: ExcludeSemantics(
                                  excluding: !widget.open,
                                  // The wide sheet follows its handle while
                                  // dragged and settles to its height on the
                                  // drill-in beat, as when its expand button
                                  // is pressed.
                                  child: TweenAnimationBuilder<double>(
                                    tween: Tween(
                                      end: dragging
                                          ? rubber(
                                              math.max(0, height - 12) - drag,
                                              math.max(0, height - 12),
                                              room.maxHeight - 12,
                                            )
                                          : math.max(
                                              0,
                                              height - (mobile ? 0 : 12),
                                            ),
                                    ),
                                    duration:
                                        dragging ||
                                            mobile ||
                                            MediaQuery.disableAnimationsOf(
                                              context,
                                            )
                                        ? Duration.zero
                                        // Growing on the drill-in beat, back
                                        // down faster.
                                        : full
                                        ? QuantlayMotion.drillIn
                                        : QuantlayMotion.drillOut,
                                    curve: QuantlayMotion.standardCurve,
                                    builder: (context, h, child) => SizedBox(
                                      height: h,
                                      width: double.infinity,
                                      child: child,
                                    ),
                                    // Phone: an M3 bottom sheet, 28 at the
                                    // top corners, no outline, elevation
                                    // 1. The wide screen's floating panel
                                    // keeps its edge and all four corners.
                                    // The demo's Desk step lights the open
                                    // panel (or, closed, the composer).
                                    child: DemoAnchor(
                                      id: 'desk',
                                      child: morphed(mobile, Material(
                                      key: const ValueKey('game-chat-sheet'),
                                      color: context.qlChat.sheet,
                                      elevation: mobile ? 1 : 5,
                                      shadowColor: context.qlScheme.shadow,
                                      // Floating, it is set apart by its
                                      // shadow and tone, never an edge.
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.vertical(
                                          top: Radius.circular(
                                            mobile ? 0 : context.qlShapes.lgInc,
                                          ),
                                          bottom: Radius.circular(
                                            mobile ? 0 : context.qlShapes.lgInc,
                                          ),
                                        ),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: Column(
                                        children: [
                                          if (mobile)
                                            _PhoneChatBar(
                                              onBack: collapse,
                                              onNew: widget.onNew,
                                              onSaved: widget.onSaved,
                                              actions: widget.actions,
                                              menu: widget.menu,
                                            )
                                          else
                                          GestureDetector(
                                            key: const ValueKey(
                                              'chat-drag-handle',
                                            ),
                                            behavior: HitTestBehavior.opaque,
                                            onVerticalDragStart: (_) =>
                                                setState(() {
                                                  dragging = true;
                                                  drag = 0;
                                                }),
                                            onVerticalDragUpdate: (e) =>
                                                setState(
                                                  () => drag += e.delta.dy,
                                                ),
                                            onVerticalDragEnd: (d) {
                                              final v = d.primaryVelocity ?? 0;
                                              final up = drag < -36 || v < -flick;
                                              final down = drag > 48 || v > flick;
                                              final closes = down && !full;
                                              setState(() {
                                                dragging = false;
                                                drag = 0;
                                                if (up) full = true;
                                                if (down && full) full = false;
                                              });
                                              if (closes) collapse();
                                            },
                                            onVerticalDragCancel: () =>
                                                setState(() {
                                                  dragging = false;
                                                  drag = 0;
                                                }),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: CrossAxisAlignment.stretch,
                                              children: [
                                                Padding(
                                                  padding: EdgeInsets.fromLTRB(
                                                    12,
                                                    mobile ? 0 : 4,
                                                    4,
                                                    0,
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: _SheetTitle(title: widget.scope),
                                                      ),
                                                      if (room.maxWidth >= 480 &&
                                                          widget.onNew != null)
                                                        // The tools name themselves: a glyph alone
                                                        // is a guess at what a stack or a pair of
                                                        // chevrons does.
                                                        _DockTool(
                                                          key: const ValueKey('new-conversation'),
                                                          tooltip: 'New conversation',
                                                          label: 'New',
                                                          icon: Icons.add_comment_outlined,
                                                          onPressed: widget.onNew,
                                                        ),
                                                      if (room.maxWidth >= 480 &&
                                                          widget.onBuilds != null)
                                                        _DockTool(
                                                          tooltip: 'Builds',
                                                          label: 'Builds',
                                                          icon: Icons.layers_outlined,
                                                          onPressed: widget.onBuilds,
                                                        ),
                                                      if (room.maxWidth >= 480 &&
                                                          widget.onSaved != null)
                                                        _DockTool(
                                                          tooltip: 'Saved answers and history',
                                                          label: 'Saved',
                                                          icon: Icons.bookmarks_outlined,
                                                          onPressed: widget.onSaved,
                                                        ),
                                                      if (room.maxWidth < 480)
                                                        PopupMenuButton<String>(
                                                          tooltip: 'Conversation tools',
                                                          onSelected: (tool) {
                                                            switch (tool) {
                                                              case 'new':
                                                                widget.onNew
                                                                    ?.call();
                                                              case 'builds':
                                                                widget.onBuilds
                                                                    ?.call();
                                                              case 'saved':
                                                                widget.onSaved
                                                                    ?.call();
                                                              default:
                                                                _extra(tool);
                                                            }
                                                          },
                                                          itemBuilder: (_) => [
                                                            if (widget.onNew !=
                                                                null)
                                                              const PopupMenuItem(
                                                                value: 'new',
                                                                child: Text(
                                                                  'New conversation',
                                                                ),
                                                              ),
                                                            if (widget.onBuilds !=
                                                                null)
                                                              const PopupMenuItem(
                                                                value: 'builds',
                                                                child: Text(
                                                                  'Builds',
                                                                ),
                                                              ),
                                                            if (widget.onSaved !=
                                                                null)
                                                              const PopupMenuItem(
                                                                value: 'saved',
                                                                child: Text(
                                                                  'Saved answers and history',
                                                                ),
                                                              ),
                                                            ..._extraItems(),
                                                          ],
                                                        ),
                                                      if (room.maxWidth >= 480 &&
                                                          widget.menu.isNotEmpty)
                                                        PopupMenuButton<String>(
                                                          tooltip: 'More chat tools',
                                                          onSelected: _extra,
                                                          itemBuilder: (_) => _extraItems(),
                                                        ),
                                                      ...widget.actions,
                                                      IconButton(
                                                        tooltip: expanded
                                                            ? 'Reduce chat height'
                                                            : 'Expand chat',
                                                        onPressed: resize,
                                                        icon: Icon(
                                                          expanded
                                                              ? Icons.close_fullscreen
                                                              : Icons.open_in_full,
                                                        ),
                                                      ),
                                                      IconButton(
                                                        tooltip: 'Close chat',
                                                        onPressed: collapse,
                                                        icon: Icon(
                                                          expanded
                                                              ? Icons.arrow_back
                                                              : Icons.close,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            // Phone: the chat's own foot (the
                                            // composer's grabber) clears the
                                            // home indicator.
                                            child: widget.builder(
                                              context,
                                              expanded,
                                              resize,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )),
                                    ),
                                  ),
                                ),
                              ),
                            )),
                            if (!widget.open)
                              _Tuck(
                                tucked: mobile ? null : widget.tucked,
                                child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  // The last answer's trace no longer floats in
                                  // front of the bar; only the working state does.
                                  if (widget.busy)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        0,
                                        12,
                                        8,
                                      ),
                                      child: ActionChip(
                                        key: const ValueKey('chat-trace'),
                                        avatar: const Icon(
                                          Icons.more_horiz,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Working · Open chat',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onPressed:
                                            widget.onTrace ?? widget.onOpen,
                                      ),
                                    ),
                                  // Phone Safari: how to get the Home Screen
                                  // app, once, above the pill (which the page
                                  // layout draws over this spot on a phone).
                                  if (QCompact.of(context))
                                    HomeScreenTip(lift: QCompact.reserve(context)),
                                  ReadingRegion(
                                    topic: ReadingTopics.composer,
                                    child: DemoAnchor(
                                      id: 'desk',
                                      child: ConversationDockBar(
                                        scope: widget.scope,
                                        leading: widget.leading,
                                        onAsk: widget.onOpen,
                                        onBuilds: widget.onBuilds,
                                        onSaved: widget.onSaved,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              ),
                          ],
                        ),
                      ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The wide screen's chat at rest: a floating composer, not a button or an
/// Ask bar (owner 2026-10-05: "no ask bar … just like a floating composer
/// … when in focus morph open to a thing for the response"). It reads as
/// the field it is, in the open panel's own material, and a click, a tap
/// or Enter grows it into the panel, where the real composer stands in its
/// place with the cursor in it (M3's search bar into its search view).
/// Utility tools live in the open panel. A phone's Ask is the dock's pill.
class ConversationDockBar extends StatelessWidget {
  const ConversationDockBar({
    super.key,
    required this.scope,
    required this.onAsk,
    this.onBuilds,
    this.onSaved,
    this.leading,
  });
  static const actionExtent = 48.0, verticalInset = 6.0;
  static const minimumHeight = actionExtent + verticalInset * 2;

  /// How wide the composer stands at rest; the open panel is wider.
  static const width = 640.0;

  final Widget? leading;
  final String scope;
  final VoidCallback onAsk;
  final VoidCallback? onBuilds, onSaved;

  @override
  Widget build(BuildContext context) {
    // Compact navigation owns Ask; its shared sheet still opens normally.
    if (QCompact.of(context)) return const SizedBox.shrink();
    // The same bar as the phone's (owner 2026-10-15), at the wide composer's height, the page's own tools before it.
    return AskComposerBar(
      barKey: const ValueKey('game-tools-bar'),
      fieldKey: const ValueKey('game-tool-chat'),
      hint: 'Ask about $scope…',
      onAsk: onAsk,
      leading: leading,
      height: minimumHeight,
    );
  }
}

/// The floating composer stepping out of the way: below the window's edge
/// and out of reach while [tucked] holds, back in place when it lets go.
/// Reduced motion cuts.
class _Tuck extends StatelessWidget {
  const _Tuck({required this.tucked, required this.child});
  final ValueListenable<bool>? tucked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final away = tucked;
    if (away == null) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: away,
      child: child,
      builder: (context, gone, child) => IgnorePointer(
        ignoring: gone,
        child: ExcludeFocus(
          excluding: gone,
          child: AnimatedSlide(
            offset: gone ? const Offset(0, 1.6) : Offset.zero,
            duration: context.qlMotion,
            curve: gone ? Easing.emphasizedAccelerate : Easing.emphasizedDecelerate,
            child: AnimatedOpacity(
              opacity: gone ? 0 : 1,
              duration: context.qlMotion,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A conversation tool on the open sheet's heading: its glyph and its name,
/// the name kept to one word.
class _DockTool extends StatelessWidget {
  const _DockTool({
    super.key,
    required this.tooltip,
    required this.label,
    required this.icon,
    required this.onPressed,
  });
  final String tooltip, label;
  final IconData icon;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: context.qlScheme.onSurface,
        textStyle: context.qlText.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(44, 44),
      ),
      icon: Icon(icon, size: 19),
      label: Text(label),
    ),
  );
}

/// Phone: the chat's top bar (owner 2026-10-17: the chat "is busy", simple
/// as the reference): round buttons at its corners, glass in the iOS app;
/// the way back to the page beneath at its start, the reader's saved
/// picks, the inbox and the conversation's menu at its end. The page's own
/// question names the chat, so the bar carries no title.
class _PhoneChatBar extends StatelessWidget {
  const _PhoneChatBar({
    required this.onBack,
    this.onNew,
    this.onSaved,
    this.actions = const [],
    this.menu = const [],
  });
  final VoidCallback onBack;
  final VoidCallback? onNew, onSaved;
  final List<Widget> actions;
  final List<DockMenuItem> menu;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 64,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: QCompact.margin),
      child: Row(
        spacing: 8,
        children: [
          _BarCircle(
            child: IconButton(
              key: const ValueKey('chat-back'),
              tooltip: 'Back to the game',
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
            ),
          ),
          const Spacer(),
          // The saved picks and the conversation tools wait out the phone
          // app's release ([QuantlayConfig.heldBack]).
          if (!QuantlayConfig.heldBack) _PicksAction(onBack: onBack),
          ...actions,
          if (!QuantlayConfig.heldBack &&
              (onNew != null || onSaved != null || menu.isNotEmpty))
            _BarCircle(
              child: PopupMenuButton<String>(
                tooltip: 'Conversation tools',
                icon: const Icon(Icons.more_horiz),
                onSelected: (tool) => switch (tool) {
                  'new' => onNew?.call(),
                  'saved' => onSaved?.call(),
                  _ => [
                    for (final (i, item) in menu.indexed)
                      if (tool == 'x:$i') item,
                  ].firstOrNull?.onTap(),
                },
                itemBuilder: (_) => [
                  if (onNew != null)
                    const PopupMenuItem(
                      value: 'new',
                      child: Text('New conversation'),
                    ),
                  if (onSaved != null)
                    const PopupMenuItem(
                      value: 'saved',
                      child: Text('Saved answers and history'),
                    ),
                  for (final (i, item) in menu.indexed)
                    PopupMenuItem(value: 'x:$i', child: Text(item.label)),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// One of the phone chat bar's round buttons on its 48 target: glass in the
/// iOS app ([QGlassSurface]), the well's tone elsewhere.
class _BarCircle extends StatelessWidget {
  const _BarCircle({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox.square(dimension: QCompact.touch, child: child);
    if (QGlassSurface.on(context)) {
      return QGlassSurface(radius: QCompact.touch / 2, child: button);
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: QuantlaySurfaces.of(context).well,
        shape: const CircleBorder(),
      ),
      child: button,
    );
  }
}

/// Phone: the reader's saved picks in the chat's top bar (owner 2026-09-30:
/// "saved picks can move towards best practice"): one of the bar's round
/// buttons with the count as its badge, beside the chat's other tools. It opens the picks and steps the chat aside.
class _PicksAction extends StatelessWidget {
  const _PicksAction({required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final picks = QCompactNavigation.maybeOf(context)?.onSwitch;
    if (picks == null) return const SizedBox.shrink();
    final count = PicksScope.maybeOf(context)?.all.length ?? 0;
    return _BarCircle(
      child: IconButton(
        key: const ValueKey('chat-saved-picks'),
        tooltip: count == 0 ? 'Saved picks' : 'Saved picks · $count',
        onPressed: () {
          onBack();
          picks();
        },
        icon: Badge.count(
          count: count,
          isLabelVisible: count > 0,
          child: const Icon(Icons.checklist),
        ),
      ),
    );
  }
}

/// The sheet's title in M3's titleMedium: the game the conversation is
/// about, on a wide screen.
class _SheetTitle extends StatelessWidget {
  const _SheetTitle({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: title,
    excludeFromSemantics: true,
    child: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: context.qlText.titleMedium,
    ),
  );
}
