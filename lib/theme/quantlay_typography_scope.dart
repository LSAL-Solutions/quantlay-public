import 'package:flutter/material.dart';

import 'quantlay_component_themes.dart';
import 'quantlay_type_tokens.dart';

/// Resolve typography once above the router. A new Material component, page,
/// dialog or sheet receives the same roles as a hand-written product widget.
class QuantlayTypographyScope extends StatelessWidget {
  const QuantlayTypographyScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final type = QuantlayTypeTokens.of(context)
        .forWidth(MediaQuery.sizeOf(context).width);
    final theme = QuantlayComponentThemes.apply(
      base.copyWith(
        textTheme: type.material,
        extensions: [
          for (final extension in base.extensions.values)
            if (extension is! QuantlayTypeTokens) extension,
          type,
        ],
      ),
    );
    return Theme(
      data: theme,
      child: DefaultTextStyle(style: type.body, child: child),
    );
  }
}
