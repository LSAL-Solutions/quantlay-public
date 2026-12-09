import 'package:web/web.dart' as web;

/// Leaves the app for an address on the site's own origin (the session
/// server's sign-in) or the sign-in service's sign-out page.
void leaveFor(String address) {
  web.window.location.assign(address);
}

/// The page's own path, query and fragment: where a sign-in returns to.
String currentPlace() {
  final l = web.window.location;
  return '${l.pathname}${l.search}${l.hash}';
}
