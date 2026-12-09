import 'dart:math' as math;

import '../widgets/sticky_header.dart';
import '../widgets/scroll_field.dart';
import '../platform/device.dart';
import 'page_format.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/team_crest.dart';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show AdaptiveLiquidGlassLayer;
import '../widgets/glass_surface.dart' show QGlassSurface;
import '../widgets/scene_sky.dart';
import '../widgets/ask_badge.dart';
import '../widgets/ask_composer_bar.dart';

/// Opt-in mobile presentation. Desktop tokens and component defaults stay put.
/// The phone layout, exactly, below 820: a slide over or a third of an iPad
/// is a phone's width, whatever the device (see [QPageWidth]).
abstract final class QCompact {
  static bool of(BuildContext context) =>
      MediaQuery.sizeOf(context).width < QPageWidth.stackedFrom;
  static const margin = 16.0, gap = 12.0, headerGap = 16.0, blockGap = 20.0;
  static const radius = QuantlaySurfaces.cardRadius,
      padding = 20.0,
      // M3's least touch target.
      touch = 48.0;
  static const toolbar = 54.0,
      // The week's strip: its games a touch target tall (48) and the
      // selected one 52, with the page margin's half above and below them.
      ticker = 68.0,
      chrome = 98.0,
      dock = 64.0,
      dockInset = 12.0,
      miniBar = 56.0,
      // The Ask composer bar's height (M3's search bar), where the conversation sheet grows from.
      askSize = 56.0,
      // The open dock's header strip: tight (8) above the grabber bar, the
      // bar (4), snug (12) between it and the scope line.
      grabber = 24.0;
  static const sectionRow = 56.0;
  static const header = 76.0, heroMax = 372.0;

  /// What every page's end clears on a phone: the Ask pill (an extended
  /// FAB, one row tall) and its inset. The destinations are in the
  /// conversation sheet the pill opens ([QCompactNavigation]).
  static double reserve(BuildContext context) =>
      miniBar + dockInset + MediaQuery.paddingOf(context).bottom;
  static TextStyle title(BuildContext context) => context.qlType.compactTitle;
  static TextStyle headline(BuildContext context) =>
      context.qlType.compactHeadline;
  static TextStyle body(BuildContext context) => context.qlType.compactBody;
  static TextStyle kicker(BuildContext context) => context.qlType.kicker;
  static TextStyle meta(BuildContext context) => context.qlType.compactMeta;
  static TextStyle number(BuildContext context) => context.qlType.compactNumber
      .copyWith(color: QuantlaySurfaces.of(context).focus);
  static double heroHeight(BuildContext context) => math.min(
    heroMax,
    MediaQuery.sizeOf(context).height -
        MediaQuery.paddingOf(context).vertical -
        chrome -
        dock -
        header -
        headerGap -
        gap -
        QuantlayScrollTheme.of(context).compactPagePeek,
  );

  static void reveal(BuildContext context, GlobalKey key) {
    final target = key.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        alignment: 0,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : context.qlMotion,
      );
    }
  }
}

/// On a phone the site's controls and cards take the phone's sizes, set once
/// here rather than card by card: every filled, outlined and text button
/// the one action height, 44 (a segmented control keeps M3's own 40 in a 48
/// target, as at every width); and every card drawn
/// with the site's card padding the hero's, 20 all round. It sits beneath
/// the spacing and type scopes, around the navigator, so sheets and dialogs
/// take it too.
class QCompactControlTheme extends StatelessWidget {
  const QCompactControlTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!QCompact.of(context)) return child;
    final theme = Theme.of(context);
    // One action height: the theme's own button, its shape, padding and
    // type unchanged, at M3's 48.
    ButtonStyle? action(ButtonStyle? style) {
      if (style == null) return null;
      final floor = style.minimumSize?.resolve(const <WidgetState>{});
      return style.copyWith(
        minimumSize: WidgetStatePropertyAll(
          Size(floor?.width ?? 0, QCompact.touch),
        ),
      );
    }

    return Theme(
      data: theme.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: action(theme.filledButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: action(theme.outlinedButtonTheme.style),
        ),
        textButtonTheme: TextButtonThemeData(
          style: action(theme.textButtonTheme.style),
        ),
        // Hero and standard cards share padding: the hero's 20 all round.
        extensions: [
          ...theme.extensions.values.where(
            (value) => value is! QuantlaySpacing,
          ),
          QuantlaySpacing.of(
            context,
          ).copyWith(card: const EdgeInsets.all(QCompact.padding)),
        ],
      ),
      child: child,
    );
  }
}

/// The dock floats over the page. The scroll view runs to the foot of the
/// screen, so the page passes behind the dock and shows around its edges
/// and corners; what the dock covers at the end of the content is scrollable
/// space ([tail]), so the last card still comes to rest clear of it.
class QCompactScrollViewport extends StatelessWidget {
  const QCompactScrollViewport({
    super.key,
    required this.child,
    this.enabled = true,
  });
  final Widget child;
  final bool enabled;

  /// The space the dock covers at the end of a page's content: the dock,
  /// its upper row, its inset and the screen's own bottom inset. None off
  /// the phone, or where the page has no dock.
  static double tail(BuildContext context, {bool enabled = true}) =>
      QCompact.of(context) && enabled ? QCompact.reserve(context) : 0;

  /// One structure at every width, so crossing the phone breakpoint keeps
  /// the scroll view and its position. Scrolling never opens or closes the
  /// dock (QCompactChrome).
  @override
  Widget build(BuildContext context) => child;
}

/// Whether a raised dock block is open. The phone's dock is the Ask pill,
/// which opens the conversation directly ([QCompactChromeDock.onAsk]); the
/// state stays for a page that still raises a block of its own.
class QCompactChrome extends ValueNotifier<bool> {
  QCompactChrome() : super(false);
  void open() => value = true;
  void close() => value = false;
}

/// The phone's dock: the Ask composer bar between the page's margins, above
/// the home indicator ([AskComposerBar]). With [onAsk] a tap or a swipe up opens the
/// conversation sheet; with a [dock] block
/// instead, the pill raises the block (see [QCompactChrome]). Under reduced
/// motion nothing slides.
class QCompactChromeDock extends StatelessWidget {
  const QCompactChromeDock({
    super.key,
    required this.chrome,
    this.dock,
    this.onSwipeUp,
    this.onAsk,
    this.hint = AskComposerBar.defaultHint,
  }) : assert(dock != null || onAsk != null);
  final QCompactChrome chrome;
  final Widget? dock;

  /// The bar's hint, as the field it reads as says it.
  final String hint;

  /// Opens the conversation sheet. Without it the pill raises [dock].
  final VoidCallback? onAsk;

  /// A swipe up on the open block, reported upward: the page decides what
  /// rising from the dock means (its own Ask, with its own scope, or none
  /// where it has nothing to ask about), so the dock never needs to know
  /// what Ask is.
  final VoidCallback? onSwipeUp;

  /// Out matches the page transition; back is faster than it left.
  static const out = Duration(milliseconds: 180),
      back = Duration(milliseconds: 140);

  /// The bar: chat at rest, as the wide screen's composer stands (owner 2026-10-15: "remove the chat bubble and add
  /// this in the site theme"): M3's search bar between the page's margins ([AskComposerBar], [QCompact.askSize] tall)
  /// with the add mark, the hint, the mic and the Ask clay's round action, at level 3 (6 dp). Every part opens the
  /// conversation sheet, which grows out of the bar ([QMorphClip]); a swipe up on it does the same. New work from the
  /// Desk waits as the action's badge (owner 2026-10-01).
  Widget pill(BuildContext context, VoidCallback onPressed) => _DockSwipe(
    onUp: onPressed,
    child: AskComposerBar(
      barKey: const ValueKey('compact-ask-survivor'),
      actionKey: const ValueKey('compact-ask-survivor-action'),
      hint: hint,
      onAsk: onPressed,
      height: QCompact.askSize,
      elevation: AskComposerBar.phoneElevation,
      badge: (mark) => AskBadgeMark(child: mark),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final block = dock;
    if (block == null) return pill(context, onAsk!);
    // Reduced motion is the reader's own setting or the phone's (both reach
    // disableAnimations). Not the carousel's broader check: this site keeps
    // web semantics on, which reports accessible navigation to every reader.
    final reduced = MediaQuery.disableAnimationsOf(context);
    // The block leaves whole: itself, its inset, the screen's bottom inset
    // and its shadow.
    final travel = QCompact.reserve(context) + 12;
    return ValueListenableBuilder<bool>(
      valueListenable: chrome,
      builder: (context, present, _) {
        final duration = reduced
            ? Duration.zero
            : present
            ? back
            : out;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: present ? 0 : 1),
              duration: duration,
              curve: Curves.easeOutCubic,
              child: _DockSwipe(
                onUp: onSwipeUp,
                onDown: chrome.close,
                child: block,
              ),
              builder: (context, t, child) => IgnorePointer(
                ignoring: !present,
                child: Transform.translate(
                  offset: Offset(0, t * travel),
                  child: child,
                ),
              ),
            ),
            Positioned(
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: present,
                  child: ExcludeSemantics(
                    excluding: present,
                    child: AnimatedOpacity(
                      opacity: present ? 0 : 1,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: AnimatedSlide(
                        offset: present ? const Offset(0, .5) : Offset.zero,
                        duration: duration,
                        curve: Curves.easeOutCubic,
                        // A swipe up on the pill opens the dock, as a tap does.
                        child: _DockSwipe(
                          onUp: chrome.open,
                          child: Material(
                          key: const ValueKey('compact-ask-survivor'),
                          color: context.qlChat.pill,
                          elevation: 3,
                          shadowColor: context.qlScheme.shadow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              context.qlShapes.lgInc,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            // The pill opens the block; Ask itself is in it.
                            child: _QCompactAsk(
                              onAsk: chrome.open,
                              survivor: true,
                            ),
                          ),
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
}

/// The compact title row: kicker, then the title with the page's one help
/// control on the same line. Its 16 of top padding is part of the 76.
class QCompactPageHeader extends StatelessWidget {
  const QCompactPageHeader({
    super.key,
    required this.title,
    this.eyebrow = '',
    this.eyebrowControl,
    this.eyebrowOverlay,
    this.onHelp,
    this.showHelp = true,
    this.showTitle = true,
    this.below,
  }) : assert(
         eyebrowOverlay == null || (eyebrowControl == null && eyebrow != ''),
       );
  final String title, eyebrow;
  final VoidCallback? onHelp;

  /// The kicker as a control, in the kicker's own place, the title directly
  /// beneath it: it keeps the header's gap above itself.
  final Widget? eyebrowControl;

  /// The kicker as a control laid over the kicker's line (What happened's
  /// week). The line is held at the height of the words ([eyebrow]), so the
  /// title keeps its own; the control draws the words on it, the header's
  /// gap above them. A finger's target taller than the line overlaps that
  /// gap and the top of the title row instead of pushing the title down.
  final Widget? eyebrowOverlay;

  /// A page state with nothing to walk through carries no help button.
  final bool showHelp;

  /// A page whose scene already says what its title says (a game's teams)
  /// draws no title: the kicker and the help control share its row, and the
  /// page's level 1 heading stays for a screen reader.
  final bool showTitle;

  /// One line beneath the title: the game's own result on a game's page.
  final Widget? below;

  /// The kicker's line as its words take it: their style over the ambient
  /// one, the reader's text scale, one line.
  double kickerLine(BuildContext context) {
    final ambient = DefaultTextStyle.of(context);
    final painter = TextPainter(
      text: TextSpan(
        text: eyebrow,
        style: ambient.style.merge(QCompact.kicker(context)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      textHeightBehavior:
          ambient.textHeightBehavior ??
          DefaultTextHeightBehavior.maybeOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    final kicker = Text(
      eyebrow,
      style: QCompact.kicker(context),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    if (!showTitle) {
      // No title to draw: the kicker (the week, as the control it is) takes
      // the start of the help control's row, 8 below the top as the kicker's
      // line was. The heading is an empty cell under the kicker: a screen
      // reader still reads the title, and the kicker's control stays on top.
      final words = eyebrowOverlay ?? eyebrowControl ?? (eyebrow.isEmpty ? null : kicker);
      return ConstrainedBox(
        key: const ValueKey('compact-page-header'),
        constraints: const BoxConstraints(
          minHeight: QCompact.headerGap / 2 + QCompact.touch,
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: QCompact.headerGap / 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Stack(
                      alignment: AlignmentDirectional.centerStart,
                      children: [
                        Semantics(
                          header: true,
                          headingLevel: 1,
                          label: title,
                          child: const SizedBox(
                            width: double.infinity,
                            height: QCompact.touch,
                          ),
                        ),
                        ?words,
                      ],
                    ),
                  ),
                  const SizedBox(width: QCompact.gap),
                  if (showHelp)
                    QCompactInfoButton(
                      onPressed:
                          onHelp ?? () => showQuantlayGuideSheet(context),
                    ),
                ],
              ),
              ?below,
            ],
          ),
        ),
      );
    }
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            headingLevel: 1,
            child: Text(
              title,
              style: QCompact.title(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: QCompact.gap),
        if (showHelp)
          QCompactInfoButton(
            onPressed: onHelp ?? () => showQuantlayGuideSheet(context),
          ),
      ],
    );
    // 76 in all: the M3 kicker line (16) and the 48 help target fit it with
    // an 8 top gap (the kicker's own leading sits above its letters).
    final header = Padding(
      padding: EdgeInsets.only(
        top: eyebrowControl == null ? QCompact.headerGap / 2 : 0,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (eyebrowControl != null)
            Align(alignment: Alignment.centerLeft, child: eyebrowControl)
          else if (eyebrow.isNotEmpty) ...[
            // Under an overlay the line is held at the words' own height and
            // the overlay alone draws them.
            if (eyebrowOverlay == null)
              kicker
            else
              SizedBox(height: kickerLine(context)),
            const SizedBox(height: 4),
          ],
          // Under a shell's bar that takes it over, the row hands off to it
          // as the page scrolls ([QCompactTitleHandoff]).
          switch (QCompactTitleHandoffScope.maybeOf(context)) {
            final handoff? => _HandingOff(
              handoff: handoff,
              title: title,
              child: row,
            ),
            null => row,
          },
          ?below,
        ],
      ),
    );
    return ConstrainedBox(
      key: const ValueKey('compact-page-header'),
      // 76 at the reference text size; enlarged text grows the row instead of
      // clipping the title.
      constraints: const BoxConstraints(minHeight: QCompact.header),
      child: eyebrowOverlay == null
          ? header
          : Stack(
              children: [
                header,
                // Last, so its target wins where it overlaps the title row.
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: eyebrowOverlay,
                  ),
                ),
              ],
            ),
    );
  }
}

/// The page's one guide, by name: the masthead's button ("How it works · 6
/// steps") and the icon that stands for it where there is no room for words.
const quantlayGuideLabel = 'How it works';

/// The guide's icon on a 48 target (M3), plain, as the wide page's
/// [QInfoButton] stands: no box or outline of its own (owner 2026-10-15:
/// "remove the outline around the info icon"). The label is the page's
/// existing help string.
class QCompactInfoButton extends StatelessWidget {
  const QCompactInfoButton({super.key, required this.onPressed, this.color});
  final VoidCallback? onPressed;

  /// Its ink on a scene's sky; the page's own otherwise.
  final Color? color;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: QCompact.touch,
    child: IconButton(
      tooltip: quantlayGuideLabel,
      padding: EdgeInsets.zero,
      onPressed: QInfoScope.enabledOf(context) ? onPressed : null,
      icon: Icon(
        Icons.info_outline,
        size: QuantlayInfoTokens.iconSize,
        color: color,
      ),
    ),
  );
}

/// A child across a phone page's margins: a scene that runs to the screen's
/// edges from inside the page's padded column (the week's). Taps land within
/// the column's own width.
class QCompactBleed extends SingleChildRenderObjectWidget {
  const QCompactBleed({super.key, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleed();
}

class _RenderBleed extends RenderProxyBox {
  static const _shift = Offset(-QCompact.margin, 0);

  @override
  void performLayout() {
    final child = this.child!;
    final width = constraints.maxWidth + 2 * QCompact.margin;
    child.layout(
      constraints.copyWith(minWidth: width, maxWidth: width),
      parentUsesSize: true,
    );
    size = constraints.constrain(Size(constraints.maxWidth, child.size.height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.paintChild(child!, offset + _shift);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintOffset(
        offset: _shift,
        position: position,
        hitTest: (result, transformed) =>
            child!.hitTest(result, position: transformed),
      );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(Matrix4.translationValues(_shift.dx, 0, 0));
}

/// Reports its child's laid-out height after each layout that changes it:
/// how a collapsing header learns the natural size it collapses from.
class QMeasureHeight extends SingleChildRenderObjectWidget {
  const QMeasureHeight({super.key, required this.onHeight, super.child});
  final ValueChanged<double> onHeight;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(onHeight);
  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasureHeight renderObject,
  ) => renderObject.onHeight = onHeight;
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onHeight);
  ValueChanged<double> onHeight;
  double? _last;
  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _last) return;
    _last = height;
    // After the frame: the tree is locked while it lays out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(height);
    });
  }
}

/// The phone's chrome, the nav bar and the week's strip, giving way to a
/// page that scrolls under it (owner 2026-10-13: the game's scene "moves to
/// the top where the nav hides … and the teams underneath nav collapse as
/// well"). A page writes [hidden], the pixels of the chrome its scroll has
/// taken, and keeps that much room at its head so its content follows the
/// finger one to one; the shell reads [extent], the chrome's full height,
/// as it measures it. The chrome only returns at the top of the page. A
/// page takes part through [QCompactChromeFollow] and [QCompactChromeRoom].
class QCompactChromeCollapse extends InheritedWidget {
  const QCompactChromeCollapse({
    super.key,
    required this.hidden,
    required this.extent,
    required super.child,
  });
  final ValueNotifier<double> hidden, extent;
  static QCompactChromeCollapse? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QCompactChromeCollapse>();

