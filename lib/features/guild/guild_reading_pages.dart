import '../walkthrough/reading_guide.dart';
import '../../layout/adaptation.dart';
import '../../layout/compact_layout.dart';
import '../../layout/page_format.dart';
import '../../layout/spacing.dart';
import '../../widgets/inset_panel.dart';
import '../explorer/inner_games_bar.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import 'guild_content.dart';
import 'guild_controller.dart';
import 'guild_detail.dart';
import 'guild_widgets.dart';

/// Public funding goals. A progress track never invents a target or a balance.
class GuildFundingPage extends StatefulWidget {
  const GuildFundingPage({super.key, this.onDestination, this.onBack});
  final ValueChanged<int>? onDestination;
  final VoidCallback? onBack;
  @override
  State<GuildFundingPage> createState() => _GuildFundingPageState();
}

class _GuildFundingPageState extends State<GuildFundingPage> {
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GuildFrame(
    key: const ValueKey('guild-funding-page'),
    scroll: scroll,
    showSupport: false,
    backLabel: 'Back',
    back: widget.onBack ?? () => Navigator.pop(context),
    onDestination: widget.onDestination ?? (v) => Navigator.pop(context, v),
    child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        // The page header every page wears at its width.
        if (QCompact.of(context))
          const QCompactPageHeader(
            title: 'Support the work',
            eyebrow: 'Public reading · Shared infrastructure',
          )
        else
          const QPageMasthead(
            title: 'Support the work',
            eyebrow: 'Public reading · Shared infrastructure',
          ),
        QInsetPanel(
          treatment: QInsetTreatment.register,
          label: 'What support would make possible',
          child: AnalysisPair(
            supportOffset: 0,
            primary: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.base,
              children: [
                Text(
                  'Give the work more room.',
                  style: context.qlType.displayMedium,
                ),
                Text(
                  'Better questions need the right observations, and the room to revisit them.',
                  style: context.qlType.bodyLarge,
                ),
                for (final goal in guildFundingGoals) _FundingGoal(goal),
              ],
            ),
            support: ReadingRegion(
              topic: ReadingTopics.free,
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.base,
                children: [
                  const GuildStatus('Not open yet'),
                  Text(
                    'Donations aren’t open yet.',
                    style: context.qlType.headline,
                  ),
                  const Text(
                    'Costs, targets, and a reporting plan need to be published before support opens. No payments are taken here.',
                  ),
                  // Space, not a rule, between the card's parts: each opens
                  // on its own heading.
                  const GuildLabel('What supporters do not get'),
                  const Text(
                    'No earlier numbers, private forecasts, forecast authority, or favourable results. Public briefs and the track record stay open to everyone.',
                  ),
                  const Text(
                    'Research access and data contributions have their own terms. Supporting the work does not grant either.',
                  ),
                  Text('Reading is free.', style: context.qlType.headline),
                  const Text(
                    'You can inspect the saved forecasts, settled games, public briefs, and funding directions without signing in.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _FundingGoal extends StatelessWidget {
  const _FundingGoal(this.goal);
  final GuildFundingGoal goal;
  @override
  Widget build(BuildContext context) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.snug,
    children: [
      QWrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(goal.title, style: context.qlType.labelMultiline),
          Text('Target not published', style: context.qlType.metadata),
        ],
      ),
      Semantics(
        label: '${goal.title} Funding progress is not available.',
        child: ExcludeSemantics(
          child: Container(
            height: 8,
            decoration: BoxDecoration(
              color: QuantlayColors.quietOf(context.qlScheme),
              borderRadius: BorderRadius.circular(context.qlShapes.sm),
            ),
          ),
        ),
      ),
      Text(goal.description, style: context.qlType.body),
      Text(goal.next, style: context.qlType.caption),
      const Divider(),
    ],
  );
}

class GuildNotesPage extends StatefulWidget {
  const GuildNotesPage({
    super.key,
    required this.controller,
    this.initialUpdateId,
  });
  final GuildController controller;
  final String? initialUpdateId;
  @override
  State<GuildNotesPage> createState() => _GuildNotesPageState();
}

class _GuildNotesPageState extends State<GuildNotesPage> {
  final scroll = ScrollController();
  final updateKeys = {
    for (final update in guildUpdates) update.id: GlobalKey(),
  };
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = updateKeys[widget.initialUpdateId]?.currentContext;
      if (mounted && anchor != null) {
        Scrollable.ensureVisible(anchor, alignment: .05);
      }
    });
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> read(GuildProject project) async {
    final games = GameNavigationScope.maybeOf(context);
    final next = await Navigator.push<int>(
      context,
      quantlayRoute<int>(
        context,
        pattern: QuantlayTransition.detail,
        builder: (routeContext) {
          final page = GuildDetailPage(
            controller: widget.controller,
            project: project,
            backLabel: 'Back to the notebook',
          );
          return games == null
              ? page
              : GameNavigationScope(
                  controller: games.notifier!,
                  onOpen: (game) {
                    Navigator.pop(routeContext);
                    games.onOpen(game);
                  },
                  child: page,
                );
        },
      ),
    );
    if (mounted && next != null) Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) => GuildFrame(
    key: const ValueKey('guild-notes-page'),
    scroll: scroll,
    back: () => Navigator.pop(context),
    onDestination: (v) => Navigator.pop(context, v),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The page header every page wears at its width.
        if (QCompact.of(context))
          const QCompactPageHeader(
            title: 'The notebook',
            eyebrow: 'The guild · Dated interface notes',
          )
        else
          const QPageMasthead(
            title: 'The notebook',
            eyebrow: 'The guild · Dated interface notes',
          ),
        const QGap(QSpace.base),
        // Each note is one of the guild's own sections: its date is the
        // panel's label, with the guild's gap between notes.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: QCompact.of(context)
              ? QCompact.blockGap
              : context.qlSpacing.vertical(QSpace.base),
          children: [
            const Text(
              'Dated interface notes. Each entry keeps what changed '
              'beside what is still unfinished.',
            ),
            for (final update in guildUpdates)
              QInsetPanel(
                key: updateKeys[update.id],
                treatment: QInsetTreatment.register,
                label: update.date,
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  gap: QSpace.base,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(update.title, style: context.qlType.headline),
                    ),
                    Text(update.body, style: context.qlText.bodyLarge),
                    if (update.projectId != null)
                      TextButton.icon(
                        onPressed: () =>
                            read(guildProject(update.projectId!)!),
                        label: const Text('Read the project brief'),
                        icon: const Icon(Icons.north_east, size: 18),
                        iconAlignment: IconAlignment.end,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
