import 'package:flutter/material.dart';

import '../../theme.dart';
import '../explorer/explorer_bundle.dart' show grouped;
import '../loading/loading_surface.dart';
import '../live/live_feed.dart' show feedTime;
import '../state/state_words.dart';
import 'forecast_record.dart';

/// A tier's name and its one line, in the record's words.
String tierName(ProvenanceTier tier) => switch (tier) {
  ProvenanceTier.verified => ProvenanceWords.verified,
  ProvenanceTier.attested => ProvenanceWords.attested,
  ProvenanceTier.afterTheFact => ProvenanceWords.afterTheFact,
};

String tierLine(ProvenanceTier tier) => switch (tier) {
  ProvenanceTier.verified => ProvenanceWords.verifiedLine,
  ProvenanceTier.attested => ProvenanceWords.attestedLine,
  ProvenanceTier.afterTheFact => ProvenanceWords.afterTheFactLine,
};

/// The record by provenance tier: TIER, FORECASTS, SETTLED, one row per
/// tier and never one total. Attested says its closed scope beneath it;
/// after the fact never settles.
class TierRecordTable extends StatelessWidget {
  const TierRecordTable({super.key, required this.rows});
  final List<TierRecord> rows;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final rule = QuantlayRegisterTheme.of(context).rule;
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: child,
    );
    Widget head(String label, {bool end = false}) => cell(
      Text(
        label,
        textAlign: end ? TextAlign.right : TextAlign.left,
        style: type.metadata,
      ),
    );
    Widget count(String value) =>
        cell(Text(value, textAlign: TextAlign.right, style: type.data));
    final scope = ProvenanceWords.attestedScope(
      attestedWeeks.map((w) => ProvenanceWords.weekOf(w.$1, w.$2)).join(', '),
    );
    return Column(
      key: const ValueKey('track-record-tiers'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          columnWidths: const {
            0: FlexColumnWidth(3),
            1: FlexColumnWidth(1.4),
            2: FlexColumnWidth(1.4),
          },
          border: TableBorder(horizontalInside: BorderSide(color: rule)),
          children: [
            TableRow(
              children: [
                head(ProvenanceWords.tier),
                head(ProvenanceWords.forecasts, end: true),
                head(ProvenanceWords.settledColumn, end: true),
              ],
            ),
            for (final row in rows)
              TableRow(
                key: ValueKey('track-record-tier:${row.tier.name}'),
                children: [
                  cell(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(tierName(row.tier), style: type.body),
                        Text(
                          row.tier == ProvenanceTier.attested
                              ? '${tierLine(row.tier)} $scope'
                              : tierLine(row.tier),
                          style: type.caption,
                        ),
                      ],
                    ),
                  ),
                  count(grouped(row.forecasts)),
                  count(
                    row.settled == null
                        ? ProvenanceWords.never
                        : grouped(row.settled!),
                  ),
                ],
              ),
          ],
        ),
        Text(ProvenanceWords.recordNote, style: type.caption),
      ],
    );
  }
}

class ForecastRecordDetails extends StatelessWidget {
  const ForecastRecordDetails({super.key, required this.record});
  final Future<ForecastRecord> record;
  @override
  Widget build(BuildContext context) => FutureBuilder<ForecastRecord>(
    future: record,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data == null) {
        if (snapshot.hasError) {
          return const Text(
            'The saved forecast record is unavailable. Try again later.',
          );
        }
        // The proof, the sentence under it and the first records.
        return const LoadingSurface(
          label: 'The saved forecast record',
          height: 180,
          layout: SkeletonLayout.lines,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(data.proof, style: context.qlText.titleMedium),
          Text(
            '${data.matched.length} forecasts linked to verified final results. '
            'Only a verified publication before kickoff, an exact event match, '
            'and a full-game final count toward calibration.',
            style: context.qlText.bodyMedium,
          ),
          TierRecordTable(rows: data.tiers),
          if (data.matched.isEmpty)
            Text(
              'Saved issue dates alone do not prove a forecast was published before a game. '
              'The retained forecasts below can be inspected now; accuracy is not yet established.',
              style: context.qlText.bodySmall,
            ),
          Text('Saved forecasts', style: context.qlText.titleSmall),
          for (final forecast in data.saved) ...[
            const Divider(height: 1),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  '${forecast.awayCode} at ${forecast.homeCode} · W${forecast.week} ${forecast.season}',
                  style: context.qlText.titleSmall,
                ),
                Text(
                  'Saved ${feedTime(forecast.publishedAt)}',
                  style: context.qlText.bodySmall,
                ),
                SelectableText(
                  'Forecast ${forecast.digest}',
                  style: context.qlText.labelSmall,
                ),
              ],
            ),
          ],
        ],
      );
    },
  );
}
