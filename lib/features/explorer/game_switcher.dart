import '../../layout/compact_layout.dart';
import '../../layout/adaptation.dart';

import 'package:flutter/material.dart';

import '../../widgets/slate_rail.dart';
export '../../model/team_media.dart';
import 'explorer_bundle.dart';

/// Interior pages share The week’s calendar in a quiet navigation strip.
/// This adapter only translates a selected bundle into the page’s load action.
class GameSwitcher extends StatelessWidget {
  const GameSwitcher({
    super.key,
    this.bundles = const [],
    this.members,
    required this.selectedGameId,
    required this.onSelect,
    this.enabled = true,
  });
  final List<ExplorerBundle> bundles;
  final List<ExplorerMember>? members;
  final String? selectedGameId;
  final ValueChanged<ExplorerMember> onSelect;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Switch saved game',
    child: members != null
        ? SlateRail.members(
            key: const ValueKey('game-switcher'),
            members: members!,
            selectedGameId: selectedGameId,
            enabled: enabled,
            onSelectMember: onSelect,
          )
        : SlateRail(
            key: const ValueKey('game-switcher'),
            bundles: bundles,
            selectedGameId: selectedGameId,
            enabled: enabled,
            onOpen: (bundle) => onSelect(bundle.member),
          ),
  );
}

/// The same schedule stays above the reader in its quiet navigation density.
/// Keep the current game in place and ink it, so position in the week is clear.
class GamesBand extends StatelessWidget {
  const GamesBand({
    super.key,
    this.bundles = const [],
    this.members,
    required this.selectedGameId,
    required this.onSelect,
    this.enabled = true,
    this.maxWidth = double.infinity,
    this.loading,
  });
  final List<ExplorerBundle> bundles;
  final List<ExplorerMember>? members;
  final String? selectedGameId;
  final ValueChanged<ExplorerMember> onSelect;
  final bool enabled;
  final double maxWidth;

  /// The band while its games are read, in the band's own frame, where the
  /// strip will stand.
  final Widget? loading;

  @override
  Widget build(BuildContext context) {
    // One calendar for the whole season; the strip leads with the selected
    // game, else the current week, and never cuts the year to one week.
    final shown = members ?? bundles.map((b) => b.member).toList();
    return Padding(
      key: const ValueKey('games-band'),
      padding: QCompact.of(context) ? EdgeInsets.zero : QuantlayPresentation.innerSchedulePadding,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child:
              loading ??
              (shown.isEmpty
                  ? const SizedBox.shrink()
                  : GameSwitcher(
                      members: shown,
                      selectedGameId: selectedGameId,
                      enabled: enabled,
                      onSelect: onSelect,
                    )),
        ),
      ),
    );
  }
}
