import 'package:flutter/material.dart';

import '../layout/spacing.dart';
import '../theme.dart';
import 'population_label.dart';

export 'population_label.dart';

/// Labelled product verbs share their shape, type, padding and interaction.
class QAction extends StatelessWidget {
  const QAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.role = QActionRole.primary,
    this.icon,
    this.trailingIcon,
    this.focusNode,
    this.selected = false,
    this.count,
    this.total,
  }) : assert((count == null) == (total == null));
  final String label;
  final VoidCallback? onPressed;
  final QActionRole role;
  final IconData? icon, trailingIcon;
  final FocusNode? focusNode;
  final bool selected;
  final int? count, total;

  @override
  Widget build(BuildContext context) {
    final style = QuantlayComponentThemes.action(
      context,
      role,
      selected: selected,
    );
    final title = count == null
        ? Text(label)
        : QPopulationLabel(label: label, count: count!, total: total!);
    final child = icon == null && trailingIcon == null
        ? title
        : QRow(
            mainAxisSize: MainAxisSize.min,
            gap: QSpace.tight,
            children: [
              if (icon != null) Icon(icon, size: 18),
              Flexible(child: title),
              if (trailingIcon != null) Icon(trailingIcon, size: 18),
            ],
          );
    if (role == QActionRole.primary || role == QActionRole.save) {
      return FilledButton(
        onPressed: onPressed,
        focusNode: focusNode,
        style: style,
        child: child,
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      focusNode: focusNode,
      style: style,
      child: child,
    );
  }
}
