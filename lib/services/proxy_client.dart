import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Any failure talking to the proxy: no signed-in user, network, timeout, non-200,
/// or a body that is not JSON. Details stay in [reason] for logs and tests and are
/// never shown to users.
class ProxyException implements Exception {
  const ProxyException(this.reason);

  final String reason;

  @override
  String toString() => 'ProxyException: $reason';
}

/// Returns the current user's Firebase ID token, or null when nobody is signed in.
typedef IdTokenProvider = Future<String?> Function();

/// Shared HTTP client for the local proxy that holds the Groq key.
/// Each request carries the signed-in user's Firebase ID token.
class ProxyClient {
  ProxyClient({
    required Uri baseUrl,
    required IdTokenProvider idToken,
    IdTokenProvider? refreshIdToken,
    http.Client? client,
    this.timeout = const Duration(seconds: 8),
  })  : _baseUrl = baseUrl,
        _idToken = idToken,
        _refreshIdToken = refreshIdToken,
        _client = client ?? http.Client();

  final Uri _baseUrl;
  final IdTokenProvider _idToken;
  final IdTokenProvider? _refreshIdToken;
  final http.Client _client;
  final Duration timeout;

  /// POSTs [body] as JSON to [path] and returns the decoded JSON response.
  /// [timeout] overrides the client default for slow endpoints such as /detour.
  /// If the proxy replies 401 and [refreshIdToken] is provided, refreshes the
  /// Firebase ID token once and retries.
  Future<Object?> postJson(String path, Map<String, Object?> body, {Duration? timeout}) async {
    final token = await _readToken(_idToken);
    var response = await _send(path, body, token, timeout: timeout);

    if (response.statusCode == 401 && _refreshIdToken != null) {
      final freshToken = await _readToken(_refreshIdToken);
      response = await _send(path, body, freshToken, timeout: timeout);
    }

    if (response.statusCode != 200) throw ProxyException('status ${response.statusCode}');
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ProxyException('body is not JSON');
    }
  }

  Future<String> _readToken(IdTokenProvider provider) async {
    final String? token;
    try {
      token = await provider();
    } on Object catch (error) {
      throw ProxyException('id token: ${error.runtimeType}');
    }
    if (token == null || token.isEmpty) throw const ProxyException('not signed in');
    return token;
  }

  Future<http.Response> _send(
    String path,
    Map<String, Object?> body,
    String token, {
    Duration? timeout,
  }) async {
    try {
      return await _client
          .post(
            _baseUrl.resolve(path),
            headers: {'content-type': 'application/json', 'authorization': 'Bearer $token'},
            body: jsonEncode(body),
          )
          .timeout(timeout ?? this.timeout);
    } on TimeoutException {
      throw const ProxyException('timeout');
    } on Object catch (error) {
      throw ProxyException('network: ${error.runtimeType}');
    }
  }
}
