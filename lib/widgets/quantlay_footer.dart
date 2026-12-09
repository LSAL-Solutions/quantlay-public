import '../features/model/model_page.dart' deferred as model_part;
import '../features/navigation/section_router.dart';
import '../features/explorer/inner_games_bar.dart';

import 'package:flutter/material.dart';

import '../layout/compact_layout.dart';
import '../theme.dart';
import '../features/review/forecast_record.dart';
import '../features/review/forecast_record_widgets.dart';

/// The dialog every page-level explanation is presented in: one title, a
/// close control, and the page's own content beneath it.
Future<void> quantlayInfo(
  BuildContext context,
  String title,
  List<Widget> children,
) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 18,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: context.qlText.headlineMedium!),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: 'Close dialog',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    ),
  ),
);

/// The season's forecast record ([ForecastRecord], from the backend), from the
/// footer.
Future<void> showTrackRecord(
  BuildContext context, {
  Future<ForecastRecord>? record,
}) => quantlayInfo(context, 'Forecast record', [
  ForecastRecordDetails(record: record ?? ForecastRecord.load()),
]);

/// How the model works, from the footer, beside the other things about the
/// work itself.
Future<void> showModel(BuildContext context) async {
  final navigation = SectionNavigationScope.maybeOf(context);
  final explorer = GameNavigationScope.maybeOf(context)?.notifier;
  if (navigation != null) {
    navigation.openModel(game: explorer?.requestedGameId);
    return;
  }
  await model_part.loadLibrary();
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    quantlayRoute<void>(
      context,
      builder: (routeContext) => model_part.ModelPage(
        explorer: explorer,
        onBack: () => Navigator.of(routeContext).pop(),
      ),
    ),
  );
}

Future<void> showSupportInfo(BuildContext context) => quantlayInfo(
  context,
  'Independent by design.',
  [
    Text('Curiosity without the noise.', style: context.qlText.headlineMedium!),
    Text(
      'Quantlay is being built around transparent forecasts, an open '
      'record, and room to ask better questions.',
      style: context.qlText.bodyMedium!,
    ),
    Text(
      'This is the development preview. Memberships and support are not '
      'open yet.',
      style: context.qlText.bodyMedium!.copyWith(
        color: context.qlScheme.onSurfaceVariant,
      ),
    ),
  ],
);

/// The page foot, the same on every page: where the work explains itself.
///
/// It owns its own explanations, so a route only has to place it. [onExplorer]
/// is the one link a page can be standing on already — leave it out and the
/// footer does not offer the page you are reading.
class QuantlayFooter extends StatelessWidget {
  const QuantlayFooter({super.key, this.onExplorer});
  final VoidCallback? onExplorer;
  static const _gap = 20.0;
  @override
  Widget build(BuildContext context) {
    final tagline = QuantlayTypography.context(Theme.of(context));
    // One link per place: the model's current forecasts are a room of the
    // model page, reached from Model.
    final links = <(String, VoidCallback)>[
      ('Track record', () => showTrackRecord(context)),
      ('Model', () => showModel(context)),
      ('Support', () => showSupportInfo(context)),
    ];
    final phone = QCompact.of(context);
    return Semantics(
      container: true,
      label: 'About Quantlay',
      // The foot is one object on every page: a section's gap above it, then
      // the links, set apart by space alone (owner 2026-10-17, the polish
      // pass: no rules). A page places it and adds no gap of its own.
      child: Column(
        key: const ValueKey('quantlay-footer'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: context.qlSpacing.vertical(QSpace.band)),
          LayoutBuilder(
            builder: (context, box) {
              // The links share one row wherever the row holds them all (a
              // phone included; each keeps its 48 target); else one per line,
              // never two and one.
              double width(String label) {
                final painter = TextPainter(
                  text: TextSpan(text: label, style: tagline),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout();
                final w = painter.width;
                painter.dispose();
                return w;
              }

              final row =
                  links.fold(0.0, (sum, l) => sum + width(l.$1)) +
                      _gap * (links.length - 1) <=
                  box.maxWidth;
              final items = [
                for (final (label, open) in links)
                  _FooterLink(
                    label: label,
                    style: tagline,
                    touch: phone,
                    onPressed: open,
                  ),
              ];
              final line = Text(
                'quantlay.world · saved forecasts · every read keeps its source',
                style: tagline,
                textAlign: TextAlign.center,
              );
              // Every line centred, the links above the line (owner
              // 2026-09-29: "center all footer text").
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (row)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: _gap,
                      children: items,
                    )
                  else
                    ...items,
                  SizedBox(height: context.qlSpacing.vertical(QSpace.tight)),
                  line,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A footer link: the tagline's own size and regular weight, the quietest
/// type on the page. Nothing in a footer is selected, so it never wears a
/// fill; hover and keyboard focus underline it instead.
class _FooterLink extends StatelessWidget {
  const _FooterLink({
    required this.label,
    required this.style,
    required this.touch,
    required this.onPressed,
  });
  final String label;
  final TextStyle style;
  final bool touch;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: ButtonStyle(
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      minimumSize: WidgetStatePropertyAll(Size(0, touch ? QCompact.touch : 32)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      alignment: Alignment.center,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      foregroundColor: WidgetStatePropertyAll(context.qlScheme.onSurface),
      textStyle: WidgetStateProperty.resolveWith(
        (states) => style.copyWith(
          decoration:
              states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)
              ? TextDecoration.underline
              : TextDecoration.none,
        ),
      ),
    ),
    child: Text(label),
  );
}
