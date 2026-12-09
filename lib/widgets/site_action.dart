import 'package:flutter/material.dart';

import '../theme.dart';
import 'population_label.dart';

/// Per-reader familiarity, independent of route/widget lifetime. It only moves
/// on a completed action, never on a clock or a page impression.
class QActionExperience extends ChangeNotifier {
  final _uses = <QVerb, int>{};
  int uses(QVerb verb) => _uses[verb] ?? 0;
  void record(QVerb verb) {
    _uses[verb] = uses(verb) + 1;
    notifyListeners();
  }
}

class QActionExperienceScope extends StatefulWidget {
  const QActionExperienceScope({super.key, required this.child});
  final Widget child;
  static QActionExperience? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Experience>()?.notifier;
  @override
  State<QActionExperienceScope> createState() => _ActionExperienceState();
}

class _ActionExperienceState extends State<QActionExperienceScope> {
  final experience = QActionExperience();
  @override
  void dispose() {
    experience.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Experience(notifier: experience, child: widget.child);
}

class _Experience extends InheritedNotifier<QActionExperience> {
  const _Experience({required super.notifier, required super.child});
}

/// One entry point for common site actions. Counts and destinations cannot
/// collapse. Every icon-only control has the same name in tooltip and semantics.
class QSiteAction extends StatelessWidget {
  const QSiteAction({
    super.key,
    required this.verb,
    required this.onPressed,
    this.label,
    this.repeated = false,
    this.destination = false,
    this.count,
    this.total,
    this.focusNode,
    this.style,
  }) : assert((count == null) == (total == null)),
       assert(verb != QVerb.custom || label != null);
  final QVerb verb;
  final VoidCallback? onPressed;
  final String? label;
  final bool repeated, destination;
  final int? count, total;
  final FocusNode? focusNode;
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) {
    final language = QuantlayActionLanguage.of(context);
    final experience = QActionExperienceScope.maybeOf(context);
    final title = label ?? language.name(verb);
    final glyph = language.icon(verb);
    final words = language.showsWords(
      verb,
      compact: MediaQuery.sizeOf(context).width < 768,
      uses: experience?.uses(verb) ?? 0,
      repeated: repeated,
      destination: destination,
      hasCount: count != null,
    );
    void invoke() {
      onPressed?.call();
      experience?.record(verb);
    }

    final buttonStyle = (style ?? const ButtonStyle()).copyWith(
      minimumSize: WidgetStatePropertyAll(
        Size(language.target, language.target),
      ),
    );
    if (!words && glyph != null) {
      return Semantics(
        label: title,
        button: true,
        enabled: onPressed != null,
        onTap: onPressed == null ? null : invoke,
        excludeSemantics: true,
        child: IconButton(
          tooltip: title,
          focusNode: focusNode,
          onPressed: onPressed == null ? null : invoke,
          style: buttonStyle,
          icon: Icon(glyph, size: language.iconSize),
        ),
      );
    }
    final text = count == null
        ? Text(title)
        : QPopulationLabel(label: title, count: count!, total: total!);
    return TextButton(
      onPressed: onPressed == null ? null : invoke,
      focusNode: focusNode,
      style: buttonStyle,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.qlSpacing.horizontal(QSpace.tight),
        children: [
          if (glyph != null && verb != QVerb.explore)
            Icon(glyph, size: language.iconSize),
          Flexible(child: text),
          if (verb == QVerb.explore) Icon(glyph, size: language.iconSize),
        ],
      ),
    );
  }
}
