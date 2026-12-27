import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/account.dart';
import 'formatters.dart';

class ApiException implements Exception {
  const ApiException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

/// Only communicates with the configured backend. Auth cookies are scoped to
/// this client, access tokens stay in memory, and TLS is never bypassed.
class ApiClient {
  ApiClient({String? baseUrl, HttpClient? client})
    : base = Uri.parse(
        baseUrl ??
            const String.fromEnvironment(
              'API_BASE_URL',
              defaultValue: 'https://bashahishab-backend.vercel.app',
            ),
      ),
      _http = client ?? HttpClient() {
    if (base.scheme != 'https' &&
        !(base.scheme == 'http' &&
            ['localhost', '127.0.0.1', '10.0.2.2'].contains(base.host))) {
      throw ArgumentError('API_BASE_URL must be HTTPS (except local testing).');
    }
    _http.connectionTimeout = const Duration(seconds: 20);
  }

  final Uri base;
  final HttpClient _http;
  static const refreshCookie = 'bashahishab_refresh';
  final Map<String, Cookie> _cookies = {};
  String? _access;
  Account? account;
  Future<Account>? _refreshing;

  String? get savedRefresh => _cookies[refreshCookie]?.value;
  void restoreRefresh(String value) {
    _cookies[refreshCookie] = Cookie(refreshCookie, value)
      ..path = '/api/auth/'
      ..httpOnly = true
      ..secure = base.scheme == 'https';
  }

  void clear() {
    _cookies.clear();
    _access = null;
    account = null;
  }

  void close() {
    clear();
    _http.close(force: true);
  }

  String _error(dynamic data, int status) {
    if (data is Map) {
      return data.entries
          .map(
            (e) =>
                '${e.key == 'detail' || e.key == 'non_field_errors' ? '' : '${e.key}: '}${e.value is List ? (e.value as List).join(', ') : e.value}',
          )
          .join('\n');
    }
    return 'Request failed (HTTP $status). Please try again.';
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Json? body,
    Map<String, String>? query,
    bool auth = true,
    String? csrf,
  }) async {
    if (!path.startsWith('/api/') || path.contains('..')) {
      throw ArgumentError('Invalid API path.');
    }
    final uri = base.resolve(path).replace(queryParameters: query);
    try {
      final request = await _http
          .openUrl(method, uri)
          .timeout(const Duration(seconds: 25));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) request.headers.contentType = ContentType.json;
      if (auth && _access != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_access');
      }
      if (csrf != null) {
        request.headers.set('X-CSRFToken', csrf);
        request.headers.set('Origin', base.origin);
        request.headers.set('Referer', '${base.origin}/');
      }
      for (final cookie in _cookies.values) {
        if (cookie.secure && uri.scheme != 'https') continue;
        if (cookie.path != null && !uri.path.startsWith(cookie.path!)) continue;
        if (cookie.expires?.isBefore(DateTime.now()) ?? false) continue;
        request.cookies.add(cookie);
      }
      if (body != null) {
        final payload = utf8.encode(jsonEncode(body));
        request.contentLength = payload.length;
        request.add(payload);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      for (final cookie in response.cookies) {
        if (cookie.name != 'csrftoken' && cookie.name != refreshCookie)
          continue;
        if ((cookie.maxAge != null && cookie.maxAge! <= 0) ||
            cookie.value.isEmpty ||
            (cookie.expires?.isBefore(DateTime.now()) ?? false)) {
          _cookies.remove(cookie.name);
        } else {
          _cookies[cookie.name] = cookie;
        }
      }
      final raw = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      dynamic data;
      if (raw.isNotEmpty) {
        try {
          data = jsonDecode(raw);
        } on FormatException {
          data = null;
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          response.statusCode,
          _error(data, response.statusCode),
        );
      }
      if (raw.isNotEmpty && data == null && response.statusCode != 204) {
        throw const ApiException(502, 'The server gave a non-JSON response.');
      }
      return data;
    } on SocketException {
      throw const ApiException(
        0,
        'No connection. Check your internet and try again.',
      );
    } on TimeoutException {
      throw const ApiException(0, 'Server timed out. Try again.');
    } on HandshakeException {
      throw const ApiException(0, 'Secure connection failed.');
    }
  }

  Future<String> _csrf() async {
    final data = object(await _send('GET', '/api/auth/csrf/', auth: false));
    final token = data['csrfToken'];
    if (token is! String || token.isEmpty) {
      throw const ApiException(502, 'Could not start a secure session.');
    }
    return token;
  }

  Future<dynamic> authPost(String action, Json data) async {
    final token = await _csrf();
    return _send(
      'POST',
      '/api/auth/$action/',
      body: data,
      auth: false,
      csrf: token,
    );
  }

  Account _setSession(dynamic data) {
    final json = object(data);
    _access = json['access'] as String;
    account = Account.fromJson(object(json['user']));
    return account!;
  }

  Future<Account> login(String phone, String password) async {
    clear();
    return _setSession(
      await authPost('login', {'phone': phone, 'password': password}),
    );
  }

  Future<Account> refresh() {
    if (_refreshing != null) return _refreshing!;
    final operation = () async {
      try {
        return _setSession(await authPost('refresh', {}));
      } on ApiException catch (e) {
        if (e.status == 401 || e.status == 403) clear();
        rethrow;
      }
    }();
    _refreshing = operation;
    return operation.whenComplete(() => _refreshing = null);
  }

  Future<void> logout() async {
    await authPost('logout', {});
    clear();
  }

  Future<dynamic> request(
    String method,
    String path, {
    Json? body,
    Map<String, String>? query,
  }) async {
    try {
      return await _send(method, path, body: body, query: query);
    } on ApiException catch (e) {
      if (e.status != 401 || savedRefresh == null) rethrow;
      await refresh();
      return _send(method, path, body: body, query: query);
    }
  }
}
