import '../walkthrough/reading_guide.dart';

import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/sticky_header.dart';
import '../../widgets/surface.dart';

class WorkspacePanel extends StatelessWidget {
  const WorkspacePanel({
    super.key,
    this.child,
    this.title,
    this.titleGap = QSpace.base,
    this.showHelp = true,
    this.headerStart,
    this.padding,
    this.reading,
    this.role = QSurfaceRole.band,
    this.fillBody = false,
  }) : assert(child != null || title != null);
  final Widget? child;

  /// The heading, on one row with the reading help so the help never
  /// pushes it down.
  final Widget? title;
  final QSpace titleGap;

  /// False when the child seats the reading help in its own heading row.
  final bool showHelp;

  /// Where this heading's collapse begins: the theme's heading start unless
  /// given; 0 opens at rest, further in opens part-way to the instrument.
  final double? headerStart;
  final QSurfaceRole role;
  final ReadingTopic? reading;
  final double? padding;

  /// A titled panel given a minimum height passes it to its child, less the
  /// heading ([QStickyHeader.fillBody]).
  final bool fillBody;
  @override
  Widget build(BuildContext context) {
    final help = reading == null || !showHelp
        ? null
        : ReadingHelp(topic: reading!);
    final pad = padding == null
        ? context.qlSpacing.cardPadding
        : EdgeInsets.all(padding!);
    final Widget body;
    if (title != null) {
      body = QPinnedHeading(
        heading: Row(
          children: [
            Expanded(child: title!),
            ?help,
          ],
        ),
        role: role,
        padding: pad,
        gap: titleGap,
        start: headerStart,
        fillBody: fillBody,
        child: child,
      );
    } else if (help == null) {
      body = Padding(padding: pad, child: child!);
    } else {
      body = Padding(
        padding: pad,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerRight, child: help),
            child!,
          ],
        ),
      );
    }
    final panel = QSurface(role: role, padding: EdgeInsets.zero, child: body);
    return reading == null
        ? panel
        : ReadingRegion(
            topic: reading!,
            child: panel,
          );
  }
}
