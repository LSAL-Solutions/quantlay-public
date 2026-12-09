import '../explorer/explorer_controller.dart';
import '../explorer/explorer_repository.dart';
import 'mechanical_space_data.dart';

/// Reads a game's mechanical archive: the saved weeks bundled with the app
/// carry each game's field in the app.
Future<MechanicalArchive> readMechanicalArchive(
  ExplorerRepository repository,
  String gameId,
  ExplorerController? controller,
) async {
  final game = (await repository.catalog()).singleWhere(
    (m) => m.gameId == gameId,
  );
  if (controller != null && controller.bundle?.member.gameId == game.gameId) {
    await controller.market.load();
  }
  return MechanicalArchive.load(repository.assets, game);
}