  /// A page scrolled to [offset] has taken that much of the chrome, up to
  /// all of it.
  void follow(double offset) {
    final taken = offset.clamp(0.0, extent.value);
    if (hidden.value != taken) hidden.value = taken;
  }

  /// Where a page let go at [offset] with the chrome part gone comes to
  /// rest: the nearer of the chrome there and gone; null at either.
  double? rest(double offset) {
    final chrome = extent.value;
    if (offset <= 0 || offset >= chrome) return null;
    return offset < chrome / 2 ? 0 : chrome;
  }

  @override
  bool updateShouldNotify(QCompactChromeCollapse old) =>
      hidden != old.hidden || extent != old.extent;
}

/// The room at a page's head the chrome has given it: as much as the chrome
/// has collapsed, so the content moves one to one with the finger while the
/// viewport grows up into the chrome's place. The page's first sliver.
class QCompactChromeRoom extends StatelessWidget {
  const QCompactChromeRoom({super.key});
  @override
  Widget build(BuildContext context) =>
      switch (QCompactChromeCollapse.maybeOf(context)) {
        final chrome? => ValueListenableBuilder<double>(
          valueListenable: chrome.hidden,
          builder: (context, hidden, _) => SizedBox(height: hidden),
        ),
        null => const SizedBox.shrink(),
      };
}

/// A page whose scroll takes the phone's chrome (owner 2026-10-17: the
/// week, "the entry into the product", takes it as the game page does):
/// the chrome follows [controller] one to one, and a page let go between
/// two poses of its head comes to the nearer in [QuantlayMotion.settle],
/// only once its scroll has come to rest, so it never takes the page from
/// the reader. The poses are the chrome there or gone, the page's own
/// ([rest], a game's scene whole or its band) and its title whole or handed
/// to the bar ([QCompactTitleHandoff]). Off the phone the chrome stays and
/// only the page's own poses settle.
class QCompactChromeFollow extends StatefulWidget {
  const QCompactChromeFollow({
    super.key,
    required this.controller,
    required this.child,
    this.rest,
  });
  final ScrollController controller;
  final Widget child;

  /// Where the page's own head, let go at an offset, comes to rest; null
  /// where it already rests.
  final double? Function(double offset)? rest;
  @override
  State<QCompactChromeFollow> createState() => _QCompactChromeFollowState();
}

class _QCompactChromeFollowState extends State<QCompactChromeFollow> {
  QCompactChromeCollapse? chrome;
  QCompactTitleHandoff? handoff;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(follow);
  }

  @override
  void didUpdateWidget(covariant QCompactChromeFollow old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(follow);
      widget.controller.addListener(follow);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    chrome = QCompactChromeCollapse.maybeOf(context);
    handoff = QCompactTitleHandoffScope.maybeOf(context);
  }

  @override
  void dispose() {
    widget.controller.removeListener(follow);
    super.dispose();
  }

  void follow() {
    if (!mounted || !widget.controller.hasClients) return;
    if (QCompact.of(context)) chrome?.follow(widget.controller.offset);
  }

  bool settle(ScrollNotification n) {
    final scroll = widget.controller;
    if (n is! ScrollEndNotification || n.depth != 0 || !scroll.hasClients) {
      return false;
    }
    final compact = QCompact.of(context);
    final chrome = compact ? this.chrome : null;
    final y = scroll.offset;
    // How far the page has gone past the chrome, into its title's handoff.
    final past = y - (chrome?.hidden.value ?? 0);
    final to =
        chrome?.rest(y) ??
        widget.rest?.call(y) ??
        switch (compact ? handoff?.rest(past) : null) {
          final at? => y - past + at,
          null => null,
        };
    if (to == null || (to - y).abs() < .5) return false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      final target = to.clamp(0.0, scroll.position.maxScrollExtent);
      if (MediaQuery.disableAnimationsOf(context)) {
        scroll.jumpTo(target);
      } else {
        scroll.animateTo(
          target,
          duration: QuantlayMotion.settle,
          curve: QuantlayMotion.settleCurve,
        );
      }
    });
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: settle,
        child: widget.child,
      );
}

/// The nav bar over the week's strip, collapsing by [hidden] (see
/// [QCompactChromeCollapse]) while [active]. They leave in stages, so the chrome never moves as
/// one sheet: the strip fades first, being covered, and the nav bar trails
/// the page a little (it moves at 85% of the scroll) before it goes.
///
/// Over a game page in the iOS app the scene's [sky] runs up behind them
/// (owner 2026-10-17: "extend the scene on ios and use liquid glass for the
/// team tiles … above"): the chrome's ground turns to the sky, the strip's
/// tray clears, its tiles turn to glass ([QSkyGlass]) and the nav bar takes
/// the appearance that reads on it.
class QCompactCollapsingChrome extends StatelessWidget {
  const QCompactCollapsingChrome({
    super.key,
    required this.hidden,
    required this.extent,
    required this.active,
    required this.nav,
    required this.strip,
    this.sky,
  });
  final ValueNotifier<double> hidden, extent;
  final bool active;
  final Widget nav, strip;
  final ValueListenable<SceneSky?>? sky;

  static double _ramp(double t, double from, double to) => Curves.easeOut
      .transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([hidden, ?sky]),
      builder: (context, _) {
        final hidden = this.hidden.value;
        final extent = this.extent.value;
        // On whole device pixels (owner 2026-10-22: "still a crease … its only
        // on scroll"): the glass the strip's tiles are drawn in, landing part
        // way through a pixel as the page scrolls, read past its foot and
        // drew a light line along the chrome's. The seam below covers the
        // part of a pixel this leaves between the chrome and the page.
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final h = !active || extent <= 0
            ? 0.0
            : (hidden.clamp(0.0, extent) * dpr).roundToDouble() / dpr;
        final p = extent <= 0 ? 0.0 : h / extent;
        return QSkyGround(
          sky: active ? sky?.value : null,
          builder: (context, _, amount, ground, shownSky) {
            final surfaces = QuantlaySurfaces.of(context);
            final glass = amount > .5 && QGlassSurface.on(context);
            // Over a sky the ground runs a pixel past the chrome's foot, under
            // the scene's top: part way through a scroll the two meet on a
            // fractional pixel, and must not part on a line of the page.
            final seam = amount > 0 ? 1.0 : 0.0;
            final strip = glass
                ? AdaptiveLiquidGlassLayer(
                    settings: QuantlayGlassTheme.of(context).settings,
                    // Each tile its own pane: they never flow into one
                    // another.
                    blendAmount: 0,
                    child: QSkyGlass(child: this.strip),
                  )
                : this.strip;
            return ClipRect(
              clipper: _ClipPast(seam),
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: extent <= 0 ? 1 : 1 - p,
                child: QMeasureHeight(
                  // Measured whole, whatever is shown of it: the room the
                  // chrome takes at rest.
                  onHeight: (v) => this.extent.value = v,
                  // The nav bar on the top chrome's ground, the strip under
                  // it on the recessed well's: three tones, the page's the
                  // third, each set apart by tone alone (owner 2026-10-16:
                  // "separate it without lines"; "I want it to read as
                  // separate from the header"). Over a scene, its sky.
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      DecoratedBox(
                        decoration: ground,
                        child: QSkyAppearance(
                          sky: amount > .5 ? shownSky : null,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Opacity(
                                opacity: still ? 1 : 1 - _ramp(p, .55, 1),
                                child: Transform.translate(
                                  offset: Offset(0, still ? 0 : .15 * h),
                                  child: nav,
                                ),
                              ),
                              ColoredBox(
                                color: surfaces.well.withValues(
                                  alpha: surfaces.well.a * (1 - amount),
                                ),
                                child: Opacity(
                                  opacity: still ? 1 : 1 - _ramp(p, .1, .7),
                                  child: strip,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (seam > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: -seam,
                          height: seam,
                          child: DecoratedBox(
                            key: const ValueKey('chrome-seam'),
                            decoration: ground,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// A clip that lets its child paint [past] its foot: the collapsing chrome's
/// ground, a pixel under the page's top.
class _ClipPast extends CustomClipper<Rect> {
  const _ClipPast(this.past);
  final double past;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width, size.height + past);
  @override
  bool shouldReclip(_ClipPast old) => old.past != past;
}

/// The ground under the phone's top chrome: its own tone, or a scene's
/// [sky] carried up behind it. The sky comes and goes in the peers' beat as
/// pages change, and follows the scene as it closes into its band; the
/// builder gets how present the sky is (the page's), how much of it shows
/// (as the scene closes it shows less), the decoration that paints it and
/// the sky itself (the last one, while it fades out).
class QSkyGround extends StatefulWidget {
  const QSkyGround({super.key, required this.sky, required this.builder});
  final SceneSky? sky;
  final Widget Function(
    BuildContext context,
    double present,
    double amount,
    Decoration ground,
    SceneSky? sky,
  )
  builder;
  @override
  State<QSkyGround> createState() => _QSkyGroundState();
}

class _QSkyGroundState extends State<QSkyGround> {
  /// The last sky shown, kept while it fades out.
  SceneSky? last;

  @override
  Widget build(BuildContext context) {
    if (widget.sky case final sky?) last = sky;
    final chrome = QuantlaySurfaces.of(context).chrome;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: widget.sky == null ? 0 : 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : QuantlayMotion.peer,
      curve: QuantlayMotion.standardCurve,
      builder: (context, present, _) {
        final sky = last;
        final amount = sky == null ? 0.0 : present * sky.shown;
        final ground = BoxDecoration(
          color: chrome,
          gradient: sky == null || amount <= 0
              ? null
              : LinearGradient(
                  colors: [
                    for (final c in sky.top) Color.lerp(chrome, c, amount)!,
                  ],
                ),
        );
        return widget.builder(
          context,
          sky == null ? 0 : present,
          amount,
          ground,
          sky,
        );
      },
    );
  }
}

/// Over a scene's sky, or a page's pinned band, what rides it takes the
/// appearance that reads on it: the dark one on a dark ground, the light on
/// a light one, its type resolved as the page's is.
class QSkyAppearance extends StatelessWidget {
  const QSkyAppearance({super.key, required this.sky, required this.child})
    : band = null;
  const QSkyAppearance.band({
    super.key,
    required SceneBand this.band,
    required this.child,
  }) : sky = null;
  final SceneSky? sky;
  final SceneBand? band;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final ground = sky?.dark ?? band?.dark;
    if (ground == null) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final riding = sky == null ? child : QOnSky(child: child);
    if (ground == dark) return riding;
    return Theme(
      data: ground ? QuantlayTheme.dark : QuantlayTheme.light,
      child: QuantlayTypographyScope(child: riding),
    );
  }
}

/// The strip behind the status bar, in the top chrome's ground
/// ([QuantlaySurfaces.chrome]), so the header runs up to the screen's edge as
/// one piece; over a game page in the iOS app, the scene's [sky] carried up
/// with the chrome under it ([QSkyGround]). The status bar's own ink reads
/// on whichever it is. A screen with no status bar (a desktop) has none.
class QStatusChrome extends StatelessWidget {
  const QStatusChrome({super.key, required this.child, this.sky});
  final Widget child;
  final ValueListenable<SceneSky?>? sky;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    if (top == 0) return child;
    final sky = this.sky;
    Widget strip(SceneSky? shown) => QSkyGround(
      sky: shown,
      builder: (context, present, amount, ground, sky) {
        // Once the page has scrolled the scene away, the scene itself in
        // miniature (owner 2026-10-17: "on scroll move a scene here in a
        // mini form"), where the ground would have been; a page with no
        // scene, the field of the band it pins.
        final small = sky?.mini ?? sky?.band?.ground;
        final mini = small == null ? 0.0 : present - amount;
        final dark = sky != null && amount + mini > .5
            ? mini > amount
                  ? sky.band?.dark ?? sky.dark
                  : sky.dark
            : Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: DecoratedBox(
            decoration: ground,
            child: mini <= 0
                ? const SizedBox.expand()
                : Opacity(
                    opacity: mini.clamp(0.0, 1.0),
                    child: SizedBox.expand(child: small),
                  ),
          ),
        );
      },
    );
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: top,
          child: sky == null
              ? strip(null)
              : ValueListenableBuilder<SceneSky?>(
                  valueListenable: sky,
                  builder: (context, shown, _) => strip(shown),
                ),
        ),
      ],
    );
  }
}

/// A phone page's large title handing off to the collapsed bar, in the
/// scroll's own hand (owner 2026-10-17: the week's head "needs to be
/// great"). Once the chrome has gone, the title's row scrolls up under the
/// bar's line: [progress] runs from 0, the title whole, to 1, the row under
/// the bar, one to one with the finger; the row fades as the bar comes, the
/// bar taking the row's own words ([title]). [travel] is the scroll that
/// takes, so a page let go part way settles to the nearer end
/// ([QCompactChromeFollow]). The page's [QCompactPageHeader] reports it.
class QCompactTitleHandoff extends ChangeNotifier {
  double _progress = 0, _travel = 0;
  String _title = '';
  double get progress => _progress;
  double get travel => _travel;
  String get title => _title;

  void report({
    required double progress,
    required double travel,
    required String title,
  }) {
    if (progress == _progress && travel == _travel && title == _title) return;
    _progress = progress;
    _travel = travel;
    _title = title;
    notifyListeners();
  }

  /// A page arriving starts with its title whole.
  void reset() => report(progress: 0, travel: _travel, title: _title);

  /// Where a page let go [past] into the handoff comes to rest: the title
  /// whole or handed to the bar; null at either.
  double? rest(double past) {
    if (_travel <= 0 || past <= 0 || past >= _travel) return null;
    return past < _travel / 2 ? 0 : _travel;
  }
}

/// Where a page's [QCompactPageHeader] finds the handoff its shell's bar
/// draws.
class QCompactTitleHandoffScope extends InheritedWidget {
  const QCompactTitleHandoffScope({
    super.key,
    required this.handoff,
    required super.child,
  });
  final QCompactTitleHandoff handoff;
  static QCompactTitleHandoff? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<QCompactTitleHandoffScope>()
      ?.handoff;
  @override
  bool updateShouldNotify(QCompactTitleHandoffScope old) =>
      handoff != old.handoff;
}

/// The title's row giving way to the bar: where it stands under the bar's
/// line is read as the page scrolls and reported, and it fades as the bar
/// comes.
class _HandingOff extends StatefulWidget {
  const _HandingOff({
    required this.handoff,
    required this.title,
    required this.child,
  });
  final QCompactTitleHandoff handoff;
  final String title;
  final Widget child;
  @override
  State<_HandingOff> createState() => _HandingOffState();
}

class _HandingOffState extends State<_HandingOff> {
  ScrollPosition? position;
  ValueNotifier<double>? hidden;

  /// How far the row's foot stands under the bar's line with the page at
  /// rest, as last laid out: the scroll past the chrome the handoff takes.
  double travel = 0;
  bool laying = false;

  @override
  void initState() {
    super.initState();
    layLater();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (next != position) {
      position?.removeListener(scrolled);
      position = next?..addListener(scrolled);
    }
    // Read with the scroll, whichever moves first: the chrome taken is not
    // the title's to hand off.
    final chrome = QCompactChromeCollapse.maybeOf(context)?.hidden;
    if (chrome != hidden) {
      hidden?.removeListener(scrolled);
      hidden = chrome?..addListener(scrolled);
    }
  }

  @override
  void didUpdateWidget(covariant _HandingOff old) {
    super.didUpdateWidget(old);
    layLater();
  }

  @override
  void dispose() {
    position?.removeListener(scrolled);
    hidden?.removeListener(scrolled);
    super.dispose();
  }

  /// A scroll reports at once, from the row's place as last laid out; the
  /// place is read again once the frame it moved has been laid out.
  void scrolled() {
    report();
    layLater();
  }

  void layLater() {
    if (laying) return;
    laying = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      laying = false;
      lay();
    });
  }

  void lay() {
    final position = this.position;
    if (!mounted || position == null || !position.hasPixels) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    // The row's top in the page, without the room the chrome gave it.
    final top =
        viewport.getOffsetToReveal(box, 0).offset - (hidden?.value ?? 0);
    travel = top + box.size.height - QCompactCollapsedTitle.height;
    report();
  }

  void report() {
    final position = this.position;
    if (!mounted || position == null || !position.hasPixels) return;
    final past = math.max(0.0, position.pixels - (hidden?.value ?? 0));
    widget.handoff.report(
      progress: travel <= 0
          ? (past > 0 ? 1 : 0)
          : (past / travel).clamp(0.0, 1.0),
      travel: math.max(0, travel),
      title: widget.title,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.handoff,
    // Handed off, the row is still the page's heading and its live help
    // to a screen reader: the bar's own help stands disabled.
    builder: (context, child) => Opacity(
      opacity: 1 - widget.handoff.progress,
      alwaysIncludeSemantics: true,
      child: child,
    ),
    child: widget.child,
  );
}

/// The title once the page has scrolled past its opening: a 44 bar directly
/// beneath the sticky chrome, the same string at 17, the same help control.
/// Under a page's pinned [band] (the week's, in the iOS app), the bar is the
/// band's: its field for ground and its line through the middle of the row.
class QCompactCollapsedTitle extends StatelessWidget {
  const QCompactCollapsedTitle({
    super.key,
    required this.title,
    required this.visible,
    this.progress,
    this.onHelp,
    this.trailing,
    this.band,
  });
  final String title;
  final bool visible;

  /// How far the page's large title has handed off to the bar
  /// ([QCompactTitleHandoff]), where the scroll draws it: the bar comes with
  /// the finger instead of in its own beat, and [visible] is not read.
  final double? progress;
  final VoidCallback? onHelp;

  /// A page's own control that must survive compaction, between the title
  /// and the help: the What happened page's game selector.
  final Widget? trailing;
  final SceneBand? band;
  static const height = 44.0;
  @override
  Widget build(BuildContext context) {
    if (progress case final progress?) {
      if (progress <= 0) {
        return const SizedBox.shrink(
          key: ValueKey('compact-collapsed-title-off'),
        );
      }
      // Part way, the page's own row is still the live one: the bar takes
      // taps once the title has handed off.
      return IgnorePointer(
        ignoring: progress < 1,
        child: Opacity(opacity: progress, child: bar(context)),
      );
    }
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : context.qlMotion;
    // The bar leaves the tree when it is not shown, so the page has one help
    // control at a time; the switcher still slides it in and out.
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(
          begin: const Offset(0, -1),
          end: Offset.zero,
        ).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      // A bar sliding out takes no taps: its help control leaves with it.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [
          for (final child in previous) IgnorePointer(child: child),
          ?current,
        ],
      ),
      child: !visible
          ? const SizedBox.shrink(key: ValueKey('compact-collapsed-title-off'))
          : bar(context),
    );
  }

