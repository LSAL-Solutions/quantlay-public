import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../platform/external_link.dart';
import '../../theme.dart';
import '../../widgets/team_split_bar.dart' show TeamSplitBar;
import 'game_reading.dart';
import 'reading_sections.dart';
import 'research_presentation.dart';
import 'research_report.dart';

/// The Desk's report as a column is set (owner 2026-10-22: "look like a true report page like from a news or sports
/// column or editorial … expressive typography"; "mobile needs the same treatment as well"): a masthead over the two
/// teams' colours, the headline at display size, the standfirst and the byline; the story in the serif at a column's
/// measure, opening on a drop cap, its sources as superscript numbers that open them and as endnotes at its foot;
/// numbered section heads, the decisive question as a pull quote, the insights as numbered sidebars, the charts as
/// figures, and what remains uncertain as an editor's note. Wider, a rail beside the column carries the game's
/// numbers and the report's editions; on a phone they follow the byline.
///
/// Every layout shares site-owned type ([QuantlayReportType]), spacing, surfaces and chart tokens. JSON controls the
/// story and placement, never styling or executable markup.
class ResearchArticle extends StatelessWidget {
  const ResearchArticle({
    super.key,
    required this.report,
    this.onOpenLink = openExternalLink,
    this.numbers,
    this.editions,
  });
  final ResearchReport report;
  final ValueChanged<Uri> onOpenLink;

  /// The game's numbers, in the rail ([rail] true) or across the column.
  final Widget Function(BuildContext context, bool rail)? numbers;

  /// The report's editions, the same.
  final Widget Function(BuildContext context, bool rail)? editions;

  /// The rail stands beside the column from this width of the article.
  static const railFrom = 1000.0, railWidth = 300.0;

