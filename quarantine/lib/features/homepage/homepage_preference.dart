import 'package:flutter/foundation.dart';

import '../../platform/local_preferences.dart' as local;

/// Independent from the hero guide. Seeing the row affects the NEXT visit;
/// only an explicit switch changes the current reading session.
class HomepagePreference extends ChangeNotifier {
  HomepagePreference({bool? seen, this.persist = true}) {
    returning = seen ?? local.readPreference(key) == 'seen';
  }
  static const key = 'quantlay.analysis-row.v1';
  final bool persist;
  late bool returning;
  bool _recorded = false;
  void markVisible() {
    if (_recorded) return;
    _recorded = true;
    if (persist) local.writePreference(key, 'seen');
  }

  void showLatest() {
    returning = true;
    markVisible();
    notifyListeners();
  }

  void exploreBasics() {
    returning = false;
    notifyListeners();
  }
}
