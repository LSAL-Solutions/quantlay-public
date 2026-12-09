import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'quantlay_population_type.dart';

/// The two bundled faces (owner 2026-10-17, the polish pass: "two typefaces
/// at most"): Newsreader for what is read as writing, Archivo for the
/// interface and every number, its figures tabular and lining so counts
/// line up without a fixed-width face. Brand artwork is independent of UI
/// type.
abstract final class QuantlayFontFamilies {
  static const editorial = 'Newsreader';
  static const interface = 'Archivo';
}

/// The sizes every role takes, one step apart: a page uses a few of them,
/// never a size between (owner 2026-10-17: "around five visible sizes").
/// The scene's art keeps sizes of its own, set to its band.
abstract final class QTypeScale {
  static const micro = 12.0,
      small = 14.0,
      body = 16.0,
      lead = 20.0,
      title = 24.0,
      display = 32.0,
      hero = 44.0;
}

enum QTypeRole {
  displayLarge,
  displayMedium,
  headline,
  sceneIdentity,
  sceneCompactIdentity,
  sceneBadge,
  scenePlace,
  sceneDate,
  sceneConditions,
  sceneTemperature,
  finding,
  bodyLarge,
  read,
  body,
  caption,
  label,
  labelSelected,
  labelMedium,
  titleLarge,
  kicker,
  metadata,
  dataLarge,
  dataMedium,
  score,
  data,
  bodyEmphasis,
  navigationSelected,
  dataStrong,
  dataCompact,
  teamAbbreviation,
  compactTitle,
  compactHeadline,
  compactBody,
  compactMeta,
  compactNumber,
  collapsedTitle,
}

/// One inherited scale for both appearances and every destination. Components
/// choose a role; only this theme owns its size, face, weight and line height.
@immutable
class QuantlayTypeTokens extends ThemeExtension<QuantlayTypeTokens> {
  const QuantlayTypeTokens(
    this.styles, {
    this.population = const QuantlayPopulationType(),
    this.measure = 680,
  });
  final Map<QTypeRole, TextStyle> styles;
  final QuantlayPopulationType population;

  /// The longest line running prose takes, at every width: about 75
  /// characters of [read]. A section's sentences and the Read view's story
  /// stop here however wide the page is (owner 2026-10-11: "make the text
  /// more readable").
  final double measure;

