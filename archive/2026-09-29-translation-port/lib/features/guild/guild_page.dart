import '../../layout/compact_layout.dart';

import 'package:flutter/material.dart';

import '../../layout/adaptation.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/inset_panel.dart';
import '../../widgets/common.dart' show QBadge;
import '../../widgets/surface.dart';
import '../explorer/inner_games_bar.dart';
import 'guild_content.dart';
import 'guild_controller.dart';
import 'guild_detail.dart';
import 'guild_reading_pages.dart';
import 'guild_widgets.dart';

class GuildPage extends StatefulWidget {
  const GuildPage({
    super.key,
    required this.controller,
    this.onDestination,
    this.dock,
  });
  final GuildController controller;
  final Widget? dock;
  final ValueChanged<int>? onDestination;
  @override
  State<GuildPage> createState() => _GuildPageState();
}

class _GuildPageState extends State<GuildPage> {
  late final scroll = ScrollController(
    initialScrollOffset: widget.controller.overviewOffset,
  );
  final work = GlobalKey();
  final chapters = List.generate(6, (_) => GlobalKey());
  GuildController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    scroll.addListener(rememberPosition);
  }

  void rememberPosition() {
    if (scroll.hasClients) c.overviewOffset = scroll.offset;
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void destination(int value) {
    if (value == 4) {
      scroll.animateTo(
        0,
        duration: context.qlMotion,
        curve: Curves.easeOutCubic,
      );
    } else if (widget.onDestination != null) {
      widget.onDestination!(value);
    } else {
      Navigator.maybePop(context, value);
    }
  }

  Future<void> read(WidgetBuilder builder) async {
    final games = GameNavigationScope.maybeOf(context);
    final next = await Navigator.push<int>(
      context,
      quantlayRoute<int>(
        context,
        pattern: QuantlayTransition.detail,
        builder: (routeContext) => games == null
            ? builder(routeContext)
            : GameNavigationScope(
                controller: games.notifier!,
                onOpen: (game) {
                  Navigator.pop(routeContext);
                  games.onOpen(game);
                },
                child: builder(routeContext),
              ),
      ),
    );
    if (mounted && next != null) destination(next);
  }

  void project(GuildProject project) =>
      read((_) => GuildDetailPage(controller: c, project: project));
  void notes() => read((_) => GuildNotesPage(controller: c));
  void funding() => read((_) => const GuildFundingPage());
  void question() {
    final p = guildProject('closer-look')!;
    c.edit(c.draftFor(p).copyWith(intent: GuildIntent.propose));
    project(p);
  }

  void seeWork() {
    if (work.currentContext != null) {
      Scrollable.ensureVisible(
        work.currentContext!,
        alignment: .04,
        duration: context.qlStoryMotion,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => GuildFrame(
    key: const ValueKey('guild-page'),
    scroll: scroll,
    sections: chapters,
    dock: widget.dock,
    onDestination: destination,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: QCompact.of(context) ? QCompact.blockGap : context.qlSpacing.vertical(QSpace.base),
      children: [
        // Compact: the "work, in public" panel reshaped as the opening
        // card, with its own label, headline, body, count and action.
        if (QCompact.of(context)) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const QCompactPageHeader(title: 'The guild', eyebrow: 'Open questions · Public project briefs'),
          QCompactHero(key: chapters[0], kicker: 'The work, in public',
            headline: 'The house has infrastructure.\nWe should have ours.',
            body: 'Open questions, public briefs, and the evidence behind them. Anyone can read. Start with a question in the register below.',
            number: '${guildProjects.length}', meta: 'Public questions',
            action: 'Read the open questions', onPressed: seeWork),
          const SizedBox(height: QCompact.gap),
          // The desktop's own role for the second action: outlined, not text.
          Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: question, child: const Text('Draft a question'))),
        ]) else const QPageMasthead(
          title: 'The guild',
          eyebrow: 'Open questions · Public project briefs',
        ),
        if (!QCompact.of(context)) QInsetPanel(
          key: chapters[0],
          treatment: QInsetTreatment.register,
          label: 'The work, in public',
          child: AnalysisPair(
            supportOffset: 0,
            primaryFlex: 5,
            supportFlex: 4,
            primary: QColumn(
              crossAxisAlignment: CrossAxisAlignment.start,
              gap: QSpace.base,
              children: [
                Text(
                  'The house has infrastructure.\nWe should have ours.',
                  style: context.qlType.displayMedium,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Text(
                    'Open questions, public briefs, and the evidence behind them. Anyone can read. Start with a question in the register below.',
                    style: context.qlType.bodyLarge,
                  ),
                ),
                QWrap(
                  gap: QSpace.snug,
                  children: [
                    FilledButton(
                      onPressed: seeWork,
                      child: const Text('Read the open questions'),
                    ),
                    OutlinedButton(
                      onPressed: question,
                      child: const Text('Draft a question'),
                    ),
                  ],
                ),
              ],
            ),
            support: const _GuildState(),
          ),
        ),
        AnalysisPair(
          key: work,
          primaryFlex: 4,
          supportFlex: 3,
          equalHeight: true,
          primary: QInsetPanel(
            key: chapters[1],
            treatment: QInsetTreatment.register,
            label: '01 · The queue · Questions to investigate',
            child: _QuestionRegister(onRead: project),
          ),
          support: QInsetPanel(
            key: chapters[2],
            treatment: QInsetTreatment.register,
            label: '02 · Briefs · What is known so far',
            child: _BriefRegister(onRead: project),
          ),
        ),
        if (QCompact.of(context)) const _GuildState(),
        LayoutBuilder(
          builder: (context, bounds) {
            final panels = [
              QInsetPanel(
                key: chapters[3],
                treatment: QInsetTreatment.register,
                label: '03 · Ways in',
                inset: false,
                child: _WaysIn(
                  onQuestions: seeWork,
                  onDraft: question,
                  onFunding: funding,
                ),
              ),
              QInsetPanel(
                key: chapters[4],
                treatment: QInsetTreatment.register,
                label: '04 · What a contribution needs',
                child: _ContributionTerms(),
              ),
              QInsetPanel(
                key: chapters[5],
                treatment: QInsetTreatment.register,
                label: '05 · Check the work',
                child: _EvidenceDoor(
                  onNotes: notes,
                  onRead: () => project(guildProject('closer-look')!),
                ),
              ),
            ];
            if (bounds.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                1050) {
              return QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: panels,
              );
            }
            return QRow(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: panels[0]),
                Expanded(flex: 4, child: panels[1]),
                Expanded(flex: 3, child: panels[2]),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _GuildState extends StatelessWidget {
  const _GuildState();
  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.snug,
    children: [
      const GuildLabel('STATE OF THE GUILD · BRIEFS UPDATED 18 SEP 2026'),
      QRow(
        crossAxisAlignment: CrossAxisAlignment.start,
        gap: QSpace.snug,
        children: [
          Expanded(
            child: _Metric(
              '${guildProjects.length}',
              'Public questions',
              prominent: true,
            ),
          ),
          const Expanded(
            child: _Metric('—', 'Asserted claims', note: 'Not connected'),
          ),
        ],
      ),
      LayoutBuilder(
        builder: (context, box) {
          final columns =
              box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 420
              ? 4
              : 2;
          final width =
              (box.maxWidth -
                  context.qlSpacing.horizontal(QSpace.snug) * (columns - 1)) /
              columns;
          return QWrap(
            gap: QSpace.snug,
            lineGap: QSpace.snug,
            children: [
              for (final metric in [
                _Metric(
                  '${guildProjects.length}',
                  'Project briefs',
                  small: true,
                ),
                const _Metric(
                  '—',
                  'Negative results',
                  small: true,
                  note: 'Not published',
                ),
                const _Metric(
                  '—',
                  'Contributors',
                  small: true,
                  note: 'Not published',
                ),
                const _Metric('18 Sep', 'Last brief update', small: true),
              ])
                SizedBox(width: width, child: metric),
            ],
          );
        },
      ),
      Text(
        'Project briefs describe the work and its limits. Claim totals, contributor counts, and research results are not published yet.',
        style: context.qlType.caption,
      ),
    ],
  );
}

class _Metric extends StatelessWidget {
  const _Metric(
    this.value,
    this.label, {
    this.prominent = false,
    this.small = false,
    this.note,
  });
  final String value, label;
  final String? note;
  final bool prominent, small;
  @override
  Widget build(BuildContext context) {
    final tones = QuantlayRegisterTheme.of(context);
    final ink = prominent ? tones.onLead : context.qlScheme.onSurface;
    return Container(
      constraints: BoxConstraints(minHeight: small ? 100 : 126),
      padding: context.qlSpacing.cardPadding,
      decoration: BoxDecoration(
        color: prominent
            ? tones.lead
            : !small
            ? tones.tileStrong
            : label == 'Negative results'
            ? tones.accentWash
            : tones.tile,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(
            prominent ? context.qlShapes.lgInc : context.qlShapes.sm,
          ),
          topRight: Radius.circular(
            !small && !prominent ? context.qlShapes.lgInc : context.qlShapes.sm,
          ),
          bottomLeft: Radius.circular(context.qlShapes.sm),
          bottomRight: Radius.circular(
            small ? context.qlShapes.lgInc : context.qlShapes.sm,
          ),
        ),
      ),
      child: QColumn(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        gap: QSpace.tight,
        children: [
          Text(
            value,
            style:
                (small ? context.qlType.dataMedium : context.qlType.dataLarge)
                    .copyWith(color: ink),
          ),
          Text(
            label.toUpperCase(),
            style: context.qlType.metadata.copyWith(color: ink),
          ),
          if (note != null)
            Text(note!, style: context.qlType.caption.copyWith(color: ink)),
        ],
      ),
    );
  }
}

class _QuestionRegister extends StatelessWidget {
  const _QuestionRegister({required this.onRead});
  final ValueChanged<GuildProject> onRead;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = !QCompact.of(context) &&
          box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 560;
      Widget question(GuildProject p) => Semantics(
        button: true,
        child: InkWell(
          key: ValueKey('guild-question-${p.id}'),
          onTap: () => onRead(p),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: context.qlSpacing.vertical(QSpace.snug),
            ),
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              gap: QSpace.tight,
              children: [
                Text(p.question, style: context.qlType.body),
                Text(
                  p.category.label.toUpperCase(),
                  style: context.qlType.metadata,
                ),
              ],
            ),
          ),
        ),
      );
      Widget cell(Widget child, {bool end = false}) => Padding(
        padding: EdgeInsetsDirectional.only(
          start: context.qlSpacing.horizontal(QSpace.snug),
        ),
        child: Align(
          alignment: end ? Alignment.centerRight : Alignment.centerLeft,
          child: child,
        ),
      );
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          if (wide)
            Table(
              key: const ValueKey('guild-question-table'),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {
                0: FlexColumnWidth(5),
                1: FlexColumnWidth(1.2),
                2: FlexColumnWidth(1.8),
                3: FlexColumnWidth(1),
              },
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: QuantlayRegisterTheme.of(context).rule,
                ),
              ),
              children: [
                TableRow(
                  children: [
                    for (final text in [
                      'QUESTION',
                      'ASSERTED BY',
                      'STATUS',
                      _updatedHead,
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          text,
                          textAlign: text == 'QUESTION'
                              ? TextAlign.start
                              : TextAlign.end,
                          style: context.qlType.metadata,
                        ),
                      ),
                  ],
                ),
                for (final p in guildProjects)
                  TableRow(
                    children: [
                      question(p),
                      cell(
                        Text(
                          '—',
                          semanticsLabel: 'Assertion count not available',
                          style: context.qlType.data,
                        ),
                        end: true,
                      ),
                      cell(GuildStatus(p.stage)),
                      cell(
                        Text(_updated, style: context.qlType.metadata),
                        end: true,
                      ),
                    ],
                  ),
              ],
            )
          else
            // Narrow, each question is an index card: the three slots a
            // reader chooses on, and the brief holds the rest.
            for (final p in guildProjects)
              _IndexCard(project: p, onRead: onRead),
          Text(
            'Every question links to its brief, current standing, and next step. Reader assertion counts are not connected; a dash is not a zero.',
            style: context.qlType.caption,
          ),
        ],
      );
    },
  );
}

