import 'package:flutter/material.dart';

/// The two axes encode one fact: the fraction of a known population retained.
/// Headers and prose never opt into this treatment.
enum QPopulationRole { control, statement }

@immutable
class QuantlayPopulationType {
  const QuantlayPopulationType({
    this.minimumWeight = 200,
    this.maximumWeight = 800,
    this.minimumWidth = 78,
    this.maximumWidth = 118,
    this.duration = const Duration(milliseconds: 400),
    this.curve = Curves.easeOutCubic,
  });

  final double minimumWeight, maximumWeight, minimumWidth, maximumWidth;
  final Duration duration;
  final Curve curve;

  /// Missing or invalid evidence is unweighted, rather than a zero probability.
  static double? share(int count, int total) =>
      total > 0 && count >= 0 && count <= total ? count / total : null;

  TextStyle apply(TextStyle role, double? share, {bool variable = true}) {
    if (share == null || !share.isFinite) return role;
    final value = share.clamp(0.0, 1.0);
    return role.copyWith(
      // The same style has a supported static fallback when axes are absent.
      fontWeight: value < .5 ? FontWeight.w400 : FontWeight.w700,
      fontVariations: variable
          ? [
              FontVariation(
                'wght',
                minimumWeight + value * (maximumWeight - minimumWeight),
              ),
              FontVariation(
                'wdth',
                minimumWidth + value * (maximumWidth - minimumWidth),
              ),
            ]
          : const [],
    );
  }

  Map<String, String> get cssVariables => {
    '--ql-type-population-weight-min': '$minimumWeight',
    '--ql-type-population-weight-max': '$maximumWeight',
    '--ql-type-population-width-min': '$minimumWidth',
    '--ql-type-population-width-max': '$maximumWidth',
    '--ql-type-population-duration': '${duration.inMilliseconds}ms',
  };
}
