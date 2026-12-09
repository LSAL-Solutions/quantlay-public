import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../features/state/words_text.dart' show sentenceCase;
import '../widgets/wordmark.dart';
import '../widgets/brand_mark.dart';
import '../widgets/masthead.dart';
import '../widgets/common.dart';
import '../features/game/game_reference.dart';
import '../features/game/game_fixture.dart';
import '../features/game/game_world.dart';

enum QuantlayContext { team, player, scenario, market, universe, research }

/// Review specimens only. These are not new production destinations.
class ContextSpecimen extends StatelessWidget {
  const ContextSpecimen({super.key, required this.kind});
  final QuantlayContext kind;
  @override
  Widget build(BuildContext context) {
    final c = context.qlColors;
    final (title, body, accent) = switch (kind) {
      QuantlayContext.team => (
        'A team is a relationship.',
        'Mineral structure, with forest reserved for the second body.',
        c.teamBodySecondary,
      ),
      QuantlayContext.player => (
        'Human movement. Shared space.',
        'Warm, precise reads of a player in context.',
        c.scenario,
      ),
      QuantlayContext.scenario => (
        'Change a condition. Keep the context.',
        'A scenario carries its own state and remains distinct from the baseline.',
        c.scenario,
      ),
      QuantlayContext.market => (
        'A reference, in perspective.',
        'External lines carry provenance and remain separate from simulation.',
        c.market,
      ),
      QuantlayContext.universe => (
        'One structure. Many possibilities.',
        'The real Quantmodel inertia projection anchors this geometry study.',
        c.neutralGeometry,
      ),
      QuantlayContext.research => (
        'Follow the evidence.',
        'Precise identifiers, retained states, and bounded comparisons.',
        c.simulation,
      ),
    };
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 22,
        children: [
          Text(
            '${sentenceCase(kind.name)} / Context study',
            style: context.qlText.labelSmall,
          ),
          Text(title, style: context.qlText.headlineMedium),
          Text(body, style: context.qlText.bodyLarge),
          if (kind == QuantlayContext.universe)
            const Center(child: TensorIdentityMark(extent: 160))
          else
            SizedBox(
              height: 160,
              child: CustomPaint(
                painter: _ContextGeometry(
                  QuantlayRenderPalette.of(context),
                  kind,
                ),
              ),
            ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: Text(switch (kind) {
                  QuantlayContext.scenario => 'Wind +10 mph',
                  QuantlayContext.market => 'External total · 47.5',
                  QuantlayContext.player => 'Receiver · spatial read',
                  _ => 'Retained relationship',
                }, style: context.qlText.titleMedium!.copyWith(color: accent)),
              ),
              const Icon(Icons.north_east),
            ],
          ),
          Text(
            'Deterministic visual specimen · awaiting Game review',
            style: context.qlText.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ContextGeometry extends CustomPainter {
  const _ContextGeometry(this.palette, this.kind);
  final QuantlayRenderPalette palette;
  final QuantlayContext kind;
  @override
  void paint(Canvas canvas, Size size) {
    final accent = switch (kind) {
      QuantlayContext.team => palette.bodySecondary,
      QuantlayContext.player || QuantlayContext.scenario => palette.scenario,
      QuantlayContext.market => palette.market,
      _ => palette.pathSelected,
    };
    for (var i = 0; i < 7; i++) {
      final p = Path()
        ..moveTo(20, size.height * .65)
        ..cubicTo(
          size.width * .30,
          size.height * (.08 + i * .05),
          size.width * .68,
          size.height * (.84 - i * .08),
          size.width - 24,
          size.height * (.15 + i * .10),
        );
      canvas.drawPath(
        p,
        Paint()
          ..color = i == 3 ? accent : palette.pathDefault
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == 3 ? 2 : 1,
      );
    }
    canvas.drawCircle(
      Offset(20, size.height * .65),
      4,
      Paint()..color = palette.source,
    );
  }

  @override
  bool shouldRepaint(_ContextGeometry old) =>
      palette != old.palette || kind != old.kind;
}

class VisualSystemPage extends StatelessWidget {
  const VisualSystemPage({super.key});
  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.maybePop(context),
    },
    child: DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Quantlay / Visual system V2'),
          actions: const [QuantlayThemeMenu()],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Game'),
              Tab(text: 'Wordmark'),
              Tab(text: 'Contexts'),
              Tab(text: 'Components'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(28),
              children: [
                Text(
                  'Game is the reference.',
                  style: context.qlText.headlineLarge,
                ),
                const SizedBox(height: 14),
                Text(
                  'Review the path world, selected reads, joint reads, pinning, signatures, and guide before extending the art direction to other destinations.',
                  style: context.qlText.bodyLarge,
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final state in GameRead.values)
                      OutlinedButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                GameReferencePage(initialRead: state),
                          ),
                        ),
                        child: Text(state.label('Denver')),
                      ),
                    OutlinedButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const GameReferencePage(initialPinned: true),
                        ),
                      ),
                      child: const Text('Pinned path'),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                const GameWorld(read: GameRead.away, active: 0, pinned: 0),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(28),
              children: [
                Text(
                  'The Q opens into a path.',
                  style: context.qlText.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'The fan-tail wordmark is the selected identity. The earlier classifier treatments remain below as studies.',
                  style: context.qlText.bodyMedium,
                ),
                const SizedBox(height: 24),
                const Wrap(
                  spacing: 32,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    QuantlayApertureMark(extent: 96),
                    QuantlayApertureMark(extent: 32),
                    QuantlayApertureMark(extent: 24),
                    QuantlayApertureMark(extent: 16),
                  ],
                ),
                const SizedBox(height: 24),
                for (final (i, variant) in WordmarkTreatment.values.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 18,
                      children: [
                        Text(
                          '${String.fromCharCode(65 + i)} / ${variant.name}${i == 0 ? ' · Selected' : ''}',
                          style: context.qlText.labelSmall,
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: QuantlayWordmark(
                            width: 900,
                            treatment: variant,
                          ),
                        ),
                        const Divider(),
                      ],
                    ),
                  ),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('Context studies', style: context.qlText.headlineLarge),
                Text(
                  'Shared theme, different semantic temperatures. These remain development specimens until Game is accepted.',
                  style: context.qlText.bodyMedium,
                ),
                for (final kind in QuantlayContext.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: ContextSpecimen(kind: kind),
                    ),
                  ),
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(28),
              children: [
                Text(
                  'Material mechanics. Quantlay tone.',
                  style: context.qlText.headlineMedium,
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton(
                      onPressed: () {},
                      child: const Text('Primary action'),
                    ),
                    OutlinedButton(
                      onPressed: () {},
                      child: const Text('Secondary action'),
                    ),
                    TextButton(
                      onPressed: () {},
                      child: const Text('Quiet action'),
                    ),
                    const FilledButton(
                      onPressed: null,
                      child: Text('Unavailable'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 8,
                  children: [
                    QChip('Default', onTap: () {}),
                    QChip('Selected', selected: true, onTap: () {}),
                  ],
                ),
                const SizedBox(height: 24),
                const TextField(
                  decoration: InputDecoration(
                    labelText: 'Context or question',
                    hintText: 'A precise, human-readable prompt',
                  ),
                ),
                const SizedBox(height: 24),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Current')),
                    ButtonSegment(value: 1, label: Text('Compare')),
                  ],
                  selected: const {0},
                  onSelectionChanged: (_) {},
                ),
                const SizedBox(height: 24),
                for (final token in [
                  ('simulation · current read', context.qlColors.simulation),
                  ('realized · observed result', context.qlColors.realized),
                  ('market · external reference', context.qlColors.market),
                  ('scenario · intervention', context.qlColors.scenario),
                  (
                    'neutralGeometry · structure',
                    context.qlColors.neutralGeometry,
                  ),
                  ('evidence · retained context', context.qlColors.evidence),
                ])
                  ListTile(
                    leading: Icon(Icons.horizontal_rule, color: token.$2),
                    title: Text(token.$1),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
