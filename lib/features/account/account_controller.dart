import 'package:flutter/foundation.dart';

import '../../platform/preferences_service.dart';

import 'account_provider.dart';
import 'account_session.dart';

enum AccountStatus { checking, signedOut, signedIn }

/// The account as the app sees it: who is signed in according to the
/// provider, and the interests a member chose to share. Interests are
/// interests — never permissions, roles or credentials; what an account may
/// do is decided elsewhere.
class AccountController extends ChangeNotifier {
  AccountController({
    required this.provider,
    String? storedInterests,
    PreferencesService? preferences,
  }) : _preferences = preferences ?? const LocalPreferencesService(),
       _interests = _parse(
         storedInterests ??
             (preferences ?? const LocalPreferencesService()).read(
               interestsKey,
             ),
       );

  /// Where the interests a member shares are kept on this device.
  final PreferencesService _preferences;
  final AccountProvider provider;
  static const interestsKey = 'quantlay.account.interests.v1';
  static const interestOptions = [
    'Sport knowledge',
    'Research',
    'Code',
    'Data',
    'Design',
    'Testing & review',
  ];

  AccountStatus status = AccountStatus.checking;
  AccountPrincipal? principal;
  Set<String> _interests;
  Set<String> get interests => Set.unmodifiable(_interests);
  bool _disposed = false;

  static Set<String> _parse(String? stored) => {
    for (final item in (stored ?? '').split('|'))
      if (interestOptions.contains(item)) item,
  };

  /// Asks the provider for an existing session once, so the header never
  /// flashes a signed-in state before the session is known.
  Future<void> start() async {
    AccountPrincipal? restored;
    try {
      restored = await provider.restore();
    } catch (_) {
      restored = null;
    }
    if (_disposed) return;
    principal = restored;
    AccountSession.principal.value = restored;
    status = restored == null
        ? AccountStatus.signedOut
        : AccountStatus.signedIn;
    notifyListeners();
  }

  /// The provider has verified this person.
  void established(AccountPrincipal who) {
    principal = who;
    AccountSession.principal.value = who;
    status = AccountStatus.signedIn;
    notifyListeners();
  }

  Future<void> signOut() async {
    await provider.signOut();
    AccountSession.principal.value = null;
    if (!_disposed) {
      principal = null;
      status = AccountStatus.signedOut;
      notifyListeners();
    }
  }

  void setInterests(Set<String> value) {
    _interests = {
      for (final item in interestOptions)
        if (value.contains(item)) item,
    };
    _preferences.write(interestsKey, _interests.join('|'));
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
