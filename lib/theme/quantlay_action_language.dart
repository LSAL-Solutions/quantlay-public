import 'package:flutter/material.dart';

/// Universal verbs may be silent visually; product vocabulary always starts
/// with words. Navigation destinations and anything carrying a count stay named.
enum QVerb {
  close,
  back,
  forward,
  search,
  expand,
  settings,
  menu,
  external,
  ask,
  builds,
  saved,
  pinPath,
  addToBuild,
  saveFieldBook,
  howToRead,
  explore,
  custom,
}

@immutable
class QuantlayActionLanguage extends ThemeExtension<QuantlayActionLanguage> {
  const QuantlayActionLanguage({
    this.target = 48,
    this.iconSize = 20,
    this.familiarAfter = 3,
    this.allowLearnedGlyphs = true,
  }) : assert(target >= 44),
       assert(familiarAfter >= 1);
  final double target, iconSize;
  final int familiarAfter;
  final bool allowLearnedGlyphs;
  bool universal(QVerb verb) => verb.index <= QVerb.external.index;
  String name(QVerb verb) => switch (verb) {
    QVerb.close => 'Close',
    QVerb.back => 'Back',
    QVerb.forward => 'Forward',
    QVerb.search => 'Search',
    QVerb.expand => 'Expand',
    QVerb.settings => 'Settings',
    QVerb.menu => 'Menu',
    QVerb.external => 'Open in new tab',
    QVerb.ask => 'Ask',
    QVerb.builds => 'Builds',
    QVerb.saved => 'Saved',
    QVerb.pinPath => 'Pin this path',
    QVerb.addToBuild => 'Add to build',
    QVerb.saveFieldBook => 'Save to Field Book',
    QVerb.howToRead => 'How to read this',
    QVerb.explore => 'Explore this game',
    QVerb.custom => '',
  };
  IconData? icon(QVerb verb) => switch (verb) {
    QVerb.close => Icons.close,
    QVerb.back => Icons.arrow_back,
    QVerb.forward => Icons.arrow_forward,
    QVerb.search => Icons.search,
    QVerb.expand => Icons.expand_more,
    QVerb.settings => Icons.settings_outlined,
    QVerb.menu => Icons.menu,
    QVerb.external => Icons.open_in_new,
    QVerb.ask => Icons.chat_bubble_outline,
    QVerb.builds || QVerb.addToBuild => Icons.layers_outlined,
    QVerb.saved || QVerb.saveFieldBook => Icons.bookmark_border,
    QVerb.pinPath => Icons.push_pin_outlined,
    QVerb.howToRead => Icons.info_outline,
    QVerb.explore => Icons.arrow_forward,
    QVerb.custom => null,
  };
  bool showsWords(
    QVerb verb, {
    required bool compact,
    int uses = 0,
    bool repeated = false,
    bool destination = false,
    bool hasCount = false,
  }) {
    if (hasCount || destination || verb == QVerb.custom) return true;
    if (universal(verb)) return false;
    // A tooltip cannot substitute for a label on touch; rare verbs never learn.
    return compact || !repeated || !allowLearnedGlyphs || uses < familiarAfter;
  }

  static QuantlayActionLanguage of(BuildContext context) =>
      Theme.of(context).extension<QuantlayActionLanguage>() ??
      const QuantlayActionLanguage();
  @override
  QuantlayActionLanguage copyWith({
    double? target,
    double? iconSize,
    int? familiarAfter,
    bool? allowLearnedGlyphs,
  }) => QuantlayActionLanguage(
    target: target ?? this.target,
    iconSize: iconSize ?? this.iconSize,
    familiarAfter: familiarAfter ?? this.familiarAfter,
    allowLearnedGlyphs: allowLearnedGlyphs ?? this.allowLearnedGlyphs,
  );
  @override
  QuantlayActionLanguage lerp(
    covariant QuantlayActionLanguage? other,
    double t,
  ) => other == null
      ? this
      : copyWith(
          target: target + (other.target - target) * t,
          iconSize: iconSize + (other.iconSize - iconSize) * t,
          familiarAfter: t < .5 ? familiarAfter : other.familiarAfter,
          allowLearnedGlyphs: t < .5
              ? allowLearnedGlyphs
              : other.allowLearnedGlyphs,
        );
}
