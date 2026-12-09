import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme.dart';

/// A floating surface in Liquid Glass ([QuantlayGlassTheme]): the iOS app's,
/// the one place Apple's own controls wear it. The web and Android keep their
/// solid surfaces, as does Increase Contrast, which asks for less see-through
/// chrome (Flutter reads no Reduce Transparency).
class QGlassSurface extends StatelessWidget {
  const QGlassSurface({super.key, required this.radius, required this.child});

  /// The surface's corner: a superellipse, as iOS draws its own.
  final double radius;
  final Widget child;

  /// Whether this platform draws glass at all: the iOS app (main warms the
  /// glass's shaders on it alone).
  static bool get platform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Whether a surface here is glass: the platform's, unless the reader asked
  /// for more contrast.
  static bool on(BuildContext context) =>
      !kIsWeb &&
      Theme.of(context).platform == TargetPlatform.iOS &&
      !MediaQuery.highContrastOf(context);

  @override
  Widget build(BuildContext context) => GlassContainer(
    // Its own layer, so the token's settings hold rather than a group's.
    useOwnLayer: true,
    quality: GlassQuality.premium,
    shape: LiquidRoundedSuperellipse(borderRadius: radius),
    settings: QuantlayGlassTheme.of(context).settings,
    child: child,
  );
}
