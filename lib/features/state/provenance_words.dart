import 'settlement_words.dart';
import 'words_text.dart';

/// A publication's provenance (the board "Provenance · three tiers, not
/// two"). The label describes the evidence, never the forecast: a tier says
/// what shows a forecast came before its game, and nothing about how good it
/// was.
abstract final class ProvenanceWords {
  /// The tiers' names: the chip's, and the track record's rows.
  static const verified = 'Verified';
  static const attested = 'Attested';
  static const afterTheFact = 'After the fact';

  /// Each tier in one line, as the board states it.
  static const verifiedLine = 'Published before kickoff, with a receipt.';
  static const attestedLine = 'Run before kickoff, without a receipt.';
  static const afterTheFactLine = 'Computed once the result was known.';

  /// The evidence card's line for an attested week, as drawn for week 1.
  static String attestedCardLine(int week) =>
      'Saved before kickoff, without a verified receipt — the receipt '
      'mechanism did not exist in week $week.';

  /// The evidence card's title: "JAX by 24 · settled".
  static String settledTitle(String result) =>
      '$result · ${SettlementWords.settled.toLowerCase()}';

  /// The evidence card's panel.
  static const panel = 'Provenance · The evidence, named';

  /// The evidence rows, each named for what it is.
  static const run = 'Run';
  static const timing = 'Timing';
  static const publication = 'Publication';
  static const missing = 'Missing';

  /// What each row is for an attested run, in the board's words. The values
  /// beside them are the receipt's own.
  static const attestedRun =
      'The run digest, as carried by every other publication.';
  static const attestedTiming =
      'The artefacts’ own timestamps, from before the first kickoff.';
  static const attestedPublication =
      'The prior site’s record of the same forecasts, if it can be pointed at.';
  static const attestedMissing =
      'No pregame receipt. The mechanism arrived after the week did.';

  /// What each row is for a verified publication: a receipt written before
  /// kickoff, carrying the run digest and the publication time.
  static const verifiedRun = 'The run digest, as the receipt carries it.';
  static const verifiedTiming = 'The publication time the receipt carries.';
  static const verifiedPublication =
      'Where the forecast was published, as the receipt names it.';

  /// The run's values beneath its digest: "8,192 saved games · generation
  /// full_week_r3_v1:37a9bc8f7b90588e7205".
  static String runDetail(String population, String generation) =>
      '$population saved games · generation $generation';

  /// A bounded forecast's run: "8,192 saved paths · 28.6% resolved to a
  /// final · generation e20a8efa…".
  static String boundedRunDetail(
    String population,
    String resolved,
    String lineage,
  ) => '$population saved paths · $resolved resolved to a final · $lineage';
  static String generation(String hash) => 'generation $hash';
  static String population(String hash) => 'population $hash';

  /// A time and how long before kickoff it was: "1 Sep 2026 · 15:09 UTC ·
  /// 12 days 5 hours before kickoff".
  static String beforeKickoff(String at, Duration lead) =>
      '$at · ${span(lead)} before kickoff';

  /// A verified publication's times.
  static String published(String line) => 'Published $line';
  static String informationCutoff(String at) => 'Information cutoff $at';

  /// An attested run's time in the sources, where a publication time would
  /// be: "Run · 2026-09-01 15:09:52.000Z · without a publication receipt".
  static String runAt(String at) => 'Run · $at · without a publication receipt';

  /// Where an attested timestamp was read: "Read from the artefact's own
  /// issueAt, inside the file its digest covers."
  static String readFrom(String source) => 'Read from $source.';
  static const openPublication = 'Open the publication';

  /// A span in days and hours, or hours and minutes when under a day:
  /// "12 days 5 hours", "3 hours 20 minutes".
  static String span(Duration d) {
    String unit(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
    if (d.inDays > 0) {
      final hours = d.inHours % 24;
      return [unit(d.inDays, 'day'), if (hours > 0) unit(hours, 'hour')].join(' ');
    }
    if (d.inHours > 0) {
      final minutes = d.inMinutes % 60;
      return [
        unit(d.inHours, 'hour'),
        if (minutes > 0) unit(minutes, 'minute'),
      ].join(' ');
    }
    return unit(d.inMinutes < 1 ? 1 : d.inMinutes, 'minute');
  }

  /// The week's settled games by tier, beneath the recap's counts: "Sixteen
  /// attested: run before kickoff, without a receipt." A week of one tier
  /// says that tier's line; a mixed week counts each, and a settled game
  /// whose tier has not been read is counted as not yet checked.
  static String weekTiers({
    required int verified,
    required int attested,
    int unchecked = 0,
  }) {
    if (unchecked == 0 && (verified == 0) != (attested == 0)) {
      final n = verified + attested;
      final (name, line) = verified > 0
          ? (ProvenanceWords.verified, verifiedLine)
          : (ProvenanceWords.attested, attestedLine);
      return '${sentenceCase(countInWords(n))} ${name.toLowerCase()}: '
          '${line[0].toLowerCase()}${line.substring(1)}';
    }
    final parts = [
      if (verified > 0)
        '${countInWords(verified)} ${ProvenanceWords.verified.toLowerCase()}',
      if (attested > 0)
        '${countInWords(attested)} ${ProvenanceWords.attested.toLowerCase()}',
      if (unchecked > 0) '${countInWords(unchecked)} not yet checked',
    ];
    return '${sentenceCase(parts.join(', '))}.';
  }

  /// The track record, one row per tier and never one total.
  static const tier = 'Tier';
  static const forecasts = 'Forecasts';
  static const settledColumn = 'Settled';

  /// After the fact's settled cell: it never settles.
  static const never = 'Never';
  static const recordNote =
      'Each tier is its own row, never one total. A tier names the evidence '
      'that a forecast came before its game, never how good it was. After '
      'the fact never settles and never enters the record.';

  /// Attested's scope beneath its row: "2026 week 1 only; closed to every
  /// later publication."
  static String attestedScope(String weeks) =>
      '$weeks only; closed to every later publication.';
  static String weekOf(int season, int week) => '$season week $week';
}