  @override
  Widget build(BuildContext context) {
    final p = report.presentation;
    return KeyedSubtree(
      key: ValueKey('report-layout-${p?.layout ?? 'legacy'}'),
      child: SelectionArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final rail = box.maxWidth >= railFrom && (numbers != null || editions != null);
            final story = _Story(
              report: report,
              onOpenLink: onOpenLink,
              aside: rail
                  ? null
                  : [?editions?.call(context, false), ?numbers?.call(context, false)],
            );
            if (!rail) return story;
            final rt = QuantlayReportType.of(context);
            final gap = context.qlSpacing.horizontal(QSpace.chapter);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: ConstrainedBox(constraints: BoxConstraints(maxWidth: rt.measure), child: story),
                  ),
                ),
                SizedBox(width: gap),
                SizedBox(
                  width: railWidth,
                  child: QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.section,
                    children: [?numbers?.call(context, true), ?editions?.call(context, true)],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The report's sources by number, as its endnotes list them.
class _Citer {
  _Citer(this.report, this.open);
  final ResearchReport report;
  final ValueChanged<Uri> open;

  List<(int, Map<String, dynamic>)> refs(Iterable<String> claims) {
    final all = report.sources;
    return [
      for (final source in report.sourcesForClaims(claims))
        (all.indexWhere((s) => s['id'] == source['id']) + 1, source),
    ];
  }

  /// The numbers after a sentence, raised and small, each opening its source.
  InlineSpan? marks(BuildContext context, Iterable<String> claims) {
    final found = refs(claims);
    if (found.isEmpty) return null;
    final rt = QuantlayReportType.of(context);
    return WidgetSpan(
      alignment: PlaceholderAlignment.top,
      child: Padding(
        padding: const EdgeInsets.only(left: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, (n, source)) in found.indexed) ...[
              // Commas between them, as a column sets them: "1,6", never "16".
              if (i > 0) ExcludeSemantics(child: Text(',', style: rt.mark)),
              Semantics(
                link: true,
                label: 'Source $n: ${source['title']}',
                excludeSemantics: true,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _link(source['url'], open),
                    child: Text('$n', style: rt.mark),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Story extends StatelessWidget {
  const _Story({required this.report, required this.onOpenLink, this.aside});
  final ResearchReport report;
  final ValueChanged<Uri> onOpenLink;

  /// What the rail would carry, where there is none: after the byline.
  final List<Widget>? aside;

  @override
  Widget build(BuildContext context) {
    final p = report.presentation, rt = QuantlayReportType.of(context), type = context.qlType;
    final cite = _Citer(report, onOpenLink);
    final space = context.qlSpacing;
    final gap = SizedBox(height: space.vertical(QSpace.section));
    var figures = 0;

    List<Widget> visuals(int section) {
      if (p == null) return [];
      return [
        for (final chart in p.charts.where((c) => c.afterSection == section)) ...[
          ReportChartCard(
            key: ValueKey(chart.id),
            chart: chart,
            number: ++figures,
            sources: _SourceLine(
              refs: cite.refs([...chart.claimIds, ...chart.points.expand((p) => p.claimIds)]),
              open: onOpenLink,
            ),
          ),
          gap,
        ],
        for (final item in p.media.where((m) => m.afterSection == section)) ...[
          ReportMediaCard(key: ValueKey(item.id), item: item, source: report.source(item.sourceId), onOpenLink: onOpenLink),
          gap,
        ],
      ];
    }

    Widget insights(ReportPresentation p) => _Sidebars(
      kicker: switch (p.layout) {
        'game_flow' => 'The game in phases',
        'matchup' => 'Matchups that matter',
        _ => 'What changes from here',
      },
      items: p.insights,
      cite: cite,
      sequence: p.layout == 'game_flow',
    );

    final (away, home) = _teams(report.data['gameId']);
    final checkpoint = researchCheckpointLabels[report.data['checkpoint']] ?? 'Report';
    // The paragraph the story opens on, which takes the drop cap.
    final opening = [for (final s in report.sections) ...s['paragraphs'] as List].firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The masthead: the edition and the Desk, over the two teams' colours.
        Text('$checkpoint · The Desk'.toUpperCase(), style: rt.masthead),
        SizedBox(height: space.vertical(QSpace.tight)),
        _TeamRule(away: away, home: home),
        SizedBox(height: space.vertical(QSpace.roomy)),
        Semantics(header: true, child: Text(report.headline, style: rt.headline)),
        SizedBox(height: space.vertical(QSpace.base)),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: report.dek),
            ?cite.marks(context, List<String>.from(report.data['leadClaimIds'] as List? ?? [])),
          ]),
          style: rt.dek,
        ),
        SizedBox(height: space.vertical(QSpace.roomy)),
        _Byline(text: 'By the Desk · Sources through ${_day(report.cutoff)} · ${_minutes(report)} min read'),
        if (aside case final aside? when aside.isNotEmpty) ...[
          for (final widget in aside) ...[SizedBox(height: space.vertical(QSpace.roomy)), widget],
        ],
        gap,
        if (p != null) ...[
          _PullQuote(label: p.focus.title, quote: p.focus.text, marks: cite.marks(context, p.focus.claimIds)),
          gap,
          if (p.layout != 'turning_point') ...[insights(p), gap],
        ],
        ...visuals(-1),
        for (final (i, section) in report.sections.indexed) ...[
          _SectionHead(number: i + 1, heading: section['heading'] as String),
          SizedBox(height: space.vertical(QSpace.base)),
          for (final paragraph in section['paragraphs'] as List) ...[
            _Paragraph(
              text: (paragraph as Map)['text'] as String,
              marks: cite.marks(context, List<String>.from(paragraph['claimIds'] as List? ?? [])),
              style: rt.body,
              dropCap: identical(paragraph, opening) ? rt.dropCap : null,
            ),
            SizedBox(height: space.vertical(QSpace.base)),
          ],
          gap,
          ...visuals(i),
          if (i == 0 && p?.layout == 'turning_point') ...[insights(p!), gap],
        ],
        if (p?.chartsUnavailableReason case final reason?) ...[Text(reason, style: rt.note), gap],
        if (report.limitations.isNotEmpty) ...[_EditorsNote(notes: report.limitations), gap],
        if (p != null && p.mediaSearch.values.any((s) => s['status'] == 'unavailable')) ...[
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Media availability', style: type.label),
            children: [
              for (final key in ['videos', 'images'])
                if (p.mediaSearch[key]['status'] == 'unavailable')
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(key == 'videos' ? 'Video links' : 'Matchup photos'),
                    subtitle: Text(p.mediaSearch[key]['note'] as String),
                  ),
            ],
          ),
          gap,
        ],
        _Endnotes(sources: report.sources, open: onOpenLink),
      ],
    );
  }

  /// The game's two teams from its id ("2026_07_NE_CHI").
  static (String, String) _teams(dynamic id) {
    final parts = id is String ? id.split('_') : const <String>[];
    return parts.length >= 4 ? (parts[2], parts[3]) : ('', '');
  }

  /// About how long the story takes to read, at a reader's 230 words a minute.
  static int _minutes(ResearchReport r) {
    final p = r.presentation;
    final words = [
      r.dek,
      for (final s in r.sections)
        for (final para in s['paragraphs'] as List) (para as Map)['text'] as String,
      if (p != null) ...[p.focus.text, for (final i in p.insights) i.text],
    ].fold(0, (n, text) => n + text.split(RegExp(r'\s+')).length);
    return math.max(1, (words / 230).round());
  }
}