  Widget bar(BuildContext context) {
    // Compact keeps its margin; a wider page takes the page frame, so the
    // bar's text sits on the masthead's own column.
    Widget content(BuildContext context) => SizedBox(
      height: height,
      child: QCompact.of(context)
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: QCompact.margin),
              child: row(context),
            )
          : QPageFrame(child: row(context)),
    );
    final band = this.band;
    if (band == null) {
      return Material(
        key: const ValueKey('compact-collapsed-title'),
        color: context.qlScheme.surface,
        child: content(context),
      );
    }
    // The band's field is the bar's ground, and what is on it reads on it.
    return Material(
      key: const ValueKey('compact-collapsed-title'),
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: band.gradient),
        child: QSkyAppearance.band(
          band: band,
          child: Builder(builder: content),
        ),
      ),
    );
  }

  Widget row(BuildContext context) {
    final text = Text(
      title,
      style: context.qlType.collapsedTitle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    // The title's collapsed form: its ⓘ stays in place, disabled; the page's
    // own title row carries the live one.
    final help = QInfoScope(
      enabled: false,
      child: QCompactInfoButton(
        onPressed: onHelp ?? () => showQuantlayGuideSheet(context),
      ),
    );
    // A band's line runs through the middle of the row, centred on the bar
    // (owner 2026-10-21: "center that timeline in the header"), as far from
    // either edge as the wider of the title and the help reaches.
    if (band case final band? when trailing == null && band.line != null) {
      final label = band.title ?? title;
      final style = context.qlType.collapsedTitle;
      final measured = (TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout()).width;
      return LayoutBuilder(
        builder: (context, box) {
          final most = box.maxWidth * .45;
          final side =
              math.min(most, math.max(measured, QCompact.touch)) + QCompact.gap;
          return Stack(
            children: [
              Row(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: most),
                    child: Text(
                      label,
                      style: style,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Spacer(),
                  help,
                ],
              ),
              Positioned(
                left: side,
                right: side,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: ExcludeSemantics(child: band.line),
                ),
              ),
            ],
          );
        },
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: text),
        if (trailing case final trailing?) ...[
          const SizedBox(width: QCompact.gap),
          Flexible(child: trailing),
        ],
        const SizedBox(width: QCompact.gap),
        help,
      ],
    );
  }
}

/// A bottom sheet at one of two heights. A 38 by 4 handle, the page's scrim,
/// and three ways out: swipe down, tap the scrim, or the sheet's own action.
Future<T?> showQCompactSheet<T>(
  BuildContext context, {
  required Widget child,
  bool tall = false,
  String? label,
  bool scroll = true,
  bool fit = false,
}) {
  // A sheet is 50% or 60% of the screen; one that must show all of its
  // content at once, like the guide, grows to that content, up to 90%.
  final fraction = fit
      ? .9
      : tall
      ? .6
      : .5;
  return showModalBottomSheet<T>(
    context: context,
    // Above the shell's dock, whichever section navigator asked.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    barrierColor: context.qlChat.scrim,
    backgroundColor: QuantlaySurfaces.of(context).sheet,
    // M3: a bottom sheet takes the extra-large corner (28) on top.
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(context.qlShapes.xl),
      ),
    ),
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * fraction,
    ),
    builder: (context) => Semantics(
      container: true,
      label: label,
      child: SizedBox(
        height: fit ? null : MediaQuery.sizeOf(context).height * fraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: fit ? MainAxisSize.min : MainAxisSize.max,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: Container(
                  key: const ValueKey('compact-sheet-handle'),
                  // M3's drag handle: 32 × 4 in the variant ink.
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.qlScheme.onSurfaceVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            // A list that pins its own heads owns the body and its scrolling.
            // Any other body sits in the site's sheet padding.
            if (fit)
              Flexible(
                child: SingleChildScrollView(
                  padding: context.qlSpacing.sheetPadding,
                  child: child,
                ),
              )
            else
              Expanded(
                child: scroll
                    ? SingleChildScrollView(
                        padding: context.qlSpacing.sheetPadding,
                        child: child,
                      )
                    : child,
              ),
          ],
        ),
      ),
    ),
  );
}

/// The six steps of the flow, one drawn figure each, as the guide sheet
/// shows them: the fan from a game, a grid with a given, a claim line, the
/// counted shape, the kept record, and the settle from forecast to final.
/// After them, the card guides' figures: each draws the part of a card its
/// row explains (see [_guideStrokes]).
enum QFlowFigure {
  pick,
  assume,
  claim,
  count,
  keep,
  settle,
  skyStages,
  skyMarks,
  skySeam,
  skyWords,
  skyNotScore,
  stageChips,
  portraitArc,
  perHundred,
  clubColour,
  playerRange,
  roster,
  runLanes,
  passDepth,
  attackSample,
  withBall,
  dottedFigures,
  radarShape,
  viewChips,
  notPositions,
  openSource,
  aboveCount,
  modelBook,
  gapBar,
  labelledPrice,
  pickQuestion,
  chanceScale,
  equivalentOdds,
  datedPrice,
  resolvedLine,
  unresolvedBand,
  priceDots,
  dragThreshold,
  askBubble,
  calibration,
  smallSample,
  trackRecord,
  highlightOutcomes,
  playerPair,
  proposedView,
  forecastBar,
  sourceLine,
  newsRows,
  gameOrLeague,
  savedTime,
  newArrivals,
  questionChance,
  resultStates,
  awaitingLink,
  expandRows,
  pregameBars,
  actualMarker,
  percentile,
  valuesTable,
  middleBand,
  clearedOpen,
  scopeChips,
  teamChips,
  followSave,
  emptyScope,
  widen,
  rareTail,
  savedCount,
  solidSlots,
  openSlots,
  slotEditor,
  yourVersion,
  quietField,
  emptyOverlay,
  matchupMarks,
  runPanel,
  pausedQueue,
  compareBaseline,
  copyRequest,
  guildTiles,
  dashTile,
  queueRow,
  queueStates,
  openDetail,
  brief,
  noResult,
  doors,
  openReading,
  closedDoor,
  terms,
  verdictTest,
  saveHere,
  evidenceTrail,
  researchBrief,
  goals,
  emptyTrack,
  fieldSides,
  litPaths,
  bigShare,
  hatchFew,
  pointCount,
  fanLines,
  homeAbove,
  typicalLine,
  shapeSide,
  dragWindow,
  pctRank,
  densityCurve,
  lineAcross,
  savedNow,
  clockMark,
  rangeShare,
  coreBars,
  insideBars,
  medianTick,
  weekScale,
  overCurve,
}

class QFlowFigurePainter extends CustomPainter {
  const QFlowFigurePainter(this.figure, this.line, this.accent);
  final QFlowFigure figure;
  final Color line, accent;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Offset at(double x, double y) => Offset(x * w, y * h);
    final grey = Paint()
      ..color = line
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final clay = Paint()
      ..color = accent
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final dot = Paint()
      ..color = accent
      ..style = PaintingStyle.fill;
    final greyDot = Paint()
      ..color = line
      ..style = PaintingStyle.fill;
    switch (figure) {
      case QFlowFigure.pick:
        for (var i = 0; i < 7; i++) {
          canvas.drawLine(at(.22, .5), at(.88, .16 + i * .113), grey);
        }
        canvas.drawCircle(at(.22, .5), 2.6, dot);
      case QFlowFigure.assume:
        for (var i = 0; i < 4; i++) {
          final t = .18 + i * .213;
          canvas.drawLine(at(t, .18), at(t, .82), grey);
          canvas.drawLine(at(.18, t), at(.82, t), grey);
        }
        canvas.drawCircle(at(.6, .39), 2.6, dot);
      case QFlowFigure.claim:
        for (var i = 0; i < 5; i++) {
          canvas.drawLine(
            at(.18, .5),
            at(.86, .3 + i * .1),
            grey..color = line.withValues(alpha: .55),
          );
        }
        for (var x = .28; x < .86; x += .12) {
          canvas.drawLine(at(x, .42), at(x + .06, .42), clay);
        }
        canvas.drawCircle(at(.18, .42), 2.6, dot);
      case QFlowFigure.count:
        final curve = Path()
          ..moveTo(.12 * w, .82 * h)
          ..cubicTo(.4 * w, .82 * h, .38 * w, .2 * h, .5 * w, .2 * h)
          ..cubicTo(.62 * w, .2 * h, .6 * w, .82 * h, .88 * w, .82 * h);
        canvas.drawPath(curve, grey);
        canvas.drawLine(at(.12, .82), at(.88, .82), grey);
        canvas.drawLine(at(.5, .82), at(.5, .24), clay);
      case QFlowFigure.keep:
        canvas.drawLine(at(.2, .2), at(.2, .8), clay..strokeWidth = 3);
        canvas.drawLine(at(.14, .84), at(.86, .84), clay..strokeWidth = 1.5);
        for (var i = 0; i < 3; i++) {
          canvas.drawLine(at(.32, .32 + i * .17), at(.84, .32 + i * .17), grey);
        }
      case QFlowFigure.settle:
        canvas.drawLine(at(.2, .5), at(.8, .5), grey);
        canvas.drawCircle(at(.2, .5), 2.4, greyDot);
        canvas.drawCircle(at(.8, .5), 3, dot);
      default:
        _paintStrokes(
          canvas,
          size,
          _guideStrokes[figure] ?? const [],
          line,
          accent,
        );
    }
  }

  @override
  bool shouldRepaint(QFlowFigurePainter old) =>
      old.figure != figure || old.line != line || old.accent != accent;
}

/// A stroke of a card guide's figure, in the tile's unit square. Grey is the
/// chart's context line; clay is the one thing the row is about.
sealed class _Stroke {
  const _Stroke({this.clay = false, this.faint = false});
  final bool clay, faint;
}

/// A straight stroke; dashed where the card draws a missing or proposed mark.
final class _Line extends _Stroke {
  const _Line(
    this.x1,
    this.y1,
    this.x2,
    this.y2, {
    super.clay,
    super.faint,
    this.dash = false,
    this.heavy = false,
  });
  final double x1, y1, x2, y2;
  final bool dash, heavy;
}

/// A mark: filled, or open where the card draws an open dot.
final class _Dot extends _Stroke {
  const _Dot(this.x, this.y, {super.clay = true, this.open = false, this.r = 2.6});
  final double x, y, r;
  final bool open;
}

/// A card, slot, band or bar: outlined, filled to [fill], or both.
final class _Box extends _Stroke {
  const _Box(
    this.x,
    this.y,
    this.w,
    this.h, {
    super.clay,
    super.faint,
    this.fill = 0,
    this.round = .06,
    this.line = true,
    this.dash = false,
  });
  final double x, y, w, h, fill, round;
  final bool line, dash;
}

/// Part of a ring: [start] and [sweep] in turns, clockwise from the top.
final class _Arc extends _Stroke {
  const _Arc(this.x, this.y, this.r, this.start, this.sweep, {super.clay, super.faint});
  final double x, y, r, start, sweep;
}

/// A run of points, x then y; [smooth] curves through them.
final class _Path extends _Stroke {
  const _Path(this.points, {super.clay, super.faint, this.smooth = false, this.dash = false});
  final List<double> points;
  final bool smooth, dash;
}

/// A wave along [y]: the weather seam's figure.
final class _Wave extends _Stroke {
  const _Wave(this.x0, this.x1, this.y, this.amp, this.cycles)
    : super(clay: true);
  final double x0, x1, y, amp, cycles;
}

void _paintStrokes(
  Canvas canvas,
  Size size,
  List<_Stroke> strokes,
  Color line,
  Color accent,
) {
  final w = size.width, h = size.height;
  Offset at(double x, double y) => Offset(x * w, y * h);
  Paint pen(_Stroke s, {bool heavy = false}) => Paint()
    ..color = (s.clay ? accent : line).withValues(alpha: s.faint ? .45 : 1)
    ..strokeWidth = heavy ? 3 : s.clay ? 1.5 : 1
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  void dashed(Offset a, Offset b, Paint paint) {
    final length = (b - a).distance;
    final count = math.max(1, (length / 7).floor());
    for (var i = 0; i < count; i++) {
      final from = i / count, to = math.min(1.0, (i + 4 / 7) / count);
      canvas.drawLine(
        Offset.lerp(a, b, from)!,
        Offset.lerp(a, b, to)!,
        paint,
      );
    }
  }

  for (final s in strokes) {
    switch (s) {
      case _Line():
        final paint = pen(s, heavy: s.heavy);
        if (s.dash) {
          dashed(at(s.x1, s.y1), at(s.x2, s.y2), paint);
        } else {
          canvas.drawLine(at(s.x1, s.y1), at(s.x2, s.y2), paint);
        }
      case _Dot():
        final paint = pen(s);
        if (s.open) {
          canvas.drawCircle(at(s.x, s.y), s.r, paint..strokeWidth = 1.2);
        } else {
          canvas.drawCircle(at(s.x, s.y), s.r, paint..style = PaintingStyle.fill);
        }
      case _Box():
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(s.x * w, s.y * h, s.w * w, s.h * h),
          Radius.circular(s.round * w),
        );
        if (s.fill > 0) {
          canvas.drawRRect(
            rect,
            Paint()..color = (s.clay ? accent : line).withValues(alpha: s.fill),
          );
        }
        if (s.line && s.dash) {
          final r = rect.outerRect;
          final paint = pen(s);
          dashed(r.topLeft, r.topRight, paint);
          dashed(r.topRight, r.bottomRight, paint);
          dashed(r.bottomRight, r.bottomLeft, paint);
          dashed(r.bottomLeft, r.topLeft, paint);
        } else if (s.line) {
          canvas.drawRRect(rect, pen(s));
        }
      case _Arc():
        final r = s.r * w;
        canvas.drawArc(
          Rect.fromCircle(center: at(s.x, s.y), radius: r),
          -math.pi / 2 + s.start * 2 * math.pi,
          s.sweep * 2 * math.pi,
          false,
          pen(s),
        );
      case _Path():
        final points = [
          for (var i = 0; i + 1 < s.points.length; i += 2)
            at(s.points[i], s.points[i + 1]),
        ];
        if (s.dash) {
          for (var i = 0; i + 1 < points.length; i++) {
            dashed(points[i], points[i + 1], pen(s));
          }
          continue;
        }
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (var i = 0; i + 1 < points.length; i++) {
          if (!s.smooth || points.length < 3) {
            path.lineTo(points[i + 1].dx, points[i + 1].dy);
            continue;
          }
          // Catmull-Rom through the points, as cubic segments.
          final p0 = points[math.max(0, i - 1)], p1 = points[i];
          final p2 = points[i + 1];
          final p3 = points[math.min(points.length - 1, i + 2)];
          path.cubicTo(
            p1.dx + (p2.dx - p0.dx) / 6,
            p1.dy + (p2.dy - p0.dy) / 6,
            p2.dx - (p3.dx - p1.dx) / 6,
            p2.dy - (p3.dy - p1.dy) / 6,
            p2.dx,
            p2.dy,
          );
        }
        canvas.drawPath(path, pen(s));
      case _Wave():
        final path = Path();
        for (var i = 0; i <= 48; i++) {
          final t = i / 48;
          final p = at(
            s.x0 + (s.x1 - s.x0) * t,
            s.y + s.amp * math.sin(2 * math.pi * s.cycles * t),
          );
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, pen(s));
    }
  }
}

