import 'package:flutter/material.dart';

import '../layout/spacing.dart';
import '../theme.dart';

/// A shared section label in sentence case, set apart by weight and tone,
/// distinct from editorial headings and controls.
class QSectionLabel extends StatelessWidget {
  const QSectionLabel(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      label,
      style: context.qlType.kicker,
    ),
  );
}

/// Headings and their controls share a line when their actual content fits.
/// Wrap uses the available width and text scale, not a page-specific breakpoint.
class QSectionHeader extends StatelessWidget {
  const QSectionHeader({super.key, required this.title, this.action});
  final Widget title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => QWrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    gap: QSpace.base,
    lineGap: QSpace.tight,
    children: [title, ?action],
  );
}
