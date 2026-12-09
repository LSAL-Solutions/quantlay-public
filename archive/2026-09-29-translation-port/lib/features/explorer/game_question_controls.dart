import 'package:flutter/material.dart';

import '../../layout/page_format.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../state/state_words.dart';
import 'explorer_bundle.dart';
import 'explorer_controller.dart';

/// Landing and game reader share question labels, selection and responsive controls.
class GameQuestionControls extends StatefulWidget {
  const GameQuestionControls({super.key, required this.controller});
  final ExplorerController controller;

  @override
  State<GameQuestionControls> createState() => _GameQuestionControlsState();
}

class _GameQuestionControlsState extends State<GameQuestionControls> {
  final menuFocus = FocusNode(debugLabel: 'Hero question menu');
  ExplorerController get controller => widget.controller;

  @override
  void dispose() {
    menuFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = controller.cardIdentity!;
    final full = controller.bundle, partial = controller.partialSummary;
    final populationCount = full?.populationCount ?? partial!.populationCount;
    // The spread and the total ask at the game's own lines, and not at all
    // without one.
    final lines = b.lines;
    final choices = [
      (ExplorerQuestion.all, 'All games'),
      (ExplorerQuestion.awayWin, '${b.awayCode} wins'),
      (ExplorerQuestion.homeWin, '${b.homeCode} wins'),
      if (b.marginClaim case (final side, final by)?)
        (ExplorerQuestion.homeBySeven, '$side by $by+'),
      if (lines.total case final t?)
        (ExplorerQuestion.over, 'Total over ${t.number}'),
    ];
    // A book's line names its source where the chip is pointed at.
    String? source(ExplorerQuestion q) => switch (q) {
      ExplorerQuestion.over => LineWords.bookSource(lines.total),
      ExplorerQuestion.homeBySeven => LineWords.bookSource(lines.margin),
      _ => null,
    };
    final selectedLabel =
        choices
            .where((choice) => controller.isQuickQuestion(choice.$1))
            .firstOrNull
            ?.$2 ??
        controller.questionLabel;

    void choose(ExplorerQuestion question) {
      controller.choose(question, userInitiated: true);
      if (partial == null && question == ExplorerQuestion.over) {
        controller.market.load();
      }
    }

    final chart = QuantlayChartTheme.of(context);
    return ChipTheme(
      data: chart.questionChips(Theme.of(context)),
      child: LayoutBuilder(
        key: const ValueKey('featured-questions'),
        builder: (context, bounds) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          if (bounds.maxWidth / scale < 600) {
            return MenuAnchor(
              childFocusNode: menuFocus,
              consumeOutsideTap: true,
              style: MenuStyle(
                minimumSize: WidgetStatePropertyAll(Size(bounds.maxWidth, 0)),
              ),
              menuChildren: [
                if (!choices.any(
                  (choice) => controller.isQuickQuestion(choice.$1),
                ))
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.check, size: 20),
                    onPressed: () {},
                    child: QPopulationLabel(
                      label: selectedLabel,
                      count: controller.fullCount,
                      readout: partial?.interval(controller.question),
                      total: controller.market.hasApplied
                          ? controller.market.result!.denominator
                          : populationCount,
                    ),
                  ),
                for (final (question, label) in choices)
                  Semantics(
                    selected: controller.isQuickQuestion(question),
                    child: MenuItemButton(
                      key: ValueKey('featured-question-${question.name}'),
                      autofocus:
                          label == selectedLabel ||
                          (!choices.any(
                                (choice) =>
                                    controller.isQuickQuestion(choice.$1),
                              ) &&
                              question == ExplorerQuestion.all),
                      leadingIcon: controller.isQuickQuestion(question)
                          ? const Icon(Icons.check, size: 20)
                          : const SizedBox(width: 20),
                      style: ButtonStyle(
                        backgroundColor: controller.isQuickQuestion(question)
                            ? WidgetStatePropertyAll(
                                chart.selection(context.qlScheme),
                              )
                            : null,
                        foregroundColor: controller.isQuickQuestion(question)
                            ? WidgetStatePropertyAll(
                                chart.selectionInk(context.qlScheme),
                              )
                            : null,
                        iconColor: controller.isQuickQuestion(question)
                            ? WidgetStatePropertyAll(
                                chart.selectionInk(context.qlScheme),
                              )
                            : null,
                        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
                        visualDensity: VisualDensity.standard,
                      ),
                      onPressed: () => choose(question),
                      child: QPopulationLabel(
                        label: label,
                        count: full?.countFor(question) ?? 0,
                        readout: partial?.interval(question),
                        total: populationCount,
                      ),
                    ),
                  ),
              ],
              builder: (context, menu, _) => Semantics(
                label: 'Ask this game',
                expanded: menu.isOpen,
                child: OutlinedButton(
                  key: const ValueKey('featured-question-menu'),
                  focusNode: menuFocus,
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  style: chart.populationSelector(context.qlScheme),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: QPopulationLabel(
                          label: selectedLabel,
                          count: controller.fullCount,
                          readout: partial?.interval(controller.question),
                          total: controller.market.hasApplied
                              ? controller.market.result!.denominator
                              : populationCount,
                        ),
                      ),
                      const Icon(Icons.expand_more, size: 20),
                    ],
                  ),
                ),
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              if (!QuantlayPageFormat.of(context).tight)
                Text(
                  'Ask this game. Watch the matching paths light up.',
                  style: context.qlText.bodySmall,
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!choices.any(
                    (choice) => controller.isQuickQuestion(choice.$1),
                  ))
                    QChip(
                      selectedLabel,
                      key: const ValueKey('featured-selected-market'),
                      count: controller.fullCount,
                      readout: partial?.interval(controller.question),
                      total: controller.market.hasApplied
                          ? controller.market.result!.denominator
                          : populationCount,
                      selected: true,
                      onTap: () {},
                    ),
                  for (final (question, label) in choices)
                    QChip(
                      label,
                      key: ValueKey('featured-question-${question.name}'),
                      count: full?.countFor(question) ?? 0,
                      readout: partial?.interval(question),
                      total: populationCount,
                      tooltip: source(question),
                      selected: controller.isQuickQuestion(question),
                      onTap: () => choose(question),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
