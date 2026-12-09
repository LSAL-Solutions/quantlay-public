import '../../layout/compact_layout.dart';
import '../../layout/spacing.dart';
import '../../widgets/reveal_expansion.dart';
import '../../widgets/section_header.dart';
import '../../widgets/surface.dart';
import '../../widgets/tactile_finish.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme.dart';
import '../state/words_text.dart' show sentenceCase;
import '../../widgets/action.dart';
import '../../widgets/common.dart' show QBadge;
import 'guild_content.dart';
import 'guild_controller.dart';
import 'guild_widgets.dart';

class GuildDetailPage extends StatefulWidget {
  const GuildDetailPage({
    super.key,
    required this.controller,
    required this.project,
    this.backLabel = 'Back to the Guild',
  });
  final GuildController controller;
  final GuildProject project;
  final String backLabel;
  @override
  State<GuildDetailPage> createState() => _GuildDetailPageState();
}

class _GuildDetailPageState extends State<GuildDetailPage> {
  final scroll = ScrollController();
  final draftAnchor = GlobalKey();
  final draftFocus = FocusNode(debugLabel: 'Guild contribution draft');
  late final text = TextEditingController(text: draft.text);
  late bool showDraft = c.drafts.any((d) => d.objectId == p.id);

  /// Whether Evidence & access is open. The tile keeps it under its storage
  /// key as well; handing it back as the tile's first state means a page
  /// rebuilt across a width reopens it without announcing a change mid-build.
  bool evidenceOpen = false;
  GuildController get c => widget.controller;
  GuildProject get p => widget.project;
  GuildDraft get draft => c.draftFor(p);
  String get topic => c.researchTopicFor(p);

  @override
  void dispose() {
    scroll.dispose();
    text.dispose();
    draftFocus.dispose();
    super.dispose();
  }

  void contribute(GuildIntent intent) {
    c.edit(
      draft.copyWith(
        intent: intent,
        researchTopic: p.category == GuildCategory.research ? topic : null,
      ),
    );
    setState(() => showDraft = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || draftAnchor.currentContext == null) return;
      Scrollable.ensureVisible(
        draftAnchor.currentContext!,
        alignment: .05,
        duration: context.qlMotion,
        curve: Curves.easeOutCubic,
      );
      draftFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return GuildFrame(
      key: ValueKey('guild-project-${p.id}'),
      scroll: scroll,
      onDestination: (v) => Navigator.pop(context, v),
      // A brief is a document about an open question, not a data page, and
      // every brief is the same seven slots and nothing else: the way back,
      // its status beside its date, the question, where it stands, the next
      // useful step, evidence and access (closed), and one way to take part.
      // The question is the only display line on the page, stated once; the
      // sections are mono kickers over prose. No page title paraphrasing the
      // question, no product help, no texture.
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          // Prose never runs past about 68 characters, whatever the column.
          constraints: const BoxConstraints(maxWidth: 720),
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.roomy,
            children: [
              heading(),
              Text(
                p.question,
                key: const ValueKey('guild-brief-question'),
                style: QCompact.of(context)
                    ? QCompact.headline(context)
                    : type.displayMedium,
              ),
              slot('Where it stands', Text(p.standing, style: type.read)),
              slot('The next useful step', Text(p.next, style: type.read)),
              slot('Evidence & access', evidence()),
              takePart(),
            ],
          ),
        ),
      ),
    );
  }

  /// The way back, the brief's status as one word, and its date, on one
  /// quiet row. The way back is a breadcrumb, not an action.
  Widget heading() {
    final type = context.qlType;
    final place = widget.backLabel.replaceFirst(RegExp(r'^Back to\s+'), '');
    return Row(
      children: [
        Semantics(
          link: true,
          label: widget.backLabel,
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('guild-brief-return'),
            onTap: () => Navigator.pop(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: QCompact.touch),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: context.qlSpacing.horizontal(QSpace.tight),
                children: [
                  Icon(Icons.arrow_back, size: 14, color: type.kicker.color),
                  Text(sentenceCase(place), style: type.kicker),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
        // Status is a chip, not a chain: one word beside the date.
        QBadge(
          p.category.label,
          ink: QuantlaySurfaces.of(context).focus,
        ),
        const Spacer(),
        // A phone's row carries the day and month; the year is the page's.
        Text(
          QCompact.of(context) ? p.shortDateLabel : p.dateLabel,
          style: type.metadata,
        ),
      ],
    );
  }

  /// One slot: its name as a mono kicker, its prose beneath.
  Widget slot(String label, Widget body) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.tight,
    children: [
      Semantics(
        header: true,
        child: Text(label, style: context.qlType.kicker),
      ),
      body,
    ],
  );

  /// Evidence and access are provenance rather than the argument: closed by
  /// default, opened by the chevron, the row the same colour open or shut.
  Widget evidence() => QExpansionTile(
    key: PageStorageKey('guild-evidence-${p.id}'),
    initiallyExpanded: evidenceOpen,
    onExpansionChanged: (open) => evidenceOpen = open,
    maintainState: true,
    tilePadding: EdgeInsets.zero,
    childrenPadding: EdgeInsets.zero,
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    title: Text(
      'Public summary · publication and access stay separate',
      style: context.qlType.caption,
    ),
    children: [
      QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.base,
        children: [
          Text(p.evidence, style: context.qlType.read),
          Text(
            'A current, verified status requires a dated source. '
            'This page describes the brief and names what still needs evidence.',
            style: context.qlType.read,
          ),
        ],
      ),
    ],
  );

  /// One way to take part, in clay, with its state beside it; the draft it
  /// opens comes in beneath, where the reader says what they bring (and, for
  /// a research question, which way in). On a phone the action is the only
  /// one, so it spans the column, with its state beneath it.
  Widget takePart() {
    final clay = QuantlaySurfaces.of(context).focus;
    final compact = QCompact.of(context);
    final action = FilledButton(
      key: const ValueKey('guild-brief-draft'),
      style:
          QuantlayComponentThemes.action(
            context,
            QActionRole.primary,
          ).copyWith(
            backgroundColor: WidgetStatePropertyAll(clay),
            foregroundColor: WidgetStatePropertyAll(
              QuantlayVisualLayers.of(context).readableOn(clay),
            ),
          ),
      onPressed: () => contribute(GuildIntent.help),
      child: const Text('Draft a contribution'),
    );
    final state = Text(
      'Not open yet · Draft kept on this device',
      style: context.qlType.metadata,
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        const Divider(),
        if (compact) ...[
          SizedBox(width: double.infinity, child: action),
          state,
        ] else
          Wrap(
            spacing: context.qlSpacing.horizontal(QSpace.base),
            runSpacing: context.qlSpacing.vertical(QSpace.tight),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [action, state],
          ),
        if (showDraft)
          _DraftEditor(
            key: draftAnchor,
            controller: c,
            project: p,
            text: text,
            focus: draftFocus,
            ways: p.category == GuildCategory.research ? researchWays() : null,
          ),
      ],
    );
  }

  /// For a research question, the ways in, one at a time in the site's pill
  /// selector, three to a row so all six read whole at a phone's width.
  Widget researchWays() {
    final ways = guildResearchTopics.keys.toList();
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.tight,
      children: [
        const QSectionLabel('Choose a way in'),
        for (var i = 0; i < ways.length; i += 3)
          wayIn(ways.skip(i).take(3).toList()),
        Semantics(
          liveRegion: true,
          child: Text(
            guildResearchTopics[topic]!,
            style: context.qlText.bodyMedium,
          ),
        ),
      ],
    );
  }

  /// One row of the research ways in. The row without the chosen one shows
  /// none chosen, and a tap on the chosen one keeps it.
  Widget wayIn(List<String> row) => TactileSegmentedButton<String>(
    showSelectedIcon: false,
    emptySelectionAllowed: true,
    segments: [
      for (final label in row) ButtonSegment(value: label, label: Text(label)),
    ],
    selected: {if (row.contains(topic)) topic},
    onSelectionChanged: (value) {
      if (value.isNotEmpty) {
        setState(() => c.selectResearchTopic(p, value.single));
      }
    },
  );
}

