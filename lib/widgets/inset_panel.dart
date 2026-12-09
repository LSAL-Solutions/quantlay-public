import '../features/walkthrough/reading_guide.dart';

import 'package:flutter/material.dart';

import '../layout/compact_layout.dart' show QCompact;
import '../theme.dart';
import 'compact_card.dart';
import 'sticky_header.dart';
import 'surface.dart';

enum QInsetTreatment { standard, register }

/// A section is a band; an autonomous reader is a sheet. Both share the Guild's
/// shade ladder. The optional inset takes one step, and a sheet inside a sheet
/// becomes a well through QSurface rather than another floating card.
class QInsetPanel extends StatelessWidget {
  const QInsetPanel({
    super.key,
    required this.label,
    required this.child,
    this.treatment = QInsetTreatment.standard,
    this.inset = true,
    this.role,
  });
  final String label;
  final Widget child;
  final QInsetTreatment treatment;
  final bool inset;
  final QSurfaceRole? role;
  @override
  Widget build(BuildContext context) {
    final register = QuantlayRegisterTheme.of(context);
    final topic = ReadingTopics.forPanel(label);
    final heading = Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: context.qlType.kicker.copyWith(
              color: treatment == QInsetTreatment.register
                  ? register.accent
                  : null,
            ),
          ),
        ),
        if (topic != null) ReadingHelp(topic: topic),
      ],
    );
    // A phone draws one surface: no band around the card, which sits on the
    // page at the phone's card padding with its label heading it. Each
    // nested surface would cost a phone about 36 of width and as much again
    // in height. What the inner sheet held still reads as held by a sheet.
    final panel = inset && QCompact.of(context)
        ? QCompactCard(
            heading: heading,
            gap: QSpace.snug,
            child: QSurfaceScope(role: QSurfaceRole.sheet, child: child),
          )
        : QSurface(
            role: role ?? QSurfaceRole.band,
            padding: EdgeInsets.zero,
            // The label row pins and collapses as every card heading does.
            child: QPinnedHeading(
              role: role ?? QSurfaceRole.band,
              gap: QSpace.snug,
              heading: heading,
              child: !inset
                  ? child
                  : QSurface(
                      role: QSurfaceRole.sheet,
                      padding: context.qlSpacing.cardPadding,
                      child: child,
                    ),
            ),
          );
    return topic == null ? panel : ReadingRegion(topic: topic, child: panel);
  }
}
