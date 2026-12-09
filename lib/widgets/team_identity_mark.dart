import 'package:flutter/material.dart';

import '../theme.dart';
import 'surface.dart';

/// Declare the teams actually sharing a card/panel. Color separation belongs
/// here, not in the global brand table, so LA/DEN can use blue/orange together
/// while Denver keeps its primary in a one-team component.
class QTeamIdentityScope extends StatelessWidget {
  const QTeamIdentityScope({
    super.key,
    required this.teams,
    required this.child,
    this.background,
  });
  final List<String> teams;
  final Widget child;
  final Color? background;

  static Color ground(BuildContext context) {
    final surfaces = QuantlaySurfaces.of(context);
    final role = QSurfaceScope.maybeOf(context);
    final material = context.findAncestorWidgetOfExactType<Material>()?.color;
    return Color.alphaBlend(
      material == null || material.a == 0
          ? (role == null ? surfaces.ground : surfaces.color(role))
          : material,
      surfaces.ground,
    );
  }

  static Color ink(BuildContext context, String code, {Color? background}) {
    final policy = QuantlayTeamColorTheme.of(context);
    final team = QuantlayTeams.byCode(code);
    final surface = background ?? ground(context);
    if (team == null) {
      return policy.adapt(context.qlScheme.onSurfaceVariant, surface);
    }
    final inherited = context
        .dependOnInheritedWidgetOfExactType<_TeamIdentityPalette>()
        ?.inks[team.abbreviation];
    final chosen =
        inherited ?? policy.resolve([code], surface)[team.abbreviation]!;
    return policy.adapt(chosen.source, surface);
  }

  @override
  Widget build(BuildContext context) => _TeamIdentityPalette(
    inks: QuantlayTeamColorTheme.of(context)
        .resolve(teams, background ?? ground(context)),
    child: child,
  );
}

class _TeamIdentityPalette extends InheritedWidget {
  const _TeamIdentityPalette({required this.inks, required super.child});
  final Map<String, QTeamIdentityInk> inks;
  @override
  bool updateShouldNotify(_TeamIdentityPalette old) => inks != old.inks;
}

/// The mark surrounds a neutral avatar; photo and crest pixels are untouched.
/// The caller owns the spoken player/team name, avoiding a duplicate row label.
class QTeamAvatar extends StatelessWidget {
  const QTeamAvatar({
    super.key,
    required this.teamCode,
    required this.child,
    this.size = 40,
    this.background,
  });
  final String teamCode;
  final Widget child;
  final double size;
  final Color? background;
  @override
  Widget build(BuildContext context) {
    final theme = QuantlayTeamColorTheme.of(context);
    final fill = background ?? QuantlaySurfaces.of(context).well;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border: Border.all(
              color: QTeamIdentityScope.ink(
                context,
                teamCode,
                background: fill,
              ),
              width: theme.ringWidth,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.all(theme.ringWidth),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// A short club mark beside identity copy; never used as a value or data bar.
class QTeamIdentityBar extends StatelessWidget {
  const QTeamIdentityBar({super.key, required this.teamCode, this.background});
  final String teamCode;
  final Color? background;
  @override
  Widget build(BuildContext context) {
    final theme = QuantlayTeamColorTheme.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: theme.barWidth,
        height: theme.barHeight,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: QTeamIdentityScope.ink(
              context,
              teamCode,
              background: background,
            ),
            borderRadius: BorderRadius.circular(theme.barWidth / 2),
          ),
        ),
      ),
    );
  }
}

/// Identity stays small even when the name or its metadata wraps.
class QTeamIdentityLabel extends StatelessWidget {
  const QTeamIdentityLabel({
    super.key,
    required this.teamCode,
    required this.child,
  });
  final String teamCode;
  final Widget child;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.center,
    spacing: context.qlSpacing.horizontal(QSpace.tight),
    children: [
      QTeamIdentityBar(teamCode: teamCode),
      Flexible(child: child),
    ],
  );
}
