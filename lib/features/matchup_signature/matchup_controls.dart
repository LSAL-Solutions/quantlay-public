import 'package:flutter/material.dart';

import '../../theme.dart';

/// A direction choice with natural multi-line height. Material chips reserve a
/// single label line, which clips full matchup names on phones and at large text.
class MatchupDirectionChoice extends StatefulWidget {
  const MatchupDirectionChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });
  final String label;
  final bool selected;
  final VoidCallback onSelected;
  @override
  State<MatchupDirectionChoice> createState() => _MatchupDirectionChoiceState();
}

class _MatchupDirectionChoiceState extends State<MatchupDirectionChoice> {
  final focus = FocusNode();
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    checked: widget.selected,
    enabled: true,
    focusable: true,
    focused: focus.hasFocus,
    inMutuallyExclusiveGroup: true,
    label: widget.label,
    onTap: widget.onSelected,
    onFocus: focus.requestFocus,
    child: ExcludeSemantics(
      child: OutlinedButton(
        focusNode: focus,
        onFocusChange: (_) => setState(() {}),
        onPressed: widget.onSelected,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 56),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: const StadiumBorder(),
          // Told by its fill, never an outline: the well's tone at rest,
          // the inverse ink chosen.
          backgroundColor: widget.selected
              ? context.qlScheme.inverseSurface
              : QuantlaySurfaces.of(context).well,
          foregroundColor: widget.selected
              ? context.qlScheme.onInverseSurface
              : context.qlScheme.onSurface,
          side: BorderSide.none,
          textStyle: context.qlText.bodyLarge,
        ),
        child: Text(widget.label, textAlign: TextAlign.center, softWrap: true),
      ),
    ),
  );
}
