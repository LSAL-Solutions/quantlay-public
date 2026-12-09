import 'package:web/web.dart' as web;

String? readPreference(String key, {bool session = false}) {
  try {
    return (session ? web.window.sessionStorage : web.window.localStorage)
        .getItem(key);
  } catch (_) {
    return null;
  }
}

bool writePreference(String key, String value, {bool session = false}) {
  try {
    (session ? web.window.sessionStorage : web.window.localStorage).setItem(
      key,
      value,
    );
    return true;
  } catch (_) {
    return false;
  }
}

bool removePreference(String key, {bool session = false}) {
  try {
    (session ? web.window.sessionStorage : web.window.localStorage).removeItem(
      key,
    );
    return true;
  } catch (_) {
    return false;
  }
}