/// The card guides' figures, in the same hand as the flow's six: thin grey
/// for what the card shows around the point, clay for the point itself.
const _guideStrokes = <QFlowFigure, List<_Stroke>>{
  QFlowFigure.skyStages: [
    _Box(.12, .30, .25, .36, fill: .10, round: 0, line: false),
    _Box(.37, .30, .26, .36, fill: .24, round: 0, line: false),
    _Box(.63, .30, .25, .36, fill: .40, round: 0, line: false),
    _Box(.12, .30, .76, .36, round: .05),
    _Line(.12, .80, .86, .80),
    _Line(.80, .76, .86, .80),
    _Line(.80, .84, .86, .80),
    _Dot(.12, .80),
  ],
  QFlowFigure.skyMarks: [
    _Line(.37, .20, .37, .80, faint: true),
    _Line(.63, .20, .63, .80, faint: true),
    _Arc(.23, .48, .06, 0, 1, clay: true),
    _Line(.23, .30, .23, .35, clay: true),
    _Line(.23, .61, .23, .66, clay: true),
    _Line(.08, .48, .13, .48, clay: true),
    _Line(.33, .48, .35, .48, clay: true),
    _Arc(.455, .56, .05, .75, .5, clay: true),
    _Arc(.535, .555, .065, .75, .5, clay: true),
    _Line(.405, .56, .60, .56, clay: true),
    _Line(.71, .38, .69, .46, clay: true),
    _Line(.78, .38, .76, .46, clay: true),
    _Line(.85, .38, .83, .46, clay: true),
    _Line(.74, .52, .72, .60, clay: true),
    _Line(.81, .52, .79, .60, clay: true),
  ],
  QFlowFigure.skySeam: [
    _Line(.37, .22, .37, .78, faint: true),
    _Line(.63, .22, .63, .78, faint: true),
    _Wave(.12, .88, .58, .07, 2.5),
    _Dot(.24, .32, clay: false, r: 2),
    _Dot(.50, .32, clay: false, r: 2),
    _Dot(.76, .32, clay: false, r: 2),
  ],
  QFlowFigure.skyWords: [
    _Line(.16, .34, .60, .34, heavy: true),
    _Dot(.68, .29, open: true, r: 2.2),
    _Line(.16, .52, .84, .52),
    _Line(.16, .68, .60, .68),
  ],
  QFlowFigure.skyNotScore: [
    _Box(.10, .32, .32, .36, fill: .25, round: .06),
    _Box(.58, .32, .32, .36, round: .06),
    _Line(.68, .42, .68, .58),
    _Line(.80, .42, .80, .58),
    _Line(.45, .46, .55, .46, clay: true),
    _Line(.45, .54, .55, .54, clay: true),
    _Line(.53, .40, .47, .60, clay: true),
  ],
  QFlowFigure.stageChips: [
    _Box(.06, .40, .22, .20, fill: .18, round: .1, faint: true),
    _Path([.32, .46, .35, .50, .32, .54], faint: true),
    _Box(.39, .40, .22, .20, clay: true, fill: .35, round: .1),
    _Path([.65, .46, .68, .50, .65, .54]),
    _Box(.72, .40, .22, .20, round: .1, dash: true),
  ],
  QFlowFigure.portraitArc: [
    _Arc(.5, .5, .30, 0, 1, faint: true),
    _Arc(.5, .5, .30, 0, .62, clay: true),
    _Arc(.5, .42, .09, 0, 1),
    _Path([.34, .70, .40, .60, .60, .60, .66, .70], smooth: true),
  ],
  QFlowFigure.perHundred: [
    _Box(.12, .42, .066, .16, clay: true, fill: .8, line: false, round: .02),
    _Box(.198, .42, .066, .16, clay: true, fill: .8, line: false, round: .02),
    _Box(.276, .42, .066, .16, clay: true, fill: .8, line: false, round: .02),
    _Box(.354, .42, .066, .16, clay: true, fill: .8, line: false, round: .02),
    _Box(.432, .42, .066, .16, clay: true, fill: .8, line: false, round: .02),
    _Box(.51, .42, .066, .16, clay: true, fill: .8, line: false, round: .02),
    _Box(.588, .42, .066, .16, round: .02),
    _Box(.666, .42, .066, .16, round: .02),
    _Box(.744, .42, .066, .16, round: .02),
    _Box(.822, .42, .066, .16, round: .02),
  ],
  QFlowFigure.clubColour: [
    _Dot(.34, .5, clay: false, r: 8),
    _Dot(.66, .5, r: 8),
  ],
  QFlowFigure.playerRange: [
    _Path([.12, .78, .30, .74, .42, .40, .52, .26, .62, .40, .74, .74, .88, .78], smooth: true),
    _Line(.12, .78, .88, .78),
    _Line(.64, .22, .64, .80, clay: true),
  ],
  QFlowFigure.roster: [
    _Arc(.20, .28, .06, 0, 1),
    _Line(.32, .28, .80, .28),
    _Arc(.20, .50, .06, 0, 1, clay: true),
    _Line(.32, .50, .72, .50, clay: true),
    _Arc(.20, .72, .06, 0, 1),
    _Line(.32, .72, .76, .72),
  ],
  QFlowFigure.runLanes: [
    _Line(.10, .56, .90, .56),
    _Box(.14, .46, .10, .10, fill: .5, line: false, round: 0),
    _Box(.30, .34, .10, .22, fill: .5, line: false, round: 0),
    _Box(.46, .26, .10, .30, clay: true, fill: .85, line: false, round: 0),
    _Box(.62, .40, .10, .16, fill: .5, line: false, round: 0),
    _Box(.78, .48, .10, .08, fill: .5, line: false, round: 0),
    _Box(.14, .58, .10, .08, faint: true, round: 0),
    _Box(.30, .58, .10, .14, faint: true, round: 0),
    _Box(.46, .58, .10, .18, faint: true, round: 0),
    _Box(.62, .58, .10, .10, faint: true, round: 0),
    _Box(.78, .58, .10, .06, faint: true, round: 0),
  ],
  QFlowFigure.passDepth: [
    _Line(.50, .14, .50, .86),
    _Box(.50, .20, .14, .12, fill: .5, line: false, round: 0),
    _Box(.50, .38, .24, .12, fill: .5, line: false, round: 0),
    _Box(.50, .56, .36, .12, clay: true, fill: .85, line: false, round: 0),
    _Box(.50, .74, .10, .12, fill: .5, line: false, round: 0),
    _Box(.36, .20, .14, .12, faint: true, round: 0),
    _Box(.30, .38, .20, .12, faint: true, round: 0),
    _Box(.22, .56, .28, .12, faint: true, round: 0),
    _Box(.42, .74, .08, .12, faint: true, round: 0),
  ],
  QFlowFigure.attackSample: [
    _Dot(.24, .38, clay: false, r: 1.8),
    _Dot(.36, .30, clay: false, r: 1.8),
    _Dot(.48, .42, clay: false, r: 1.8),
    _Dot(.60, .32, clay: false, r: 1.8),
    _Dot(.74, .40, clay: false, r: 1.8),
    _Dot(.30, .52, clay: false, r: 1.8),
    _Dot(.54, .56, clay: false, r: 1.8),
    _Dot(.70, .54, clay: false, r: 1.8),
    _Path([.18, .66, .18, .74, .82, .74, .82, .66], clay: true),
  ],
  QFlowFigure.withBall: [
    _Box(.12, .38, .38, .24, round: .12),
    _Box(.50, .38, .38, .24, round: .12, clay: true, fill: .28),
    _Dot(.69, .50, r: 2.4),
  ],
  QFlowFigure.dottedFigures: [
    _Line(.12, .28, .88, .28, faint: true),
    _Line(.12, .44, .38, .44, faint: true),
    _Line(.43, .44, .63, .44),
    _Line(.43, .49, .63, .49, clay: true, dash: true),
    _Line(.68, .44, .88, .44, faint: true),
    _Box(.20, .70, .14, .10, fill: .3, line: false, round: .02),
    _Box(.44, .62, .18, .18, clay: true, fill: .6, line: false, round: .02),
    _Box(.70, .68, .14, .12, fill: .3, line: false, round: .02),
  ],
  QFlowFigure.radarShape: [
    _Path([.5, .18, .726, .274, .82, .5, .726, .726, .5, .82, .274, .726, .18, .5, .274, .274, .5, .18], dash: true),
    _Path([.5, .26, .69, .31, .74, .5, .66, .66, .5, .70, .31, .69, .24, .5, .33, .33, .5, .26]),
    _Path([.5, .5, .69, .31, .74, .5, .5, .5], clay: true),
  ],
  QFlowFigure.viewChips: [
    _Box(.05, .42, .20, .16, clay: true, fill: .3, round: .08),
    _Box(.285, .42, .20, .16, round: .08),
    _Box(.52, .42, .20, .16, round: .08),
    _Box(.755, .42, .20, .16, round: .08),
  ],
  QFlowFigure.notPositions: [
    _Box(.14, .24, .72, .52, round: .04),
    _Line(.32, .24, .32, .76, faint: true),
    _Line(.50, .24, .50, .76, faint: true),
    _Line(.68, .24, .68, .76, faint: true),
    _Dot(.5, .5, clay: false, r: 3.4),
    _Line(.40, .40, .60, .60, clay: true),
    _Line(.60, .40, .40, .60, clay: true),
  ],
  QFlowFigure.openSource: [
    _Path([.20, .18, .56, .18, .70, .32, .70, .82, .20, .82, .20, .18]),
    _Path([.56, .18, .56, .32, .70, .32]),
    _Line(.28, .44, .60, .44, faint: true),
    _Line(.28, .56, .60, .56, faint: true),
    _Line(.28, .68, .50, .68, faint: true),
    _Line(.58, .64, .86, .36, clay: true),
    _Line(.86, .36, .76, .36, clay: true),
    _Line(.86, .36, .86, .46, clay: true),
  ],
  QFlowFigure.aboveCount: [
    _Line(.14, .30, .86, .30, faint: true),
    _Line(.50, .25, .50, .35),
    _Dot(.66, .30, r: 2.6),
    _Line(.14, .50, .86, .50, faint: true),
    _Line(.58, .45, .58, .55),
    _Dot(.40, .50, clay: false, r: 2.6),
    _Line(.14, .70, .86, .70, faint: true),
    _Line(.44, .65, .44, .75),
    _Dot(.62, .70, r: 2.6),
  ],
  QFlowFigure.modelBook: [
    _Box(.24, .30, .20, .50, clay: true, fill: .6, line: false, round: .03),
    _Box(.56, .42, .20, .38, round: .03),
    _Line(.14, .80, .86, .80),
  ],
  QFlowFigure.gapBar: [
    _Line(.5, .18, .5, .82),
    _Box(.5, .30, .30, .14, clay: true, fill: .6, line: false, round: .02),
    _Line(.84, .37, .90, .37, clay: true),
    _Line(.87, .34, .87, .40, clay: true),
    _Box(.34, .58, .16, .12, fill: .4, line: false, round: .02),
    _Line(.22, .64, .28, .64),
  ],
  QFlowFigure.labelledPrice: [
    _Path([.14, .56, .30, .38, .72, .38, .72, .74, .30, .74, .14, .56], dash: true),
    _Box(.56, .18, .32, .14, clay: true, fill: .30, round: .07, line: false),
  ],
  QFlowFigure.pickQuestion: [
    _Line(.18, .28, .82, .28),
    _Box(.12, .41, .76, .18, clay: true, fill: .22, round: .05),
    _Dot(.21, .50, r: 2.2),
    _Line(.29, .50, .80, .50, clay: true),
    _Line(.18, .72, .82, .72),
  ],
  QFlowFigure.chanceScale: [
    _Line(.12, .58, .88, .58),
    _Line(.12, .52, .12, .64),
    _Line(.88, .52, .88, .64),
    _Dot(.44, .58, clay: false, open: true, r: 3.4),
    _Dot(.64, .58, r: 3.4),
    _Line(.44, .40, .64, .40, faint: true, dash: true),
  ],
  QFlowFigure.equivalentOdds: [
    _Box(.18, .30, .22, .40, fill: .5, line: false, round: .04),
    _Dot(.5, .42, r: 2.4),
    _Dot(.5, .58, r: 2.4),
    _Box(.60, .44, .22, .26, fill: .5, line: false, round: .04),
  ],
  QFlowFigure.datedPrice: [
    _Path([.14, .50, .30, .32, .72, .32, .72, .68, .30, .68, .14, .50]),
    _Dot(.28, .50, clay: false, open: true, r: 2),
    _Line(.40, .44, .62, .44, clay: true),
    _Line(.40, .56, .56, .56, faint: true),
  ],
  // The alternate lines' curve: each line a dot on the over's falling
  // count, the main line ringed, the coin-flip line dashed.
  QFlowFigure.overCurve: [
    _Line(.14, .16, .14, .84),
    _Line(.14, .84, .86, .84),
    _Line(.14, .50, .86, .50, faint: true, dash: true),
    _Path([.14, .24, .34, .30, .50, .46, .66, .62, .86, .72], smooth: true, faint: true),
    _Dot(.26, .27, r: 2.4),
    _Dot(.42, .38, r: 2.4),
    _Dot(.62, .58, clay: false, r: 2.4),
    _Dot(.78, .68, clay: false, r: 2.4),
    _Dot(.50, .46, clay: false, open: true, r: 4.2),
  ],
  QFlowFigure.resolvedLine: [
    _Line(.14, .16, .14, .84),
    _Line(.14, .84, .86, .84),
    _Path([.14, .26, .34, .32, .50, .48, .66, .64, .86, .72], smooth: true, clay: true),
  ],
  QFlowFigure.unresolvedBand: [
    _Line(.14, .16, .14, .84),
    _Line(.14, .84, .86, .84),
    _Path([.14, .34, .34, .40, .50, .56, .66, .72, .86, .78], smooth: true),
    _Path([.14, .22, .34, .28, .50, .42, .66, .56, .86, .62], smooth: true, clay: true),
    _Line(.34, .29, .34, .39, faint: true),
    _Line(.50, .43, .50, .55, faint: true),
    _Line(.66, .57, .66, .71, faint: true),
  ],
  QFlowFigure.priceDots: [
    _Path([.14, .26, .34, .32, .50, .48, .66, .64, .86, .72], smooth: true, faint: true),
    _Dot(.40, .37, r: 3.2),
    _Dot(.72, .66, open: true, r: 3.8),
  ],
  QFlowFigure.dragThreshold: [
    _Path([.14, .30, .34, .36, .50, .52, .66, .66, .86, .74], smooth: true, faint: true),
    _Line(.56, .22, .56, .86, clay: true, dash: true),
    _Dot(.56, .57, r: 3.2),
    _Line(.40, .12, .72, .12, clay: true),
    _Path([.44, .08, .40, .12, .44, .16], clay: true),
    _Path([.68, .08, .72, .12, .68, .16], clay: true),
  ],
  QFlowFigure.askBubble: [
    _Path([.16, .24, .84, .24, .84, .62, .46, .62, .30, .78, .33, .62, .16, .62, .16, .24]),
    _Line(.28, .37, .72, .37, faint: true),
    _Line(.28, .50, .58, .50, clay: true),
  ],
  QFlowFigure.calibration: [
    _Line(.16, .16, .16, .84),
    _Line(.16, .84, .84, .84),
    _Line(.16, .84, .84, .16, faint: true, dash: true),
    _Dot(.30, .72, r: 2.2),
    _Dot(.44, .54, r: 2.2),
    _Dot(.60, .44, r: 2.2),
    _Dot(.74, .26, r: 2.2),
  ],
  QFlowFigure.smallSample: [
    _Line(.16, .16, .16, .84),
    _Line(.16, .84, .84, .84),
    _Line(.16, .84, .84, .16, faint: true, dash: true),
    _Line(.58, .20, .58, .74, clay: true),
    _Line(.54, .20, .62, .20, clay: true),
    _Line(.54, .74, .62, .74, clay: true),
    _Dot(.58, .46, r: 2.6),
  ],
  QFlowFigure.trackRecord: [
    _Box(.22, .18, .56, .64, round: .04),
    _Line(.31, .18, .31, .82),
    _Line(.40, .40, .68, .40, faint: true),
    _Line(.40, .54, .68, .54, faint: true),
    _Line(.40, .68, .60, .68, faint: true),
    _Path([.58, .18, .58, .34, .63, .29, .68, .34, .68, .18], clay: true),
  ],
  QFlowFigure.highlightOutcomes: [
    _Box(.14, .60, .08, .20, fill: .5, line: false, round: .02),
    _Box(.25, .44, .08, .36, fill: .5, line: false, round: .02),
    _Box(.36, .30, .08, .50, fill: .5, line: false, round: .02),
    _Box(.47, .26, .08, .54, fill: .5, line: false, round: .02),
    _Box(.58, .36, .08, .44, clay: true, fill: .9, line: false, round: .02),
    _Box(.69, .50, .08, .30, clay: true, fill: .9, line: false, round: .02),
    _Box(.80, .64, .08, .16, clay: true, fill: .9, line: false, round: .02),
    _Line(.12, .82, .90, .82),
  ],
  QFlowFigure.playerPair: [
    _Arc(.30, .44, .14, 0, 1),
    _Arc(.70, .44, .14, 0, 1, clay: true),
    _Line(.46, .44, .54, .44, faint: true),
    _Line(.20, .72, .40, .72),
    _Line(.60, .72, .80, .72, clay: true),
  ],
  QFlowFigure.proposedView: [
    _Path([.5, .16, .84, .5, .5, .84, .16, .5, .5, .16], clay: true),
    _Path([.5, .34, .66, .5, .5, .66, .34, .5, .5, .34], faint: true, dash: true),
  ],
  QFlowFigure.forecastBar: [
    _Line(.12, .36, .12, .64, faint: true),
    _Line(.88, .36, .88, .64, faint: true),
    _Box(.12, .44, .76, .12, fill: .25, line: false, round: .06),
    _Box(.31, .44, .36, .12, clay: true, fill: .75, line: false, round: .06),
  ],
  QFlowFigure.sourceLine: [
    _Box(.14, .20, .72, .60, round: .06),
    _Line(.24, .36, .56, .36, faint: true),
    _Line(.24, .48, .50, .48, faint: true),
    _Line(.24, .68, .62, .68, clay: true),
    _Arc(.74, .34, .05, 0, 1),
    _Line(.725, .355, .755, .325),
  ],
  QFlowFigure.newsRows: [
    _Line(.14, .26, .80, .26, heavy: true),
    _Line(.14, .36, .46, .36, faint: true),
    _Line(.14, .46, .86, .46, faint: true),
    _Line(.14, .58, .72, .58, heavy: true),
    _Line(.14, .68, .40, .68, faint: true),
    _Box(.46, .64, .18, .08, clay: true, fill: .45, line: false, round: .04),
  ],
  QFlowFigure.gameOrLeague: [
    _Box(.06, .40, .42, .20, clay: true, fill: .28, round: .1),
    _Dot(.20, .50, r: 2),
    _Dot(.34, .50, r: 2),
    _Box(.52, .40, .42, .20, round: .1),
    _Line(.62, .50, .84, .50, faint: true),
  ],
  QFlowFigure.savedTime: [
    _Line(.46, .18, .46, .84, clay: true),
    _Dot(.46, .18),
    _Line(.14, .36, .38, .36),
    _Line(.14, .54, .38, .54),
    _Line(.54, .46, .86, .46, faint: true),
    _Line(.54, .66, .86, .66, faint: true),
  ],
  QFlowFigure.newArrivals: [
    _Box(.26, .14, .48, .14, clay: true, fill: .3, round: .07),
    _Path([.44, .23, .5, .18, .56, .23], clay: true),
    _Line(.14, .44, .86, .44, faint: true),
    _Line(.14, .60, .80, .60, faint: true),
    _Line(.14, .76, .84, .76, faint: true),
  ],
  QFlowFigure.questionChance: [
    _Line(.14, .34, .70, .34),
    _Box(.14, .52, .72, .12, round: .06),
    _Box(.14, .52, .46, .12, clay: true, fill: .55, line: false, round: .06),
  ],
  QFlowFigure.resultStates: [
    _Dot(.22, .5, r: 4.5),
    _Dot(.5, .5, clay: false, open: true, r: 4.5),
    _Arc(.78, .5, .085, .02, .16),
    _Arc(.78, .5, .085, .27, .16),
    _Arc(.78, .5, .085, .52, .16),
    _Arc(.78, .5, .085, .77, .16),
  ],
  QFlowFigure.awaitingLink: [
    _Line(.14, .40, .48, .40),
    _Line(.54, .40, .72, .40, clay: true, dash: true),
    _Dot(.80, .40, open: true, r: 3.2),
    _Line(.14, .64, .86, .64, faint: true),
  ],
  QFlowFigure.expandRows: [
    _Line(.14, .28, .64, .28),
    _Path([.74, .25, .78, .30, .82, .25], clay: true),
    _Line(.22, .46, .82, .46, faint: true),
    _Line(.22, .60, .76, .60, faint: true),
    _Line(.22, .74, .68, .74, faint: true),
  ],
  QFlowFigure.pregameBars: [
    _Box(.14, .62, .08, .18, fill: .5, line: false, round: .02),
    _Box(.25, .46, .08, .34, fill: .5, line: false, round: .02),
    _Box(.36, .30, .08, .50, fill: .5, line: false, round: .02),
    _Box(.47, .24, .08, .56, fill: .5, line: false, round: .02),
    _Box(.58, .34, .08, .46, fill: .5, line: false, round: .02),
    _Box(.69, .50, .08, .30, fill: .5, line: false, round: .02),
    _Box(.80, .64, .08, .16, fill: .5, line: false, round: .02),
    _Line(.12, .82, .90, .82),
  ],
  QFlowFigure.actualMarker: [
    _Box(.14, .62, .08, .18, fill: .22, line: false, round: .02),
    _Box(.25, .46, .08, .34, fill: .22, line: false, round: .02),
    _Box(.36, .30, .08, .50, fill: .22, line: false, round: .02),
    _Box(.47, .24, .08, .56, fill: .22, line: false, round: .02),
    _Box(.58, .34, .08, .46, fill: .22, line: false, round: .02),
    _Box(.69, .50, .08, .30, fill: .22, line: false, round: .02),
    _Line(.12, .82, .90, .82),
    _Line(.73, .18, .73, .82, clay: true),
    _Dot(.73, .18),
  ],
  QFlowFigure.percentile: [
    _Line(.14, .60, .86, .60),
    _Line(.14, .54, .14, .66),
    _Line(.50, .56, .50, .64),
    _Line(.86, .54, .86, .66),
    _Line(.72, .36, .72, .60, clay: true),
    _Dot(.72, .60),
  ],
  QFlowFigure.valuesTable: [
    _Box(.14, .22, .72, .56, round: .04),
    _Line(.14, .40, .86, .40, faint: true),
    _Line(.14, .58, .86, .58, faint: true),
    _Line(.50, .22, .50, .78, faint: true),
    _Box(.50, .40, .36, .18, clay: true, fill: .3, line: false, round: 0),
  ],
  QFlowFigure.middleBand: [
    _Line(.12, .5, .88, .5, faint: true),
    _Box(.22, .40, .56, .20, clay: true, fill: .4, line: false, round: .1),
    _Line(.60, .28, .60, .72, dash: true),
    _Dot(.70, .5, clay: false, r: 3.2),
  ],
  QFlowFigure.clearedOpen: [
    _Box(.20, .24, .60, .14, fill: .2, line: false, round: .07),
    _Line(.56, .16, .56, .46, clay: true, dash: true),
    _Dot(.68, .31, r: 3.2),
    _Box(.20, .62, .60, .14, fill: .2, line: false, round: .07),
    _Line(.56, .54, .56, .84, clay: true, dash: true),
    _Dot(.40, .69, open: true, r: 3.2),
  ],
  QFlowFigure.scopeChips: [
    _Box(.10, .30, .38, .16, clay: true, fill: .25, round: .08),
    _Box(.52, .30, .38, .16, round: .08),
    _Box(.10, .54, .38, .16, round: .08),
    _Box(.52, .54, .38, .16, round: .08),
  ],
  QFlowFigure.teamChips: [
    _Arc(.28, .5, .13, 0, 1, clay: true),
    _Arc(.72, .5, .13, 0, 1, clay: true),
    _Line(.45, .5, .55, .5),
    _Line(.5, .45, .5, .55),
  ],
  QFlowFigure.followSave: [
    _Arc(.30, .50, .14, 0, 1),
    _Line(.30, .42, .30, .58),
    _Line(.22, .50, .38, .50),
    _Path([.60, .32, .60, .68, .68, .60, .76, .68, .76, .32, .60, .32], clay: true),
  ],
  QFlowFigure.emptyScope: [
    _Box(.16, .26, .68, .48, dash: true, round: .05),
    _Line(.36, .5, .64, .5, faint: true),
  ],
  QFlowFigure.widen: [
    _Box(.38, .38, .24, .24, dash: true, round: .04),
    _Line(.33, .50, .12, .50, clay: true),
    _Path([.18, .44, .12, .50, .18, .56], clay: true),
    _Line(.67, .50, .88, .50, clay: true),
    _Path([.82, .44, .88, .50, .82, .56], clay: true),
  ],
  QFlowFigure.rareTail: [
    _Path([.10, .78, .26, .74, .38, .40, .48, .26, .58, .40, .70, .72, .90, .78], smooth: true),
    _Line(.48, .24, .48, .80, faint: true, dash: true),
    _Line(.48, .66, .80, .66, clay: true),
    _Dot(.86, .76, r: 3.2),
  ],
  QFlowFigure.savedCount: [
    _Dot(.19, .34, r: 2.2),
    _Dot(.31, .34, r: 2.2),
    _Dot(.43, .34, r: 2.2),
    _Dot(.55, .34, r: 2.2),
    _Dot(.67, .34, r: 2.2),
    _Dot(.79, .34, r: 2.2),
    _Dot(.19, .50, r: 2.2),
    _Dot(.31, .50, clay: false, r: 2.2),
    _Dot(.43, .50, clay: false, r: 2.2),
    _Dot(.55, .50, clay: false, r: 2.2),
    _Dot(.67, .50, clay: false, r: 2.2),
    _Dot(.79, .50, clay: false, r: 2.2),
    _Dot(.19, .66, clay: false, r: 2.2),
    _Dot(.31, .66, clay: false, r: 2.2),
    _Dot(.43, .66, clay: false, r: 2.2),
    _Dot(.55, .66, clay: false, r: 2.2),
    _Dot(.67, .66, clay: false, r: 2.2),
    _Dot(.79, .66, clay: false, r: 2.2),
  ],
  QFlowFigure.solidSlots: [
    _Box(.12, .32, .20, .36, fill: .55, round: .08),
    _Box(.40, .32, .20, .36, fill: .55, round: .08),
    _Box(.68, .32, .20, .36, fill: .55, round: .08),
  ],
  QFlowFigure.openSlots: [
    _Box(.12, .32, .20, .36, fill: .55, round: .08),
    _Box(.40, .32, .20, .36, clay: true, round: .08),
    _Box(.68, .32, .20, .36, round: .08, dash: true),
  ],
  QFlowFigure.slotEditor: [
    _Box(.12, .18, .76, .64, round: .05),
    _Box(.20, .30, .60, .16, clay: true, round: .04),
    _Line(.27, .34, .27, .42, clay: true),
    _Box(.20, .60, .26, .12, round: .06),
    _Box(.54, .60, .26, .12, fill: .5, line: false, round: .06),
  ],
  QFlowFigure.yourVersion: [
    _Box(.14, .20, .52, .44, fill: .18, round: .05),
    _Box(.34, .36, .52, .44, clay: true, round: .05),
  ],
  QFlowFigure.quietField: [
    _Box(.12, .24, .76, .52, fill: .12, round: .05),
    _Path([.18, .70, .32, .66, .42, .40, .50, .32, .58, .40, .68, .66, .82, .70], smooth: true, faint: true),
  ],
  QFlowFigure.emptyOverlay: [
    _Box(.12, .24, .76, .52, fill: .10, line: false, round: .05),
    _Box(.26, .34, .48, .32, clay: true, dash: true, round: .04),
  ],
  QFlowFigure.matchupMarks: [
    _Arc(.24, .34, .09, 0, 1),
    _Arc(.76, .34, .09, 0, 1),
    _Line(.36, .34, .64, .34, faint: true),
    _Arc(.24, .66, .09, 0, 1, clay: true),
    _Arc(.76, .66, .09, 0, 1, clay: true),
    _Line(.36, .66, .64, .66, clay: true),
  ],
  QFlowFigure.runPanel: [
    _Box(.14, .18, .72, .64, round: .05),
    _Dot(.25, .33, r: 2.4),
    _Line(.33, .33, .76, .33),
    _Box(.25, .47, .51, .08, round: .04),
    _Box(.25, .47, .30, .08, clay: true, fill: .55, line: false, round: .04),
    _Line(.25, .67, .46, .67),
    _Line(.55, .67, .76, .67, faint: true),
  ],
  QFlowFigure.pausedQueue: [
    _Box(.12, .40, .16, .20, faint: true, round: .06),
    _Box(.33, .40, .16, .20, faint: true, round: .06),
    _Box(.54, .40, .16, .20, faint: true, round: .06),
    _Line(.78, .38, .78, .62, clay: true, heavy: true),
    _Line(.87, .38, .87, .62, clay: true, heavy: true),
  ],
  QFlowFigure.compareBaseline: [
    _Path([.14, .22, .86, .22, .86, .66, .46, .66, .30, .80, .33, .66, .14, .66, .14, .22]),
    _Path([.24, .58, .36, .56, .44, .34, .50, .30, .56, .34, .64, .56, .76, .58], smooth: true, clay: true),
  ],
  QFlowFigure.copyRequest: [
    _Box(.24, .20, .52, .64, round: .05),
    _Box(.40, .14, .20, .10, clay: true, fill: .55, line: false, round: .04),
    _Line(.32, .40, .68, .40, faint: true),
    _Line(.32, .54, .64, .54, faint: true),
    _Line(.32, .68, .58, .68, faint: true),
  ],
  QFlowFigure.guildTiles: [
    _Box(.10, .24, .24, .22, clay: true, fill: .45, line: false, round: .06),
    _Box(.38, .24, .24, .22, round: .06),
    _Line(.45, .35, .55, .35),
    _Box(.66, .24, .24, .22, fill: .35, line: false, round: .06),
    _Box(.10, .54, .24, .22, round: .06),
    _Line(.17, .65, .27, .65),
    _Box(.38, .54, .24, .22, round: .06),
    _Line(.45, .65, .55, .65),
    _Box(.66, .54, .24, .22, fill: .2, line: false, round: .06),
  ],
  QFlowFigure.dashTile: [
    _Box(.10, .30, .32, .40, round: .06),
    _Line(.19, .50, .33, .50, clay: true, heavy: true),
    _Line(.46, .46, .54, .46),
    _Line(.46, .54, .54, .54),
    _Line(.53, .40, .47, .60),
    _Box(.58, .30, .32, .40, round: .06),
    _Arc(.74, .50, .07, 0, 1),
  ],
  QFlowFigure.queueRow: [
    _Line(.14, .38, .64, .38),
    _Dot(.76, .38, r: 3.2),
    _Line(.14, .56, .38, .56, faint: true),
    _Line(.14, .72, .86, .72, faint: true),
  ],
  QFlowFigure.queueStates: [
    _Dot(.17, .5, clay: false, open: true, r: 4),
    _Dot(.39, .5, clay: false, open: true, r: 4),
    _Dot(.39, .5, r: 1.8),
    _Dot(.61, .5, r: 4),
    _Dot(.83, .5, clay: false, open: true, r: 4),
    _Line(.79, .56, .87, .44),
  ],
  QFlowFigure.openDetail: [
    _Box(.10, .36, .80, .28, round: .06),
    _Line(.18, .50, .60, .50),
    _Path([.70, .43, .77, .50, .70, .57], clay: true),
  ],
  QFlowFigure.brief: [
    _Path([.20, .18, .56, .18, .70, .32, .70, .82, .20, .82, .20, .18]),
    _Path([.56, .18, .56, .32, .70, .32]),
    _Line(.28, .42, .58, .42, clay: true, heavy: true),
    _Line(.28, .58, .60, .58, faint: true),
    _Line(.28, .70, .52, .70, faint: true),
  ],
  QFlowFigure.noResult: [
    _Path([.20, .18, .56, .18, .70, .32, .70, .82, .20, .82, .20, .18]),
    _Path([.56, .18, .56, .32, .70, .32]),
    _Box(.28, .40, .34, .18, clay: true, dash: true, round: .03),
    _Line(.28, .68, .56, .68, faint: true),
  ],
  QFlowFigure.doors: [
    _Box(.12, .20, .30, .62, round: .03),
    _Dot(.36, .52, clay: false, r: 1.8),
    _Box(.58, .20, .30, .62, faint: true, round: .03),
    _Path([.58, .20, .82, .27, .82, .76, .58, .82], clay: true),
  ],
  QFlowFigure.openReading: [
    _Path([.12, .30, .50, .38, .88, .30, .88, .74, .50, .82, .12, .74, .12, .30]),
    _Line(.5, .38, .5, .82),
    _Line(.20, .46, .42, .50, faint: true),
    _Line(.20, .58, .42, .62, faint: true),
    _Line(.58, .50, .80, .46, clay: true),
  ],
  QFlowFigure.closedDoor: [
    _Box(.22, .18, .40, .64, round: .03),
    _Dot(.54, .52, clay: false, r: 1.8),
    _Box(.62, .52, .20, .16, clay: true, fill: .55, line: false, round: .03),
    _Arc(.72, .52, .06, .75, .5, clay: true),
  ],
  QFlowFigure.terms: [
    _Box(.14, .18, .72, .64, round: .05),
    _Box(.24, .30, .08, .08, round: .02),
    _Line(.40, .34, .76, .34, faint: true),
    _Box(.24, .46, .08, .08, round: .02),
    _Line(.40, .50, .76, .50, faint: true),
    _Box(.24, .62, .08, .08, clay: true, round: .02),
    _Path([.25, .65, .28, .69, .33, .60], clay: true),
    _Line(.40, .66, .70, .66, faint: true),
  ],
  QFlowFigure.verdictTest: [
    _Line(.5, .30, .5, .78),
    _Line(.36, .78, .64, .78),
    _Line(.18, .34, .82, .26),
    _Dot(.5, .30, clay: false, r: 2),
    _Line(.18, .34, .18, .46),
    _Arc(.18, .46, .09, .25, .5),
    _Line(.82, .26, .82, .38, clay: true),
    _Arc(.82, .38, .09, .25, .5, clay: true),
  ],
  QFlowFigure.saveHere: [
    _Box(.30, .16, .40, .68, round: .08),
    _Line(.5, .30, .5, .58, clay: true),
    _Line(.5, .58, .42, .50, clay: true),
    _Line(.5, .58, .58, .50, clay: true),
    _Line(.42, .70, .58, .70, faint: true),
  ],
  QFlowFigure.evidenceTrail: [
    _Dot(.14, .70, clay: false, r: 2.4),
    _Line(.14, .70, .34, .50, clay: true),
    _Dot(.34, .50, clay: false, r: 2.4),
    _Line(.34, .50, .52, .56, clay: true),
    _Path([.58, .24, .80, .24, .88, .32, .88, .76, .58, .76, .58, .24]),
    _Line(.64, .44, .80, .44, faint: true),
    _Line(.64, .58, .80, .58, faint: true),
  ],
  QFlowFigure.researchBrief: [
    _Path([.16, .16, .50, .16, .62, .28, .62, .78, .16, .78, .16, .16]),
    _Path([.50, .16, .50, .28, .62, .28]),
    _Line(.24, .38, .52, .38, faint: true),
    _Line(.24, .50, .44, .50, faint: true),
    _Arc(.64, .62, .11, 0, 1, clay: true),
    _Line(.72, .70, .84, .82, clay: true),
  ],
  QFlowFigure.goals: [
    _Line(.12, .26, .42, .26),
    _Box(.50, .22, .38, .08, round: .04),
    _Line(.12, .50, .42, .50),
    _Box(.50, .46, .38, .08, round: .04),
    _Line(.12, .74, .42, .74),
    _Box(.50, .70, .38, .08, round: .04, dash: true),
  ],
  QFlowFigure.emptyTrack: [
    _Line(.12, .34, .46, .34),
    _Box(.12, .48, .64, .10, round: .05),
    _Line(.84, .38, .84, .68, clay: true, dash: true),
  ],
  QFlowFigure.fieldSides: [
    _Line(.5, .14, .5, .86),
    _Path([.08, .22, .30, .34, .5, .46], smooth: true, faint: true),
    _Path([.08, .48, .30, .49, .5, .5], smooth: true, faint: true),
    _Path([.08, .78, .30, .64, .5, .54], smooth: true, faint: true),
    _Path([.92, .26, .70, .37, .5, .47], smooth: true, clay: true),
    _Path([.92, .52, .70, .51, .5, .5], smooth: true, clay: true),
    _Path([.92, .80, .70, .65, .5, .53], smooth: true, clay: true),
  ],
  QFlowFigure.litPaths: [
    _Path([.10, .34, .30, .28, .50, .36, .70, .30, .90, .34], smooth: true, faint: true),
    _Path([.10, .46, .30, .40, .50, .48, .70, .42, .90, .46], smooth: true, faint: true),
    _Path([.10, .60, .30, .54, .50, .62, .70, .56, .90, .60], smooth: true, clay: true),
    _Path([.10, .72, .30, .66, .50, .74, .70, .68, .90, .72], smooth: true, clay: true),
  ],
  QFlowFigure.bigShare: [
    _Line(.16, .38, .66, .38, heavy: true),
    _Line(.16, .54, .56, .54, faint: true),
    _Box(.16, .68, .68, .08, round: .04),
    _Box(.16, .68, .44, .08, clay: true, fill: .7, line: false, round: .04),
  ],
  QFlowFigure.hatchFew: [
    _Box(.16, .24, .68, .52, round: .04),
    _Line(.22, .70, .36, .30, clay: true),
    _Line(.36, .70, .50, .30, clay: true),
    _Line(.50, .70, .64, .30, clay: true),
    _Line(.64, .70, .78, .30, clay: true),
  ],
  QFlowFigure.pointCount: [
    _Path([.26, .30, .26, .68, .35, .59, .42, .74, .48, .71, .41, .57, .52, .56, .26, .30]),
    _Box(.52, .18, .36, .16, clay: true, fill: .3, round: .06),
    _Line(.58, .26, .80, .26, clay: true),
  ],
  QFlowFigure.fanLines: [
    _Line(.36, .18, .36, .84, faint: true, dash: true),
    _Line(.60, .18, .60, .84, faint: true, dash: true),
    _Path([.12, .5, .36, .42, .60, .36, .88, .24], smooth: true),
    _Path([.12, .5, .36, .50, .60, .52, .88, .48], smooth: true, faint: true),
    _Path([.12, .5, .36, .58, .60, .64, .88, .72], smooth: true, faint: true),
    _Path([.12, .5, .36, .46, .60, .44, .88, .36], smooth: true, clay: true),
    _Dot(.12, .5, clay: false, r: 2.6),
  ],
  QFlowFigure.homeAbove: [
    _Box(.12, .22, .76, .28, clay: true, fill: .22, line: false, round: 0),
    _Box(.12, .50, .76, .28, fill: .10, line: false, round: 0),
    _Line(.12, .50, .88, .50),
    _Path([.24, .40, .30, .30, .36, .40], clay: true),
  ],
  QFlowFigure.typicalLine: [
    _Path([.12, .5, .36, .52, .60, .57, .88, .56], dash: true),
    _Path([.12, .5, .36, .43, .60, .45, .88, .36], clay: true),
    _Dot(.36, .43, r: 2.2),
    _Dot(.60, .45, r: 2.2),
    _Dot(.88, .36, r: 2.2),
  ],
  QFlowFigure.shapeSide: [
    _Line(.40, .18, .40, .82),
    _Box(.40, .22, .16, .07, fill: .5, line: false, round: .02),
    _Box(.40, .31, .30, .07, fill: .5, line: false, round: .02),
    _Box(.40, .40, .44, .07, fill: .5, line: false, round: .02),
    _Box(.40, .49, .36, .07, fill: .5, line: false, round: .02),
    _Box(.40, .58, .24, .07, fill: .5, line: false, round: .02),
    _Box(.40, .67, .12, .07, fill: .5, line: false, round: .02),
    _Box(.40, .40, .24, .07, clay: true, fill: .85, line: false, round: .02),
    _Box(.40, .49, .16, .07, clay: true, fill: .85, line: false, round: .02),
  ],
  QFlowFigure.dragWindow: [
    _Path([.12, .5, .36, .42, .62, .34, .88, .26], smooth: true, faint: true),
    _Path([.12, .5, .36, .50, .62, .48, .88, .50], smooth: true),
    _Path([.12, .5, .36, .60, .62, .68, .88, .76], smooth: true, faint: true),
    _Line(.62, .38, .62, .58, clay: true, heavy: true),
    _Line(.56, .38, .68, .38, clay: true),
    _Line(.56, .58, .68, .58, clay: true),
  ],
  QFlowFigure.pctRank: [
    _Line(.5, .16, .5, .84),
    _Line(.44, .16, .56, .16),
    _Line(.46, .50, .54, .50),
    _Line(.44, .84, .56, .84),
    _Dot(.5, .28, r: 3.4),
    _Line(.58, .28, .80, .28, clay: true),
  ],
  QFlowFigure.densityCurve: [
    _Line(.10, .78, .90, .78),
    _Path([.10, .78, .28, .74, .40, .44, .50, .26, .60, .44, .72, .74, .90, .78], smooth: true),
    _Line(.30, .77, .30, .72, faint: true),
    _Line(.40, .77, .40, .46, faint: true),
    _Line(.50, .77, .50, .30, faint: true),
    _Line(.60, .77, .60, .46, faint: true),
    _Line(.70, .77, .70, .70, faint: true),
  ],
  QFlowFigure.lineAcross: [
    _Line(.10, .74, .90, .74),
    _Path([.10, .74, .28, .70, .40, .42, .50, .26, .60, .42, .72, .70, .90, .74], smooth: true, faint: true),
    _Line(.62, .18, .62, .80, clay: true),
    _Path([.50, .14, .46, .18, .50, .22], clay: true),
    _Path([.74, .14, .78, .18, .74, .22], clay: true),
    _Line(.46, .18, .78, .18, clay: true),
  ],
  QFlowFigure.savedNow: [
    _Line(.12, .36, .46, .36, faint: true),
    _Line(.56, .36, .68, .36),
    _Line(.76, .36, .88, .36, clay: true),
    _Line(.12, .52, .40, .52, faint: true),
    _Line(.56, .52, .68, .52),
    _Line(.76, .52, .88, .52, clay: true),
    _Line(.12, .68, .44, .68, faint: true),
    _Line(.56, .68, .68, .68),
    _Line(.76, .68, .88, .68, clay: true),
  ],
  QFlowFigure.clockMark: [
    _Arc(.5, .5, .26, 0, 1),
    _Line(.5, .5, .5, .32),
    _Line(.5, .5, .64, .58, clay: true),
    _Dot(.5, .5, clay: false, r: 1.8),
  ],
  QFlowFigure.rangeShare: [
    _Box(.12, .46, .76, .08, round: .04),
    _Box(.34, .46, .30, .08, clay: true, fill: .7, line: false, round: .04),
    _Line(.34, .36, .34, .64, clay: true),
    _Line(.64, .36, .64, .64, clay: true),
  ],
  QFlowFigure.coreBars: [
    _Box(.14, .60, .08, .16, fill: .5, line: false, round: .02),
    _Box(.25, .44, .08, .32, fill: .5, line: false, round: .02),
    _Box(.36, .30, .08, .46, fill: .5, line: false, round: .02),
    _Box(.47, .24, .08, .52, fill: .5, line: false, round: .02),
    _Box(.58, .34, .08, .42, fill: .5, line: false, round: .02),
    _Box(.69, .48, .08, .28, fill: .5, line: false, round: .02),
    _Box(.80, .62, .08, .14, fill: .5, line: false, round: .02),
    _Line(.12, .78, .90, .78),
    _Path([.14, .84, .14, .88, .88, .88, .88, .84], clay: true),
  ],
  QFlowFigure.insideBars: [
    _Box(.14, .58, .08, .20, fill: .3, line: false, round: .02),
    _Box(.25, .42, .08, .36, fill: .3, line: false, round: .02),
    _Box(.36, .28, .08, .50, fill: .3, line: false, round: .02),
    _Box(.47, .22, .08, .56, fill: .3, line: false, round: .02),
    _Box(.58, .32, .08, .46, fill: .3, line: false, round: .02),
    _Box(.69, .46, .08, .32, fill: .3, line: false, round: .02),
    _Box(.58, .52, .08, .26, clay: true, fill: .85, line: false, round: .02),
    _Box(.69, .58, .08, .20, clay: true, fill: .85, line: false, round: .02),
    _Line(.12, .78, .90, .78),
  ],
  QFlowFigure.medianTick: [
    _Box(.14, .60, .08, .16, fill: .3, line: false, round: .02),
    _Box(.25, .44, .08, .32, fill: .3, line: false, round: .02),
    _Box(.36, .30, .08, .46, fill: .3, line: false, round: .02),
    _Box(.58, .34, .08, .42, fill: .3, line: false, round: .02),
    _Box(.69, .48, .08, .28, fill: .3, line: false, round: .02),
    _Line(.12, .76, .90, .76),
    _Line(.51, .16, .51, .84, clay: true),
  ],
  QFlowFigure.weekScale: [
    _Line(.12, .44, .88, .44),
    _Box(.40, .30, .06, .14, fill: .5, line: false, round: .02),
    _Box(.48, .22, .06, .22, fill: .5, line: false, round: .02),
    _Box(.56, .32, .06, .12, fill: .5, line: false, round: .02),
    _Line(.12, .78, .88, .78),
    _Box(.20, .66, .06, .12, clay: true, fill: .7, line: false, round: .02),
    _Box(.28, .58, .06, .20, clay: true, fill: .7, line: false, round: .02),
    _Box(.36, .68, .06, .10, clay: true, fill: .7, line: false, round: .02),
  ],
};

