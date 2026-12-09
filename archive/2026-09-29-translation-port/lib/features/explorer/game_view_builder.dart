import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../markets/market_contract.dart';
import 'game_view.dart';
import 'explorer_bundle.dart' show grouped;

enum _ViewSlot { population, first, second, join, slice, compare, ask }

class GameViewBuilder extends StatefulWidget {
  const GameViewBuilder({
    super.key,
    required this.initial,
    required this.choices,
    required this.saved,
    required this.onPreview,
    required this.onSave,
    required this.onClose,
    this.marketAvailable,
    this.sheet = false,
  });
  final GameView initial;
  final GameViewChoices choices;
  final List<GameView> saved;
  final ValueChanged<GameView> onPreview;
  final void Function(GameView view, String? replaceId) onSave;
  final VoidCallback onClose;
  final bool Function(GameView)? marketAvailable;
  final bool sheet;
  @override
  State<GameViewBuilder> createState() => _GameViewBuilderState();
}

class _GameViewBuilderState extends State<GameViewBuilder> {
  late GameView draft = widget.initial;
  final search = TextEditingController();
  final searchFocus = FocusNode();
  _ViewSlot slot = _ViewSlot.second;
  String? sliceGroup, replaceId;
  bool compact = false, rename = false;
  @override
  void dispose() {
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  void chooseSlot(_ViewSlot next) => setState(() {
    slot = next;
    search.clear();
    sliceGroup = null;
    compact = false;
    if (next == _ViewSlot.ask) searchFocus.requestFocus();
  });
  GameView supportedComparison(GameView next) =>
      next.compare == GameViewCompare.market &&
          !(widget.marketAvailable?.call(next) ?? false)
      ? next.copy(compare: GameViewCompare.none)
      : next;
  void change(GameView next) => setState(() {
    draft = supportedComparison(next);
  });
  @override
  Widget build(BuildContext context) {
    final chart = QuantlayChartTheme.of(context), type = context.qlType;
    final compiled = slot == _ViewSlot.ask
        ? widget.choices.compile(search.text, draft)
        : null;
    final parsed = compiled == null ? null : supportedComparison(compiled);
    final displayed = parsed ?? draft;
    final live = widget.choices.result(displayed);
    final invalidProse =
        slot == _ViewSlot.ask &&
        search.text.trim().isNotEmpty &&
        parsed == null;
    final full =
        widget.saved.length >= GameViewLibrary.limit &&
        !widget.saved.any((v) => v.id == draft.id);
    final needsReplacement = full && replaceId == null;
    final header = QRow(
      gap: QSpace.tight,
      children: [
        Expanded(
          child: rename
              ? TextFormField(
                  initialValue: draft.name ?? draft.sentence,
                  autofocus: true,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'View name',
                    counterText: '',
                  ),
                  onChanged: (v) => change(draft.copy(name: v)),
                  onFieldSubmitted: (_) => setState(() => rename = false),
                )
              : Text(
                  widget.saved.any((v) => v.id == draft.id)
                      ? 'EDIT VIEW'
                      : 'CREATE VIEW',
                  style: type.kicker,
                ),
        ),
        IconButton(
          tooltip: 'Rename view',
          onPressed: () => setState(() => rename = !rename),
          icon: const Icon(Icons.edit_outlined, size: 18),
        ),
        IconButton(
          tooltip: 'Close create view',
          onPressed: widget.onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    );
    final actions = QWrap(
      key: const ValueKey('view-actions'),
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (compact)
          TextButton(
            onPressed: () => setState(() => compact = false),
            child: const Text('Edit sentence'),
          ),
        OutlinedButton(
          key: const ValueKey('view-preview'),
          onPressed: invalidProse
              ? null
              : () {
                  widget.onPreview(displayed);
                  setState(() {
                    draft = displayed;
                    compact = true;
                  });
                },
          child: const Text('Preview'),
        ),
        FilledButton(
          key: const ValueKey('view-add'),
          onPressed: needsReplacement || invalidProse
              ? null
              : () => widget.onSave(displayed, replaceId),
          child: Text(
            widget.saved.any((v) => v.id == draft.id)
                ? 'Update view'
                : 'Add to rail',
          ),
        ),
      ],
    );
    final builder = QColumn(
      key: const ValueKey('view-sentence-builder'),
      gap: QSpace.base,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sentence(context, live.count == 0),
        if (!widget.sheet) ...[
          Divider(height: 1, color: chart.rule),
          count(
            context,
            displayed,
            live.count,
            live.denominator,
            actions: actions,
          ),
        ],
        if (live.unknown > 0 || live.voided > 0)
          Text(
            '${grouped(live.unknown + live.voided)} games lack a required measurement and are excluded from this count.',
            style: type.caption,
          ),
        if (live.count == 0)
          Text(
            'No saved games match this sentence. Change the highlighted question or its slice.',
            style: type.caption,
          ),
        if (needsReplacement) ...[
          Text(
            'Your rail has six custom views. Choose one to replace.',
            style: type.body,
          ),
          for (final view in widget.saved)
            option(
              context,
              view.label,
              () => setState(() => replaceId = view.id),
            ),
        ],
        if (replaceId != null)
          QRow(
            gap: QSpace.tight,
            children: [
              Expanded(
                child: Text(
                  'Replacing ${widget.saved.firstWhere((v) => v.id == replaceId).label}',
                  style: type.caption,
                ),
              ),
              TextButton(
                onPressed: () => setState(() => replaceId = null),
                child: const Text('Change'),
              ),
            ],
          ),
        if (widget.sheet)
          Align(alignment: Alignment.centerRight, child: actions),
      ],
    );
    final body = QColumn(
      gap: QSpace.roomy,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [if (!compact) menu(context, parsed), builder],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: chart.paper,
        borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
      ),
      child: Padding(
        padding: context.qlSpacing.cardPadding,
        child: widget.sheet
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const QGap(QSpace.tight),
                  count(context, displayed, live.count, live.denominator),
                  const QGap(QSpace.base),
                  Expanded(child: SingleChildScrollView(child: body)),
                ],
              )
            : QColumn(
                gap: QSpace.base,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [header, body],
              ),
      ),
    );
  }

  Widget sentence(BuildContext context, bool zero) {
    final chart = QuantlayChartTheme.of(context);
    Widget token(
      String text,
      _ViewSlot target, {
      bool empty = false,
      bool invalid = false,
    }) {
      final question =
          !empty && (target == _ViewSlot.first || target == _ViewSlot.second);
      return OutlinedButton(
        key: ValueKey('view-token-${target.name}'),
        onPressed: () => chooseSlot(target),
        style: OutlinedButton.styleFrom(
          padding: context.qlSpacing.selectorPadding,
          backgroundColor: question
              ? context.qlScheme.onSurface
              : target == _ViewSlot.join
              ? context.qlScheme.surfaceContainerLow
              : context.qlScheme.surface,
          foregroundColor: question
              ? context.qlScheme.surface
              : context.qlScheme.onSurface,
          side: BorderSide(
            color: invalid
                ? context.qlScheme.error
                : question
                ? Colors.transparent
                : chart.rule,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.qlShapes.xs),
          ),
        ),
        child: Text(text, style: empty ? context.qlType.body : null),
      );
    }

    return QColumn(
      gap: QSpace.tight,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QWrap(
          key: const ValueKey('view-sentence'),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Among', style: context.qlType.body),
            token(draft.population?.label ?? 'all games', _ViewSlot.population),
            Text('show', style: context.qlType.body),
            token(
              draft.first.label,
              _ViewSlot.first,
              invalid: zero && draft.second == null,
            ),
            if (draft.second != null) ...[
              token(draft.connector, _ViewSlot.join),
              token(draft.second!.label, _ViewSlot.second, invalid: zero),
            ] else
              token('+ another question', _ViewSlot.second, empty: true),
            Text('sliced by', style: context.qlType.body),
            token(
              draft.period == MarketPeriod.fullGame
                  ? 'full game'
                  : periodLabel(draft.period).toLowerCase(),
              _ViewSlot.slice,
            ),
            if (draft.compare != GameViewCompare.none) ...[
              Text('compared with', style: context.qlType.body),
              token(draft.compare.name, _ViewSlot.compare),
            ],
          ],
        ),
        if (draft.population != null)
          Text(
            'Parent: ${draft.population!.sentence}',
            style: context.qlType.caption,
          ),
      ],
    );
  }

  Widget menu(BuildContext context, GameView? parsed) => LayoutBuilder(
    builder: (context, box) {
      Widget well(Widget child) => DecoratedBox(
        decoration: BoxDecoration(
          color: context.qlScheme.surface,
          borderRadius: BorderRadius.circular(context.qlShapes.sm),
        ),
        child: Padding(padding: context.qlSpacing.controlPadding, child: child),
      );
      final verbs = well(
        QColumn(
          key: const ValueKey('view-menu-verbs'),
          gap: QSpace.tight,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            verb(
              context,
              'Combine',
              'Two questions you already have',
              'Pick from the rail: both, either, or one without the other.',
              _ViewSlot.second,
            ),
            verb(
              context,
              'Slice',
              'The same question, smaller',
              'A quarter, a half, regulation or overtime.',
              _ViewSlot.slice,
            ),
            verb(
              context,
              'Compare',
              'Against the market or the baseline',
              'Add a second line to the chart; keep the same games.',
              _ViewSlot.compare,
            ),
            verb(
              context,
              'Ask',
              'Say it in words',
              'Your words become the same editable sentence.',
              _ViewSlot.ask,
            ),
          ],
        ),
      );
      final options = well(
        QColumn(
          key: const ValueKey('view-menu-options'),
          gap: QSpace.tight,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              slot == _ViewSlot.ask ? 'ASK IN WORDS' : 'CHOOSE THE NEXT PART',
              style: context.qlType.kicker,
            ),
            if (slot != _ViewSlot.ask) ...optionsFor(context, parsed),
            TextField(
              key: const ValueKey('view-search'),
              controller: search,
              focusNode: searchFocus,
              decoration: InputDecoration(
                hintText: slot == _ViewSlot.ask
                    ? widget.choices.example
                    : 'Search or type a question',
                prefixIcon: const Icon(Icons.search, size: 18),
                isDense: true,
              ),
              onChanged: (_) => setState(() {
                if (slot == _ViewSlot.ask) {
                  final parsed = widget.choices.compile(search.text, draft);
                  if (parsed != null) draft = supportedComparison(parsed);
                }
              }),
            ),
            if (slot == _ViewSlot.ask) ...optionsFor(context, parsed),
          ],
        ),
      );
      return box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 680
          ? IntrinsicHeight(
              child: QRow(
                key: const ValueKey('view-menu'),
                gap: QSpace.snug,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 3, child: verbs),
                  Expanded(flex: 2, child: options),
                ],
              ),
            )
          : QColumn(
              key: const ValueKey('view-menu'),
              gap: QSpace.base,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [verbs, options],
            );
    },
  );

  Widget count(
    BuildContext context,
    GameView view,
    int count,
    int denominator, {
    Widget? actions,
  }) => Semantics(
    liveRegion: true,
    child: LayoutBuilder(
      builder: (context, box) {
        final number = QColumn(
          gap: QSpace.tight,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('AMONG THESE GAMES · LIVE', style: context.qlType.kicker),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: grouped(count),
                    style: context.qlType.dataLarge.copyWith(
                      color: QuantlayChartTheme.of(context).answer,
                    ),
                  ),
                  TextSpan(
                    text: ' of ${grouped(denominator)}',
                    style: context.qlType.data,
                  ),
                ],
              ),
              key: const ValueKey('view-live-count'),
            ),
          ],
        );
        final reading = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Text(
            '${view.description}, ${denominator == 0 ? 'with no games in this population.' : 'in about ${(count / denominator * 100).round()} of every 100 saved games.'}',
            style: context.qlType.bodyLarge,
          ),
        );
        return box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 1000
            ? QRow(
                key: const ValueKey('view-count-actions'),
                gap: QSpace.roomy,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  number,
                  Expanded(child: reading),
                  ?actions,
                ],
              )
            : QColumn(
                key: const ValueKey('view-count-actions'),
                gap: QSpace.base,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  QWrap(
                    gap: QSpace.roomy,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [number, reading],
                  ),
                  if (actions != null)
                    Align(alignment: Alignment.centerRight, child: actions),
                ],
              );
      },
    ),
  );
  Widget verb(
    BuildContext context,
    String name,
    String title,
    String subtitle,
    _ViewSlot target,
  ) {
    final selected =
        slot == target ||
        (target == _ViewSlot.second &&
            [
              _ViewSlot.first,
              _ViewSlot.join,
              _ViewSlot.population,
            ].contains(slot));
    return TextButton(
      key: ValueKey('view-verb-${name.toLowerCase()}'),
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: context.qlSpacing.selectorPadding,
        backgroundColor: selected ? context.qlScheme.surfaceContainerLow : null,
      ),
      onPressed: () => chooseSlot(target),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(name.toUpperCase(), style: context.qlType.kicker),
          ),
          Expanded(
            child: QColumn(
              gap: QSpace.hair,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: context.qlType.label),
                Text(subtitle, style: context.qlType.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget option(
    BuildContext context,
    String label,
    VoidCallback onTap, {
    int? count,
    String? key,
    bool selected = false,
  }) => Semantics(
    selected: selected,
    child: TextButton(
      key: key == null ? null : ValueKey(key),
      onPressed: onTap,
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        minimumSize: const Size(0, 44),
        padding: context.qlSpacing.selectorPadding,
        backgroundColor: selected ? context.qlScheme.surfaceContainerLow : null,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.qlType.body)),
          const QGap(QSpace.tight, axis: Axis.horizontal),
          if (count != null)
            Text(
              grouped(count),
              style: context.qlType.data.copyWith(
                color: context.qlScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    ),
  );
  List<Widget> optionsFor(BuildContext context, GameView? parsed) {
    final searchText = search.text.toLowerCase().trim();
    bool matches(String label) => label.toLowerCase().contains(searchText);
    switch (slot) {
      case _ViewSlot.first:
      case _ViewSlot.second:
        final second = slot == _ViewSlot.second;
        final options = widget.choices.suggestions(
          draft,
          second: second,
          search: search.text,
        );
        return [
          if (second && draft.second != null)
            TextButton(
              onPressed: () => change(draft.copy(clearSecond: true)),
              child: const Text('Remove second question'),
            ),
          for (final q in options.take(second && draft.second != null ? 5 : 6))
            option(
              context,
              q.label,
              () =>
                  change(second ? draft.copy(second: q) : draft.copy(first: q)),
              count: widget.choices
                  .result(draft.copy(first: q, clearSecond: true))
                  .count,
              selected:
                  q.definition.identity ==
                  (second ? draft.second : draft.first)?.definition.identity,
              key: 'view-option-${q.definition.species}-${q.definition.entity}',
            ),
          if (options.isEmpty)
            Text(
              'No matching question in this slice. Try another name, exact line, or full game.',
              style: context.qlType.caption,
            ),
          Text(
            'Six choices at a time, ordered by how much they change the population.',
            style: context.qlType.caption,
          ),
        ];
      case _ViewSlot.population:
        return [
          if (matches('All games'))
            option(
              context,
              'All games',
              () => change(draft.copy(clearPopulation: true)),
              selected: draft.population == null,
            ),
          for (final v
              in widget.saved
                  .where(
                    (v) =>
                        v.population == null &&
                        v.id != draft.id &&
                        matches(v.label),
                  )
                  .take(matches('All games') ? 5 : 6))
            option(
              context,
              v.label,
              () => change(draft.copy(population: v)),
              count: widget.choices.result(v).count,
              selected: draft.population?.id == v.id,
            ),
        ];
      case _ViewSlot.join:
        return [
          for (final j in MarketJoin.values.where(
            (j) =>
                widget.choices.result(draft.copy(join: j)).contradiction ==
                null,
          ))
            option(
              context,
              switch (j) {
                MarketJoin.all => 'and · both happen',
                MarketJoin.any => 'or · either happens',
                MarketJoin.without => 'without · first, excluding second',
              },
              () => change(draft.copy(join: j)),
              selected: draft.join == j,
              key: 'view-join-${j.name}',
            ),
        ];
      case _ViewSlot.slice:
        final periods = widget.choices.periods(draft);
        final groups = <String, List<MarketPeriod>>{
          'Full game': [MarketPeriod.fullGame],
          'Regulation': [MarketPeriod.regulation],
          'Half': [MarketPeriod.firstHalf, MarketPeriod.secondHalf],
          'Quarter': [
            MarketPeriod.q1,
            MarketPeriod.q2,
            MarketPeriod.q3,
            MarketPeriod.q4,
          ],
          'Overtime': [MarketPeriod.overtime],
        };
        if (sliceGroup != null || searchText.isNotEmpty) {
          final choices = (sliceGroup == null ? periods : groups[sliceGroup]!)
              .where((p) => periods.contains(p) && matches(periodLabel(p)));
          return [
            for (final p in choices.take(6))
              option(
                context,
                periodLabel(p),
                () => change(draft.copy(period: p)),
                selected: draft.period == p,
                key: 'view-slice-${p.name}',
              ),
          ];
        }
        return [
          for (final group in groups.entries.where(
            (g) => g.value.any(periods.contains),
          ))
            option(
              context,
              group.key,
              () {
                if (group.value.length == 1) {
                  change(draft.copy(period: group.value.single));
                } else {
                  setState(() => sliceGroup = group.key);
                }
              },
              selected: group.value.contains(draft.period),
              key: 'view-slice-${group.key.toLowerCase().replaceAll(' ', '-')}',
            ),
        ];
      case _ViewSlot.compare:
        return [
          for (final kind in GameViewCompare.values.where(
            (v) =>
                v != GameViewCompare.market ||
                (widget.marketAvailable?.call(draft) ?? false),
          ))
            if (matches(kind.name))
              option(
                context,
                switch (kind) {
                  GameViewCompare.none => 'No comparison',
                  GameViewCompare.baseline => 'Saved baseline · typical paths',
                  GameViewCompare.market => 'Matching market line',
                },
                () => change(draft.copy(compare: kind)),
                selected: draft.compare == kind,
                key: 'view-compare-${kind.name}',
              ),
        ];
      case _ViewSlot.ask:
        return [
          if (parsed != null)
            option(
              context,
              parsed.sentence,
              () {
                change(parsed);
                chooseSlot(_ViewSlot.first);
              },
              count: widget.choices.result(parsed).count,
              key: 'view-use-sentence',
            )
          else
            Text(
              searchText.isEmpty
                  ? 'Type a team win, margin, total or a named player stat. Join two with and, or, or without.'
                  : 'Try an exact question such as “${widget.choices.example}”. Quarter checkpoints and final player stats are available here.',
              style: context.qlType.caption,
            ),
        ];
    }
  }
}
