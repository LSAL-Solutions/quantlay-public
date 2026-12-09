import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/control_overlay.dart';
import '../explorer/explorer_repository.dart';
import '../reading/reading_sections.dart';
import 'account_widgets.dart';
import 'reader_preferences.dart';

class AccountPreferencesPanel extends StatelessWidget {
  const AccountPreferencesPanel({
    super.key,
    required this.repository,
    this.paths = 512,
  });
  final ExplorerRepository repository;
  final int paths;

  Widget toggle(
    BuildContext context,
    String title,
    String description,
    bool value,
    ValueChanged<bool>? onChanged,
  ) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: AccountDetailRow(title: title, description: description),
          ),
          SizedBox(width: context.qlSpacing.horizontal(QSpace.snug)),
          Semantics(
            label: title,
            child: Switch(value: value, onChanged: onChanged),
          ),
        ],
      ),
      const Divider(height: 1),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final prefs = ReaderPreferencesScope.maybeOf(context);
    final appearance = QuantlayThemeMode.maybeOf(context);
    return ReadingSection(
      kicker: 'Preferences · How you read',
      title: 'On this device',
      note:
          'These settings apply across pages. Your saved forecast and its counts stay the same.',
      child: ReadingCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            toggle(
              context,
              'Show equivalent odds',
              'Add odds equivalents beside game and player probabilities. Counts out of 100 remain visible.',
              prefs?.equivalentOdds ?? false,
              prefs?.setEquivalentOdds,
            ),
            toggle(
              context,
              'Forecast re-run notifications',
              'Notifications are not connected yet.',
              false,
              null,
            ),
            toggle(
              context,
              'Share my claims with the guild',
              'Automatic sharing is not available. Review any contribution before submitting it.',
              false,
              null,
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: context.qlSpacing.vertical(QSpace.snug),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: context.qlSpacing.vertical(QSpace.tight),
                children: [
                  Text('Default view', style: context.qlType.label),
                  Text(
                    'How newly opened Mechanics panels show their evidence.',
                    style: context.qlType.caption,
                  ),
                  ValueListenableBuilder<String>(
                    valueListenable: repository.mechanicalView,
                    builder: (context, view, _) => Wrap(
                      spacing: context.qlSpacing.horizontal(QSpace.tight),
                      runSpacing: context.qlSpacing.vertical(QSpace.tight),
                      children: [
                        for (final value in ['shape', 'field', 'bars', 'numbers'])
                          ChoiceChip(
                            label: Text(
                              '${value[0].toUpperCase()}${value.substring(1)}',
                            ),
                            selected: value == view,
                            onSelected: (_) =>
                                repository.setMechanicalView(value),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            toggle(
              context,
              'Reduced motion',
              'Keep transitions and guides quiet. Your system’s reduced-motion setting is always respected.',
              prefs?.reducedMotion ?? false,
              prefs?.setReducedMotion,
            ),
            toggle(
              context,
              'Dark ground',
              appearance?.appearance == QuantlayAppearance.system
                  ? 'Following your system setting.'
                  : 'A shared appearance for every page.',
              Theme.of(context).brightness == Brightness.dark,
              appearance == null
                  ? null
                  : (v) => appearance.onChanged(
                      v ? QuantlayAppearance.dark : QuantlayAppearance.light,
                    ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: appearance == null
                    ? null
                    : () => appearance.onChanged(QuantlayAppearance.system),
                child: const Text('Use system appearance'),
              ),
            ),
            const Divider(height: 1),
            AccountDetailRow(
              title: 'Paths drawn per chart',
              description:
                  'The saved drawing contains $paths paths. This sample size is fixed for now; probabilities count the complete population.',
              state: '$paths',
            ),
            ControlOverlay(
              child: Slider(
                value: paths.toDouble(),
                min: 0,
                max: paths.toDouble().clamp(1, double.infinity),
                onChanged: null,
                semanticFormatterCallback: (_) =>
                    '$paths saved paths, fixed sample',
              ),
            ),
            if (prefs?.persistenceError case final String error)
              Text(error, style: context.qlType.caption),
          ],
        ),
      ),
    );
  }
}