/// The one guide every page's title-row ⓘ opens on compact: how Quantlay
/// works, six steps with one figure each, closed by its own action.
/// The one guide every page's top-level "How it works" opens: the same
/// six steps everywhere.
const quantlayGuideRows = [
  QCompactGuideRow(
    figure: QFlowFigure.pick,
    title: 'Pick the game',
    copy: 'A matchup from the week, or one you arrived on.',
  ),
  QCompactGuideRow(
    figure: QFlowFigure.assume,
    title: 'Say what you are assuming',
    copy: 'Who plays, what the weather does, which roster.',
  ),
  QCompactGuideRow(
    figure: QFlowFigure.claim,
    title: 'Make a claim',
    copy: 'A sentence that can come out true or false.',
  ),
  QCompactGuideRow(
    figure: QFlowFigure.count,
    title: 'Read the count',
    copy: 'The population is counted. Nothing is estimated.',
  ),
  QCompactGuideRow(
    figure: QFlowFigure.keep,
    title: 'Keep it',
    copy: 'Saved, sealed with the run it was read from.',
  ),
  QCompactGuideRow(
    figure: QFlowFigure.settle,
    title: 'Watch it settle',
    copy: 'True or false against the final, beside what you read.',
  ),
];

/// Illustrated help shares the same rows: a compact sheet, or a centred
/// desktop modal. Page entry points do not choose a separate treatment.
Future<void> showQuantlayInfoGuide(
  BuildContext context, {
  required String title,
  required List<QCompactGuideRow> rows,
}) {
  assert(rows.every((row) => row.figure != null));
  if (QCompact.of(context)) {
    return showQCompactSheet<void>(
      context,
      label: title,
      fit: true,
      child: Builder(
        builder: (sheet) => QCompactGuideSheet(
          title: title,
          action: 'Got it',
          onDone: () => Navigator.of(sheet, rootNavigator: true).pop(),
          rows: rows,
        ),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierLabel: 'Close the guide',
    builder: (dialog) => Dialog(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: QuantlayInfoTokens.modalMaxWidth,
        ),
        child: SingleChildScrollView(
          padding: context.qlSpacing.sheetPadding,
          child: QCompactGuideSheet(
            title: title,
            action: 'Got it',
            onDone: () => Navigator.of(dialog).pop(),
            rows: rows,
          ),
        ),
      ),
    ),
  );
}

