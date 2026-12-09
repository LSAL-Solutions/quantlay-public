import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/action.dart';
import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_controller.dart';
import '../highlights/highlight_charts.dart';
import 'home_analysis.dart';

class AnalysisDetail extends StatelessWidget {
  const AnalysisDetail({
    super.key,
    required this.analysis,
    required this.onExplore,
  });
  final HomeAnalysis analysis;
  final VoidCallback onExplore;
  @override
  Widget build(BuildContext context) {
    final a = analysis;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Text(a.category, style: context.qlText.labelSmall),
        Text(a.bundle.title, style: context.qlText.titleMedium),
        SizedBox(
          height: a.data.length > 3 ? 140 + a.data.length * 32 : 210,
          child: HighlightChart(analysis: a),
        ),
        Text(a.excerpt, style: context.qlText.bodyLarge),
        Text(a.detail, style: context.qlText.bodyMedium),
        Text(a.source, style: context.qlText.labelSmall),
        Text(
          'Forecast saved ${a.bundle.dateLabel} · ${a.bundle.timeLabel}',
          style: context.qlText.labelSmall,
        ),
        if (a.sourceDigest != null)
          ExpansionTile(
            title: const Text('Source details'),
            children: [
              SelectableText(
                'Observed source SHA-256: ${a.sourceDigest}\nForecast SHA-256: ${a.bundle.member.digest}\n${a.playerIds.isEmpty ? '' : 'Player identities: ${a.playerIds.join(', ')}'}',
                style: context.qlText.labelSmall,
              ),
            ],
          ),
        FilledButton(
          onPressed: onExplore,
          child: const Text('Open this saved game'),
        ),
      ],
    );
  }
}

/// Exact supported reads. Free text cannot manufacture an unsupported model answer.
class AskQuantlay extends StatefulWidget {
  const AskQuantlay({
    super.key,
    required this.controller,
    required this.onExplore,
    this.initial = '',
    this.prepared,
  });
  final ExplorerController controller;
  final VoidCallback onExplore;
  final String initial;
  final ExplorerQuestion? prepared;
  @override
  State<AskQuantlay> createState() => _AskQuantlayState();
}

class _AskQuantlayState extends State<AskQuantlay> {
  late final input = TextEditingController(text: widget.initial);
  ExplorerQuestion? question;
  String? unsupported;
  @override
  void initState() {
    super.initState();
    question = widget.prepared;
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void choose(ExplorerQuestion q) {
    setState(() {
      question = q;
      unsupported = null;
      input.text = widget.controller.bundle!.questionLabel(q);
    });
    widget.controller.choose(q, userInitiated: true);
  }

  void send() {
    final b = widget.controller.bundle!, q = input.text.trim().toLowerCase();
    final chosen = ExplorerQuestion.values
        .where(
          (v) =>
              v != ExplorerQuestion.all &&
              b.asks(v) &&
              b.questionLabel(v).toLowerCase() == q,
        )
        .firstOrNull;
    if (chosen != null) {
      choose(chosen);
      return;
    }
    setState(
      () => unsupported = 'Choose one of the supported questions below. Free-form analysis is not connected to this saved world.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.controller.bundle!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Text(
          '${b.title} · saved ${b.dateLabel}',
          style: context.qlText.titleMedium,
        ),
        TextField(
          key: const ValueKey('question-input'),
          controller: input,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Ask about this game',
            counterText: '',
          ),
          onSubmitted: (_) => send(),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in ExplorerQuestion.values.where(
              (q) => q != ExplorerQuestion.all && b.asks(q),
            ))
              ChoiceChip(
                label: Text(b.questionLabel(q)),
                selected: question == q,
                onSelected: (_) => choose(q),
              ),
          ],
        ),
        if (unsupported != null)
          Text(unsupported!, style: context.qlText.bodyMedium),
        if (question != null) ...[
          Text(
            '${grouped(b.countFor(question!))} of ${grouped(b.populationCount)} simulated games match · ${(b.countFor(question!) / b.populationCount * 100).toStringAsFixed(1)}%',
            style: context.qlText.bodyLarge,
          ),
          FilledButton(
            onPressed: () {
              widget.controller.choose(question!, userInitiated: true);
              widget.onExplore();
            },
            child: const Text('See the matching games'),
          ),
        ] else
          QAction(
            role: QActionRole.ask,
            onPressed: send,
            label: 'Ask this question',
          ),
      ],
    );
  }
}
