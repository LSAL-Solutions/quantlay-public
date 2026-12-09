import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'phone_sized_client.dart';
import 'quantlay_config.dart';

/// quantlay.world's backend (`backend/` in this repository): its data API (PostgREST over the `api` views) and its
/// Realtime, both on the site's own origin under [QuantlayConfig.backend] (quantlay-infra: the web cells' `/backend`
/// routes). Every published read goes through this one client: the week, forecasts, lines, games and their states,
/// outcomes, weather, news and the reports. Auth0 owns the site's login; this reader never persists or discovers a
/// session and reads as anon, with the published key. Its answers are held to the phone's main-thread limit
/// ([PhoneSizedClient]).
abstract final class QuantlayDatastore {
  static const postgrestOptions = PostgrestClientOptions(schema: 'api');
  static const authOptions = FlutterAuthClientOptions(
    autoRefreshToken: false,
    persistSession: false,
    detectSessionInUri: false,
  );

  static Future<SupabaseClient>? _client;

  static Future<SupabaseClient> client() => _client ??= () async {
    const key = QuantlayConfig.dataKey;
    await Supabase.initialize(
      url: QuantlayConfig.backend.toString(),
      publishableKey: key,
      accessToken: () async => key,
      httpClient: PhoneSizedClient(http.Client()),
      postgrestOptions: postgrestOptions,
      authOptions: authOptions,
    );
    return Supabase.instance.client;
  }();
}
