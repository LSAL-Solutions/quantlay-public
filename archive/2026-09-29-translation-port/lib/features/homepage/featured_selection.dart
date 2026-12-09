import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../explorer/side_paths.dart';
import '../published_week/game_card_read.dart';

/// A question changes highlighted records, never the saved forecast. Counts
/// come from the complete population or its exact marginal distribution.
class FeaturedSelection {
  FeaturedSelection(ExplorerController controller)
    : bundle = controller.cardIdentity!,
      all = !controller.hasFilter,
      count = controller.fullCount,
      denominator = controller.market.hasApplied
          ? controller.market.result!.denominator
          : GameCardRead(controller.cardIdentity!).populationCount,
      highlighted = controller.matching.toSet(),
      _winChances = controller.bundle == null
          ? null
          : SideCounts.saved(controller.bundle!);

  final GameIdentity bundle;
  final bool all;
  final int count, denominator;
  final Set<int> highlighted;
  // Questions select records inside the forecast; they never renormalize its
  // away/tie/home win chances to 100% of the selected subset.
  final SideCounts? _winChances;
  SideCounts get winChances => _winChances!;
}
