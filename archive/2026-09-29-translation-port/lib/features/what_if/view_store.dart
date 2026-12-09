import 'dart:convert';

import '../../platform/preferences_service.dart';

import 'conditioned_view.dart';

abstract interface class ConditionedViewStore {
  List<SavedConditionedView> read();
  bool write(List<SavedConditionedView> views);
}

class LocalConditionedViewStore implements ConditionedViewStore {
  const LocalConditionedViewStore({
    this.preferences = const LocalPreferencesService(),
  });
  final PreferencesService preferences;
  static const key = 'quantlay.conditionedViews.v2';
  @override
  List<SavedConditionedView> read() {
    final raw = preferences.read(key);
    if (raw == null) return [];
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (j['version'] != 2) {
      throw const FormatException('Unknown saved view format.');
    }
    return (j['views'] as List)
        .map((v) => SavedConditionedView.fromJson(v as Map<String, dynamic>))
        .toList();
  }

  @override
  bool write(List<SavedConditionedView> views) => preferences.write(
    key,
    jsonEncode({'version': 2, 'views': views.map((v) => v.toJson()).toList()}),
  );
}
