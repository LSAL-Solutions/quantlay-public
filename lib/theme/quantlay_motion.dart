import 'package:flutter/cupertino.dart'
    show CupertinoPageTransitionsBuilder, CupertinoRouteTransitionMixin;
import 'package:flutter/material.dart';

/// Navigation moves only the body; the shell never takes part. The
/// destinations are peers with no order: the one leaving fades out quickly
/// and the one arriving fades in as it rises a little into place, both on
/// the layer (a tween chained with its curve, as a page route animates), so
/// no frame of the motion rebuilds or repaints the page. Drilling in is the
/// one navigation with a real hierarchy, so it earns more depth: the layer
/// rises further and fades in while the page behind holds still. Back
/// reverses either one. Reduced motion cuts every navigation.
enum QuantlayTransition { destination, detail }

abstract final class QuantlayMotion {
  // M3 easing/duration fallback for Flutter: large movement, utility changes,
  // arriving surfaces, and permanent exits have distinct timing.
  static const duration = Durations.long2;
  static const utilityDuration = Durations.medium2;
  static const enterDuration = Durations.medium4;
  static const reducedDuration = Durations.short2;
  static const exitDuration = Durations.short4;
  static const curve = Curves.easeInOutCubicEmphasized;
  static const enterCurve = Cubic(.05, .7, .1, 1);
  static const exitCurve = Cubic(.3, 0, .8, .15);
  static const standardCurve = Cubic(.2, 0, 0, 1);
  static Duration durationOf(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? reducedDuration : duration;

  /// Peers: the leaving body gone by [peerOut], the arriving one in by
  /// [peer], overlapping, rising [peerRise] of its height as it fades in.
  static const peer = Duration(milliseconds: 280);
  static const peerOut = Duration(milliseconds: 140);
  static const peerRise = .012;

  /// Revealing in place (owner 2026-10-17, the animation pass): content that a
  /// control opens, folds or changes where it stands opens in [reveal], its
  /// height and its fade together, and folds or leaves faster, in
  /// [revealOut]; the control that moved it (a chevron) turns in [reveal] too.
  static const reveal = Duration(milliseconds: 200);
  static const revealOut = Duration(milliseconds: 140);

  /// Settling: a phone page let go between two poses of its head (the
  /// chrome there or gone, the scene whole or its band, the title whole or
  /// handed to the bar) comes to the nearer in [settle], once its scroll has
  /// come to rest.
  static const settle = Duration(milliseconds: 220);
  static const settleCurve = Curves.easeOut;

  /// Drilling in: the layer rises [drillRise] of its height and fades in;
  /// going back runs the same motion reversed, faster.
  static const drillIn = Duration(milliseconds: 240);
  static const drillOut = Duration(milliseconds: 170);
  static const drillRise = .02;
  static const pageTheme = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: QuantlayPageTransitionsBuilder(),
      // iOS pushes slide in as the platform's own do, with its edge swipe
      // back; the drill is every other platform's.
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: QuantlayPageTransitionsBuilder(),
      TargetPlatform.windows: QuantlayPageTransitionsBuilder(),
      TargetPlatform.linux: QuantlayPageTransitionsBuilder(),
      TargetPlatform.fuchsia: QuantlayPageTransitionsBuilder(),
    },
  );
  static Widget transition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
    QuantlayTransition pattern,
  ) {
    // Fades become cuts.
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return pattern == QuantlayTransition.destination
        ? QuantlayCrossFade(animation: animation, child: child)
        : QuantlayDrillTransition(animation: animation, child: child);
  }
}

/// A peer arriving: it fades in as it rises [QuantlayMotion.peerRise] of
/// its height into place.
class QuantlayCrossFade extends StatelessWidget {
  const QuantlayCrossFade({
    super.key,
    required this.animation,
    required this.child,
  });
  final Animation<double> animation;
  final Widget child;

  static final _fade = CurveTween(curve: Curves.easeOutCubic);
  static final _rise = Tween<Offset>(
    begin: const Offset(0, QuantlayMotion.peerRise),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: animation.drive(_fade),
    child: SlideTransition(position: animation.drive(_rise), child: child),
  );
}

