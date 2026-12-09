import 'package:flutter/material.dart';

import '../theme.dart';

class Calibration extends StatelessWidget {
  const Calibration({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Calibration illustration, not a measured track record',
    child: SizedBox(
      height: 100,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 6,
        children: [
          for (final (index, value) in [34, 50, 58, 70, 80, 92, 56].indexed)
            Expanded(
              child: ColoredBox(
                color: index == 6
                    ? context.qlScheme.onSurface
                    : context.qlColors.realized,
                child: SizedBox(height: value.toDouble()),
              ),
            ),
        ],
      ),
    ),
  );
}
