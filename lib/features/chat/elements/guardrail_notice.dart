import 'package:flutter/material.dart';

import '../../../layout/spacing.dart';
import '../../../theme.dart';
import 'element_parts.dart';

/// What the Desk says when it will not answer (assistant-ui's guardrail
/// notice, owner 2026-09-30, in the site's own theme): a shield and the
/// title, with the policy as a small tag beside them; the explanation,
/// always; and, when there are any, "Try instead" with questions it can
/// answer. With [onPick] each is a suggestion chip (the thread's own
/// suggestion form) that hands the question back; without it they are
/// words only. It is calm: a refusal is not an error.
class GuardrailNotice extends StatelessWidget {
  const GuardrailNotice({
    super.key,
    required this.title,
    required this.explanation,
    this.policy,
    this.alternatives = const [],
    this.onPick,
  });
  final String title, explanation;

  /// A short tag naming why it stopped ("content-filter", "Not advice").
  final String? policy;
  final List<String> alternatives;
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme, type = context.qlType;
    final shapes = context.qlShapes;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 448),
        child: DecoratedBox(
          decoration: elementSurface(context, radius: shapes.lgInc),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.snug,
              children: [
                Semantics(
                  header: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: scheme.secondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(title, style: type.label)),
                      if (policy != null && policy!.trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(shapes.xs),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Text(policy!, style: type.metadata),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  explanation,
                  style: type.body.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (alternatives.isNotEmpty)
                  QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.tight,
                    children: [
                      Text('Try instead', style: type.kicker),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final alternative in alternatives)
                            _Alternative(
                              alternative,
                              onPick: onPick == null
                                  ? null
                                  : () => onPick!(alternative),
                            ),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A question to try: the thread's suggestion form (8 corners, the outline
/// variant, the label type) as an outlined button whose words wrap, so a
/// long question is read whole. Words only without [onPick].
class _Alternative extends StatelessWidget {
  const _Alternative(this.words, {this.onPick});
  final String words;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = context.qlScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(context.qlShapes.sm),
    );
    final label = Text(words, style: context.qlText.labelLarge);
    if (onPick == null) {
      // On the well's tone, never outlined.
      return DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          color: QuantlaySurfaces.of(context).well,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: label,
        ),
      );
    }
    return OutlinedButton(
      onPressed: onPick,
      style: OutlinedButton.styleFrom(
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: shape,
        foregroundColor: scheme.onSurface,
        backgroundColor: QuantlaySurfaces.of(context).well,
      ),
      child: label,
    );
  }
}