  factory QuantlayTypeTokens.fromScheme(
    ColorScheme scheme, {
    String editorialFamily = QuantlayFontFamilies.editorial,
    String interfaceFamily = QuantlayFontFamilies.interface,
  }) {
    TextStyle role(
      String family,
      double size,
      double height, {
      FontWeight weight = FontWeight.w400,
      bool quiet = false,
      double tracking = 0,
    }) => TextStyle(
      fontFamily: family,
      fontFamilyFallback: family == editorialFamily
          ? const ['Georgia', 'serif']
          : const ['Helvetica Neue', 'Arial', 'sans-serif'],
      fontSize: size,
      height: height,
      fontWeight: weight,
      fontVariations: [
        FontVariation('wght', weight.value.toDouble()),
        if (family == editorialFamily) FontVariation('opsz', size.clamp(6, 72)),
      ],
      letterSpacing: tracking,
      color: quiet ? scheme.onSurfaceVariant : scheme.onSurface,
      fontFeatures: const [
        FontFeature.tabularFigures(),
        FontFeature.liningFigures(),
      ],
    );
    const t = QTypeScale.title, b = QTypeScale.body, s = QTypeScale.small;
    const m = QTypeScale.micro;
    return QuantlayTypeTokens({
      QTypeRole.displayLarge: role(
        editorialFamily,
        QTypeScale.hero,
        1.05,
        weight: FontWeight.w500,
      ),
      QTypeRole.displayMedium: role(
        editorialFamily,
        QTypeScale.display,
        1.1,
        weight: FontWeight.w500,
      ),
      QTypeRole.headline: role(editorialFamily, t, 1.15),
      // The scene is art set to its band (its height is fixed): its sizes are
      // its own, and its badges, place and date keep the broadcast capitals
      // a scoreboard carries, tracked as capitals are.
      QTypeRole.sceneIdentity: role(
        editorialFamily,
        38,
        1.05,
        weight: FontWeight.w500,
      ),
      QTypeRole.sceneCompactIdentity: role(
        editorialFamily,
        17,
        1.1,
        weight: FontWeight.w500,
      ),
      QTypeRole.sceneBadge: role(
        interfaceFamily,
        9,
        1.2,
        weight: FontWeight.w600,
        tracking: 1.2,
      ),
      QTypeRole.scenePlace: role(
        interfaceFamily,
        12,
        1.2,
        weight: FontWeight.w500,
        tracking: 1,
      ),
      QTypeRole.sceneDate: role(interfaceFamily, 11, 1.3, tracking: .4),
      QTypeRole.sceneConditions: role(
        interfaceFamily,
        10,
        1.3,
        quiet: true,
        tracking: .4,
      ),
      // The kickoff's temperature, the full-bleed scene's one large figure
      // (owner 2026-10-17: the game page's hero "full bleed"), a step under
      // the mock's so the matchup reads first.
      QTypeRole.sceneTemperature: role(
        interfaceFamily,
        72,
        1,
        tracking: -1.5,
      ),
      QTypeRole.finding: role(
        interfaceFamily,
        QTypeScale.lead,
        1.35,
        weight: FontWeight.w500,
      ),
      QTypeRole.bodyLarge: role(interfaceFamily, b, 1.5),
      QTypeRole.read: role(interfaceFamily, b, 1.62),
      QTypeRole.body: role(interfaceFamily, s, 1.5),
      QTypeRole.caption: role(interfaceFamily, m, 1.5, quiet: true),
      QTypeRole.label: role(interfaceFamily, s, 1.43, weight: FontWeight.w500),
      QTypeRole.labelSelected: role(
        interfaceFamily,
        s,
        1.43,
        weight: FontWeight.w700,
      ),
      QTypeRole.labelMedium: role(
        interfaceFamily,
        m,
        1.33,
        weight: FontWeight.w500,
      ),
      QTypeRole.titleLarge: role(editorialFamily, t, 1.2),
      // A label over a value or a group, in sentence case at a size that
      // reads: set apart by weight and tone, never by capitals and tracking
      // (owner 2026-10-17, the polish pass).
      QTypeRole.kicker: role(
        interfaceFamily,
        m,
        1.33,
        weight: FontWeight.w600,
        quiet: true,
      ),
      QTypeRole.metadata: role(interfaceFamily, m, 1.33, quiet: true),
      QTypeRole.dataLarge: role(
        interfaceFamily,
        QTypeScale.hero,
        1,
        weight: FontWeight.w500,
      ),
      QTypeRole.dataMedium: role(interfaceFamily, t, 1.15, weight: FontWeight.w500),
      QTypeRole.score: role(interfaceFamily, b, 1.3, weight: FontWeight.w600),
      QTypeRole.data: role(interfaceFamily, s, 1.3),
      QTypeRole.bodyEmphasis: role(
        interfaceFamily,
        b,
        1.5,
        weight: FontWeight.w500,
      ),
      QTypeRole.navigationSelected: role(
        interfaceFamily,
        b,
        1.5,
        weight: FontWeight.w600,
      ),
      QTypeRole.dataStrong: role(interfaceFamily, s, 1.3, weight: FontWeight.w600),
      QTypeRole.dataCompact: role(interfaceFamily, m, 1.3),
      // A team's three letters are capitals by nature: a little tracking, as
      // capitals take.
      QTypeRole.teamAbbreviation: role(
        interfaceFamily,
        m,
        1.2,
        weight: FontWeight.w600,
        tracking: .4,
      ),
      QTypeRole.compactTitle: role(
        editorialFamily,
        QTypeScale.display,
        1.1,
        weight: FontWeight.w500,
      ),
      QTypeRole.compactHeadline: role(
        editorialFamily,
        t,
        1.16,
        weight: FontWeight.w500,
      ),
      QTypeRole.compactBody: role(interfaceFamily, b, 1.5),
      QTypeRole.compactMeta: role(interfaceFamily, m, 1.3, quiet: true),
      QTypeRole.compactNumber: role(
        interfaceFamily,
        QTypeScale.lead,
        1.2,
        weight: FontWeight.w600,
      ),
      QTypeRole.collapsedTitle: role(
        editorialFamily,
        b,
        1.2,
        weight: FontWeight.w500,
      ),
    });
  }

