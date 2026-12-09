import 'package:flutter/widgets.dart';

/// One shared configuration for destination identity, order, labels, and
/// silhouette. Desktop tray, compact bar, and the overflow section list all
/// consume this list; the page remains the authority for which is selected.
enum QuantlayShape {
  roundedSquare,
  capsule,
  circle,
  lobed,
  hexagon,
  roundedDiamond,
}

@immutable
class QuantlayDestination {
  const QuantlayDestination({
    required this.section,
    required this.route,
    required this.label,
    required this.compactLabel,
    required this.shape,
    required this.width,
    required this.height,
  });

  /// The shell's section this destination opens: its place in
  /// `SectionNavigation.paths`. Positions in [quantlayDestinations] are not
  /// section numbers; a retired section keeps its number, so the ones after
  /// it keep theirs.
  final int section;

  /// Stable route identity, independent of the visible label.
  final String route;

  /// Desktop label.
  final String label;

  /// Shorter label for the compact bar. The accessible name stays [label].
  final String compactLabel;
  final QuantlayShape shape;

  /// Optical size of the silhouette at desktop scale.
  final double width, height;
}

const quantlayDestinations = <QuantlayDestination>[
  // The week (section 0) retired 2026-09-30: its read is the game page's The
  // read tab; its address opens Games.
  // Games (section 1) left the navigation 2026-09-30 (owner: "remove games in
  // nav"): the game pages are reached by the kickoff rail and the week menu
  // under the header; its section and address stay.
  // What if (section 2) retired 2026-09-29: it is the game page's What if…
  // sheet now, asked of a prop. The guild (section 4) and What happened
  // (section 3: a final is the game page's settled state) retired the same
  // day.
];

/// The destination that opens [section], or null when the navigation has
/// none for it (the landing, support, the model, the account pages).
QuantlayDestination? quantlayDestinationFor(int section) {
  for (final destination in quantlayDestinations) {
    if (destination.section == section) return destination;
  }
  return null;
}

/// [section]'s position in [quantlayDestinations], or -1.
int quantlayDestinationSlot(int section) =>
    quantlayDestinations.indexWhere((d) => d.section == section);
