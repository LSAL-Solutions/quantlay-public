/// Where the Home Screen tip helps (owner 2026-09-30): iPhone and iPad
/// Safari only, never the Home Screen app itself and never another browser
/// or an in-app view, whose menus differ. Safari's bars cannot shrink or
/// clear over a Flutter page; the Home Screen app has none.
library;

export 'home_screen_tip_stub.dart'
    if (dart.library.js_interop) 'home_screen_tip_web.dart';

/// [eligible]: iOS Safari, not already the Home Screen app. [menuFirst]:
/// Safari 26's bar, where Share sits behind the ••• button.
typedef HomeScreenTipContext = ({bool eligible, bool menuFirst});
