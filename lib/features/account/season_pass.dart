import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../platform/account_navigation.dart';
import '../../platform/quantlay_config.dart';

/// The Season Pass an account holds (owner 2026-09-30: "account feature in
/// general is only have a subscriptions"): the season it covers and the day
/// it runs through. The account service keeps it; the app only reads it.
@immutable
class SeasonPass {
  const SeasonPass({required this.season, required this.until});
  final int season;
  final DateTime until;

  static SeasonPass? decode(Object? value) {
    if (value is! Map) return null;
    final until = DateTime.tryParse('${value['until']}');
    final season = (value['season'] as num?)?.toInt();
    if (until == null || season == null) return null;
    return SeasonPass(season: season, until: until);
  }
}

/// What the pass is sold as, from the session server (`/api/billing/offer`),
/// so the price and the free questions change without an app release.
@immutable
class PassOffer {
  const PassOffer({
    required this.season,
    required this.until,
    required this.available,
    required this.freeAsks,
    required this.freeWindow,
    this.priceCents,
    this.currency = 'usd',
  });
  final int season, freeAsks;
  final DateTime until;
  final bool available;
  final String freeWindow, currency;
  final int? priceCents;

  /// "$29.99", or null until the pass is priced.
  String? get price => priceCents == null
      ? null
      : '${currency == 'usd' ? r'$' : '${currency.toUpperCase()} '}'
            '${(priceCents! / 100).toStringAsFixed(2)}';

  static PassOffer? decode(Object? value) {
    if (value is! Map || value['season'] == null) return null;
    return PassOffer(
      season: (value['season'] as num).toInt(),
      until: DateTime.tryParse('${value['until']}') ?? DateTime(2027, 2, 15),
      available: value['available'] == true,
      freeAsks: (value['freeAsks'] as num? ?? 0).toInt(),
      freeWindow: '${value['freeWindow'] ?? 'day'}',
      priceCents: (value['price'] as num?)?.toInt(),
      currency: '${value['currency'] ?? 'usd'}',
    );
  }
}

/// The pass through the site's own session server: the offer, and the
/// hand-off to Stripe Checkout. Nothing here is stored.
class PassRepository {
  PassRepository({http.Client? client, Uri? origin})
    : _client = client ?? http.Client(),
      _origin = origin ?? QuantlayConfig.origin;
  final http.Client _client;
  final Uri _origin;
  Future<PassOffer?>? _offer;

  static final shared = PassRepository();

  /// The offer, read once per visit; null when there is no session server.
  Future<PassOffer?> offer() => _offer ??= () async {
    try {
      final response = await _client
          .get(_origin.resolve('/api/billing/offer'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      return PassOffer.decode(jsonDecode(response.body));
    } catch (_) {
      _offer = null;
      return null;
    }
  }();

  /// Leaves for Stripe Checkout; the account must be signed in. Returns a
  /// reader-facing reason when it cannot.
  Future<String?> checkout() async {
    try {
      final response = await _client
          .post(_origin.resolve('/api/billing/checkout'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 401) return 'Sign in first.';
      if (response.statusCode != 200) {
        return 'The Season Pass isn’t on sale yet.';
      }
      final url = (jsonDecode(response.body) as Map)['url'];
      if (url is! String) return 'Checkout is unavailable. Please try again.';
      leaveFor(url);
      return null;
    } catch (_) {
      return 'Checkout is unavailable. Please try again.';
    }
  }
}
