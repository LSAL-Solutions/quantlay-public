// Cut from lib/features/workspace/workspace_panels.dart on 2026-09-24 (stale-code quarantine).
// Symbols: ConditionsPanel, _ConditionsPanelState, _WeatherShape, _WeatherShapeState.
// Why stale: No page builds ConditionsPanel; _WeatherShape was built only by it.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/workspace/workspace_panels.dart lines 21-227 (ConditionsPanel, _ConditionsPanelState, _WeatherShape, _WeatherShapeState) ----
class ConditionsPanel extends StatefulWidget {
  const ConditionsPanel({
    super.key,
    required this.controller,
    this.onContentChanged,
    this.compact = false,
  });
  final ExplorerController controller;
  final VoidCallback? onContentChanged;
  final bool compact;
  @override
  State<ConditionsPanel> createState() => _ConditionsPanelState();
}

class _ConditionsPanelState extends State<ConditionsPanel> {
  ExplorerBundle get b => widget.controller.bundle!;
  Venue? get v => GameWeatherSource.venueNow(b);
  @override
  Widget build(BuildContext context) => WorkspacePanel(
    child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        Text('Conditions at kickoff', style: context.qlText.titleLarge),
        GameWeatherBuilder(
          bundle: b,
          assets: widget.controller.repository.assets,
          onContentChanged: widget.onContentChanged,
          builder: (context, horizon) {
            if (widget.compact) {
              return QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.snug,
                children: [
                  Text(horizon.conditions, style: context.qlType.finding),
                  Text(
                    '${v?.stadium ?? 'Venue unavailable'} · ${v?.city ?? ''}',
                    style: context.qlType.body,
                  ),
                  if (horizon.periods.isNotEmpty)
                    for (final period in horizon.periods)
                      Text(
                        '${period.label} · ${horizon.during(period).conditions}',
                        style: context.qlType.caption,
                      ),
                  Text(
                    'Weather for the scheduled kickoff. Saved simulations retain their original inputs.',
                    style: context.qlType.caption,
                  ),
                ],
              );
            }
            final r = horizon.reading;
            // Equal square frames keep the reading and the venue balanced.
            // Their different outlines carry the visual contrast.
            final weather = r != null
                ? _WeatherShape(
                    condition:
                        (r.payload['current']
                                as Map<String, dynamic>)['conditionCode']
                            as String,
                    child: WeatherSurface(
                      reading: r,
                      active: ModalRoute.of(context)?.isCurrent ?? true,
                    ),
                  )
                : QColumn(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    gap: QSpace.tight,
                    children: [
                      Icon(
                        Icons.cloud_outlined,
                        size: 30,
                        color: context.qlScheme.onSurfaceVariant,
                      ),
                      Text(
                        horizon.loading
                            ? 'Checking the forecast'
                            : 'Weather unavailable',
                        style: context.qlText.titleSmall,
                      ),
                      Text(
                        horizon.loading
                            ? 'Reading weather for the game’s scheduled kickoff.'
                            : 'Weather for the scheduled kickoff could not be read.',
                        style: context.qlText.bodySmall,
                      ),
                    ],
                  );
            // The venue holds still while the weather changes shape.
            final porthole = v == null
                ? null
                : Semantics(
                    label: 'Map of ${v!.stadium}',
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          context.qlShapes.lg * 2,
                        ),
                        child: StadiumMap(venue: v!, chrome: false),
                      ),
                    ),
                  );
            return LayoutBuilder(
              builder: (context, c) => QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.snug,
                children: [
                  if (c.maxWidth >=
                      560 * MediaQuery.textScalerOf(context).scale(14) / 14)
                    QRow(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      gap: QSpace.base,
                      children: [
                        Expanded(child: weather),
                        ?porthole == null ? null : Expanded(child: porthole),
                      ],
                    )
                  else ...[
                    weather,
                    ?porthole,
                  ],
                  // No source captions here: OpenStreetMap's and Open-Meteo's
                  // attributions belong to the data-provider section, which
                  // reads them from the reading's provenance and the map's
                  // tile source.
                  QWrap(
                    gap: QSpace.snug,
                    lineGap: QSpace.hair,
                    children: [
                      Text(
                        v == null
                            ? 'Venue unavailable'
                            : '${v!.stadium} · ${v!.city}',
                        style: context.qlText.labelMedium,
                      ),
                      Text(
                        v?.exposure ?? 'Roof unknown',
                        style: context.qlText.labelMedium,
                      ),
                      Text(
                        'Surface unverified',
                        style: context.qlText.labelMedium,
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    ),
  );
}

/// The weather in its condition's outline: a sun's points, a flake's arms, a
/// cloud's billows. Hovering settles it to the square, where the numbers read
/// most easily, and a matte keeps the scene from dominating the panel.
class _WeatherShape extends StatefulWidget {
  const _WeatherShape({required this.condition, required this.child});
  final String condition;
  final Widget child;
  @override
  State<_WeatherShape> createState() => _WeatherShapeState();
}

class _WeatherShapeState extends State<_WeatherShape> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final settle = hovered || MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: TweenAnimationBuilder<double>(
        duration: context.qlMotion,
        curve: Curves.easeOutCubic,
        tween: Tween(end: settle ? 0.0 : 1.0),
        builder: (context, depth, child) {
          final shape = WeatherBorder.forCondition(
            widget.condition,
            depth: depth,
          );
          // The scene fills the outline: padding it would leave the lobes
          // empty instead of full of sky. Keeping the reading clear is the
          // shape's job, which is why it rests so close to a square.
          return ClipPath(
            clipper: ShapeBorderClipper(shape: shape),
            child: child,
          );
        },
        // A square: the condition outlines are radial, and they read as a
        // sun or a flake only when the field they sit in is not stretched.
        child: AspectRatio(
          aspectRatio: 1,
          // The matte film over the scene is painted inside the scene's own
          // document (see WeatherSurface), never as a Flutter layer over the
          // platform view: such a layer is composited outside the outline
          // and floods past it.
          child: widget.child,
        ),
      ),
    );
  }
}
