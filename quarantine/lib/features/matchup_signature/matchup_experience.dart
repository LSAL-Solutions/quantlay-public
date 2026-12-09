import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'matchup_signature.dart';
import 'matchup_story_preview.dart';
import 'matchup_view.dart';

/// The development app opens the requested illustrative interaction. Release
/// keeps the verified saved-input view; illustration never becomes forecast
/// evidence, changes filters, enters the analyst context, or runs a model.
class MatchupExperience extends StatefulWidget {
  const MatchupExperience({
    super.key,
    required this.data,
    required this.homeCode,
    required this.awayCode,
    required this.home,
    required this.away,
    required this.onInspect,
    this.active = true,
    this.onContentChanged,
    this.showPreview = kDebugMode,
  });
  final Future<MatchupSignature?> data;
  final String homeCode, awayCode, home, away;
  final ValueChanged<MatchupEvidence> onInspect;
  final VoidCallback? onContentChanged;
  final bool active, showPreview;
  @override
  State<MatchupExperience> createState() => _MatchupExperienceState();
}

class _MatchupExperienceState extends State<MatchupExperience> {
  late bool preview = widget.showPreview;
  @override
  void didUpdateWidget(MatchupExperience old) {
    super.didUpdateWidget(old);
    if (!widget.showPreview) preview = false;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 24,
    children: [
      if (widget.showPreview)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final value in [true, false])
              ChoiceChip(
                label: Text(value ? 'Illustrative preview' : 'Saved inputs'),
                selected: preview == value,
                onSelected: (_) {
                  setState(() => preview = value);
                  widget.onContentChanged?.call();
                },
              ),
          ],
        ),
      if (widget.showPreview)
        Offstage(
          offstage: !preview,
          child: TickerMode(
            enabled: preview && widget.active,
            child: ExcludeFocus(
              excluding: !preview,
              child: ExcludeSemantics(
                excluding: !preview,
                child: MatchupStoryPreview(
                  homeCode: widget.homeCode,
                  awayCode: widget.awayCode,
                  home: widget.home,
                  away: widget.away,
                  active: preview && widget.active,
                  onContentChanged: widget.onContentChanged,
                ),
              ),
            ),
          ),
        ),
      Offstage(
        offstage: preview,
        child: TickerMode(
          enabled: !preview && widget.active,
          child: ExcludeFocus(
            excluding: preview,
            child: ExcludeSemantics(
              excluding: preview,
              child: MatchupView(
                data: widget.data,
                homeCode: widget.homeCode,
                awayCode: widget.awayCode,
                active: !preview && widget.active,
                onInspect: widget.onInspect,
                onContentChanged: widget.onContentChanged,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
