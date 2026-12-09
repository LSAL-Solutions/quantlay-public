import 'package:flutter/material.dart';

import '../features/explorer/explorer_bundle.dart';
import '../features/explorer/explorer_repository.dart';
import '../features/homepage/featured_game_type.dart';
import '../features/live/live_feed.dart';
import '../theme.dart';
import '../layout/adaptation.dart';
import '../widgets/pigment_game_card.dart';
import '../widgets/pigment_game_row.dart';

/// The warm direction is primary. Carbon uses the exact same cards, pigments,
/// saved counts and interactions. Earlier shape/rail studies remain separate.
class PigmentGamePreview extends StatefulWidget {
  const PigmentGamePreview({super.key, this.bundles, this.onOpen});
  final List<ExplorerBundle>? bundles;
  final ValueChanged<ExplorerBundle>? onOpen;

  @override
  State<PigmentGamePreview> createState() => _PigmentGamePreviewState();
}

class _PigmentGamePreviewState extends State<PigmentGamePreview> {
  late final Future<List<ExplorerBundle>> loaded = load();
  String? opened;

  Future<List<ExplorerBundle>> load() async {
    if (widget.bundles != null) return widget.bundles!;
    final repository = ExplorerRepository();
    final members = await repository.catalog();
    return Future.wait(
      members.map((m) => repository.load(m.gameId, expectedDigest: m.digest)),
    );
  }

  void open(ExplorerBundle b) {
    if (widget.onOpen != null) {
      Navigator.pop(context);
      widget.onOpen!(b);
    } else {
      setState(() => opened = b.title);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Selected ${b.title}')));
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: QuantlayTheme.light,
    child: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Game cards · warm / carbon')),
        body: FutureBuilder<List<ExplorerBundle>>(
          future: loaded,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text('Saved games could not be loaded.'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            const codes = [
              'GB_MIN',
              'MIA_LV',
              'NE_SEA',
              'NO_DET',
              'SF_LA',
              'DEN_KC',
            ];
            final bundles = [
              for (final code in codes)
                snapshot.data!.firstWhere(
                  (b) => b.member.gameId.endsWith(code),
                ),
            ];
            final den = bundles.last, no = bundles[3];
            final example = LiveScore.fromJson({
              'gameId': no.member.gameId,
              'season': no.season,
              'away': no.awayCode,
              'home': no.homeCode,
              'awayScore': 17,
              'homeScore': 13,
              'phase': 'live',
              'status': 'Q3',
              'source': 'Design fixture',
              'url': 'https://quantlay.world',
              'updatedAt': '2026-09-19T12:00:00Z',
            });
            return SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(
                  QuantlayPresentation.of(context).compact ? 16 : 24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'The weekly field',
                          style: context.qlText.labelMedium,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Pick a game. See where it goes.',
                          style: featuredEditorial(
                            context.qlText.displaySmall!,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Saved forecasts, in team colours. Open a game to follow its paths.',
                          style: context.qlText.bodyLarge,
                        ),
                        const SizedBox(height: 32),
                        PigmentGameRow(
                          bundles: bundles,
                          onOpen: open,
                          showAllAction: false,
                        ),
                        const SizedBox(height: 24),
                        const Divider(),
                        const SizedBox(height: 24),
                        Text(
                          'The same card, four states',
                          style: context.qlText.labelMedium,
                        ),
                        const SizedBox(height: 20),
                        LayoutBuilder(
                          builder: (context, c) {
                            final scale = MediaQuery.textScalerOf(context)
                                .scale(1);
                            final columns = (c.maxWidth / (280 * scale))
                                .floor()
                                .clamp(1, 4);
                            final width =
                                (c.maxWidth - 24 * (columns - 1)) / columns;
                            const labels = [
                              'Rest',
                              'Hover / focus',
                              'Pressed',
                              'Live · example',
                            ];
                            const descriptions = [
                              'A visible action. The split comes from the saved forecast.',
                              'The seam reveals actual saved paths. Keyboard focus opens it too.',
                              'Corners soften under your finger. The probabilities stay fixed.',
                              'The score changes independently. This is a labelled live-score fixture.',
                            ];
                            return Wrap(
                              spacing: 24,
                              runSpacing: 28,
                              children: [
                                for (var i = 0; i < 4; i++)
                                  SizedBox(
                                    width: width,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        PigmentGameCard(
                                          bundle: i == 3 ? no : den,
                                          onOpen: () => open(i == 3 ? no : den),
                                          pose: i == 1
                                              ? PigmentCardPose.hover
                                              : i == 2
                                              ? PigmentCardPose.pressed
                                              : PigmentCardPose.rest,
                                          score: i == 3 ? example : null,
                                          exampleLive: i == 3,
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          labels[i],
                                          style: context.qlText.titleMedium,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          descriptions[i],
                                          style: context.qlText.bodyMedium,
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 40),
                        Theme(
                          data: QuantlayTheme.dark,
                          child: Builder(
                            builder: (context) => ColoredBox(
                              color: context.qlScheme.surface,
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Carbon · Same components',
                                      style: context.qlText.labelMedium,
                                    ),
                                    const SizedBox(height: 20),
                                    PigmentGameRow(
                                      bundles: bundles,
                                      onOpen: open,
                                      compact: true,
                                      showAllAction: false,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Counts and path samples come from saved forecasts. Only the live-score state is illustrative.',
                          style: context.qlText.bodySmall,
                        ),
                        if (opened != null)
                          Text(
                            'Selected: $opened',
                            style: context.qlText.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