/// Manual info triggers share the guide's illustrated list treatment.
class QInfoButton extends StatelessWidget {
  const QInfoButton({
    super.key,
    required this.title,
    required this.rows,
    this.tooltip,
  });
  final String title;
  final List<QCompactGuideRow> rows;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip ?? 'How to read: $title',
    visualDensity: VisualDensity.compact,
    onPressed: QInfoScope.enabledOf(context)
        ? () => showQuantlayInfoGuide(context, title: title, rows: rows)
        : null,
    icon: const Icon(Icons.info_outline, size: QuantlayInfoTokens.iconSize),
  );
}

Future<void> showQuantlayGuide(BuildContext context) => showQuantlayInfoGuide(
  context,
  title: 'How Quantlay works',
  rows: quantlayGuideRows,
);

// Preserve existing entry points without forcing a bottom sheet on desktop.
Future<void> showQuantlayGuideSheet(BuildContext context) =>
    showQuantlayGuide(context);

/// One row of the guide sheet: a drawn figure in its tile, the step, one line.
class QCompactGuideRow {
  const QCompactGuideRow({
    required this.title,
    required this.copy,
    this.figure,
  });
  final String title, copy;
  final QFlowFigure? figure;
}

/// The guide sheet's content: a title, the rows, and the one action that
/// closes it. The sheet itself comes from [showQCompactSheet].
class QCompactGuideSheet extends StatelessWidget {
  const QCompactGuideSheet({
    super.key,
    this.title,
    required this.rows,
    required this.action,
    required this.onDone,
  });
  final String? title, action;
  final List<QCompactGuideRow> rows;
  final VoidCallback onDone;
  static const figureTile = QuantlayInfoTokens.figureTile;
  @override
  Widget build(BuildContext context) {
    final surfaces = QuantlaySurfaces.of(context);
    final accent = QuantlayCarouselTheme.of(context).edge;
    return Column(
      key: const ValueKey('compact-guide-sheet'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          Text(title!, style: context.qlType.headline),
          const SizedBox(height: QCompact.gap),
        ],
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: QCompact.gap),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (row.figure != null) ...[
                  Semantics(
                    image: true,
                    label: row.title,
                    child: Container(
                      width: figureTile,
                      height: figureTile,
                      decoration: BoxDecoration(
                        color: surfaces.band,
                        borderRadius: BorderRadius.circular(
                          surfaces.radius(QSurfaceRole.well),
                        ),
                      ),
                      child: CustomPaint(
                        painter: QFlowFigurePainter(
                          row.figure!,
                          context.qlColors.chartContext,
                          accent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: QuantlayInfoTokens.figureGap),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(row.title, style: context.qlText.titleMedium),
                      const SizedBox(height: QuantlayInfoTokens.textGap),
                      Text(row.copy, style: context.qlType.body),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: QCompact.gap),
        if (action != null)
          SizedBox(
            height: QCompact.touch,
            child: FilledButton(
              key: const ValueKey('compact-guide-done'),
              onPressed: onDone,
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, QCompact.touch),
              ),
              child: Text(action!),
            ),
          ),
      ],
    );
  }
}

/// The week finder's search, for the phone top bar's search mark. The finder
/// in front (the week rail on the page the reader is on) sets how its sheet
/// opens and clears it when it leaves, so the mark shows only while there is
/// a week to search.
abstract final class QCompactFinder {
  static final open = ValueNotifier<VoidCallback?>(null);

  /// The week's lines in the finder's sheet: the shell sets how their
  /// results are built for the reader's words, and [pop] closes the sheet
  /// before a result opens its line (the finder reads no reading itself).
  static final props =
      ValueNotifier<Widget Function(String query, VoidCallback pop)?>(null);
}

/// Keeps a finder's hold on the top bar's search mark while its rail is
/// hidden but its page is the one showing: the landing page sets the rail
/// aside and still searches the week.
class QCompactFinderKeep extends InheritedWidget {
  const QCompactFinderKeep({
    super.key,
    required this.keep,
    required super.child,
  });
  final bool keep;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QCompactFinderKeep>()?.keep ??
      false;

  @override
  bool updateShouldNotify(QCompactFinderKeep old) => keep != old.keep;
}

/// Whether the shell's dock currently carries the mini bar, so the bottom
/// reserve of every viewport matches what floats over it.
class QCompactDockPresence extends InheritedWidget {
  const QCompactDockPresence({
    super.key,
    required this.miniBar,
    this.chrome,
    this.pageMoves,
    required super.child,
  });
  final bool miniBar;

  /// The page's own scroll as the shell hears it: it ticks each time the
  /// reader starts moving the page, by finger, wheel or trackpad, so what
  /// sits above the page (the finder's line of games) can step aside while
  /// the page moves. A scroll the page makes by itself does not count.
  final Listenable? pageMoves;

  /// Whether a notification from the page's own scroll is the reader
  /// setting it moving: a new user scroll direction, which a drag and a
  /// wheel both report and a jump or an animation never does.
  static bool readerMoves(ScrollNotification n) =>
      n is UserScrollNotification && n.direction != ScrollDirection.idle;

