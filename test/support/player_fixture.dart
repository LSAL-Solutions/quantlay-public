import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/workspace/analyst_controller.dart';

import 'explorer_fixture.dart';
import 'mock_gap_slate.dart';

/// Moved from player_cards_test.dart when the translation-layer port
/// archived that test (it rendered the archived players panel): an analyst
/// over the lead game with its population and gap slate loaded.
Future<WorkspaceAnalyst> loadedPlayers() async {
  final c = ExplorerController(repository: testExplorerRepository());
  await c.load(leadGameId);
  await c.market.load();
  c.acceptGapSlate(await mockStateGapSlate(c.repository));
  c.clearFilters();
  final analyst = WorkspaceAnalyst(c);
  await analyst.submit('Explain this matchup');
  return analyst;
}
