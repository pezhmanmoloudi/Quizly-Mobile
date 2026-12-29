import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'api_exception.dart';

class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.readToken,
    this.onUnauthorized,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() readToken;
  final void Function()? onUnauthorized;
  final Duration timeout;
  final http.Client _http;

  Future<Map<String, dynamic>> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  Future<Map<String, dynamic>> post(String path, {Map<String, dynamic>? body}) =>
      _send('POST', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl/api/v1$path')
        .replace(queryParameters: (query == null || query.isEmpty) ? null : query);
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json'
      ..headers['Content-Type'] = 'application/json';
    final token = await readToken();
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(timeout))
          .timeout(timeout);
    } on SocketException {
      throw const NetworkException();
    } on TimeoutException {
      throw const NetworkException();
    } on http.ClientException {
      throw const NetworkException();
    }

    final json = _decode(response);
    if (response.statusCode < 400) return json;

    final error = (json['error'] as Map?)?.cast<String, dynamic>() ?? const {};
    final exception = ApiException(
      statusCode: response.statusCode,
      code: error['code']?.toString() ?? 'http_${response.statusCode}',
      message: error['message']?.toString() ?? 'Request failed (${response.statusCode}).',
      body: json,
    );
    if (exception.isUnauthorized && exception.code == 'unauthorized') onUnauthorized?.call();
    throw exception;
  }

  static const noApiMessage =
      'This server did not answer like the Quizly mobile API (/api/v1). Use demo mode or a server that has the API.';

  Map<String, dynamic> _decode(http.Response response) {
    if (response.body.isEmpty) return {};
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map<String, dynamic> ? decoded : {};
    } on FormatException {
      throw ApiException(
        statusCode: response.statusCode,
        code: 'unexpected_response',
        message: response.statusCode >= 500 ? 'The Quizly server had a problem. Please try again.' : noApiMessage,
      );
    }
  }
}
