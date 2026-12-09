import 'package:auth0_flutter/auth0_flutter.dart' show Credentials;
import 'package:auth0_flutter/auth0_flutter_web.dart';
import 'package:flutter/foundation.dart';

import '../../platform/quantlay_config.dart';
import '../../platform/vendor_script.dart';
import 'account_provider.dart';

/// A provider whose sign-in happens on the service's own page (a redirect
/// and back), not in the app's form: the service's page asks for the email
/// code, the password, a passkey or a social login, whichever the service is
/// set to offer. It also hands the app's own services (the chat gateway) a
/// token that says who is asking.
abstract interface class RedirectAccountProvider implements AccountProvider {
  /// Leaves for the service's sign-in page; the app comes back signed in.
  /// [signUp] opens it on its create-an-account screen.
  Future<void> signInWithRedirect({bool signUp = false});

  /// A current access token for the app's services, or null when no one is
  /// signed in or the service cannot renew one.
  Future<String?> accessToken();
}

/// Auth0 Universal Login (owner 2026-09-30: "add Auth0 authentication"),
/// through Auth0's Flutter SDK on the web (auth0-spa-js underneath:
/// authorization code with PKCE, tokens kept by the SDK, never by the app).
///
/// Sessions survive a reload and Safari's third-party cookie blocking by
/// keeping the SDK's cache in local storage with rotating refresh tokens,
/// which the Auth0 application must allow (Refresh Token Rotation on).
/// Configured by `--dart-define=AUTH0_DOMAIN=… AUTH0_CLIENT_ID=…` and, for
/// the chat gateway's access tokens, `AUTH0_AUDIENCE=…`.
class Auth0AccountProvider implements RedirectAccountProvider {
  Auth0AccountProvider({
    required String domain,
    required String clientId,
    this.audience,
  }) : _auth0 = Auth0Web(
         domain,
         clientId,
         cacheLocation: CacheLocation.localStorage,
       );

  /// The provider the build configures, or null when Auth0 is not set up.
  static Auth0AccountProvider? fromConfig() => QuantlayConfig.auth0Configured
      ? Auth0AccountProvider(
          domain: QuantlayConfig.auth0Domain,
          clientId: QuantlayConfig.auth0ClientId,
          audience: QuantlayConfig.auth0Audience.isEmpty
              ? null
              : QuantlayConfig.auth0Audience,
        )
      : null;

  final Auth0Web _auth0;
  final String? audience;

  /// openid/profile/email name the person; offline_access asks for the
  /// refresh token that keeps the session on a reload.
  static const _scopes = {'openid', 'profile', 'email', 'offline_access'};

  /// The SDK starts once per page: it finishes a sign-in the address carries
  /// back (its code and state) and reads a kept session.
  Future<Credentials?>? _loaded;

  /// Auth0's browser SDK (auth0-spa-js 2.24.1, sha256 cfd90017…), hosted in
  /// `web/vendor/` and fetched only when this provider starts.
  static const sdk = 'vendor/auth0-spa-js-2.24.production.js';
  Future<Credentials?> _load() =>
      _loaded ??= ensureVendorScript(sdk, 'auth0').then(
        (_) => _auth0.onLoad(
          audience: audience,
          scopes: _scopes,
          useRefreshTokens: true,
          useRefreshTokensFallback: true,
          cacheLocation: CacheLocation.localStorage,
        ),
      );

  /// Where Auth0 sends the reader back: the site's root, which the Auth0
  /// application lists among its Allowed Callback URLs.
  static String get _home => Uri.base.origin;

  @override
  bool get available => true;
  @override
  String get method => 'Auth0';
  @override
  bool get createsAccounts => true;

  static AccountPrincipal _principal(UserProfile user) => AccountPrincipal(
    id: user.sub,
    email: user.email ?? '',
    displayName: user.name ?? user.nickname,
  );

  @override
  Future<AccountPrincipal?> restore() async {
    final loaded = await _load();
    if (loaded != null) return _principal(loaded.user);
    if (!await _auth0.hasValidCredentials()) return null;
    return _principal((await _auth0.credentials(audience: audience)).user);
  }

  @override
  Future<void> signInWithRedirect({bool signUp = false}) async {
    await _load();
    await _auth0.loginWithRedirect(
      audience: audience,
      scopes: _scopes,
      redirectUrl: _home,
      parameters: {if (signUp) 'screen_hint': 'signup'},
    );
  }

  @override
  Future<String?> accessToken() async {
    try {
      await _load();
      if (!await _auth0.hasValidCredentials()) return null;
      return (await _auth0.credentials(audience: audience)).accessToken;
    } catch (error) {
      // An expired session the SDK cannot renew reads as signed out; the
      // chat then speaks as this device's reader.
      debugPrint('Auth0 token unavailable: $error');
      return null;
    }
  }

  static const _elsewhere = 'Sign-in continues on the Auth0 page.';
  @override
  Future<ChallengeResult> requestCode(String email) async =>
      const ChallengeUnavailable(_elsewhere);
  @override
  Future<VerifyResult> verify(String challengeId, String code) async =>
      const VerifyFailed(_elsewhere);

  @override
  Future<void> signOut() async {
    await _load();
    await _auth0.logout(returnToUrl: _home);
  }
}