/// A thin rule in the two teams' colours under the masthead: the game the column is about.
class _TeamRule extends StatelessWidget {
  const _TeamRule({required this.away, required this.home});
  final String away, home;
  @override
  Widget build(BuildContext context) {
    final (a, h) = TeamSplitBar.colors(away, home);
    return ExcludeSemantics(
      child: SizedBox(
        height: 4,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: [
          Expanded(child: ColoredBox(color: a)),
          Expanded(child: ColoredBox(color: h)),
        ]),
      ),
    );
  }
}

/// Who wrote it, when its sources stop and how long it takes, between hairlines.
class _Byline extends StatelessWidget {
  const _Byline({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    final rt = QuantlayReportType.of(context);
    final rule = BorderSide(color: rt.rule);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: rule, bottom: rule)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(text.toUpperCase(), style: rt.byline),
      ),
    );
  }
}

/// A section's head: its number in the accent, its heading in the condensed caps, under a short rule.
class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.number, required this.heading});
  final int number;
  final String heading;
  @override
  Widget build(BuildContext context) {
    final rt = QuantlayReportType.of(context);
    return Semantics(
      header: true,
      label: heading,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 32, height: 3, child: ColoredBox(color: rt.accent)),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: number.toString().padLeft(2, '0'), style: rt.sectionNumber),
              const TextSpan(text: '   '),
              TextSpan(text: heading.toUpperCase()),
            ]),
            style: rt.section,
          ),
        ],
      ),
    );
  }
}

/// A paragraph of the story with its source numbers; the first opens on a drop cap three lines deep, the text
/// running beside it and then under it at the column's full width.
class _Paragraph extends StatelessWidget {
  const _Paragraph({required this.text, required this.marks, required this.style, this.dropCap});
  final String text;
  final InlineSpan? marks;
  final TextStyle style;
  final TextStyle? dropCap;

  static const _lines = 3;

  @override
  Widget build(BuildContext context) {
    InlineSpan span(String words, {bool last = true}) =>
        TextSpan(children: [TextSpan(text: words), if (last) ?marks]);
    final cap = dropCap;
    if (cap == null || text.length < 2) return Text.rich(span(text), style: style);
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final direction = Directionality.of(context);
        final letter = text.characters.first, rest = text.characters.skip(1).toString();
        final line = (TextPainter(
          text: TextSpan(text: 'Hg', style: style),
          textDirection: direction,
          textScaler: scaler,
        )..layout()).height;
        final depth = line * _lines;
        // The cap stands as deep as its lines, its own height set to them.
        final capStyle = cap.copyWith(height: depth / scaler.scale(cap.fontSize ?? 72) * .98);
        final capPainter = TextPainter(
          text: TextSpan(text: letter, style: capStyle),
          textDirection: direction,
          textScaler: scaler,
        )..layout();
        const gutter = 8.0;
        final narrow = box.maxWidth - capPainter.width - gutter;
        if (narrow < box.maxWidth * .5) return Text.rich(span(text), style: style);
        final beside = TextPainter(
          text: TextSpan(text: rest, style: style),
          textDirection: direction,
          textScaler: scaler,
          maxLines: _lines,
        )..layout(maxWidth: narrow);
        var first = rest, second = '';
        if (beside.didExceedMaxLines) {
          var cut = beside.getPositionForOffset(Offset(narrow, depth - line / 2)).offset.clamp(0, rest.length);
          while (cut > 0 && rest[cut - 1] != ' ') {
            cut--;
          }
          if (cut > 0) {
            first = rest.substring(0, cut).trimRight();
            second = rest.substring(cut);
          }
        }
        return Semantics(
          label: text,
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: depth,
                    child: Text(letter, style: capStyle, textHeightBehavior: const TextHeightBehavior(
                      applyHeightToFirstAscent: false,
                    )),
                  ),
                  const SizedBox(width: gutter),
                  Expanded(child: Text.rich(span(first, last: second.isEmpty), style: style)),
                ],
              ),
              if (second.isNotEmpty) Text.rich(span(second), style: style),
            ],
          ),
        );
      },
    );
  }
}