  TextStyle operator [](QTypeRole role) => styles[role]!;
  TextStyle get displayLarge => this[QTypeRole.displayLarge];
  TextStyle get displayMedium => this[QTypeRole.displayMedium];
  TextStyle get headline => this[QTypeRole.headline];
  TextStyle get finding => this[QTypeRole.finding];
  TextStyle get bodyLarge => this[QTypeRole.bodyLarge];
  TextStyle get read => this[QTypeRole.read];
  TextStyle get body => this[QTypeRole.body];
  TextStyle get caption => this[QTypeRole.caption];
  TextStyle get label => this[QTypeRole.label];
  TextStyle get labelSelected => this[QTypeRole.labelSelected];
  TextStyle get labelMedium => this[QTypeRole.labelMedium];
  TextStyle get titleLarge => this[QTypeRole.titleLarge];
  TextStyle get kicker => this[QTypeRole.kicker];

  /// Compact source, time and status labels.
  TextStyle get metadata => this[QTypeRole.metadata];

  /// Sentence-length labels keep the control face, with room for wrapped lines.
  TextStyle get labelMultiline => label.copyWith(height: body.height);
  TextStyle get dataLarge => this[QTypeRole.dataLarge];
  TextStyle get dataMedium => this[QTypeRole.dataMedium];
  TextStyle get score => this[QTypeRole.score];
  TextStyle get data => this[QTypeRole.data];
  TextStyle get bodyEmphasis => this[QTypeRole.bodyEmphasis];
  TextStyle get navigationSelected => this[QTypeRole.navigationSelected];
  TextStyle get dataStrong => this[QTypeRole.dataStrong];
  TextStyle get dataCompact => this[QTypeRole.dataCompact];
  TextStyle get teamAbbreviation => this[QTypeRole.teamAbbreviation];
  TextStyle get compactTitle => this[QTypeRole.compactTitle];
  TextStyle get compactHeadline => this[QTypeRole.compactHeadline];
  TextStyle get compactBody => this[QTypeRole.compactBody];
  TextStyle get compactMeta => this[QTypeRole.compactMeta];
  TextStyle get compactNumber => this[QTypeRole.compactNumber];
  TextStyle get collapsedTitle => this[QTypeRole.collapsedTitle];

  /// The same semantic roles adapt once at the application boundary. Ordinary
  /// TextTheme consumers and newly added components inherit this resolution.
  QuantlayTypeTokens forWidth(double width) => width >= 768
      ? this
      : copyWith(
          styles: {
            QTypeRole.displayLarge: compactTitle,
            QTypeRole.displayMedium: compactHeadline,
          },
        );

  /// Embedded HTML uses the resolved Flutter roles, including reader scaling.
  /// It never owns an independent size, family or weight scale.
  Map<String, String> cssVariables(TextScaler scaler) => {
    ...population.cssVariables,
    for (final entry in styles.entries) ...{
      '--ql-type-${entry.key.name}-family': [
        entry.value.fontFamily!,
        ...?entry.value.fontFamilyFallback,
      ].map((family) => '"$family"').join(', '),
      '--ql-type-${entry.key.name}-size':
          '${scaler.scale(entry.value.fontSize!)}px',
      '--ql-type-${entry.key.name}-height': '${entry.value.height}',
      '--ql-type-${entry.key.name}-weight': '${entry.value.fontWeight!.value}',
      '--ql-type-${entry.key.name}-tracking': '${entry.value.letterSpacing}px',
    },
  };

