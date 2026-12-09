import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data.dart';
import '../../theme.dart';
import '../../widgets/quantlay_footer.dart';
import '../../widgets/common.dart';
import 'game_fixture.dart';
import 'game_world.dart';

class GameReferencePage extends StatefulWidget {
  const GameReferencePage({
    super.key,
    this.game = const Game(
      'den-kc',
      'Denver',
      'Kansas City',
      'KC',
      58,
      'Sun 4:25 ET',
    ),
    this.initialRead = GameRead.all,
    this.initialPinned = false,
  });
  final Game game;
  final GameRead initialRead;
  final bool initialPinned;
  @override
  State<GameReferencePage> createState() => _GameReferencePageState();
}

class _GameReferencePageState extends State<GameReferencePage> {
  late GameRead read = widget.initialRead;
  int active = 0;
  late int? pinned = widget.initialPinned ? 0 : null;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void selectRead(GameRead value) => setState(() {
    read = value;
    if (!read.matches(gamePathFixtures[active])) {
      active = gamePathFixtures.indexWhere(read.matches);
    }
  });
  Widget inspector() {
    final path = gamePathFixtures[active];
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: QuantlayColors.quietOf(context.qlScheme),
        borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const Eyebrow('Contextual inspector'),
          Text(read.label(widget.game.away), style: context.qlText.titleLarge),
          Text(
            '${gamePathFixtures.where(read.matches).length} of 16 illustrative paths match this read.',
            style: context.qlText.bodyMedium,
          ),
          const Divider(),
          DropdownButton<int>(
            value: active,
            isExpanded: true,
            items: [
              for (final (i, p) in gamePathFixtures.indexed)
                DropdownMenuItem(
                  value: i,
                  child: Text(
                    'Path ${p.id}',
                    style: QuantlayTypography.code(Theme.of(context)),
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => active = value);
            },
          ),
          Text(
            '${widget.game.away} ${path.awayScore}\n${widget.game.home} ${path.homeScore}',
            style: context.qlText.headlineSmall,
          ),
          Semantics(
            toggled: pinned == active,
            child: QAction(
              role: QActionRole.pin,
              selected: pinned == active,
              onPressed: () =>
                  setState(() => pinned = pinned == active ? null : active),
              icon: pinned == active ? Icons.push_pin : Icons.push_pin_outlined,
              label: pinned == active ? 'Unpin path' : 'Pin path',
            ),
          ),
          if (pinned != null)
            Text(
              'Pinned · path ${gamePathFixtures[pinned!].id}',
              style: context.qlText.labelMedium,
            ),
          const Divider(),
          const Eyebrow('Path signature'),
          PathSignature(path: path),
          Text(
            'A compact view of one possible score progression.',
            style: context.qlText.bodySmall,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.maybePop(context),
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Game / NFL'),
        actions: [
          const QuantlayThemeMenu(),
          const SizedBox(width: 12),
        ],
      ),
      body: SingleChildScrollView(
        controller: scroll,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1320),
            child: Padding(
              padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < 600 ? 20 : 36,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 24,
                children: [
                  const Eyebrow('Game · Week 2'),
                  Semantics(
                    header: true,
                    child: Text(
                      '${widget.game.away} at ${widget.game.home}',
                      style: context.qlText.headlineLarge,
                    ),
                  ),
                  Text(
                    'A world of possibilities. Choose a read, then follow a path.',
                    style: context.qlText.bodyLarge,
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final value in GameRead.values)
                        QChip(
                          value.label(widget.game.away),
                          selected: read == value,
                          onTap: () => selectRead(value),
                        ),
                    ],
                  ),
                  LayoutBuilder(
                    builder: (context, c) {
                      final world = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Possible game paths',
                                  style: context.qlText.labelSmall,
                                ),
                              ),
                              Text(
                                '${gamePathFixtures.where(read.matches).length} / 16',
                                style: QuantlayTypography.number(
                                  context.qlText.labelMedium!,
                                ),
                              ),
                            ],
                          ),
                          GameWorld(
                            read: read,
                            active: active,
                            pinned: pinned,
                            height: c.maxWidth < 760 ? 280 : 390,
                            onSelect: (value) => setState(() => active = value),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (final label in [
                                'Kickoff',
                                'Q1',
                                'Q2',
                                'Q3',
                                'Final',
                              ])
                                Text(label, style: context.qlText.labelSmall),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 20,
                            runSpacing: 12,
                            children: [
                              _Legend(
                                'Selected read',
                                context.qlColors.pathSelected,
                              ),
                              _Legend(
                                'Pinned path',
                                context.qlColors.pathPinned,
                              ),
                              _Legend(
                                'Other paths',
                                context.qlColors.neutralGeometry,
                              ),
                            ],
                          ),
                        ],
                      );
                      return c.maxWidth < 900
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 28,
                              children: [world, inspector()],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 36,
                              children: [
                                Expanded(child: world),
                                SizedBox(width: 320, child: inspector()),
                              ],
                            );
                    },
                  ),
                  const Divider(),
                  Text(
                    'Design fixture · 16 illustrative paths. These are not model forecasts.',
                    style: context.qlText.bodySmall!.copyWith(
                      color: context.qlScheme.onSurfaceVariant,
                    ),
                  ),
                  const QuantlayFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      SizedBox(width: 18, child: Divider(color: color, thickness: 2)),
      Text(label, style: context.qlText.labelMedium),
    ],
  );
}
