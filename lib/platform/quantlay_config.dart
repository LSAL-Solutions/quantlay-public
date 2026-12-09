import 'package:flutter/foundation.dart';

import 'phone_build.dart';

/// The build's configuration: every `--dart-define` the app reads, in one
/// place, with the default each build relies on. The names stay as the
/// scripts set them (`scripts/dev.mjs`, `scripts/release_lan.sh`,
/// `scripts/profile_build.sh`, a release's `build.sh`), so a value is read
/// here and nowhere else.
abstract final class QuantlayConfig {
  /// Calculations in the worker: every web build, and release builds
  /// elsewhere.
  static const backgroundCalculations = bool.fromEnvironment(
    'QUANTLAY_BACKGROUND',
    defaultValue: kIsWeb || !kDebugMode,
  );

  /// The tactile raster cache (an audit-only switch; on in every build).
  static const cacheMaterials = bool.fromEnvironment(
    'QUANTLAY_CACHE_MATERIALS',
    defaultValue: true,
  );

  /// Performance tracing states.
  static const perf = bool.fromEnvironment('QUANTLAY_PERF');

  /// The frame readout, armed by `?perf=1` in the address.
  static const frameReadout = bool.fromEnvironment('QUANTLAY_FRAME_READOUT');

  /// The site the app reads from (owner 2026-10-15, the phone app: "quantlay needs a phone app"). A web build is
  /// the page's own origin, as it always was; a native build (the iOS app) has no page, so it names its site:
  /// `--dart-define=QUANTLAY_SITE=…` (config/ios-dev.json: the development server; config/ios-prod.json:
  /// quantlay.world), and without one (an Xcode build) reads production's. Tests and desktops read the page's own,
  /// so a test never reaches a network.
  static const site = String.fromEnvironment('QUANTLAY_SITE');
  static const productionSite = 'https://quantlay.world';
  static Uri get origin => site.isNotEmpty
      ? Uri.parse(site)
      : phoneBuild
      ? Uri.parse(productionSite)
      : Uri.base;

  /// What the phone app's release holds back while new features are tested (owner 2026-10-16: "lets hide this for
  /// now just for this release"; "hide these as well"): the header's account (signing in, the Season Pass, the
  /// account page) and the chat's saved picks and conversation tools. The web keeps them.
  static bool get heldBack => debugHeldBack ?? phoneBuild;

  /// [heldBack] as a test sets it: tests never run as the phone app.
  @visibleForTesting
  static bool? debugHeldBack;

  /// Whether the app reads a running site's data (a web page served over http(s), or a native app with its site),
  /// rather than the fixtures a test or a preview injects.
  static bool get hosted => origin.scheme == 'https' || origin.scheme == 'http';

  /// The backend's place on the site's origin: its data API at `<backend>/rest/v1/` and Realtime at
  /// `<backend>/realtime/v1/` (quantlay-infra: the web cells' `/backend` routes). A path is the page's own origin; a
  /// local backend may be named in full.
  static const backendPath = String.fromEnvironment('QUANTLAY_BACKEND_PATH', defaultValue: '/backend');
  static Uri get backend {
    final resolved = origin.resolve(backendPath);
    return resolved.replace(path: resolved.path.replaceAll(RegExp(r'/+$'), ''));
  }

  /// The backend's published key: the anon key its data API and Realtime check (quantlay-infra
  /// apps/quantlay-backend, the same published key lab and production take). Public by design, as a Supabase anon
  /// key is: it only reads the `api` views; its signing key was never kept. The default is that key, until
  /// 2036-10-07.
  static const dataKey = String.fromEnvironment(
    'QUANTLAY_DATA_KEY',
    defaultValue: 'eyJhbGciOiJFUzI1NiIsImtpZCI6InF1YW50bGF5LWFub24tMjAyNi0xMCIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiIsImlzcyI6InF1YW50bGF5IiwiaWF0IjoxNzkxNjcxODIwLCJleHAiOjIxMDcwMzE4MjB9.aJutotF9DNXSJTNJlfJfsMU4UGZENHoOcVSJczP4xPKSWG67Oldchr7LG-C7pXjUkkOYAksD7fB9FlObLY_X8Q',
  );

  /// The development server's reload port; 0 means none.
  static const devReloadPort = int.fromEnvironment('QUANTLAY_DEV_RELOAD_PORT');

  /// The chat gateway's origin (`quantlay_agent/deploy/serve_gateway.py`),
  /// for example `http://localhost:8700`; none configured means the chat
  /// keeps its saved answers and asks no model.
  static const chatUrl = String.fromEnvironment('QUANTLAY_CHAT_URL');
  static Uri? get chat {
    if (chatUrl.isEmpty) return null;
    final parsed = Uri.tryParse(chatUrl);
    // `/api/chat` means the site's own origin (the session server's proxy).
    return parsed == null || parsed.hasScheme ? parsed : origin.resolveUri(parsed);
  }

  /// A Cloudflare Access service token's id and secret, for a build that reads a site behind Access (the lab,
  /// config/ios-lab.json; owner 2026-10-16: "connect it to the lab backend in the kubernetes cluster"): every request
  /// to [origin]'s host carries them (access_pass.dart). None in a production or web build.
  static const accessId = String.fromEnvironment('QUANTLAY_ACCESS_ID');
  static const accessSecret = String.fromEnvironment('QUANTLAY_ACCESS_SECRET');

  /// Auth0 (Universal Login): the tenant's domain and the Single Page
  /// Application's client id; without both, sign-in stays as it was. The
  /// audience is the Auth0 API the chat gateway checks tokens for.
  static const auth0Domain = String.fromEnvironment('AUTH0_DOMAIN');
  static const auth0ClientId = String.fromEnvironment('AUTH0_CLIENT_ID');
  static const auth0Audience = String.fromEnvironment('AUTH0_AUDIENCE');
  static bool get auth0Configured =>
      auth0Domain.isNotEmpty && auth0ClientId.isNotEmpty;

  /// Sign-in through the site's own session server (`/api/auth/*`, an
  /// HttpOnly cookie; tokens never in the page). Preferred over the in-page
  /// Auth0 SDK when both are set.
  static const sessionAuth = bool.fromEnvironment('QUANTLAY_SESSION_AUTH');
}