  /// Material widgets inherit the same roles, including callers that use the
  /// standard TextTheme API. Interactive labels always remain sans serif.
  TextTheme get material => TextTheme(
    displayLarge: displayLarge,
    displayMedium: displayMedium,
    displaySmall: displayMedium,
    headlineLarge: displayMedium,
    headlineMedium: headline,
    headlineSmall: headline,
    titleLarge: titleLarge,
    titleMedium: finding,
    titleSmall: bodyEmphasis,
    bodyLarge: bodyLarge,
    bodyMedium: body,
    bodySmall: caption,
    labelLarge: label,
    labelMedium: labelMedium,
    labelSmall: kicker,
  );

  /// Only factual population share moves these axes. The string and count
  /// remain exact while the label's width/weight settle. No timer invents work.
  TextStyle populationLabel(
    double? share, {
    QPopulationRole role = QPopulationRole.control,
    bool variable = true,
  }) => population.apply(
    role == QPopulationRole.control ? label : finding,
    share,
    variable: variable,
  );

  /// Distance from the middle of a saved distribution carries emphasis on
  /// result names and actuals only. Counts, thresholds and captions stay fixed.
  TextStyle settlement(double? percentile, {bool number = false}) {
    if (number) return dataStrong;
    var weight = 400.0, width = 100.0;
    if (percentile != null && percentile.isFinite) {
      final distance = (percentile.clamp(0.0, 1.0) - .5).abs();
      const stops = [
        (0.05, 400.0, 96.0),
        (.20, 560.0, 103.0),
        (.35, 680.0, 108.0),
        (.45, 760.0, 112.0),
      ];
      weight = stops.first.$2;
      width = stops.first.$3;
      for (var i = 1; i < stops.length; i++) {
        final lower = stops[i - 1], upper = stops[i];
        final t = ((distance - lower.$1) / (upper.$1 - lower.$1)).clamp(
          0.0,
          1.0,
        );
        weight += (upper.$2 - lower.$2) * t;
        width += (upper.$3 - lower.$3) * t;
      }
    }
    return body.copyWith(
      fontWeight: weight >= 600 ? FontWeight.w700 : FontWeight.w400,
      fontVariations: [
        FontVariation('wght', weight),
        FontVariation('wdth', width),
      ],
    );
  }

  /// Exact countdowns keep their width by their tabular figures. Only their
  /// weight changes when the clock crosses the imminent threshold.
  TextStyle countdown(double progress, {bool imminent = false}) => dataMedium
      .copyWith(fontWeight: imminent ? FontWeight.w600 : FontWeight.w500);

  @override
  QuantlayTypeTokens copyWith({
    Map<QTypeRole, TextStyle>? styles,
    QuantlayPopulationType? population,
    double? measure,
  }) => QuantlayTypeTokens(
    Map.unmodifiable({...this.styles, ...?styles}),
    population: population ?? this.population,
    measure: measure ?? this.measure,
  );

  @override
  QuantlayTypeTokens lerp(covariant QuantlayTypeTokens? other, double t) =>
      other == null
      ? this
      : QuantlayTypeTokens({
          for (final role in QTypeRole.values)
            role: TextStyle.lerp(this[role], other[role], t)!,
        },
          population: t < .5 ? population : other.population,
          measure: lerpDouble(measure, other.measure, t)!,
        );

  static QuantlayTypeTokens of(BuildContext context) =>
      Theme.of(context).extension<QuantlayTypeTokens>() ??
      QuantlayTypeTokens.fromScheme(Theme.of(context).colorScheme);
}
