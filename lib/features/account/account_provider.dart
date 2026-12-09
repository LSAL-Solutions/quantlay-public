import 'package:flutter/foundation.dart';

import 'season_pass.dart';

/// Who the service says the person is. New or returning comes from the
/// service too; the client never decides it.
@immutable
class AccountPrincipal {
  const AccountPrincipal({
    required this.id,
    required this.email,
    this.displayName,
    this.isNew = false,
    this.seasonPass,
  });
  final String id, email;
  final String? displayName;
  final bool isNew;

  /// The Season Pass the account holds, or null: the account exists for it.
  final SeasonPass? seasonPass;

  /// One or two letters for the compact avatar: a name's initials, or the
  /// first letter of an address — never a letter from its domain.
  String get initials {
    final name = displayName?.trim() ?? '';
    if (name.isNotEmpty) {
      final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
      return parts.take(2).map((p) => p[0].toUpperCase()).join();
    }
    final local = email.trim().split('@').first;
    return local.isEmpty ? '?' : local[0].toUpperCase();
  }
}

/// The service's answer to a request for a code.
sealed class ChallengeResult {
  const ChallengeResult();
}

class ChallengeAccepted extends ChallengeResult {
  const ChallengeAccepted({
    required this.challengeId,
    required this.address,
    this.resendAfter,
  });
  final String challengeId, address;

  /// When the service will accept another send for this challenge.
  final Duration? resendAfter;
}

/// No service can take the request: nothing was sent and nothing is pending.
class ChallengeUnavailable extends ChallengeResult {
  const ChallengeUnavailable(this.message);
  final String message;
}

class ChallengeRejected extends ChallengeResult {
  const ChallengeRejected(this.message);
  final String message;
}

class ChallengeThrottled extends ChallengeResult {
  const ChallengeThrottled(this.retryAfter);
  final Duration retryAfter;
}

/// The service's answer to a code.
sealed class VerifyResult {
  const VerifyResult();
}

class VerifySucceeded extends VerifyResult {
  const VerifySucceeded(this.principal);
  final AccountPrincipal principal;
}

class VerifyWrongCode extends VerifyResult {
  const VerifyWrongCode();
}

class VerifyExpired extends VerifyResult {
  const VerifyExpired();
}

class VerifyThrottled extends VerifyResult {
  const VerifyThrottled(this.retryAfter);
  final Duration retryAfter;
}

class VerifyFailed extends VerifyResult {
  const VerifyFailed(this.message);
  final String message;
}

/// The boundary the account flow talks to. A real provider binds the
/// configured authentication service behind it; until one is configured the
/// app carries [UnconnectedAccountProvider], which says so.
abstract interface class AccountProvider {
  /// Whether a sign-in can be requested at all.
  bool get available;

  /// The method, as the account view names it.
  String get method;

  /// Whether verifying a new address creates an account, which the form
  /// must say before continuing.
  bool get createsAccounts;

  /// An existing session, if the service has one.
  Future<AccountPrincipal?> restore();
  Future<ChallengeResult> requestCode(String email);
  Future<VerifyResult> verify(String challengeId, String code);
  Future<void> signOut();
}

/// No authentication service is configured. Nothing is sent, no session
/// exists, and the flow says so instead of pretending.
class UnconnectedAccountProvider implements AccountProvider {
  const UnconnectedAccountProvider();
  static const notice = 'Sign-in isn’t connected yet.';
  @override
  bool get available => false;
  @override
  String get method => 'Not connected';
  @override
  bool get createsAccounts => false;
  @override
  Future<AccountPrincipal?> restore() async => null;
  @override
  Future<ChallengeResult> requestCode(String email) async =>
      const ChallengeUnavailable(notice);
  @override
  Future<VerifyResult> verify(String challengeId, String code) async =>
      const VerifyFailed(notice);
  @override
  Future<void> signOut() async {}
}

/// A provider for the development preview and for tests: in memory, no
/// network, one sample code. It is never the app's provider; the preview
/// says so on its own page.
class PreviewAccountProvider implements AccountProvider {
  PreviewAccountProvider({this.sampleCode = '482913', this.latency});
  final String sampleCode;
  final Duration? latency;
  final _known = <String>{};
  final _challenges = <String, String>{};
  AccountPrincipal? _session;
  var _next = 0;

  Future<void> _wait() async {
    if (latency != null) await Future<void>.delayed(latency!);
  }

  @override
  bool get available => true;
  @override
  String get method => 'Email code (preview)';
  @override
  bool get createsAccounts => true;
  @override
  Future<AccountPrincipal?> restore() async {
    await _wait();
    return _session;
  }

  @override
  Future<ChallengeResult> requestCode(String email) async {
    await _wait();
    final id = 'preview-${++_next}';
    _challenges[id] = email.trim().toLowerCase();
    return ChallengeAccepted(
      challengeId: id,
      address: email.trim(),
      resendAfter: const Duration(seconds: 30),
    );
  }

  @override
  Future<VerifyResult> verify(String challengeId, String code) async {
    await _wait();
    final address = _challenges[challengeId];
    if (address == null) return const VerifyExpired();
    if (code.trim() != sampleCode) return const VerifyWrongCode();
    final isNew = _known.add(address);
    _session = AccountPrincipal(
      id: 'preview:$address',
      email: address,
      isNew: isNew,
    );
    return VerifySucceeded(_session!);
  }

  @override
  Future<void> signOut() async {
    await _wait();
    _session = null;
  }
}
