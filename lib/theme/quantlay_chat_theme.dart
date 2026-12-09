import 'package:flutter/material.dart';

import 'quantlay_colors.dart';

import 'quantlay_action_tokens.dart';
import 'quantlay_navigation_colors.dart';
import 'quantlay_surfaces.dart';

/// Conversation panels use the site's neutral surfaces. The floating Ask pill
/// sits below that ladder, with one fixed tone over every page surface.
@immutable
class QuantlayChatTheme extends ThemeExtension<QuantlayChatTheme> {
  const QuantlayChatTheme({
    required this.surface,
    required this.userSurface,
    required this.edge,
    required this.focus,
    required this.action,
    required this.onAction,
    required this.bar,
    required this.onBar,
    required this.barSelected,
    required this.barEdge,
    required this.pill,
    required this.pillEdge,
    required this.onPill,
    required this.pillAction,
    required this.askContainer,
    required this.onAskContainer,
    required this.quiet,
    required this.onQuiet,
    required this.ready,
    required this.onReady,
    required this.sheet,
    required this.scrim,
    this.radius = 28,
  });
  final Color surface, userSurface, edge, focus, action, onAction;

  /// The composer's send while chat cannot answer: the site's disabled
  /// filled button, a neutral fill and muted ink with no clay in either.
  final Color quiet, onQuiet;

  /// The send while chat can answer and nothing is typed yet: ready, with
  /// nothing to send. A step off the field with the field's own readable
  /// ink, so it reads as waiting, never as unavailable.
  final Color ready, onReady;

  /// The open conversation's ground. A sheet rises: on the light ground it
  /// is the site's raised sheet, lighter than the page; on the dark ground
  /// it keeps the bars' pill it opened from.
  final Color sheet;

  /// The game tools bar: its fill, its icons and labels, the fill behind the
  /// open tool, and its edge.
  final Color bar, onBar, barSelected, barEdge;

  /// Chrome recedes below the deepest page surface it can cover. This is
  /// resolved once from the site palette, never sampled from scrolling content.
  final Color pill, pillEdge, onPill, pillAction;

  /// The Ask pill: M3's extended FAB in the clay (secondary) container, with
  /// the container's own ink. The clay's chroma sets the pill apart from the
  /// neutral cards it floats over, which a step of the surface ladder cannot
  /// (owner 2026-09-29: "pill needs diff color or chroma").
  final Color askContainer, onAskContainer;

  /// The deployed conversation's light wash leaves the page readable.
  final Color scrim;
  final double radius;
  factory QuantlayChatTheme.fromScheme(ColorScheme s) {
    final surfaces = QuantlaySurfaces.fromScheme(s);
    // The pill sits a step under the product's deepest surface (the ground,
    // band, card and well), not under M3's ladder ends.
    final deepest = [
      s.surface,
      surfaces.ground,
      surfaces.band,
      surfaces.sheet,
      surfaces.well,
    ].reduce((a, b) => a.computeLuminance() < b.computeLuminance() ? a : b);
    final tone = HSLColor.fromColor(deepest);
    final pill = tone
        .withLightness((tone.lightness - .035).clamp(0.0, 1.0))
        .toColor();
    final navigation = QuantlayNavigationColors.fromScheme(s);
    Color readable(Color ink) {
      final background = pill.computeLuminance();
      for (var step = 0; step <= 20; step++) {
        final candidate = Color.lerp(ink, s.onSurface, step / 20)!;
        final foreground = candidate.computeLuminance();
        final contrast = foreground > background
            ? (foreground + .05) / (background + .05)
            : (background + .05) / (foreground + .05);
        if (contrast >= 4.5) return candidate;
      }
      return s.onSurface;
    }

    final onPill = readable(navigation.inactive);
    return QuantlayChatTheme(
      surface: s.surface,
      // The deployed neutral fills, kept through M3's reordered ladder.
      userSurface: QuantlayColors.quietOf(s),
      edge: s.outlineVariant,
      focus: s.secondary,
      action: s.secondary,
      onAction: s.onSecondary,
      bar: QuantlayColors.quietOf(s),
      onBar: navigation.inactive,
      barSelected: QuantlayColors.quietOf(s),
      barEdge: s.outlineVariant,
      pill: pill,
      pillEdge: Color.lerp(pill, s.outlineVariant, .6)!,
      onPill: onPill,
      pillAction: readable(navigation.selectedLabel),
      askContainer: s.secondaryContainer,
      onAskContainer: s.onSecondaryContainer,
      // The disabled filled button's fill and ink (quantlay_component_themes).
      quiet: QuantlayColors.quietOf(s),
      onQuiet: s.onSurfaceVariant.withValues(alpha: .74),
      ready: Color.alphaBlend(onPill.withValues(alpha: .10), pill),
      onReady: onPill,
      sheet: s.brightness == Brightness.light ? surfaces.sheet : pill,
      // Live chat uses a lighter wash than the full detail sheets (which
      // take M3's modal 32%): the page stays readable beside it.
      scrim: s.scrim.withValues(alpha: .10),
    );
  }