/// The decisive question as a pull quote: large serif hung on a rule in the accent.
class _PullQuote extends StatelessWidget {
  const _PullQuote({required this.label, required this.quote, this.marks});
  final String label, quote;
  final InlineSpan? marks;
  @override
  Widget build(BuildContext context) {
    final rt = QuantlayReportType.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(left: BorderSide(color: rt.accent, width: 4))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 0, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(label.toUpperCase(), style: rt.pullLabel)),
            const SizedBox(height: 10),
            Text.rich(TextSpan(children: [TextSpan(text: quote), ?marks]), style: rt.pullQuote),
          ],
        ),
      ),
    );
  }
}

/// The insights as numbered sidebars: a big condensed numeral, the title, the text; two across in a column wide
/// enough, a game's phases always in order down it.
class _Sidebars extends StatelessWidget {
  const _Sidebars({required this.kicker, required this.items, required this.cite, required this.sequence});
  final String kicker;
  final List<ReportInsight> items;
  final _Citer cite;
  final bool sequence;
  @override
  Widget build(BuildContext context) {
    final rt = QuantlayReportType.of(context);
    final space = context.qlSpacing;
    Widget item(int i, ReportInsight insight) => DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: rt.rule))),
      child: Padding(
        padding: EdgeInsets.only(top: space.vertical(QSpace.base)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Text((i + 1).toString().padLeft(2, '0'), style: rt.sidebarNumber)),
            SizedBox(height: space.vertical(QSpace.tight)),
            Semantics(header: true, child: Text(insight.title, style: rt.sidebarTitle)),
            SizedBox(height: space.vertical(QSpace.tight)),
            Text.rich(
              TextSpan(children: [TextSpan(text: insight.text), ?cite.marks(context, insight.claimIds)]),
              style: rt.sidebarBody,
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(kicker.toUpperCase(), style: rt.pullLabel)),
        SizedBox(height: space.vertical(QSpace.base)),
        LayoutBuilder(
          builder: (context, box) {
            final across = !sequence && box.maxWidth >= 560 ? 2 : 1;
            final gap = space.horizontal(QSpace.roomy);
            if (across == 1) {
              return QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.roomy,
                children: [for (final (i, insight) in items.indexed) item(i, insight)],
              );
            }
            return QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.roomy,
              children: [
                for (var row = 0; row < items.length; row += 2)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: gap,
                    children: [
                      Expanded(child: item(row, items[row])),
                      Expanded(child: row + 1 < items.length ? item(row + 1, items[row + 1]) : const SizedBox()),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// A chart as the column's figure: its number and measure, its title, what it says, the values large beside their
/// bars, its scale, scope and sources.
class ReportChartCard extends StatelessWidget {
  const ReportChartCard({super.key, required this.chart, required this.sources, this.number = 1});
  final ReportChart chart;
  final Widget sources;
  final int number;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, bars = QuantlayBarTokens.of(context), rt = QuantlayReportType.of(context);
    final c = chart;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.qlScheme.onSurface, width: 1.5), bottom: BorderSide(color: rt.rule)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: QColumn(crossAxisAlignment: CrossAxisAlignment.stretch, gap: QSpace.base, children: [
          Text('Fig. $number · ${c.measure} · ${c.metric}'.toUpperCase(), style: rt.figureLabel),
          Semantics(header: true, child: Text(c.title, style: rt.figureTitle)),
          Text(c.takeaway, style: rt.sidebarBody),
          if (c.kind == 'sequence') ...[
            Text('0–${c.format(c.max)} · checkpoint order', style: type.caption),
            ExcludeSemantics(child: AspectRatio(aspectRatio: 2.4, child: CustomPaint(
              painter: _SequencePainter(values: c.points.map((p) => p.value / c.max).toList(), bars: bars)))),
            QWrap(alignment: WrapAlignment.spaceBetween, children: [
              Text(c.points.first.label, style: type.caption), Text(c.points.last.label, style: type.caption),
            ]),
          ],
          for (final point in c.points)
            QColumn(crossAxisAlignment: CrossAxisAlignment.stretch, gap: QSpace.tight, children: [
              // Exact labels and values remain readable without color, hover or a canvas.
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: Text(point.label, style: type.label)),
                  Text(c.format(point.value), style: rt.figureValue),
                ],
              ),
              if (c.kind == 'comparison') ReadingBar(value: point.value / c.max,
                color: bars.neutral, track: bars.track, height: bars.bar),
            ]),
          if (c.kind == 'comparison') Text('Scale: 0–${c.format(c.max)}', style: type.caption),
          Text(c.scope, style: type.caption),
          sources,
        ]),
      ),
    );
  }
}

