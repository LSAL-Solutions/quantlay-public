import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../platform/apple_surfaces.dart';
import 'week_board.dart';
import 'week_page.dart' show WeekOnPage;

/// The week for the iOS Home Screen and Lock Screen widgets (owner 2026-10-16, the iOS features: "Home Screen
/// widgets"): each game's kickoff, its two sides in their team fields, and the favourite's win in 100 as the week's
/// page shows it. Written as the page's board reads each game; the widget moves on at each kickoff by itself.
abstract final class WeekWidgetSnapshot {
  static String? _last;

  /// Forgets the week last sent, for a test.
  @visibleForTesting
  static void forget() => _last = null;

  /// [summaryOf] is the board's read of each game ([WeekBoard.of]).
  static Future<void> publish(
    WeekOnPage week,
    WeekGameSummary? Function(String gameId) summaryOf,
  ) async {
    if (!AppleSurfaces.available) return;
    final json = {
      'season': week.season,
      'week': week.week,
      'games': [
        for (final m in week.members)
          if (m.kickoff case final kickoff?)
            {
              'id': m.gameId,
              'kickoff': kickoff.millisecondsSinceEpoch,
              'away': AppleSurfaces.team(m.awayCode, name: m.away),
              'home': AppleSurfaces.team(m.homeCode, name: m.home),
              if (summaryOf(m.gameId) case final s? when s.favourite != null) ...{
                'leader': s.favourite,
                'win': s.favouriteWin,
              },
            },
      ],
      'palette': AppleSurfaces.palette(),
    };
    // The same week twice asks the widgets for nothing.
    final text = jsonEncode(json);
    if (text == _last) return;
    _last = text;
    await AppleSurfaces.call('week', json);
  }
}