  /// The send's width, as the end of its field.
  static const sendWidth = 56.0;

  /// The composer's send wears a state, not a colour. With text to send it
  /// is live and takes the Ask's clay; with nothing typed yet it is ready
  /// ([ready]); only while chat cannot answer ([available] false) is it
  /// the disabled button ([quiet]). Its shape is the field's end
  /// ([QuantlayActionTokens.fieldEnd]): the field clips its outer side.
  ButtonStyle sendButton({required bool available}) => ButtonStyle(
    shape: const WidgetStatePropertyAll(QuantlayActionTokens.fieldEnd),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => !states.contains(WidgetState.disabled)
          ? pillAction
          : available
          ? ready
          : quiet,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => !states.contains(WidgetState.disabled)
          ? pill
          : available
          ? onReady
          : onQuiet,
    ),
    overlayColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? onAction.withValues(alpha: .18)
          : onAction.withValues(alpha: .08),
    ),
  );
  @override
  QuantlayChatTheme copyWith({
    Color? surface,
    Color? userSurface,
    Color? edge,
    Color? focus,
    Color? action,
    Color? onAction,
    Color? bar,
    Color? onBar,
    Color? barSelected,
    Color? barEdge,
    Color? pill,
    Color? pillEdge,
    Color? onPill,
    Color? pillAction,
    Color? askContainer,
    Color? onAskContainer,
    Color? quiet,
    Color? onQuiet,
    Color? ready,
    Color? onReady,
    Color? sheet,
    Color? scrim,
    double? radius,
  }) => QuantlayChatTheme(
    surface: surface ?? this.surface,
    userSurface: userSurface ?? this.userSurface,
    edge: edge ?? this.edge,
    focus: focus ?? this.focus,
    action: action ?? this.action,
    onAction: onAction ?? this.onAction,
    bar: bar ?? this.bar,
    onBar: onBar ?? this.onBar,
    barSelected: barSelected ?? this.barSelected,
    barEdge: barEdge ?? this.barEdge,
    pill: pill ?? this.pill,
    pillEdge: pillEdge ?? this.pillEdge,
    onPill: onPill ?? this.onPill,
    pillAction: pillAction ?? this.pillAction,
    askContainer: askContainer ?? this.askContainer,
    onAskContainer: onAskContainer ?? this.onAskContainer,
    quiet: quiet ?? this.quiet,
    onQuiet: onQuiet ?? this.onQuiet,
    ready: ready ?? this.ready,
    onReady: onReady ?? this.onReady,
    sheet: sheet ?? this.sheet,
    scrim: scrim ?? this.scrim,
    radius: radius ?? this.radius,
  );
  @override
  QuantlayChatTheme lerp(covariant QuantlayChatTheme? other, double t) =>
      other == null
      ? this
      : QuantlayChatTheme(
          surface: Color.lerp(surface, other.surface, t)!,
          userSurface: Color.lerp(userSurface, other.userSurface, t)!,
          edge: Color.lerp(edge, other.edge, t)!,
          focus: Color.lerp(focus, other.focus, t)!,
          action: Color.lerp(action, other.action, t)!,
          onAction: Color.lerp(onAction, other.onAction, t)!,
          bar: Color.lerp(bar, other.bar, t)!,
          onBar: Color.lerp(onBar, other.onBar, t)!,
          barSelected: Color.lerp(barSelected, other.barSelected, t)!,
          barEdge: Color.lerp(barEdge, other.barEdge, t)!,
          pill: Color.lerp(pill, other.pill, t)!,
          pillEdge: Color.lerp(pillEdge, other.pillEdge, t)!,
          onPill: Color.lerp(onPill, other.onPill, t)!,
          pillAction: Color.lerp(pillAction, other.pillAction, t)!,
          askContainer: Color.lerp(askContainer, other.askContainer, t)!,
          onAskContainer: Color.lerp(onAskContainer, other.onAskContainer, t)!,
          quiet: Color.lerp(quiet, other.quiet, t)!,
          onQuiet: Color.lerp(onQuiet, other.onQuiet, t)!,
          ready: Color.lerp(ready, other.ready, t)!,
          onReady: Color.lerp(onReady, other.onReady, t)!,
          sheet: Color.lerp(sheet, other.sheet, t)!,
          scrim: Color.lerp(scrim, other.scrim, t)!,
          radius: radius + (other.radius - radius) * t,
        );
}

extension QuantlayChatAccess on BuildContext {
  QuantlayChatTheme get qlChat =>
      Theme.of(this).extension<QuantlayChatTheme>()!;
}
