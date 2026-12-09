import 'package:flutter/material.dart';

import '../data.dart';
import '../theme.dart';
import 'common.dart';

class Composer extends StatefulWidget {
  const Composer({super.key, this.initial = ''});
  final String initial;
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late final TextEditingController input = TextEditingController(
    text: widget.initial,
  );
  String answer = '';
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void send([String? preset]) {
    final value = (preset ?? input.text).trim();
    if (value.isEmpty) return;
    setState(() {
      input.text = value;
      answer = sampleAnswer(value);
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 8,
          children: [
            for (final question in [
              'Who wins?',
              'Over 47.5?',
              'Two TD passes?',
            ])
              QChip(question, onTap: () => send(question)),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.qlScheme.surfaceContainer,
          border: Border.all(color: context.qlScheme.outlineVariant),
          borderRadius: BorderRadius.circular(QuantlaySurfaces.cardRadius),
        ),
        child: Column(
          spacing: 10,
          children: [
            TextField(
              key: const ValueKey('question-input'),
              controller: input,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText: 'Ask anything…',
                labelText: 'Ask about a game',
                counterText: '',
              ),
              onSubmitted: (_) => send(),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Local preview · sample data',
                    style: context.qlText.labelSmall!,
                  ),
                ),
                IconButton.filled(
                  onPressed: () => send(),
                  tooltip: 'Send question',
                  icon: const Icon(Icons.arrow_upward, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
      if (answer.isNotEmpty)
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              border: Border.all(color: context.qlScheme.outlineVariant),
              borderRadius: BorderRadius.circular(context.qlShapes.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                const Eyebrow('PREVIEW RESPONSE'),
                Text(answer, style: context.qlText.bodyMedium!),
              ],
            ),
          ),
        ),
    ],
  );
}
