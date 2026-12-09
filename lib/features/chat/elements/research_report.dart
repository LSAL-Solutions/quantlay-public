import 'package:flutter/material.dart';

import '../../../layout/spacing.dart';
import '../../../theme.dart';
import 'chat_markdown.dart';
import 'element_parts.dart';
import 'sources.dart';

/// One part of a report: its heading and its words, in markdown.
typedef ReportSection = ({String heading, String body});

/// A piece the report read.
typedef ReportSource = ({String title, String url, String site});

/// A report the Desk wrote (assistant-ui's research report, owner
/// 2026-09-30, in the site's own theme): the title with its count ("3
/// sections · 5 sources"), the summary, each section under a rule with its
/// heading and its words (drawn by [ChatMarkdown], so `[1]` cites a source),
/// then the numbered sources, each opening in a new tab.
class ResearchReport extends StatelessWidget {
  const ResearchReport({
    super.key,
    required this.title,
    required this.summary,
    required this.sections,
    required this.sources,
    this.onCite,
  });
  final String title, summary;
  final List<ReportSection> sections;
  final List<ReportSource> sources;

  /// A citation `[n]` tapped in the words; without it the numbers stay
  /// words.
  final ValueChanged<int>? onCite;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final refs = [
      for (final (i, s) in sources.indexed)
        SourceRef(index: i + 1, title: s.title, url: s.url, site: s.site),
    ];
    final meta = [
      '${sections.length} ${sections.length == 1 ? 'section' : 'sections'}',
      '${sources.length} ${sources.length == 1 ? 'source' : 'sources'}',
    ].join(' · ');
    Widget rule() => const Divider();
    return DecoratedBox(
      decoration: elementSurface(context, radius: context.qlShapes.lgInc),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.snug,
          children: [
            Semantics(
              header: true,
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.hair,
                children: [
                  Text('Report · $meta', style: type.kicker),
                  Text(
                    title,
                    style: weighted(
                      context.qlText.titleMedium ?? type.finding,
                      FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (summary.trim().isNotEmpty)
              ChatMarkdown(
                summary,
                style: type.bodyLarge,
                onCite: onCite,
                sources: refs,
              ),
            for (final section in sections) ...[
              rule(),
              Semantics(
                header: true,
                child: Text(
                  section.heading,
                  style: weighted(type.label, FontWeight.w700),
                ),
              ),
              ChatMarkdown(section.body, onCite: onCite, sources: refs),
            ],
            if (refs.isNotEmpty) ...[
              rule(),
              Text('Sources', style: type.kicker),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final ref in refs) SourceRow(ref)],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