  static Listenable? pageMovesOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<QCompactDockPresence>()
      ?.pageMoves;

  /// Whether the dock is on screen, which the pages' own scroll moves.
  final QCompactChrome? chrome;

  static QCompactChrome? chromeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<QCompactDockPresence>()
      ?.chrome;

  /// Whether the page carries the compact dock: at this width the dock is
  /// the one navigation, so the header drops its row of marks.
  static bool present(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QCompactDockPresence>() !=
      null;
  static bool miniBarOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<QCompactDockPresence>()
          ?.miniBar ??
      true;
  @override
  bool updateShouldNotify(QCompactDockPresence old) =>
      old.miniBar != miniBar ||
      old.chrome != chrome ||
      old.pageMoves != pageMoves;
}

/// A scroller that never rests between two items: a release or a fling
/// lands on the nearest item boundary, in the direction of travel.
class QCompactSnapPhysics extends ScrollPhysics {
  const QCompactSnapPhysics({required this.extent, super.parent});
  final double extent;
  @override
  QCompactSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      QCompactSnapPhysics(extent: extent, parent: buildParent(ancestor));
  double _target(ScrollMetrics position, double velocity) {
    var item = position.pixels / extent;
    if (velocity < -toleranceFor(position).velocity) {
      item -= .5;
    } else if (velocity > toleranceFor(position).velocity) {
      item += .5;
    }
    return (item.roundToDouble() * extent).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final target = _target(position, velocity);
    if (target == position.pixels) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: toleranceFor(position),
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// Three pixels of a second surface at the bottom edge of a card: something
/// is behind this, and pressing brings it forward. Never on a card that pages.
class QCompactLeaf extends StatelessWidget {
  const QCompactLeaf({
    super.key,
    required this.child,
    this.radius = QCompact.radius,
  });
  final Widget child;
  final double radius;
  static const height = 3.0;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        ColoredBox(
          color: QuantlaySurfaces.of(context).band,
          child: const SizedBox(height: height),
        ),
      ],
    ),
  );
}

/// A countable set of peers: horizontal, snapped, one page per swipe. The
/// page is the block's width less the peek and the gap (306 at 390); the
/// next page shows 40 at the right edge, cut by the block's edge; the rail
/// beneath is the control for anyone not swiping, its segments sized evenly
/// because the pages are. Every page is the height of the tallest. The
/// position is the caller's, so it survives leaving and returning and resets
/// when the caller's key changes. No hints, no arrows.
class QCompactPager extends StatefulWidget {
  const QCompactPager({
    super.key,
    required this.pages,
    required this.labels,
    this.index = 0,
    this.onIndex,
  });
  final List<Widget> pages;
  final List<String> labels;
  final int index;
  final ValueChanged<int>? onIndex;
  static const peek = 40.0, gap = 8.0;
  static const motion = Duration(milliseconds: 240);
  @override
  State<QCompactPager> createState() => _QCompactPagerState();
}

class _QCompactPagerState extends State<QCompactPager> {
  final scroll = ScrollController();
  final contentKeys = <int, GlobalKey>{};
  double? tallest;
  double extent = 0;
  int shown = 0;

