import 'dart:convert';

import '../../platform/preferences_service.dart';

import 'package:flutter/material.dart';

/// Device preferences are separate from identity and saved research. Changing
/// their presentation never changes a forecast, its population, or a query.
class ReaderPreferences extends ChangeNotifier {
  ReaderPreferences({
    String? stored,
    bool Function(String, String)? write,
    PreferencesService? preferences,
  }) : _write =
           write ?? (preferences ?? const LocalPreferencesService()).write {
    try {
      final data = jsonDecode(
        stored ??
            (preferences ?? const LocalPreferencesService()).read(storageKey) ??
            '{}',
      );
      equivalentOdds = data['equivalentOdds'] == true;
      reducedMotion = data['reducedMotion'] == true;
    } catch (_) {
      // An old or damaged preference does not prevent reading the site.
    }
  }
  static const storageKey = 'quantlay.reader-preferences.v1';
  final bool Function(String, String) _write;
  bool equivalentOdds = false, reducedMotion = false;
  String? persistenceError;

  void setEquivalentOdds(bool value) {
    equivalentOdds = value;
    _save();
  }

  void setReducedMotion(bool value) {
    reducedMotion = value;
    _save();
  }

  void _save() {
    final saved = _write(
      storageKey,
      jsonEncode({
        'equivalentOdds': equivalentOdds,
        'reducedMotion': reducedMotion,
      }),
    );
    persistenceError = saved ? null : 'These preferences apply now, but this browser could not save them for next time.';
    notifyListeners();
  }
}

class ReaderPreferencesScope extends InheritedNotifier<ReaderPreferences> {
  const ReaderPreferencesScope({
    super.key,
    required ReaderPreferences controller,
    required super.child,
  }) : super(notifier: controller);
  static ReaderPreferences? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ReaderPreferencesScope>()
      ?.notifier;
}

/// Preserve the operating system's accessibility request even when the site's
/// switch is off. All existing motions already consume MediaQuery.
class ReaderMotion extends StatelessWidget {
  const ReaderMotion({
    super.key,
    required this.preferences,
    required this.child,
  });
  final ReaderPreferences preferences;
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preferences,
    builder: (context, _) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(
          disableAnimations:
              media.disableAnimations || preferences.reducedMotion,
        ),
        child: child,
      );
    },
  );
}
