import 'package:flutter/foundation.dart';

import 'account_provider.dart';

/// Who is signed in, for the app's services that live outside the widget
/// tree (the chat repository): the account controller writes it, a service
/// reads it per request. A token comes from the provider each time it is
/// asked for, so a renewed session never leaves a stale one behind.
abstract final class AccountSession {
  /// The signed-in person, or null.
  static final principal = ValueNotifier<AccountPrincipal?>(null);

  /// A current access token for the app's own services, when the provider
  /// issues one (Auth0); null otherwise.
  static Future<String?> Function()? accessToken;
}
