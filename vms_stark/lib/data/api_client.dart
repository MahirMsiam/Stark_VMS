import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'data_exception.dart';

/// A failed API call. [message] is the backend's `detail` (ProblemDetail, see vms-backend/API.md).
class ApiException extends DataException {
  const ApiException(super.message, {this.statusCode, this.fieldErrors = const {}, this.code});

  /// Null when the server could not be reached at all.
  final int? statusCode;

  /// Per-field validation messages from a 400 response, e.g. {"type": "Type is required"}.
  final Map<String, String> fieldErrors;

  /// Machine-readable reason from the backend (ProblemDetail `code`), e.g. STALE_VERSION. Null when not given.
  final String? code;
}

/// Small reusable JSON-over-HTTP client. The only class in the app that knows about HTTP.
/// Repositories use it; widgets never do.
class ApiClient {
  ApiClient({
    required String baseUrl,
    http.Client? httpClient, // injectable, so tests can use package:http/testing.dart
    this.timeout = const Duration(seconds: 180),
    this.transferTimeout = const Duration(seconds: 240),
    this.authToken,
    this.onUnauthorized,
  })  : _baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl,
        _http = httpClient ?? http.Client();

  final String _baseUrl;
  final http.Client _http;

  /// The longest wait for a whole answer. Long, because the free backend sleeps when idle and a cold start was
  /// measured at 147 s (2026-12-03); a shorter limit would turn a slow first call into an error.
  final Duration timeout;

  /// The same for uploads and downloads (up to 5 MB each way).
  final Duration transferTimeout;

  /// Current access token, sent as "Authorization: Bearer ..." when not null.
  final String? Function()? authToken;

  /// Called when the server rejects a token we sent (expired or revoked), so the app can sign out.
  final void Function()? onUnauthorized;

  Future<dynamic> get(String path) => _sendJson('GET', path);
  Future<dynamic> post(String path, Object body) => _sendJson('POST', path, body);
  Future<dynamic> put(String path, Object body) => _sendJson('PUT', path, body);
  Future<dynamic> delete(String path) => _sendJson('DELETE', path); // most deletes answer 204; unassign answers the vehicle

  /// POSTs a form with one file in the part named "file" and returns the JSON answer.
  Future<dynamic> upload(String path,
      {required Map<String, String> fields,
      required String fileName,
      required String contentType,
      required Uint8List bytes}) async {
    final request = http.MultipartRequest('POST', _uri(path))
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: fileName, contentType: MediaType.parse(contentType)));
    return _decode(await _send(request, transferTimeout));
  }

  /// GETs a file as raw bytes. Errors still arrive as the server's JSON message.
  Future<Uint8List> download(String path) async =>
      (await _send(http.Request('GET', _uri(path))..headers['Accept'] = '*/*', transferTimeout)).bodyBytes;

  /// Releases kept-alive connections. Call when the client is no longer needed.
  void close() => _http.close();

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  Future<dynamic> _sendJson(String method, String path, [Object? body]) async {
    final request = http.Request(method, _uri(path));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _decode(await _send(request, timeout));
  }

  static dynamic _decode(http.Response response) =>
      response.body.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));

  /// Sends with the token; returns a 2xx response or throws [ApiException]. [limit] covers waiting for the answer
  /// and reading all of it.
  Future<http.Response> _send(http.BaseRequest request, Duration limit) async {
    request.headers.putIfAbsent('Accept', () => 'application/json');
    final token = authToken?.call();
    if (token != null) request.headers['Authorization'] = 'Bearer $token';

    final http.Response response;
    try {
      response = await _http.send(request).then(http.Response.fromStream).timeout(limit);
    } on TimeoutException {
      throw const ApiException('The server took too long to respond. Please try again.');
    } catch (_) {
      // Server down, wrong URL, no network, or blocked by CORS: the browser can't tell us which.
      throw const ApiException('Cannot reach the server. Check your connection and try again.');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    // Only a rejected *token* ends the session; a 401 from the login call itself means wrong password.
    if (response.statusCode == 401 && token != null) {
      onUnauthorized?.call();
      throw const ApiException('Your session has expired. Please sign in again.', statusCode: 401);
    }
    throw _toException(response);
  }

  /// Reads the backend's ProblemDetail JSON; falls back to a generic message.
  static ApiException _toException(http.Response response) {
    String? detail;
    String? code;
    var fieldErrors = const <String, String>{};
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      detail = json['detail'] as String?;
      code = json['code'] as String?;
      final errors = json['errors'];
      if (errors is Map) {
        fieldErrors = errors.map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {
      // Not JSON (e.g. a proxy error page): use the generic message below.
    }
    final message = switch ((detail, fieldErrors.isNotEmpty)) {
      // "Validation failed" alone isn't helpful: list what failed instead.
      (_, true) => fieldErrors.values.join('\n'),
      (final String d, _) => d,
      _ => 'Something went wrong (error ${response.statusCode}). Please try again.',
    };
    return ApiException(message, statusCode: response.statusCode, fieldErrors: fieldErrors, code: code);
  }
}
