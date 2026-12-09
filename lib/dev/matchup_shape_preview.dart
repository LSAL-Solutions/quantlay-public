import 'package:flutter/material.dart';

import '../theme.dart';
import '../features/explorer/explorer_carousel.dart';
import '../features/matchup_signature/matchup_story_preview.dart';
import '../features/workspace/workspace_panels.dart';

class MatchupShapePreview extends StatefulWidget {
  const MatchupShapePreview({super.key});
  @override
  State<MatchupShapePreview> createState() => _MatchupShapePreviewState();
}

class _MatchupShapePreviewState extends State<MatchupShapePreview> {
  int page = 1;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Matchup shape study')),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: Text(
            'Illustrative sample · fictional geometry, mechanisms and trajectories',
            style: context.qlText.labelMedium,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: WorkspacePanel(
                  padding: MediaQuery.sizeOf(context).width >= 760 ? 40 : 24,
                  child: ExplorerCarousel(
                    page: page,
                    onPage: (value) => setState(() => page = value),
                    period: 'Design study',
                    matchupLabel: 'DEN · KC / Game explorer',
                    paths: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        const Text(
                          'Twelve illustrative trajectories · placeholder study of the functioning path explorer',
                        ),
                        SizedBox(
                          height: 240,
                          child: CustomPaint(
                            painter: _StudyPaths(context.qlScheme.primary),
                          ),
                        ),
                        const Text(
                          'The production first view keeps its filters, full population counts, linked distribution and path inspection.',
                        ),
                      ],
                    ),
                    matchup: MatchupStoryPreview(
                      homeCode: 'KC',
                      awayCode: 'DEN',
                      home: 'Kansas City',
                      away: 'Denver',
                      active: page == 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _StudyPaths extends CustomPainter {
  const _StudyPaths(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    for (var i = 0; i < 12; i++) {
      final path = Path()..moveTo(0, s.height * .5);
      for (var q = 1; q <= 4; q++) {
        path.lineTo(
          s.width * q / 4,
          s.height * (.5 + (i - 5.5) * .014 * q + (i % 3 - 1) * .025),
        );
      }
      c.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: i == 6 ? .95 : .28)
          ..strokeWidth = (i == 6 ? 2 : 1)
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_StudyPaths old) => old.color != color;
}
