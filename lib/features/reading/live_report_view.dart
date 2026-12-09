import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../live/live_game.dart';
import '../live/live_summary_repository.dart';
import '../week_analysis/week_analysis.dart';
import 'game_read_view.dart';
import 'game_reading.dart';
import 'reading_sections.dart';

String _fmt(num v) => v is int || v == v.roundToDouble()
    ? v.round().toString()
    : v.toStringAsFixed(1);

/// The Report tab once the game is under way: a chip per version (Pregame ·
/// Q1 · Half · Q3 · Final), each live version enabled once the Desk has
/// written it (QuantlayLiveReportV1 at `reports/<asOf>.json`), then the
/// chosen one. Pregame is today's report, unchanged. With no choice made
/// the newest written version shows.
class LiveReportVersions extends StatelessWidget {
  const LiveReportVersions({
    super.key,
    required this.reading,
    required this.entry,
    required this.repository,
    required this.pregame,
    required this.onOpenProp,
    required this.onOpenPlayer,
    required this.onNumbers,
    this.asOf,
    this.onChoose,
  });
  final GameReading reading;
  final LiveGameState entry;
  final LiveSummaryRepository repository;
  final String? asOf;
  final ValueChanged<String?>? onChoose;

  /// Today's report, as the tab shows it before kickoff.
  final WidgetBuilder pregame;
  final ValueChanged<String> onOpenProp;
  final ValueChanged<ReadingPlayer> onOpenPlayer;
  final VoidCallback onNumbers;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: repository,
    builder: (context, _) {
      repository.wantReports(entry);
      final id = reading.gameId;
      final written = [
        for (final v in ReportVersion.live)
          if (repository.reportOf(id, v) != null) v,
      ];
      final asked = ReportVersion.of(asOf);
      final chosen = asOf == 'pregame'
          ? ReportVersion.pregame
          : asked != null && written.contains(asked)
          ? asked
          : written.isEmpty
          ? ReportVersion.pregame
          : written.last;
      final next = ReportVersion.live
          .where((v) => !written.contains(v))
          .firstOrNull;
      final type = context.qlType;
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [
          Semantics(
            label: 'Report as of',
            container: true,
            child: QuantlayComponentThemes.readingSelection(
              // One row that scrolls sideways from the page's edge, as the
              // markets' filter chips do.
              child: SingleChildScrollView(
                key: const ValueKey('report-versions'),
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  spacing: 8,
                  children: [
                    for (final v in ReportVersion.values)
                      ChoiceChip(
                        key: ValueKey('report-version-${v.name}'),
                        label: Text(
                          v == next && v != ReportVersion.pregame
                              ? '${v.label} · soon'
                              : v.label,
                        ),
                        selected: v == chosen,
                        showCheckmark: false,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected:
                            v == ReportVersion.pregame || written.contains(v)
                            ? (_) => onChoose?.call(v.asOf ?? 'pregame')
                            : null,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (chosen == ReportVersion.pregame)
            pregame(context)
          else
            _LiveReport(
              report: repository.reportOf(id, chosen)!,
              reading: reading,
              next: next,
              onOpenProp: onOpenProp,
              onOpenPlayer: onOpenPlayer,
              onNumbers: onNumbers,
            ),
          if (chosen == ReportVersion.pregame && written.isEmpty)
            Text(
              'The Desk writes a report at the end of each quarter, at the '
              'half and at the final, every number from the live reruns; '
              'each joins these versions once written.',
              style: type.caption,
            ),
        ],
      );
    },
  );
}

/// One live report, laid out as every game's report is ([GameReadView]):
/// the headline and who wins in 100 live sims at that point, the Desk's
/// story (its dek first), what moved since kickoff and when the next comes.
class _LiveReport extends StatelessWidget {
  const _LiveReport({
    required this.report,
    required this.reading,
    required this.next,
    required this.onOpenProp,
    required this.onOpenPlayer,
    required this.onNumbers,
  });
  final LiveQuarterReport report;
  final GameReading reading;
  final ReportVersion? next;
  final ValueChanged<String> onOpenProp;
  final ValueChanged<ReadingPlayer> onOpenPlayer;
  final VoidCallback onNumbers;

  @override
  Widget build(BuildContext context) {
    final r = report, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final asOf = r.version.asOfWords;
    final read = GameRead(
      analysis: WeekAnalysis(
        season: reading.season,
        week: reading.week,
        headline: r.headline,
        dek: r.dek,
        sections: const [],
        writer: 'the Desk',
        sources: 0,
        generatedAt: r.writtenAt,
      ),
      section: WeekAnalysisSection(
        title: r.headline,
        body: [if (r.dek.isNotEmpty) r.dek, ...r.body],
        gameId: r.gameId,
        kicker: '${asOf[0].toUpperCase()}${asOf.substring(1)}',
        readFacts: [
          for (final f in r.facts)
            if (f['kind'] is String)
              ReadFact.decode({
                ...f,
                // A live count is `per100`; the view reads a win's value.
                if (f['kind'] == 'win' && f['value'] == null)
                  'value': f['per100'],
              }),
        ],
      ),
    );
    return GameReadView(
      key: ValueKey('live-report-${r.version.name}'),
      read: read,
      reading: reading,
      onOpenProp: onOpenProp,
      onOpenPlayer: onOpenPlayer,
      onNumbers: onNumbers,
      footnote:
          'Every number is from the live reruns $asOf, counted in 100 sims; '
          'nothing here is a price.'
          '${next == null ? '' : ' The next report comes ${next!.when}.'}'
          ' The pregame report stays one tap away, unchanged.',
      after: [
        if (r.moved.isNotEmpty)
          ReadingSection(
            kicker: 'What moved since kickoff',
            child: ReadingCard(
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.tight,
                children: [
                  for (final m in r.moved)
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(child: Text(m.label, style: type.body)),
                        Text(
                          '${_fmt(m.from)} → ${_fmt(m.to)}',
                          style: type.dataStrong.copyWith(
                            color: m.to > m.from
                                ? ink.over
                                : m.to < m.from
                                ? ink.under
                                : ink.close,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