/// A question as the guild list gives it where there is no room for the
/// table: an index card of three slots, its status beside its date, the
/// question, and the next step on one line, and nothing else. A reader
/// scanning the guild is choosing which question to open, and the question
/// is what they choose on: it is the largest thing on the card and is never
/// cut. No prose, no action, no evidence; those are the brief's.
class _IndexCard extends StatelessWidget {
  const _IndexCard({required this.project, required this.onRead});
  final GuildProject project;
  final ValueChanged<GuildProject> onRead;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, p = project;
    return QSurface(
      role: QSurfaceRole.sheet,
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        child: InkWell(
          key: ValueKey('guild-question-${p.id}'),
          onTap: () => onRead(p),
          child: Padding(
            padding: context.qlSpacing.cardPadding,
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: [
                Row(
                  children: [
                    QBadge(
                      p.category.label.toUpperCase(),
                      ink: QuantlaySurfaces.of(context).focus,
                    ),
                    const Spacer(),
                    Text(
                      p.shortDateLabel.toUpperCase(),
                      style: type.metadata,
                    ),
                  ],
                ),
                Text(
                  p.question,
                  style: QuantlayTypography.editorial(
                    context.qlText.titleMedium!,
                  ),
                ),
                // Out of its brief the step needs its label.
                Text(
                  'Next · ${p.next}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.caption,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BriefRegister extends StatelessWidget {
  const _BriefRegister({required this.onRead});
  final ValueChanged<GuildProject> onRead;
  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.snug,
    children: [
      for (final p in guildProjects) ...[
        InkWell(
          key: ValueKey('guild-brief-${p.id}'),
          onTap: () => onRead(p),
          child: Semantics(
            button: true,
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: [
                QWrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GuildStatus(p.stage),
                    Text(_updated, style: context.qlType.metadata),
                  ],
                ),
                Text(p.shortTitle, style: context.qlType.labelMultiline),
                Text(p.deck, style: context.qlType.caption),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: QuantlayRegisterTheme.of(context).rule),
      ],
      Text(
        'These are public project summaries. Reproducible studies, including negative results, will be identified separately when published.',
        style: context.qlType.caption,
      ),
    ],
  );
}

class _WaysIn extends StatelessWidget {
  const _WaysIn({
    required this.onQuestions,
    required this.onDraft,
    required this.onFunding,
  });
  final VoidCallback onQuestions, onDraft, onFunding;
  @override
  Widget build(BuildContext context) => QColumn(
    key: const ValueKey('guild-ways-in'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.snug,
    children: [
      for (final (index, item) in [
        (
          'OPEN NOW',
          'Read the questions',
          'Read every brief, its evidence, and its limits without an account.',
          onQuestions,
        ),
        (
          'ON THIS DEVICE',
          'Draft a question',
          'Keep a question with its source brief. Public submission is not connected yet.',
          onDraft,
        ),
        (
          'NOT OPEN YET',
          'Contribute to a project',
          'Access, credit, and working data need agreed terms before a contribution begins.',
          null,
        ),
        (
          'NOT OPEN YET',
          'Support the work',
          'Read the funding directions and what must be published before payments open.',
          onFunding,
        ),
      ].indexed)
        QSurface(
          key: ValueKey('guild-way-$index'),
          role: QSurfaceRole.sheet,
          child: InkWell(
            onTap: item.$4,
            borderRadius: BorderRadius.circular(
              QuantlaySurfaces.of(context).radius(QSurfaceRole.sheet),
            ),
            child: Padding(
              padding: context.qlSpacing.cardPadding,
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.tight,
                children: [
                  Text(item.$2, style: context.qlType.labelMultiline),
                  GuildStatus(item.$1),
                  Text(item.$3, style: context.qlType.caption),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

class _ContributionTerms extends StatelessWidget {
  const _ContributionTerms();
  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.base,
    children: [
      for (final item in [
        (
          'CREDIT',
          'A named question, the work you offer, and how it should be credited.',
        ),
        (
          'COMPUTE',
          'An agreed workload and budget. No contributor allocation is available yet.',
        ),
        (
          'DATA',
          'Sources, coverage, permitted uses, and access terms stated before work begins.',
        ),
        (
          'A VERDICT',
          'A comparison that could disprove the claim, with limitations kept beside the result.',
        ),
      ])
        QColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          gap: QSpace.tight,
          children: [GuildLabel(item.$1), Text(item.$2)],
        ),
      Text(
        'Drafts stay on this device until you copy them. Saving a draft does not submit it or grant access.',
        style: context.qlType.caption,
      ),
    ],
  );
}

class _EvidenceDoor extends StatelessWidget {
  const _EvidenceDoor({required this.onNotes, required this.onRead});
  final VoidCallback onNotes, onRead;
  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.start,
    gap: QSpace.base,
    children: [
      Text('Evidence beside the claim.', style: context.qlType.headline),
      const Text(
        'Each brief separates what exists, what remains unverified, and what would be needed next.',
      ),
      OutlinedButton(
        onPressed: onRead,
        child: const Text('Read the research brief'),
      ),
      TextButton(onPressed: onNotes, child: const Text('Read the notebook')),
      Text(
        '${guildUpdates.length} dated interface notes · 18 Sep 2026',
        style: context.qlType.metadata,
      ),
    ],
  );
}

/// When the briefs were last updated, as the queue's UPDATED column and the
/// register say it at every width.
const _updatedHead = 'UPDATED';
const _updated = '18 SEP';
