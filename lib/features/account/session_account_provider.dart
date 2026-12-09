import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../platform/account_navigation.dart';
import 'account_provider.dart';
import 'auth0_account_provider.dart';
import 'season_pass.dart';
import '../../platform/quantlay_config.dart';

/// Sign-in through the site's own session server (owner 2026-09-30: "put
/// the gateway behind quantlay.world itself, and let a small server hold the
/// session in an HttpOnly cookie"). The server runs Auth0's sign-in, keeps
/// the tokens, and gives the browser only an HttpOnly cookie; this app never
/// sees a token. The chat goes to the same origin (`/api/chat`), where the
/// cookie rides along and the server adds the account's token for the
/// gateway.
///
///   GET  /api/auth/session   {"principal": {...} | null, "configured": bool}
///   GET  /api/auth/login     the redirect to Auth0 (returnTo = where to land)
///   POST /api/auth/logout    {"logoutUrl": the Auth0 sign-out page | null}
class SessionAccountProvider implements RedirectAccountProvider {
  SessionAccountProvider({http.Client? client, Uri? origin})
    : _client = client ?? http.Client(),
      _origin = origin ?? QuantlayConfig.origin;
  final http.Client _client;
  final Uri _origin;

  /// Whether the server has a sign-in service configured; unknown (true)
  /// until the first session read says otherwise.
  bool _configured = true;

  @override
  bool get available => _configured;
  @override
  String get method => 'Auth0';
  @override
  bool get createsAccounts => true;

  Future<AccountPrincipal?> _read({bool fresh = false}) async {
    final response = await _client
        .get(_origin.resolve('/api/auth/session${fresh ? '?fresh=1' : ''}'))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError('Session service unavailable');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    _configured = body['configured'] != false;
    final who = body['principal'];
    if (who is! Map) return null;
    return AccountPrincipal(
      id: '${who['id']}',
      email: '${who['email'] ?? ''}',
      displayName: who['displayName'] as String?,
      seasonPass: SeasonPass.decode(body['pass']),
    );
  }

  /// The session, and what the address asks of it on the way back:
  /// `?pass=buy` (signed in to buy) goes on to Stripe Checkout, and
  /// `?pass=welcome` (back from Stripe) waits a few seconds for Stripe's word
  /// that the pass is paid.
  @override
  Future<AccountPrincipal?> restore() async {
    final ask = _origin.queryParameters['pass'];
    var who = await _read(fresh: ask == 'welcome');
    if (who != null && who.seasonPass == null) {
      if (ask == 'buy') {
        await PassRepository.shared.checkout();
      } else if (ask == 'welcome') {
        for (var i = 0; i < 6 && who?.seasonPass == null; i++) {
          await Future<void>.delayed(const Duration(seconds: 2));
          who = await _read(fresh: true);
        }
      }
    }
    return who;
  }

  /// Signs in and comes back to buy the pass.
  Future<void> signInToBuy() async => leaveFor(
    _origin
        .resolve('/api/auth/login')
        .replace(queryParameters: {'returnTo': '/?pass=buy'})
        .toString(),
  );

  @override
  Future<void> signInWithRedirect({bool signUp = false}) async {
    final query = {'returnTo': currentPlace(), if (signUp) 'screen': 'signup'};
    leaveFor(
      _origin
          .resolve('/api/auth/login')
          .replace(queryParameters: query)
          .toString(),
    );
  }

  /// The page never holds a token: the session server adds it to the
  /// chat's requests itself.
  @override
  Future<String?> accessToken() async => null;

  static const _elsewhere = 'Sign-in continues on the Auth0 page.';
  @override
  Future<ChallengeResult> requestCode(String email) async =>
      const ChallengeUnavailable(_elsewhere);
  @override
  Future<VerifyResult> verify(String challengeId, String code) async =>
      const VerifyFailed(_elsewhere);

  @override
  Future<void> signOut() async {
    final response = await _client
        .post(_origin.resolve('/api/auth/logout'))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return;
    final logout =
        (jsonDecode(response.body) as Map<String, dynamic>)['logoutUrl'];
    // Auth0's own sign-out, then back to the site.
    if (logout is String && logout.isNotEmpty) leaveFor(logout);
  }
}