/// A layer drilled into: it rises [QuantlayMotion.drillRise] of its height
/// and fades in, easing out; back reverses it, easing in. The page behind it
/// does not move, and no shadow is drawn: the layer's own tone and edge
/// separate it.
class QuantlayDrillTransition extends StatefulWidget {
  const QuantlayDrillTransition({
    super.key,
    required this.animation,
    required this.child,
  });
  final Animation<double> animation;
  final Widget child;

  @override
  State<QuantlayDrillTransition> createState() =>
      _QuantlayDrillTransitionState();
}

class _QuantlayDrillTransitionState extends State<QuantlayDrillTransition> {
  static final _rise = Tween<Offset>(
    begin: const Offset(0, QuantlayMotion.drillRise),
    end: Offset.zero,
  );
  late CurvedAnimation curved = _curve(widget.animation);

  static CurvedAnimation _curve(Animation<double> parent) => CurvedAnimation(
    parent: parent,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void didUpdateWidget(QuantlayDrillTransition old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) {
      curved.dispose();
      curved = _curve(widget.animation);
    }
  }

  @override
  void dispose() {
    curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: curved,
    child: SlideTransition(position: curved.drive(_rise), child: widget.child),
  );
}

class QuantlayPageTransitionsBuilder extends PageTransitionsBuilder {
  const QuantlayPageTransitionsBuilder();
  // A pushed page is a layer drilled into.
  @override
  Duration get transitionDuration => QuantlayMotion.drillIn;
  @override
  Duration get reverseTransitionDuration => QuantlayMotion.drillOut;
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => QuantlayMotion.transition(
    context,
    animation,
    secondaryAnimation,
    child,
    route.isFirst ? QuantlayTransition.destination : QuantlayTransition.detail,
  );
}

/// Session views retain their source and scroll without emitting unresolved URLs.
/// A pushed view is a layer drilled into, so it takes depth by default; the
/// page it covers keeps its position for the way back.
PageRoute<T> quantlayRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  QuantlayTransition pattern = QuantlayTransition.detail,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  // On iOS a pushed view slides in as the platform's own do, and its edge
  // swipe brings the reader back; the drill is every other platform's.
  if (pattern == QuantlayTransition.detail &&
      Theme.of(context).platform == TargetPlatform.iOS) {
    return QuantlayCupertinoRoute<T>(builder: builder, reduced: reduced);
  }
  return PageRouteBuilder<T>(
    transitionDuration: reduced
        ? Duration.zero
        : pattern == QuantlayTransition.destination
        ? QuantlayMotion.peer
        : QuantlayMotion.drillIn,
    reverseTransitionDuration: reduced
        ? Duration.zero
        : pattern == QuantlayTransition.destination
        ? QuantlayMotion.peer
        : QuantlayMotion.drillOut,
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (context, animation, secondary, child) =>
        QuantlayMotion.transition(
          context,
          animation,
          secondary,
          child,
          pattern,
        ),
  );
}

/// A pushed view on iOS: the platform's slide with its parallax, and the
/// edge swipe that brings the reader back. Reduced motion cuts it.
class QuantlayCupertinoRoute<T> extends PageRoute<T>
    with CupertinoRouteTransitionMixin<T> {
  QuantlayCupertinoRoute({required this.builder, this.reduced = false});
  final WidgetBuilder builder;
  final bool reduced;
  @override
  Widget buildContent(BuildContext context) => builder(context);
  @override
  String? get title => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration =>
      reduced ? Duration.zero : super.transitionDuration;
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : super.reverseTransitionDuration;
}

/// An edge sheet arrives more slowly than it dismisses; its contents consume
/// this single route clock through GameBriefPresence.
class QuantlaySheetRoute<T> extends RawDialogRoute<T> {
  QuantlaySheetRoute({
    required BuildContext context,
    required super.pageBuilder,
  }) : reduced = MediaQuery.disableAnimationsOf(context),
       super(
         barrierDismissible: true,
         barrierLabel: 'Close analysis',
         barrierColor: Colors.transparent,
         // Reduced motion: the sheet appears, without rising or fading.
         transitionDuration: MediaQuery.disableAnimationsOf(context)
             ? Duration.zero
             : QuantlayMotion.enterDuration,
         transitionBuilder: (context, animation, secondary, child) => child,
       );
  final bool reduced;
  @override
  Duration get reverseTransitionDuration =>
      reduced ? Duration.zero : QuantlayMotion.exitDuration;
}