/// A figure's sources on one line by their numbers, each opening its source.
class _SourceLine extends StatelessWidget {
  const _SourceLine({required this.refs, required this.open});
  final List<(int, Map<String, dynamic>)> refs;
  final ValueChanged<Uri> open;
  @override
  Widget build(BuildContext context) {
    if (refs.isEmpty) return const SizedBox.shrink();
    final rt = QuantlayReportType.of(context), type = context.qlType;
    return Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Sources', style: type.caption),
        for (final (n, source) in refs)
          Semantics(
            link: true,
            label: 'Source $n: ${source['title']}',
            excludeSemantics: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(onTap: _link(source['url'], open), child: Text('$n', style: rt.mark)),
            ),
          ),
      ],
    );
  }
}

class _SequencePainter extends CustomPainter {
  _SequencePainter({required this.values, required this.bars});
  final List<double> values;
  final QuantlayBarTokens bars;
  @override
  void paint(Canvas canvas, Size size) {
    final pad = bars.pill, width = size.width - 2 * pad, height = size.height - 2 * pad;
    final stroke = Paint()..color = bars.neutral..strokeWidth = bars.thin..style = PaintingStyle.stroke;
    final grid = Paint()..color = bars.track..strokeWidth = bars.thin;
    for (final y in [pad, pad + height / 2, pad + height]) {
      canvas.drawLine(Offset(pad, y), Offset(pad + width, y), grid);
    }
    final path = Path();
    for (final (i, value) in values.indexed) {
      final x = pad + i / (values.length - 1) * width, y = pad + (1 - value) * height;
      if (i == 0) { path.moveTo(x, y); } else { path.lineTo(x, y); }
      canvas.drawCircle(Offset(x, y), bars.thin, Paint()..color = bars.neutral);
    }
    canvas.drawPath(path, stroke);
  }
  @override
  bool shouldRepaint(_SequencePainter old) => old.values != values || old.bars != bars;
}

class ReportMediaCard extends StatelessWidget {
  const ReportMediaCard({super.key, required this.item, required this.source, required this.onOpenLink});
  final ReportMedia item;
  final Map<String, dynamic> source;
  final ValueChanged<Uri> onOpenLink;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, m = item, rt = QuantlayReportType.of(context);
    final open = _link(source['url'], onOpenLink);
    return ReadingCard(child: QColumn(crossAxisAlignment: CrossAxisAlignment.stretch, gap: QSpace.snug, children: [
      Text((m.type == 'video' ? 'Watch · ${source['publisher']}' : 'Matchup photo').toUpperCase(), style: rt.figureLabel),
      if (m.type == 'image')
        Semantics(link: true, label: 'Open photo source: ${m.alt}', child: InkWell(onTap: open,
          child: AspectRatio(aspectRatio: 16 / 9, child: Image.network(m.imageUrl.toString(),
            fit: BoxFit.contain, semanticLabel: m.alt,
            loadingBuilder: (context, child, progress) => progress == null ? child :
              Center(child: Text('Loading photo…', style: type.caption)),
            errorBuilder: (context, error, stack) => Center(child: TextButton.icon(
              onPressed: open, icon: const Icon(Icons.open_in_new),
              label: const Text('View photo at source'))))))),
      Semantics(header: true, child: Text(m.title, style: rt.sidebarTitle)),
      Text(m.relevance, style: rt.sidebarBody),
      if (m.caption != null) Text(m.caption!, style: type.caption),
      Text('${source['publisher']} · ${_date(source['availableAt'] as String)}', style: type.caption),
      QWrap(children: [
        TextButton.icon(onPressed: open, icon: Icon(m.type == 'video' ? Icons.play_circle_outline : Icons.open_in_new),
          label: Text(m.type == 'video' ? 'Watch at ${source['publisher']}' : 'Photo: ${m.credit}')),
        if (m.rights != null) TextButton(onPressed: _link(m.rights!['url'], onOpenLink), child: const Text('Image rights')),
      ]),
    ]));
  }
}

