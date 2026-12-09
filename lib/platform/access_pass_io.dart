import 'dart:io';

import 'quantlay_config.dart';

/// A build's pass through Cloudflare Access (owner 2026-10-16: "connect it to the lab backend in the kubernetes
/// cluster"). lab.quantlay.world sits behind Access, whose sign-in a phone's data calls cannot make; a service token
/// can. Given one ([QuantlayConfig.accessId], [QuantlayConfig.accessSecret]), every request the app makes to its own
/// site carries the token's two headers: the data API, Realtime, the Desk and the images alike, through the one place
/// dart:io makes its clients. No other host sees them. A build without a token is unchanged.
void installAccessPass() {
  const id = QuantlayConfig.accessId, secret = QuantlayConfig.accessSecret;
  if (id.isEmpty || secret.isEmpty) return;
  HttpOverrides.global = AccessPassOverrides(
    host: QuantlayConfig.origin.host,
    headers: const {'CF-Access-Client-Id': id, 'CF-Access-Client-Secret': secret},
  );
}

/// Every client dart:io makes adds [headers] to its requests to [host].
class AccessPassOverrides extends HttpOverrides {
  AccessPassOverrides({required this.host, required this.headers});
  final String host;
  final Map<String, String> headers;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _PassClient(super.createHttpClient(context), host, headers);
}

class _PassClient implements HttpClient {
  _PassClient(this._inner, this._host, this._headers);
  final HttpClient _inner;
  final String _host;
  final Map<String, String> _headers;

  Future<HttpClientRequest> _pass(Future<HttpClientRequest> opening) async {
    final request = await opening;
    if (request.uri.host == _host) _headers.forEach(request.headers.set);
    return request;
  }

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) =>
      _pass(_inner.open(method, host, port, path));
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => _pass(_inner.openUrl(method, url));
  @override
  Future<HttpClientRequest> get(String host, int port, String path) => _pass(_inner.get(host, port, path));
  @override
  Future<HttpClientRequest> getUrl(Uri url) => _pass(_inner.getUrl(url));
  @override
  Future<HttpClientRequest> post(String host, int port, String path) => _pass(_inner.post(host, port, path));
  @override
  Future<HttpClientRequest> postUrl(Uri url) => _pass(_inner.postUrl(url));
  @override
  Future<HttpClientRequest> put(String host, int port, String path) => _pass(_inner.put(host, port, path));
  @override
  Future<HttpClientRequest> putUrl(Uri url) => _pass(_inner.putUrl(url));
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) => _pass(_inner.delete(host, port, path));
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => _pass(_inner.deleteUrl(url));
  @override
  Future<HttpClientRequest> head(String host, int port, String path) => _pass(_inner.head(host, port, path));
  @override
  Future<HttpClientRequest> headUrl(Uri url) => _pass(_inner.headUrl(url));
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) => _pass(_inner.patch(host, port, path));
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => _pass(_inner.patchUrl(url));

  @override
  Duration get idleTimeout => _inner.idleTimeout;
  @override
  set idleTimeout(Duration value) => _inner.idleTimeout = value;
  @override
  Duration? get connectionTimeout => _inner.connectionTimeout;
  @override
  set connectionTimeout(Duration? value) => _inner.connectionTimeout = value;
  @override
  int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;
  @override
  set maxConnectionsPerHost(int? value) => _inner.maxConnectionsPerHost = value;
  @override
  bool get autoUncompress => _inner.autoUncompress;
  @override
  set autoUncompress(bool value) => _inner.autoUncompress = value;
  @override
  String? get userAgent => _inner.userAgent;
  @override
  set userAgent(String? value) => _inner.userAgent = value;
  @override
  set authenticate(Future<bool> Function(Uri url, String scheme, String? realm)? f) => _inner.authenticate = f;
  @override
  set authenticateProxy(Future<bool> Function(String host, int port, String scheme, String? realm)? f) =>
      _inner.authenticateProxy = f;
  @override
  set badCertificateCallback(bool Function(X509Certificate cert, String host, int port)? callback) =>
      _inner.badCertificateCallback = callback;
  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f,
  ) => _inner.connectionFactory = f;
  @override
  set findProxy(String Function(Uri url)? f) => _inner.findProxy = f;
  @override
  set keyLog(Function(String line)? callback) => _inner.keyLog = callback;
  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) =>
      _inner.addCredentials(url, realm, credentials);
  @override
  void addProxyCredentials(String host, int port, String realm, HttpClientCredentials credentials) =>
      _inner.addProxyCredentials(host, port, realm, credentials);
  @override
  void close({bool force = false}) => _inner.close(force: force);
}
