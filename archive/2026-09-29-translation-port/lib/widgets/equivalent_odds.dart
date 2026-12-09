import 'package:flutter/material.dart';

import '../features/account/reader_preferences.dart';
import '../features/explorer/odds.dart';
import '../theme.dart';

/// An optional translation of an existing probability, never a bookmaker quote.
/// Only use for a binary event whose settlement is known (no pushes or voids).
class EquivalentOdds extends StatelessWidget {
  const EquivalentOdds({super.key, required this.chance});
  final double chance;
  @override
  Widget build(BuildContext context) {
    if (ReaderPreferencesScope.maybeOf(context)?.equivalentOdds != true) {
      return const SizedBox.shrink();
    }
    final odds = equivalentAmericanOdds(chance);
    return Text(
      odds == null
          ? 'No finite odds equivalent'
          : '${americanLabel(odds)} equivalent odds · not a price',
      style: context.qlType.caption,
    );
  }
}
