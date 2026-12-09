import 'dart:convert';

import '../explorer/explorer_bundle.dart';
import 'review_data.dart';

enum ReviewScope { everything, following, saved, surprises }

/// Scope and team are independent: scopes intersect a union of selected teams.
class ReviewPreferences {
  ReviewPreferences({required this.read, required this.write}) {
    try {
      final raw = read(storageKey);
      if (raw != null) {
        final j = jsonDecode(raw) as Map;
        following.addAll(List<String>.from(j['following'] as List));
        saved.addAll(List<String>.from(j['saved'] as List));
      }
    } catch (_) {
      /* Device preferences are optional. */
    }
  }
  static const storageKey = 'quantlay.review.preferences.v1';
  final String? Function(String) read;
  final bool Function(String, String) write;
  final following = <String>{}, saved = <String>{}, teams = <String>{};
  ReviewScope scope = ReviewScope.everything;
  bool matches(ExplorerMember m, SettlementRead? r, {ReviewScope? scope}) =>
      (teams.isEmpty ||
          teams.contains(m.homeCode) ||
          teams.contains(m.awayCode)) &&
      switch (scope ?? this.scope) {
        ReviewScope.everything => true,
        ReviewScope.following =>
          following.contains(m.homeCode) || following.contains(m.awayCode),
        ReviewScope.saved => saved.contains(m.gameId),
        ReviewScope.surprises => r?.surprising == true,
      };
  void toggle(Set<String> set, String id) {
    if (!set.remove(id)) set.add(id);
    try {
      write(
        storageKey,
        jsonEncode({'following': following.toList(), 'saved': saved.toList()}),
      );
    } catch (_) {
      /* Still usable for this session. */
    }
  }
}
