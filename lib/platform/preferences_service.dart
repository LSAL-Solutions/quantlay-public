import 'package:flutter/widgets.dart';

import 'local_preferences.dart' as local;

/// The reader's stored preferences and drafts: one service over the
/// browser's storage, so no view model or repository touches the store
/// itself, and a test gives it a [MemoryPreferencesService] instead.
abstract interface class PreferencesService {
  String? read(String key, {bool session = false});
  bool write(String key, String value, {bool session = false});
  bool remove(String key, {bool session = false});
}

/// The browser's local and session storage; nothing off the web.
class LocalPreferencesService implements PreferencesService {
  const LocalPreferencesService();
  @override
  String? read(String key, {bool session = false}) =>
      local.readPreference(key, session: session);
  @override
  bool write(String key, String value, {bool session = false}) =>
      local.writePreference(key, value, session: session);
  @override
  bool remove(String key, {bool session = false}) =>
      local.removePreference(key, session: session);
}

/// Preferences held in memory, for tests: [available] false reads as a
/// browser that refuses its storage.
class MemoryPreferencesService implements PreferencesService {
  MemoryPreferencesService({this.available = true});
  bool available;
  final local = <String, String>{};
  final session = <String, String>{};
  Map<String, String> _store(bool session) => session ? this.session : local;
  @override
  String? read(String key, {bool session = false}) =>
      available ? _store(session)[key] : null;
  @override
  bool write(String key, String value, {bool session = false}) {
    if (!available) return false;
    _store(session)[key] = value;
    return true;
  }

  @override
  bool remove(String key, {bool session = false}) {
    if (!available) return false;
    _store(session).remove(key);
    return true;
  }
}

/// The app's one [PreferencesService], for an object a widget makes.
class QuantlayPreferencesScope extends InheritedWidget {
  const QuantlayPreferencesScope({
    super.key,
    required this.preferences,
    required super.child,
  });
  final PreferencesService preferences;
  static PreferencesService of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<QuantlayPreferencesScope>()
          ?.preferences ??
      const LocalPreferencesService();
  @override
  bool updateShouldNotify(QuantlayPreferencesScope old) =>
      old.preferences != preferences;
}
