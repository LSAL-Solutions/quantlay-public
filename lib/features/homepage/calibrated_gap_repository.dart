import '../explorer/explorer_bundle.dart' show grouped;
import '../explorer/explorer_repository.dart';
import '../markets/market_population.dart';
import '../../platform/boot_diagnostics.dart';
import '../../platform/boot_trail.dart';
import '../../platform/main_thread_decode.dart';
import 'calibrated_gap.dart';
import 'home_analysis.dart';

/// What one game's market comparison read gave. A read never throws: a
/// failure is one of these answers.
sealed class GapSlateRead {
  const GapSlateRead();
}

/// The week's comparison, for the one game compared.
final class GapSlateReady extends GapSlateRead {
  const GapSlateReady(this.slate);
  final CalibratedGapSlate slate;
}

/// The homepage payload has no comparison current now: no slate, and no
/// sample built in its place.
final class GapSlateAbsent extends GapSlateRead {
  const GapSlateAbsent();
}

/// The comparison could not be read or did not pass its checks.
final class GapSlateFailed extends GapSlateRead {
  const GapSlateFailed(this.reason);
  final String reason;
}

/// Compares one game with the week's calibrated-gap report, from the saved
/// game and population the page already holds ([loadCalibratedGapSlate] with
/// `held`): it reads no other game and no population of its own. The report
/// comes with the homepage payload, one parse held to a phone's main-thread
/// limit ([MainThreadDecode]). It keeps nothing between reads;
/// [CalibratedGapRepository] keeps what was compared.
class CalibratedGapService {
  const CalibratedGapService(this.explorer, {HomepageRepository? homepage})
    : _homepage = homepage;
  final ExplorerRepository explorer;
  final HomepageRepository? _homepage;

  /// The homepage's saved context, the report's source; one read per asset
  /// source however many ask.
  HomepageRepository get homepage =>
      _homepage ?? HomepageRepository(assets: explorer.assets);

  Future<GapSlateRead> read(
    MarketPopulation held, {
    bool Function()? released,
  }) async {
    final game = held.bundle.member.gameId;
    try {
      bootTrail('gap slate $game: comparing');
      final slate = await loadCalibratedGapSlate(
        homepage,
        explorer,
        held: held,
        released: released,
      );
      if (released?.call() ?? false) {
        return const GapSlateFailed('Comparison released.');
      }
      if (slate == null) return const GapSlateAbsent();
      bootTrail(
        'gap slate $game: ${grouped(slate.candidates.length)} of '
        '${grouped(slate.marketsReviewed)} markets compared',
      );
      return GapSlateReady(slate);
    } catch (error) {
      return GapSlateFailed(
        error is FormatException ? error.message : '$error',
      );
    }
  }
}

/// A phone's one source of market comparisons. Each game is compared once
/// through [service] and kept while it is among the games compared last: two
/// on a phone, four elsewhere, never the week. A payload with no comparison
/// current is remembered for its publication, so the next game does not
/// parse the payload again only to learn that.
class CalibratedGapRepository {
  CalibratedGapRepository(this.service);
  final CalibratedGapService service;

  /// The games kept after their comparison.
  static int get kept => MainThreadDecode.limited ? 2 : 4;

  /// Least recently compared first, so the oldest goes first.
  final _games = <String, GapSlateReady>{};
  final _pending = <String, Future<GapSlateRead>>{};
  late final _holder = 'gap slates ${identityHashCode(this)}';
  int? _revision, _absentAt;
  bool _disposed = false;

  /// The comparison for the game [held] was read for, at its saved forecast.
  Future<GapSlateRead> game(MarketPopulation held) {
    if (_disposed) {
      return Future.value(const GapSlateFailed('Comparison released.'));
    }
    // A new publication may carry a new report: nothing compared against
    // the old one stands.
    final revision = service.explorer.dataRevision;
    if (revision != _revision) {
      _revision = revision;
      _absentAt = null;
      _games.clear();
      _report();
    }
    if (_absentAt == revision) return Future.value(const GapSlateAbsent());
    final key = held.bundle.snapshotKey;
    final hit = _games.remove(key);
    if (hit != null) {
      _games[key] = hit;
      return Future.value(hit);
    }
    final work = '$revision|$key';
    return _pending.putIfAbsent(work, () async {
      try {
        final read = await service.read(held, released: () => _disposed);
        if (_disposed) return const GapSlateFailed('Comparison released.');
        // Compared against a publication since replaced: answered, not kept.
        if (revision != _revision) return read;
        switch (read) {
          case GapSlateAbsent():
            _absentAt = revision;
          case GapSlateReady():
            _games[key] = read;
            while (_games.length > kept) {
              _games.remove(_games.keys.first);
            }
            _report();
          case GapSlateFailed():
            break;
        }
        return read;
      } finally {
        _pending.remove(work);
      }
    });
  }

  /// What stays kept, as counts for the page's gauge.
  void _report() {
    final markets = _games.values.fold(
      0,
      (n, read) => n + read.slate.candidates.length,
    );
    BootHeld.report(
      _holder,
      _games.isEmpty
          ? null
          : 'gap slates ${_games.length} games · ${grouped(markets)} markets',
    );
  }

  /// Lets every kept comparison go. A read still in flight stops at its next
  /// step, keeps nothing and answers as released.
  void dispose() {
    _disposed = true;
    _games.clear();
    _pending.clear();
    BootHeld.report(_holder, null);
  }
}
