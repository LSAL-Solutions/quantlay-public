import 'quantlay_component_themes.dart';
import '../features/account/reader_preferences.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../features/homepage/slate_schedule.dart';

/// Appearance is independent of the game, forecast, and route. System keeps
/// the smooth light/dark pair. Material texture belongs only to local media.
enum QuantlayAppearance {
  system('System theme', ThemeMode.system),
  light('Light theme', ThemeMode.light),
  dark('Dark theme', ThemeMode.dark);

  const QuantlayAppearance(this.label, this.mode);
  final String label;
  final ThemeMode mode;
  static QuantlayAppearance fromMode(ThemeMode mode) => switch (mode) {
    ThemeMode.system => system,
    ThemeMode.light => light,
    ThemeMode.dark => dark,
  };
  static QuantlayAppearance? parse(String? name) {
    // Migrate retired preferences without leaving a phantom menu selection.
    if (name == 'plasterLight') return light;
    if (name == 'plasterDark') return dark;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

class QuantlayThemeMode extends InheritedWidget {
  const QuantlayThemeMode({
    super.key,
    required this.appearance,
    required this.onChanged,
    required super.child,
  });
  final QuantlayAppearance appearance;
  ThemeMode get mode => appearance.mode;
  final ValueChanged<QuantlayAppearance> onChanged;

  /// The other of light and dark from the one the app shows: the reader's
  /// choice, or the system's under System. Never the theme where the control
  /// sits, which a scene's sky can set (owner 2026-10-22: "theme change light
  /// and dark mode does not work on the game page", whose nav rides a night
  /// sky in the dark appearance whatever the app's).
  QuantlayAppearance flipped(BuildContext context) {
    final showing = switch (mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    return showing == Brightness.dark
        ? QuantlayAppearance.light
        : QuantlayAppearance.dark;
  }
  static QuantlayThemeMode? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QuantlayThemeMode>();
  @override
  bool updateShouldNotify(QuantlayThemeMode oldWidget) =>
      appearance != oldWidget.appearance;
}

class QuantlayThemeMenu extends StatelessWidget {
  const QuantlayThemeMenu({
    super.key,
    this.icon = Icons.contrast,
    this.tooltip = 'Appearance',
  });
  final IconData icon;
  final String tooltip;
  @override
  Widget build(BuildContext context) {
    final settings = QuantlayThemeMode.maybeOf(context);
    if (settings == null) return const SizedBox.shrink();
    // Release: one tap flips light and dark from the app's own appearance;
    // the menu with its reading and development items stays a debug tool.
    if (!kDebugMode) {
      return IconButton(
        tooltip: tooltip,
        style: QuantlayComponentThemes.navigationIcon(context),
        onPressed: () => settings.onChanged(settings.flipped(context)),
        icon: Icon(icon),
      );
    }
    final preferences = ReaderPreferencesScope.maybeOf(context);
    return PopupMenuButton<Object>(
      tooltip: tooltip,
      style: QuantlayComponentThemes.navigationIcon(context),
      initialValue: settings.appearance,
      onSelected: (value) {
        if (value is QuantlayAppearance) {
          settings.onChanged(value);
        } else if (value == 'reduced-motion') {
          preferences?.setReducedMotion(!preferences.reducedMotion);
        } else if (value is ({WeekPageState? weekState})) {
          weekStateOverride.choose(value.weekState);
        } else if (value == 'dev-week-linked') {
          weekLinkOverride.choose(!weekLinkOverride.value);
        } else if (value == 'dev-games-postponed') {
          gamesPostponedOverride.value = !gamesPostponedOverride.value;
        } else if (value == 'dev-network-logos') {
          networkLogosOverride.value = !networkLogosOverride.value;
        } else if (value == 'dev-band-split') {
          bandSplitOverride.choose(!bandSplitOverride.value);
        }
      },
      icon: Icon(icon),
      itemBuilder: (context) => [
        for (final appearance in QuantlayAppearance.values)
          CheckedPopupMenuItem(
            key: ValueKey('theme-${appearance.name}'),
            value: appearance,
            checked: settings.appearance == appearance,
            child: Text(appearance.label),
          ),
        if (preferences != null) ...[
          const PopupMenuDivider(),
          CheckedPopupMenuItem<Object>(
            key: const ValueKey('preference-reduced-motion'),
            value: 'reduced-motion',
            checked:
                preferences.reducedMotion ||
                MediaQuery.disableAnimationsOf(context),
            child: const Text('Reduced motion'),
          ),
        ],
        // Development only: force the week page's state while it is built.
        if (kDebugMode) ...[
          const PopupMenuDivider(),
          for (final (label, state) in const <(String, WeekPageState?)>[
            ('Dev · Week: live', null),
            ('Dev · Week: ahead', WeekPageState.ahead),
            ('Dev · Week: in play', WeekPageState.inPlay),
            ('Dev · Week: settled', WeekPageState.settled),
            ('Dev · Week: next week up', WeekPageState.nextWeekUp),
          ])
            CheckedPopupMenuItem<Object>(
              key: ValueKey('dev-week-${state?.name ?? 'live'}'),
              value: (weekState: state),
              checked: weekStateOverride.value == state,
              child: Text(label),
            ),
          CheckedPopupMenuItem<Object>(
            key: const ValueKey('dev-week-linked'),
            value: 'dev-week-linked',
            checked: weekLinkOverride.value,
            child: const Text('Dev · Finals: saved forecasts as linked'),
          ),
          CheckedPopupMenuItem<Object>(
            key: const ValueKey('dev-games-postponed'),
            value: 'dev-games-postponed',
            checked: gamesPostponedOverride.value,
            child: const Text('Dev · Games: postponed'),
          ),
          CheckedPopupMenuItem<Object>(
            key: const ValueKey('dev-network-logos'),
            value: 'dev-network-logos',
            checked: networkLogosOverride.value,
            child: const Text('Dev · Networks: ESPN logos (option 2)'),
          ),
          CheckedPopupMenuItem<Object>(
            key: const ValueKey('dev-band-split'),
            value: 'dev-band-split',
            checked: bandSplitOverride.value,
            child: const Text('Dev · Header band: split board (option 2)'),
          ),
        ],
      ],
    );
  }
}
