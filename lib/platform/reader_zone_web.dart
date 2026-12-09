import 'dart:js_interop';

@JS('Intl.DateTimeFormat')
extension type _Formatter._(JSObject _) implements JSObject {
  external _Formatter();
  external _Options resolvedOptions();
}

extension type _Options._(JSObject _) implements JSObject {
  external String? get timeZone;
}

/// The reader's zone as their browser names it ("America/Chicago"), or null
/// when it will not say.
String? browserTimeZone() {
  try {
    return _Formatter().resolvedOptions().timeZone;
  } catch (_) {
    return null;
  }
}