/// What remains uncertain, as the editor's note it is: set off by a rule, in the quiet serif.
class _EditorsNote extends StatelessWidget {
  const _EditorsNote({required this.notes});
  final List<String> notes;
  @override
  Widget build(BuildContext context) {
    final rt = QuantlayReportType.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: rt.accent, width: 2))),
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: QColumn(crossAxisAlignment: CrossAxisAlignment.stretch, gap: QSpace.base, children: [
          Semantics(header: true, child: Text('Editor’s note · What remains uncertain'.toUpperCase(), style: rt.pullLabel)),
          for (final note in notes) Text(note, style: rt.note),
        ]),
      ),
    );
  }
}

/// The sources at the story's foot, numbered as the text cites them, each opening its page.
class _Endnotes extends StatelessWidget {
  const _Endnotes({required this.sources, required this.open});
  final List<Map<String, dynamic>> sources;
  final ValueChanged<Uri> open;
  @override
  Widget build(BuildContext context) {
    final rt = QuantlayReportType.of(context), type = context.qlType;
    return QColumn(crossAxisAlignment: CrossAxisAlignment.stretch, gap: QSpace.base, children: [
      Semantics(header: true, child: Text('Sources (${sources.length})'.toUpperCase(), style: rt.section)),
      for (final (i, source) in sources.indexed)
        InkWell(
          onTap: _link(source['url'], open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 32, child: Text('${i + 1}', style: rt.endnoteNumber)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(source['title'] as String, style: rt.endnote),
                      Text(
                        '${source['publisher'] ?? Uri.tryParse(source['url'] as String? ?? '')?.host ?? source['kind']}'
                        ' · ${_date(source['availableAt'] as String)}',
                        style: type.caption,
                      ),
                    ],
                  ),
                ),
                if (_link(source['url'], open) != null)
                  Icon(Icons.north_east, size: 14, color: context.qlScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
    ]);
  }
}

/// The game's numbers beside the column (or across it on a phone): who wins and by how much, the likely score and
/// the total against its line.
class ReportNumbers extends StatelessWidget {
  const ReportNumbers({super.key, required this.reading, this.rail = true});
  final GameReading reading;
  final bool rail;
  @override
  Widget build(BuildContext context) {
    final r = reading, rt = QuantlayReportType.of(context), type = context.qlType;
    final away = r.game.win[r.away], home = r.game.win[r.home];
    if (away == null || home == null) return const SizedBox.shrink();
    final leader = away > home ? r.away : r.home;
    final scores = r.game.scoreMiddle;
    final first = (scores[r.home] ?? 0) >= (scores[r.away] ?? 0) ? r.home : r.away;
    final second = first == r.home ? r.away : r.home;
    final likely = scores[first] == null || scores[second] == null
        ? null
        : '$first ${scores[first]!.round()}–${scores[second]!.round()}';
    final total = r.game.total?.middle.round();
    final line = r.game.board?.total;
    Widget stat(String label, String value, String? note) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: rt.byline, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        // Three across a phone, a figure gives way to its third rather than breaking ("CHI 24–" / "20").
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(value, style: rt.railFigure, maxLines: 1),
        ),
        if (note != null) Text(note, style: type.caption),
      ],
    );
    final stats = [
      stat('Who wins', '${math.max(away, home)}', 'in 100 · ${teamName(r, leader)}'),
      if (likely != null) stat('Likely score', likely, null),
      if (total != null) stat('Total points', '$total', line == null ? null : 'line ${line.toStringAsFixed(1)}'),
    ];
    final title = Text('The numbers'.toUpperCase(), style: rt.pullLabel);
    final rule = BorderSide(color: rt.rule);
    if (!rail) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [for (final s in stats) Expanded(child: s)],
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: 6),
        for (final s in stats)
          DecoratedBox(
            decoration: BoxDecoration(border: Border(bottom: rule)),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: s),
          ),
      ],
    );
  }
}

VoidCallback? _link(dynamic value, ValueChanged<Uri> open) {
  final uri = value is String ? Uri.tryParse(value) : null;
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty && uri.userInfo.isEmpty ? () => open(uri) : null;
}
String _date(String value) => DateTime.tryParse(value)?.toUtc().toIso8601String()
  .replaceFirst('T', ' ').replaceFirst(RegExp(r':\d\d\.\d+Z$'), ' UTC') ?? value;

/// A day as a column dates its sources: "Oct 21, 2026".
String _day(String value) {
  final at = DateTime.tryParse(value)?.toUtc();
  if (at == null) return value;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[at.month - 1]} ${at.day}, ${at.year}';
}
