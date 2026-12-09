import 'package:flutter/material.dart';

import '../theme.dart';
import 'sticky_header.dart';
import 'surface.dart';

/// A compact paper card shared by evidence readers. Its ground and type inherit
/// the same register palette as the rest of the site in either appearance.
class EvidenceCard extends StatelessWidget {
  const EvidenceCard({
    super.key,
    required this.label,
    required this.children,
    this.role,
  });
  final QSurfaceRole? role;
  final String label;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => QSurface(
    role: role ?? QSurfaceRole.sheet,
    padding: EdgeInsets.zero,
    // The label pins and collapses as every card heading does.
    child: QPinnedHeading(
      role: role ?? QSurfaceRole.sheet,
      padding: role == QSurfaceRole.ground
          ? EdgeInsets.zero
          : context.qlSpacing.cardPadding,
      gap: QSpace.snug,
      heading: Semantics(
        header: true,
        child: Text(label, style: context.qlType.kicker),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.qlSpacing.vertical(QSpace.snug),
        children: children,
      ),
    ),
  );
}

/// Honest part-to-whole bar. An unsupported value keeps the quiet ground;
/// callers show its raw count instead of manufacturing a percentage.
class EvidenceBar extends StatelessWidget {
  const EvidenceBar({super.key, required this.value, this.color});
  final double? value;
  final Color? color;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(context.qlShapes.sm),
      child: SizedBox(
        height: context.qlSpacing.vertical(QSpace.tight),
        child: ColoredBox(
          color: QuantlayRegisterTheme.of(context).tileStrong,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: (value ?? 0).clamp(0, 1),
              heightFactor: 1,
              child: ColoredBox(color: color ?? context.qlColors.simulation),
            ),
          ),
        ),
      ),
    ),
  );
}
