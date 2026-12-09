import 'package:flutter/material.dart';

import '../platform/device.dart' show QPageWidth;
import 'quantlay_register_theme.dart';
import 'quantlay_type_tokens.dart';

/// The Desk's report set as a column is (owner 2026-10-22: the report should "look like a true report page like
/// from a news or sports column or editorial … so it's not boring and has expressive typography"; "mobile needs the
/// same treatment as well"): Newsreader at reading sizes for everything read, its headline at display size;
/// Archivo, condensed and heavy, for the column's sports voice (the masthead, section heads, figures, numbers). The
/// report keeps its own steps above the page's five, set to a long read, a step smaller on a phone.
@immutable
class QuantlayReportType {
  const QuantlayReportType._({
    required this.masthead,
    required this.headline,
    required this.dek,
    required this.byline,
    required this.body,
    required this.dropCap,
    required this.section,
    required this.sectionNumber,
    required this.pullLabel,
    required this.pullQuote,
    required this.sidebarNumber,
    required this.sidebarTitle,
    required this.sidebarBody,
    required this.figureLabel,
    required this.figureTitle,
    required this.figureValue,
    required this.mark,
    required this.note,
    required this.endnoteNumber,
    required this.endnote,
    required this.railFigure,
    required this.edition,
    required this.editionChosen,
    required this.accent,
    required this.rule,
    required this.measure,
  });

  factory QuantlayReportType.of(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    final register = QuantlayRegisterTheme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= QPageWidth.stackedFrom;
    final ink = scheme.onSurface, quiet = scheme.onSurfaceVariant, accent = register.accent;
    double at(double phone, double desk) => wide ? desk : phone;

    TextStyle serif(double size, double height, {double weight = 400, Color? color, double tracking = 0}) => TextStyle(
      fontFamily: QuantlayFontFamilies.editorial,
      fontFamilyFallback: const ['Georgia', 'serif'],
      fontSize: size,
      height: height,
      fontWeight: _weight(weight),
      letterSpacing: tracking,
      color: color ?? ink,
      fontVariations: [FontVariation('wght', weight), FontVariation('opsz', size.clamp(6, 72))],
      fontFeatures: const [FontFeature.proportionalFigures(), FontFeature.liningFigures()],
    );

    TextStyle condensed(double size, double height,
        {double weight = 800, double width = 72, Color? color, double tracking = 0}) => TextStyle(
      fontFamily: QuantlayFontFamilies.interface,
      fontFamilyFallback: const ['Helvetica Neue', 'Arial', 'sans-serif'],
      fontSize: size,
      height: height,
      fontWeight: _weight(weight),
      letterSpacing: tracking,
      color: color ?? ink,
      fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
      fontFeatures: const [FontFeature.tabularFigures(), FontFeature.liningFigures()],
    );

    final body = serif(at(18, 20), 1.6);
    return QuantlayReportType._(
      masthead: condensed(at(12, 13), 1.2, color: accent, tracking: 1.8),
      headline: serif(at(34, 54), 1.04, weight: 520, tracking: at(-.5, -1.2)),
      dek: serif(at(19, 23), 1.42, color: quiet),
      byline: condensed(at(11, 12), 1.3, weight: 700, width: 86, color: quiet, tracking: 1.3),
      body: body,
      dropCap: serif(at(72, 84), 1, weight: 600, color: accent),
      section: condensed(at(15, 16), 1.15, tracking: 1.6),
      sectionNumber: condensed(at(15, 16), 1.15, color: accent, tracking: 1.6),
      pullLabel: condensed(at(11, 12), 1.2, color: accent, tracking: 1.8),
      pullQuote: serif(at(25, 32), 1.24, weight: 500, tracking: -.3),
      sidebarNumber: condensed(at(40, 52), .95, weight: 850, width: 62, color: accent),
      sidebarTitle: serif(at(20, 22), 1.25, weight: 600),
      sidebarBody: serif(at(16, 17), 1.55),
      figureLabel: condensed(11, 1.2, color: accent, tracking: 1.6),
      figureTitle: serif(at(21, 26), 1.2, weight: 520),
      figureValue: condensed(at(24, 28), 1, weight: 800, width: 74),
      mark: condensed(11, 1, weight: 700, width: 90, color: accent),
      note: serif(at(16, 17), 1.55, color: quiet),
      endnoteNumber: condensed(14, 1.3, weight: 800, width: 74, color: accent),
      endnote: serif(15, 1.4),
      railFigure: condensed(at(30, 36), 1, weight: 800, width: 70),
      edition: condensed(12, 1.2, weight: 700, width: 86, color: quiet, tracking: 1.1),
      editionChosen: condensed(12, 1.2, weight: 800, width: 86, tracking: 1.1),
      accent: accent,
      rule: register.rule,
      // About seventy characters to a line of the body, a column's measure.
      measure: wide ? 700 : double.infinity,
    );
  }

  final TextStyle masthead, headline, dek, byline, body, dropCap;
  final TextStyle section, sectionNumber, pullLabel, pullQuote;
  final TextStyle sidebarNumber, sidebarTitle, sidebarBody;
  final TextStyle figureLabel, figureTitle, figureValue;
  final TextStyle mark, note, endnoteNumber, endnote, railFigure, edition, editionChosen;
  final Color accent, rule;

  /// The reading column's widest.
  final double measure;

  static FontWeight _weight(double value) =>
      FontWeight.values[((value / 100).round() - 1).clamp(0, FontWeight.values.length - 1)];
}