  @override
  void initState() {
    super.initState();
    shown = widget.index;
    scroll.addListener(scrolled);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      measure();
      if (shown > 0 && scroll.hasClients)
        scroll.jumpTo(
          (shown * extent).clamp(0.0, scroll.position.maxScrollExtent),
        );
    });
  }

  @override
  void didUpdateWidget(covariant QCompactPager old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && widget.index != shown) go(widget.index);
    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
  }

  @override
  void dispose() {
    scroll.removeListener(scrolled);
    scroll.dispose();
    super.dispose();
  }

  void measure() {
    if (!mounted) return;
    var max = 0.0;
    for (final key in contentKeys.values) {
      final box = key.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize) max = math.max(max, box.size.height);
    }
    if (max > 0 && max != tallest) setState(() => tallest = max);
  }

  void scrolled() {
    if (!scroll.hasClients || extent <= 0) return;
    final next = (scroll.offset / extent).round().clamp(
      0,
      widget.pages.length - 1,
    );
    if (next != shown) {
      setState(() => shown = next);
      widget.onIndex?.call(next);
    }
  }

  void go(int index) {
    if (!scroll.hasClients) return;
    final target = (index.clamp(0, widget.pages.length - 1) * extent).clamp(
      0.0,
      scroll.position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(target);
    } else {
      scroll.animateTo(
        target,
        duration: QCompactPager.motion,
        curve: QuantlayMotion.standardCurve,
      );
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final pageWidth = width - QCompactPager.peek - QCompactPager.gap;
      extent = pageWidth + QCompactPager.gap;
      final card = context.qlSpacing.cardPadding;
      final surfaces = QuantlaySurfaces.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            key: const ValueKey('compact-pager'),
            controller: scroll,
            scrollDirection: Axis.horizontal,
            physics: QCompactSnapPhysics(extent: extent),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, page) in widget.pages.indexed) ...[
                  if (i > 0) const SizedBox(width: QCompactPager.gap),
                  Semantics(
                    container: true,
                    label: i < widget.labels.length
                        ? '${widget.labels[i]}. Page ${i + 1} of ${widget.pages.length}'
                        : null,
                    child: SizedBox(
                      width: pageWidth,
                      height: tallest == null ? null : tallest! + card.vertical,
                      child: Material(
                        key: ValueKey('compact-page-$i'),
                        color: surfaces.sheet,
                        borderRadius: BorderRadius.circular(QCompact.radius),
                        clipBehavior: Clip.antiAlias,
                        child: Padding(
                          padding: card,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: KeyedSubtree(
                              key: contentKeys.putIfAbsent(i, GlobalKey.new),
                              child: page,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: QCompact.gap),
          // The rail: one segment per page, evenly sized, the shown one in ink.
          Semantics(
            container: true,
            label: 'Pages',
            child: Row(
              spacing: 4,
              children: [
                for (var i = 0; i < widget.pages.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == shown,
                      label: i < widget.labels.length
                          ? widget.labels[i]
                          : 'Page ${i + 1}',
                      child: InkWell(
                        key: ValueKey('compact-pager-rail-$i'),
                        onTap: () => go(i),
                        child: SizedBox(
                          height: QCompact.touch,
                          child: Center(
                            child: AnimatedContainer(
                              duration: QCompactPager.motion,
                              height: 4,
                              decoration: BoxDecoration(
                                color: i == shown
                                    ? context.qlScheme.onSurface
                                    : context.qlScheme.outlineVariant,
                                borderRadius: BorderRadius.circular(2),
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
        ],
      );
    },
  );
}

/// A list that ends shows all of it and lets the page scroll, however long
/// it is: a bounded list in its own scroll container hides how long it is
/// and traps the page's scroll on it. Only a list with no natural end, one
/// that would push whatever must sit below it out of reach, takes a window,
/// and then a window of at least six rows, never a peephole, with the node
/// rail that says how much is there. The counts are the theme's
/// ([QuantlayListTheme.showWhole], [QuantlayListTheme.window]).
class QCompactScrollWindow extends StatelessWidget {
  const QCompactScrollWindow({
    super.key,
    required this.count,
    required this.rowExtent,
    required this.child,
    this.unbounded = false,
    this.longest,
  });
  final int count;
  final double rowExtent;
  final Widget child;

  /// The list has no natural end. A bounded list never scrolls on its own.
  final bool unbounded;

  /// How many rows an unbounded list shows in the page's flow before what
  /// follows it would be pushed out of reach: the theme's
  /// [QuantlayListTheme.showWhole] unless a call site sets it to what
  /// actually needs to sit below it.
  final int? longest;
  @override
  Widget build(BuildContext context) {
    final lists = QuantlayListTheme.of(context);
    if (!unbounded ||
        count <= (longest ?? lists.showWhole) ||
        !QCompact.of(context)) {
      return child;
    }
    return SizedBox(
      key: const ValueKey('compact-scroll-window'),
      height: rowExtent * lists.window,
      child: QScrollField(
        axis: Axis.vertical,
        expression: QScrollExpression.nodes,
        extent: 20,
        jumps: true,
        offsets: [for (var i = 0; i < count; i++) i * rowExtent],
        child: SingleChildScrollView(primary: false, child: child),
      ),
    );
  }
}

/// The scene variant of the hero: the scene is the top of the card, then the
/// headline, the number with its meta, and the one action. The card is exactly
/// as tall as that content; it never fills or distributes space.
class QCompactSceneHero extends StatelessWidget {
  const QCompactSceneHero({
    super.key,
    this.scene,
    required this.headline,
    required this.action,
    required this.onPressed,
    this.number,
    this.meta,
    this.pending,
    this.figure,
    this.chip,
    this.height = sceneHeight,
  });
  /// The scene band on top; a card without one opens on its headline.
  final Widget? scene;

  /// The number row's place while its figures are on their way: the page's
  /// still line at the row's own height, never a dash or a sentence standing
  /// in for a figure. The number, once it lands, takes the place.
  final Widget? pending;

  /// A card's one chip, beside its headline: a settled result's provenance
  /// tier on What happened. Without one the headline takes the row.
  final Widget? chip;

  /// The scene band's height; the game scene is 132, a result band 96.
  final double height;

  /// An existing figure of the block (a small chart) between the headline and
  /// the number row.
  final Widget? figure;
  final String headline, action;
  final String? number, meta;

  /// None while there is nothing yet for the action to open.
  final VoidCallback? onPressed;
  static const sceneHeight = 132.0;
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: Container(
      key: const ValueKey('compact-hero'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: QuantlaySurfaces.of(context).sheet,
        borderRadius: BorderRadius.circular(QCompact.radius),
        boxShadow: QuantlaySurfaces.of(context).shadowOf(QSurfaceRole.sheet),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (scene case final scene?)
            SizedBox(
              key: const ValueKey('compact-scene-band'),
              height: height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(QCompact.radius),
                  boxShadow: QuantlaySurfaces.of(context)
                      .shadowOf(QSurfaceRole.sheet),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(QCompact.radius),
                  child: scene,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QCompact.padding,
              16,
              QCompact.padding,
              QCompact.padding,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (chip == null)
                  Text(
                    headline,
                    style: QCompact.headline(context),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: QCompact.gap,
                    children: [
                      Expanded(
                        child: Text(
                          headline,
                          style: QCompact.headline(context),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      chip!,
                    ],
                  ),
                if (figure != null) ...[
                  const SizedBox(height: QCompact.gap),
                  figure!,
                ],
                if (number != null) ...[
                  const SizedBox(height: QCompact.gap),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    spacing: 10,
                    children: [
                      Text(number!, style: QCompact.number(context)),
                      if (meta != null)
                        Expanded(
                          child: Text(
                            meta!,
                            style: QCompact.meta(context),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ] else if (pending != null) ...[
                  const SizedBox(height: QCompact.gap),
                  pending!,
                ],
                const SizedBox(height: QCompact.gap),
                SizedBox(
                  height: QCompact.touch,
                  child: FilledButton(
                    onPressed: onPressed,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, QCompact.touch),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: Text(
                      action,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Which secondary block is open on a page: one at a time, remembered for the
/// same game in the same session, forgotten when the game or the page changes.
class QCompactSections extends ChangeNotifier {
  String? open, scope;

  /// The rows in page order with their header and row boxes, so the pinned
  /// header can find the open one and the one after it; and which rows have
  /// been opened on this game, so their content stays mounted.
  final ids = <String>[];
  final headers = <String, GlobalKey>{};
  final rows = <String, GlobalKey>{};
  final opened = <String>{};
  void register(String id, GlobalKey header, GlobalKey row) {
    if (!ids.contains(id)) ids.add(id);
    headers[id] = header;
    rows[id] = row;
  }

  void unregister(String id) {
    ids.remove(id);
    headers.remove(id);
    rows.remove(id);
  }

  void toggle(String id) {
    open = open == id ? null : id;
    if (open != null) opened.add(open!);
    notifyListeners();
  }

  void reset([String? next]) {
    if (next == scope) return;
    scope = next;
    opened.clear();
    if (open != null) {
      open = null;
      notifyListeners();
    }
  }
}

/// The open section's header, pinned beneath the chrome while its body is in
/// view. Over the first 40 of its exit it condenses from 56 to 44, kicker and
/// summary on one line with a hairline beneath; the next section's header
/// pushes it up and takes its place; scrolling back unpins it. Open state
/// never changes here. Tapping it brings the section's own header back.
class QCompactPinnedSectionHeader extends StatefulWidget {
  const QCompactPinnedSectionHeader({
    super.key,
    required this.sections,
    required this.controller,
    this.top = 0,
    this.left = 0,
  });
  final QCompactSections sections;
  final ScrollController controller;

  /// The pin line beneath the chrome: the collapsed title's height when it
  /// is showing, else 0.
  final double top, left;
  static const exit = 40.0, condensed = 44.0;
  @override
  State<QCompactPinnedSectionHeader> createState() =>
      _QCompactPinnedSectionHeaderState();
}

class _QCompactPinnedSectionHeaderState
    extends State<QCompactPinnedSectionHeader> {
  String? id;
  double height = QCompact.sectionRow, push = 0;
  bool shown = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(measure);
    widget.sections.addListener(measure);
    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
  }

  @override
  void didUpdateWidget(covariant QCompactPinnedSectionHeader old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(measure);
      widget.controller.addListener(measure);
    }
    if (old.sections != widget.sections) {
      old.sections.removeListener(measure);
      widget.sections.addListener(measure);
    }
    if (old.top != widget.top) measure();
  }

  @override
  void dispose() {
    widget.controller.removeListener(measure);
    widget.sections.removeListener(measure);
    super.dispose();
  }

  double? top(GlobalKey? key, double pixels) {
    final box = key?.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return null;
    return viewport.getOffsetToReveal(box, 0).offset - pixels;
  }

  void measure() {
    if (!mounted || !widget.controller.hasClients) return;
    final s = widget.sections;
    final open = s.open;
    var nextShown = false, nextHeight = QCompact.sectionRow, nextPush = 0.0;
    if (open != null) {
      final pixels = widget.controller.position.pixels;
      final headerTop = top(s.headers[open], pixels);
      final rowBox = s.rows[open]?.currentContext?.findRenderObject();
      final rowTop = top(s.rows[open], pixels);
      if (headerTop != null && rowTop != null && rowBox is RenderBox) {
        final rowBottom = rowTop + rowBox.size.height;
        final line = widget.top;
        if (headerTop < line && rowBottom > line) {
          nextShown = true;
          final t = ((line - headerTop) / QCompactPinnedSectionHeader.exit)
              .clamp(0.0, 1.0);
          // Whole pixels: the header condenses over 40 of scroll, so most
          // ticks leave its height where it was.
          nextHeight =
              (QCompact.sectionRow +
                      (QCompactPinnedSectionHeader.condensed -
                              QCompact.sectionRow) *
                          t)
                  .roundToDouble();
          // The row's own end, or the next header, pushes the pinned header up.
          var limit = rowBottom;
          final index = s.ids.indexOf(open);
          if (index >= 0 && index + 1 < s.ids.length) {
            final nextTop = top(s.headers[s.ids[index + 1]], pixels);
            if (nextTop != null) limit = math.min(limit, nextTop);
          }
          nextPush = math.min(0.0, limit - (line + nextHeight)).roundToDouble();
        }
      }
    }
    if (nextShown != shown ||
        nextHeight != height ||
        nextPush != push ||
        open != id) {
      setState(() {
        shown = nextShown;
        height = nextHeight;
        push = nextPush;
        id = open;
      });
    }
  }

  void reveal() {
    final open = widget.sections.open;
    if (open == null || !widget.controller.hasClients) return;
    final headerTop = top(
      widget.sections.headers[open],
      widget.controller.position.pixels,
    );
    if (headerTop == null) return;
    final target = (widget.controller.position.pixels + headerTop - widget.top)
        .clamp(
          widget.controller.position.minScrollExtent,
          widget.controller.position.maxScrollExtent,
        );
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.controller.jumpTo(target);
    } else {
      widget.controller.animateTo(
        target,
        duration: const Duration(milliseconds: 240),
        curve: QuantlayMotion.standardCurve,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = id;
    if (!shown || open == null)
      return const Positioned(
        top: 0,
        left: 0,
        width: 0,
        height: 0,
        child: SizedBox.shrink(),
      );
    final headerContext = widget.sections.headers[open]?.currentContext;
    final row = headerContext
        ?.findAncestorWidgetOfExactType<QCompactSectionRow>();
    if (row == null)
      return const Positioned(
        top: 0,
        left: 0,
        width: 0,
        height: 0,
        child: SizedBox.shrink(),
      );
    final card = context.qlSpacing.cardPadding;
    return Positioned(
      top: widget.top + push,
      left: widget.left + QCompact.margin,
      right: QCompact.margin,
      height: height,
      child: Semantics(
        button: true,
        label: row.summary == null
            ? row.kicker
            : '${row.kicker}. ${row.summary}',
        // Its own layer: the pinned header moves over the page without
        // re-recording the page beneath it.
        child: RepaintBoundary(
          child: Material(
            key: ValueKey('compact-pinned-section-$open'),
            color: QuantlaySurfaces.of(context).sheet,
            clipBehavior: Clip.antiAlias,
            // The sheet's tone over the page sets it apart: no rule.
            child: InkWell(
              onTap: reveal,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: card.left),
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.kicker,
                          style: context.qlType.kicker,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (row.summary != null) ...[
                        const SizedBox(width: QCompact.gap),
                        Flexible(
                          child: Text(
                            row.summary!,
                            style: context.qlType.metadata,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The collapsed form of a secondary block: a 56 header that is the whole
/// target, the block's kicker left, a number the block already renders right,
/// the existing disclosure glyph; the block's own content beneath, inside the
/// same surface, when open. The header never moves while the body animates.
class QCompactSectionRow extends StatefulWidget {
  const QCompactSectionRow({
    super.key,
    required this.id,
    required this.kicker,
    required this.sections,
    required this.child,
    this.summary,
    this.keepAlive = false,
    this.padding,
  });
  final String id, kicker;
  final String? summary;
  final QCompactSections sections;
  final Widget child;

  /// Keeps the block mounted while collapsed, for a block whose summary value
  /// comes from data the block itself loads.
  final bool keepAlive;

  /// The body's inset; by default the theme's card padding, shared with
  /// every card on the page, with no top because the header sits above.
  final EdgeInsets? padding;
  @override
  State<QCompactSectionRow> createState() => _QCompactSectionRowState();
}

class _QCompactSectionRowState extends State<QCompactSectionRow> {
  final headerKey = GlobalKey(), rowKey = GlobalKey();
  bool get open => widget.sections.open == widget.id;

  /// The body is built ahead of the reader: within 1.5 screens of the
  /// viewport its content mounts offstage so its data is already there when
  /// the row opens; once opened it stays mounted until it is 3 screens away.
  /// Reopening a mounted body never fetches again.
  ScrollPosition? position;
  bool bodyMounted = false;
  static const prefetchScreens = 1.5, keepScreens = 3.0;

  /// The row's place in the scroll, kept until the page's layout changes:
  /// no viewport walk per tick for every row on the page.
  double? origin;
  (double, double, String?)? originKey;

  @override
  void initState() {
    super.initState();
    widget.sections.addListener(changed);
    widget.sections.register(widget.id, headerKey, rowKey);
    WidgetsBinding.instance.addPostFrameCallback((_) => scrolled());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next != position) {
      position?.removeListener(scrolled);
      position = next;
      position?.addListener(scrolled);
    }
  }

  @override
  void didUpdateWidget(covariant QCompactSectionRow old) {
    super.didUpdateWidget(old);
    if (old.sections != widget.sections) {
      old.sections.removeListener(changed);
      old.sections.unregister(old.id);
      widget.sections.addListener(changed);
    }
    widget.sections.register(widget.id, headerKey, rowKey);
  }

  @override
  void dispose() {
    position?.removeListener(scrolled);
    widget.sections.removeListener(changed);
    widget.sections.unregister(widget.id);
    super.dispose();
  }

  void changed() {
    originKey = null;
    if (mounted) setState(() {});
  }

  void scrolled() {
    if (!mounted) return;
    final p = position;
    final box = rowKey.currentContext?.findRenderObject();
    if (p == null ||
        !p.hasContentDimensions ||
        box is! RenderBox ||
        !box.hasSize)
      return;
    final key = (p.maxScrollExtent, p.viewportDimension, widget.sections.open);
    if (key != originKey) {
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      originKey = key;
      origin = viewport.getOffsetToReveal(box, 0).offset;
    }
    final distance = origin! - p.pixels;
    final screen = p.viewportDimension;
    final near =
        distance < prefetchScreens * screen && distance > -keepScreens * screen;
    final far =
        distance > keepScreens * screen || distance < -keepScreens * screen;
    final wanted = bodyMounted ? !far : near;
    if (wanted != bodyMounted) setState(() => bodyMounted = wanted);
  }

  Duration motion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 240);

  void press() {
    final opening = !open;
    widget.sections.toggle(widget.id);
    if (!opening) return;
    // Land the header beneath the chrome. The app bar and ticker are layout,
    // so the viewport already starts beneath them; the collapsed title is an
    // overlay, so leave room for it whenever the target rests past 40.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = headerKey.currentContext;
      if (!mounted || target == null) return;
      final scrollable = Scrollable.maybeOf(target);
      final box = target.findRenderObject();
      if (scrollable == null || box is! RenderBox) return;
      final position = scrollable.position;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      var offset = viewport.getOffsetToReveal(box, 0).offset;
      if (offset > 40) offset -= QCompactCollapsedTitle.height;
      offset = offset.clamp(position.minScrollExtent, position.maxScrollExtent);
      final duration = motion(context);
      if (duration == Duration.zero) {
        position.jumpTo(offset);
      } else {
        position.animateTo(
          offset,
          duration: duration,
          curve: QuantlayMotion.standardCurve,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final expanded = open;
    final card = context.qlSpacing.cardPadding;
    final padding = widget.padding ?? card.copyWith(top: 0);
    // While the row is open its condensed header pins beneath the chrome;
    // the cards inside seat their own headings beneath that.
    final inner = QPinInset(
      inset: QPinInset.of(context) + QCompactPinnedSectionHeader.condensed,
      child: widget.child,
    );
    final body = expanded
        ? Padding(
            key: ValueKey('compact-section-body-${widget.id}'),
            padding: padding,
            child: inner,
          )
        : widget.keepAlive || bodyMounted
        ? Offstage(
            child: TickerMode(
              enabled: false,
              child: ExcludeFocus(
                child: ExcludeSemantics(
                  child: Padding(
                    key: ValueKey('compact-section-body-${widget.id}'),
                    padding: padding,
                    child: inner,
                  ),
                ),
              ),
            ),
          )
        : const SizedBox(width: double.infinity, height: 0);
    return Semantics(
      container: true,
      child: KeyedSubtree(
        key: rowKey,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(QCompact.radius),
            boxShadow: QuantlaySurfaces.of(context)
                .shadowOf(QSurfaceRole.sheet),
          ),
          child: Material(
            key: ValueKey('compact-section-${widget.id}'),
            color: QuantlaySurfaces.of(context).sheet,
            borderRadius: BorderRadius.circular(QCompact.radius),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  button: true,
                  expanded: expanded,
                  label: widget.summary == null
                      ? widget.kicker
                      : '${widget.kicker}. ${widget.summary}',
                  child: InkWell(
                    key: headerKey,
                    onTap: press,
                    child: SizedBox(
                      height: QCompact.sectionRow,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: card.left),
                        child: ExcludeSemantics(
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.kicker,
                                  style: context.qlType.kicker,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (widget.summary != null) ...[
                                const SizedBox(width: QCompact.gap),
                                Flexible(
                                  child: Text(
                                    widget.summary!,
                                    style: context.qlType.metadata,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                              ],
                              const SizedBox(width: QCompact.gap),
                              AnimatedRotation(
                                turns: expanded ? .5 : 0,
                                duration: motion(context),
                                child: Icon(
                                  Icons.expand_more,
                                  size: 20,
                                  color: context.qlScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (MediaQuery.disableAnimationsOf(context))
                  body
                else
                  AnimatedSize(
                    duration: motion(context),
                    curve: QuantlayMotion.standardCurve,
                    alignment: Alignment.topCenter,
                    child: body,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The shell's hook for the reader's saved picks, as it hands it to the
/// conversation sheet, whose header opens them ([onSwitch]).
class QCompactNavigation extends InheritedWidget {
  const QCompactNavigation({super.key, this.onSwitch, required super.child});

  /// Opens the reader's saved picks, from the sheet's lead.
  final VoidCallback? onSwitch;

  static QCompactNavigation? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QCompactNavigation>();
  @override
  bool updateShouldNotify(QCompactNavigation old) => onSwitch != old.onSwitch;
}

/// Ask, as the dock's upper row carries it: the one way to ask on this
/// width, in the conversation pill's own action style.
/// The dock's swipe, both ways: up on the collapsed pill opens the block, up
/// on the open block is the page's to answer, and down on the block closes it. A
/// flick, or a drag past a third of a touch target. Taps inside reach their
/// buttons as before.
class _DockSwipe extends StatefulWidget {
  const _DockSwipe({this.onUp, this.onDown, required this.child});
  final VoidCallback? onUp, onDown;
  final Widget child;
  @override
  State<_DockSwipe> createState() => _DockSwipeState();
}

class _DockSwipeState extends State<_DockSwipe> {
  double dragged = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onVerticalDragStart: (_) => dragged = 0,
    onVerticalDragUpdate: (d) => dragged += d.delta.dy,
    onVerticalDragEnd: (d) {
      final velocity = d.primaryVelocity ?? 0, far = QCompact.touch / 3;
      if (velocity > 300 || dragged > far) {
        widget.onDown?.call();
      } else if (velocity < -300 || dragged < -far) {
        widget.onUp?.call();
      }
      dragged = 0;
    },
    child: widget.child,
  );
}

/// The grabber on a surface the reader drags up and down: the open dock,
/// and the conversation that rises from it. It is the short bar people
/// already read as "this drags", so neither swipe needs teaching. A 36×4 bar
/// in the stone ink at hairline weight, centred above the scope line. It
/// exists only while its surface is open, which is when it is true; the
/// collapsed Ask pill opens with a tap or a swipe up. The whole strip is the
/// target, not just the bar, so a reader who takes it for a button and taps
/// it still gets the swipe down's step back.
class QCompactGrabber extends StatelessWidget {
  const QCompactGrabber({super.key, required this.onClose, required this.label});
  final VoidCallback onClose;

  /// What a screen reader hears the tap do.
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onClose,
    child: GestureDetector(
      key: key == null ? const ValueKey('compact-dock-grabber') : null,
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onClose,
      child: SizedBox(
        height: QCompact.grabber,
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: QuantlayVisualLayers.of(context).contextData,
                borderRadius: BorderRadius.circular(2),
              ),
              child: const SizedBox(width: 36, height: 4),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The usual backstop behind the open dock: a tap anywhere outside it closes
/// it, for the reader who never registers the grabber. It takes taps only. A
/// drag is not a tap, so the page still scrolls under the open dock and
/// scrolling never changes it. The tap closes the dock and nothing else, as a
/// sheet's does: it never lands on whatever lay beneath it.
class QCompactChromeBarrier extends StatelessWidget {
  const QCompactChromeBarrier({super.key, required this.chrome});
  final QCompactChrome chrome;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: chrome,
    builder: (context, present, _) => present
        ? GestureDetector(
            key: const ValueKey('compact-dock-barrier'),
            // Seen by the page too, so its scroll can still win a drag;
            // the barrier, first in the arena, wins a plain tap.
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onTap: chrome.close,
          )
        : const SizedBox.shrink(),
  );
}

class _QCompactAsk extends StatelessWidget {
  const _QCompactAsk({required this.onAsk, this.survivor = false});
  final VoidCallback onAsk;

  /// The pill Ask leaves behind while the dock is away.
  final bool survivor;
  @override
  Widget build(BuildContext context) => TextButton(
    key: ValueKey(survivor ? 'compact-ask-survivor-action' : 'compact-ask'),
    onPressed: onAsk,
    style: QuantlayComponentThemes.navigationAction(
      context,
      emphasized: true,
    ).copyWith(
      foregroundColor: WidgetStatePropertyAll(context.qlChat.pillAction),
      minimumSize: const WidgetStatePropertyAll(Size(0, QCompact.touch)),
    ),
    child: const AskBadgeMark(child: Text('Ask')),
  );
}

/// The dock's upper row while no game is in play: what Ask will talk about,
/// and Ask.
class QCompactAskBar extends StatelessWidget {
  const QCompactAskBar({super.key, required this.scope, required this.onAsk});
  final String scope;
  final VoidCallback onAsk;
  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('compact-ask-bar'),
    height: QCompact.miniBar,
    child: Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              scope,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // The desktop dock's scope line, in its role.
              style: context.qlText.labelMedium?.copyWith(
                color: context.qlChat.onPill,
              ),
            ),
          ),
        ),
        _QCompactAsk(onAsk: onAsk),
        const SizedBox(width: 6),
      ],
    ),
  );
}

/// The game currently in play, above the tabs: both marks, the saved game's
/// title with the applied question beneath it, the committed count, the
/// switch, and Ask.
class QCompactMiniBar extends StatelessWidget {
  const QCompactMiniBar({
    super.key,
    required this.awayCode,
    required this.homeCode,
    required this.title,
    this.question,
    this.count,
    required this.onSwitch,
    this.onAsk,
  });
  final String awayCode, homeCode, title;
  final String? question;
  final Widget? count;
  final VoidCallback onSwitch;
  final VoidCallback? onAsk;
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: SizedBox(
      key: const ValueKey('compact-mini-bar'),
      height: QCompact.miniBar,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Switch saved game',
              child: InkWell(
                onTap: onSwitch,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  // The crest pair leaves when the room is short (large text,
                  // a count beside the Ask): the title still names the game.
                  child: LayoutBuilder(
                    builder: (context, box) => Row(
                    spacing: box.maxWidth >= 120 ? 10 : 0,
                    children: [
                      if (box.maxWidth >= 120)
                      ExcludeSemantics(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            QTeamCrest(awayCode),
                            QTeamCrest(homeCode),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.qlText.labelLarge?.copyWith(
                                color: context.qlChat.onPill,
                              ),
                            ),
                            if (question != null)
                              Text(
                                question!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: QCompact.meta(context).copyWith(
                                  color: context.qlChat.onPill,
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
          if (count != null)
            Padding(padding: const EdgeInsets.only(right: 4), child: count!),
          SizedBox.square(
            dimension: QCompact.touch,
            child: IconButton(
              key: const ValueKey('compact-mini-bar-switch'),
              tooltip: 'Switch saved game',
              padding: EdgeInsets.zero,
              onPressed: onSwitch,
              color: context.qlChat.onPill,
              icon: const Icon(Icons.expand_more, size: 20),
            ),
          ),
          if (onAsk != null) _QCompactAsk(onAsk: onAsk!),
          SizedBox(width: onAsk == null ? 4 : 6),
        ],
      ),
    ),
  );
}

/// What the current page owns for the shell's bars: the sheet the Ask tab
/// opens and the actions behind the selection chip. The shell falls back to
/// its own conversation and the game reader when a page registers nothing.
class QuantlayShellHooks {
  const QuantlayShellHooks({
    required this.ask,
    this.viewSelection,
    this.editSelection,
    this.covering,
  });
  final VoidCallback ask;
  final VoidCallback? viewSelection, editSelection;

  /// True while one of the page's own sheets or modals covers the page; the
  /// shell keeps its bars out of the way until it clears.
  final ValueListenable<bool>? covering;
}

class QuantlayShellHooksController extends ValueNotifier<QuantlayShellHooks?> {
  QuantlayShellHooksController() : super(null);
  bool _disposed = false;
  void clearFor(ValueListenable<bool> owner) {
    if (!_disposed && value?.covering == owner) value = null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class QuantlayShellChat
    extends InheritedNotifier<QuantlayShellHooksController> {
  const QuantlayShellChat({
    super.key,
    required QuantlayShellHooksController notifier,
    required super.child,
  }) : super(notifier: notifier);
  static QuantlayShellHooksController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<QuantlayShellChat>()?.notifier;
}

/// One card, exactly as tall as its content: kicker, headline (three lines at
/// most), one body line, the number with its meta, and the one action. It
/// never fills or distributes space; its action also opens the full content.
class QCompactHero extends StatelessWidget {
  const QCompactHero({
    super.key,
    required this.kicker,
    required this.headline,
    required this.body,
    required this.action,
    required this.onPressed,
    this.number,
    this.meta,
    this.chip,
    this.pending,
    this.role = QActionRole.primary,
  }) : assert(role == QActionRole.primary || role == QActionRole.save);
  final String kicker, headline, body, action;
  final String? number, meta;

  /// None while there is nothing yet for the action to open, or the page
  /// could not read it.
  final VoidCallback? onPressed;

  /// The headline's place while there is nothing yet to say in it: the
  /// page's still line at the headline's own height, never a borrowed title.
  final Widget? pending;

  /// A card's one chip, beside its headline, where the desktop card wears
  /// it: a game's state on What happened. Without one the headline takes
  /// the row.
  final Widget? chip;

  /// The action's shape: the page's main action, or the save rectangle when
  /// the one action keeps something. Either way it is a filled button.
  final QActionRole role;
  @override
  Widget build(BuildContext context) {
    final kickerStyle = QCompact.kicker(context)
        .copyWith(color: QuantlaySurfaces.of(context).focus);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Container(
        key: const ValueKey('compact-hero'),
        decoration: BoxDecoration(
          color: QuantlaySurfaces.of(context).sheet,
          borderRadius: BorderRadius.circular(QCompact.radius),
          boxShadow: QuantlaySurfaces.of(context).shadowOf(QSurfaceRole.sheet),
        ),
        padding: const EdgeInsets.all(QCompact.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (kicker.isNotEmpty) ...[
              Text(
                kicker,
                style: kickerStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: QCompact.gap),
            ],
            if (pending != null)
              pending!
            else if (chip == null)
              Text(
                headline,
                style: QCompact.headline(context),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: QCompact.gap,
                children: [
                  Expanded(
                    child: Text(
                      headline,
                      style: QCompact.headline(context),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  chip!,
                ],
              ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: QCompact.gap),
              Text(
                body,
                style: QCompact.body(context),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (number != null) ...[
              const SizedBox(height: QCompact.gap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 10,
                children: [
                  Text(number!, style: QCompact.number(context)),
                  if (meta != null)
                    Expanded(
                      child: Text(
                        meta!,
                        style: QCompact.meta(context),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: QCompact.gap),
            SizedBox(
              height: QCompact.touch,
              child: FilledButton(
                onPressed: onPressed,
                // The hero's size and inset; any other role's shape and fill
                // come from the action family.
                style:
                    FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, QCompact.touch),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ).merge(
                      role == QActionRole.primary
                          ? null
                          : QuantlayComponentThemes.action(context, role),
                    ),
                child: Text(
                  action,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
