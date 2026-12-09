import '../../backend/backend_record.dart';
import '../explorer/explorer_bundle.dart' show grouped;

/// A publication's provenance tier (the board "Provenance · three tiers,
/// not two"). The label describes the evidence, never the forecast.
enum ProvenanceTier {
  /// Published before kickoff: the standard.
  verified,

  /// Run before kickoff without a receipt, because the receipt mechanism did
  /// not exist yet. Closed: only a publication in [attestedWeeks] could carry
  /// it; the backend publishes none.
  attested,

  /// Computed once the result was known. It never settles and never enters
  /// a record.
  afterTheFact,
}

/// The closed set attested can name: 2026 week 1, the week before the
/// receipt mechanism landed.
const attestedWeeks = {(2026, 1)};

/// One tier's row in the record: the forecasts it holds and how many have
/// settled; none for after the fact, which never settles.
typedef TierRecord = ({ProvenanceTier tier, int forecasts, int? settled});

/// A game's pregame forecast as the record lists it: the game, when it was
/// published and the engine's id for it.
typedef SavedForecast = ({
  String gameId,
  String awayCode,
  String homeCode,
  int season,
  int week,
  DateTime publishedAt,
  String digest,
  ProvenanceTier tier,
});

/// A verified forecast whose game is final: its full-game home-win chance and
/// how the game ended (home minus away).
typedef SettledForecast = ({String gameId, double homeWin, int margin});

/// Retention evidence and calibration are distinct. Only verified pregame
/// forecasts (published before kickoff) contribute an observed outcome to
/// the calibration line ([matched]); each tier is counted on its own row
/// ([tiers]), never merged into one total.
class ForecastRecord {
  ForecastRecord({required this.saved, required this.settled});

  /// The season's pregame forecasts, every tier, kickoff order.
  final List<SavedForecast> saved;

  /// The verified forecasts of finished games.
  final List<SettledForecast> settled;

  /// The settlements calibration reads: the verified ones.
  List<SettledForecast> get matched => settled;

  /// One row per tier, never one total.
  List<TierRecord> get tiers => [
    for (final tier in ProvenanceTier.values)
      (
        tier: tier,
        forecasts: saved.where((s) => s.tier == tier).length,
        settled: tier == ProvenanceTier.afterTheFact
            ? null
            : tier == ProvenanceTier.verified
            ? settled.length
            : 0,
      ),
  ];

  /// The season's record from the backend ([BackendRecord]).
  static Future<ForecastRecord> load({BackendRecord? source}) =>
      (source ?? BackendRecord()).record();

  /// Choose the most populated ten-point home-win probability band, breaking
  /// ties toward 60%. Quote its actual mean, never its rounded bucket label.
  List<SettledForecast> get band {
    final bands = <int, List<SettledForecast>>{};
    for (final r in matched) {
      bands.putIfAbsent((r.homeWin * 10).round(), () => []).add(r);
    }
    final entries = bands.entries.toList()
      ..sort((a, b) {
        final count = b.value.length.compareTo(a.value.length);
        return count != 0
            ? count
            : (a.key - 6).abs().compareTo((b.key - 6).abs());
      });
    return entries.firstOrNull?.value ?? const [];
  }

  String get proof {
    final rows = band;
    if (rows.isEmpty) {
      return '${grouped(saved.length)} saved forecast${saved.length == 1 ? '' : 's'} · Calibration awaits verified results.';
    }
    final mean = rows.fold<double>(0, (sum, r) => sum + r.homeWin) / rows.length;
    final rate = rows.where((r) => r.margin > 0).length / rows.length;
    return 'Home-win forecasts averaging ${(mean * 100).toStringAsFixed(1)}% '
        'happened ${(rate * 100).toStringAsFixed(1)}% of the time '
        'across ${grouped(rows.length)} verified forecast${rows.length == 1 ? '' : 's'}.';
  }
}