class _DraftEditor extends StatelessWidget {
  const _DraftEditor({
    super.key,
    required this.controller,
    required this.project,
    required this.text,
    required this.focus,
    this.ways,
  });
  final GuildController controller;
  final GuildProject project;
  final TextEditingController text;
  final FocusNode focus;

  /// A research question's ways in, chosen as part of the draft.
  final Widget? ways;

  Future<void> copy(BuildContext context) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: controller.export(project.id)),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Draft copied. Nothing submitted.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Copy unavailable. Your draft is still here.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final draft = controller.draftFor(project);
      // The draft is its own object in the panel: a sheet within the panel's
      // sheet, which the surfaces recess into a well.
      return QSurface(
        role: QSurfaceRole.sheet,
        padding: context.qlSpacing.cardPadding,
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.base,
          children: [
            const QSectionLabel('Your contribution draft'),
            Text(project.shortTitle, style: context.qlText.titleLarge),
            Text(
              '${project.sourceLabel}${draft.researchTopic == null ? '' : ' · ${draft.researchTopic}'}'
              '${project.sport == null ? '' : ' · ${project.sport}'}',
              style: context.qlText.bodySmall,
            ),
            DropdownButtonFormField<GuildIntent>(
              key: ValueKey('${project.id}-${draft.intent.name}'),
              initialValue: draft.intent,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'What would you like to bring?',
              ),
              items: [
                for (final intent in GuildIntent.values)
                  DropdownMenuItem(value: intent, child: Text(intent.label)),
              ],
              onChanged: (value) {
                if (value != null) {
                  controller.edit(draft.copyWith(intent: value));
                }
              },
            ),
            ?ways,
            TextField(
              key: const ValueKey('guild-draft-text'),
              controller: text,
              focusNode: focus,
              minLines: 4,
              maxLines: 12,
              maxLength: 6000,
              onChanged: (value) =>
                  controller.edit(draft.copyWith(text: value)),
              decoration: const InputDecoration(
                labelText: 'Your idea or offer',
                hintText:
                    'What would help, and what context should come with it?',
                alignLabelWithHint: true,
              ),
            ),
            QWrap(
              gap: QSpace.snug,
              children: [
                QAction(
                  role: QActionRole.save,
                  onPressed: () => controller.save(project.id),
                  label: 'Save on this device',
                ),
                TextButton.icon(
                  onPressed: () => copy(context),
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Copy draft'),
                ),
              ],
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                controller.storageMessage ??
                    (controller.saved(project.id)
                        ? 'Saved on this device. Nothing has been submitted.'
                        : 'Draft in this visit. Save or copy it to keep your text.'),
                style: context.qlText.bodySmall,
              ),
            ),
            Text(
              'When participation opens, an account and a separate '
              'confirmation will be required to send this. This draft '
              'does not reserve access or record a public signal.',
              style: context.qlText.bodySmall,
            ),
          ],
        ),
      );
    },
  );
}
