import 'dart:convert';

import 'package:http/http.dart' as http;

import 'controller.dart';
import 'model.dart';

/// An `http.Client` wrapper backed by the active API scenario.
class ApiScenarioHttpClient extends http.BaseClient {
  ApiScenarioHttpClient(this.controller, {http.Client? innerClient})
      : _innerClient = innerClient ?? http.Client();

  final ApiScenarioController controller;
  final http.Client _innerClient;
  bool _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed) throw StateError('ApiScenarioHttpClient is closed.');
    final bytes = await request.finalize().toBytes();
    final bodyText = utf8.decode(bytes, allowMalformed: true);
    Object? body = bodyText;
    if (bodyText.isNotEmpty) {
      try {
        body = jsonDecode(bodyText);
      } on FormatException {
        /* Preserve text or form data. */
      }
    } else {
      body = null;
    }
    final result = await controller.resolve(
      ApiScenarioRequest(
        method: request.method,
        uri: request.url,
        headers: request.headers,
        body: body,
      ),
    );
    if (result == null) {
      final forwarded = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..persistentConnection = request.persistentConnection
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..bodyBytes = bytes;
      return _innerClient.send(forwarded);
    }
    final responseBytes = utf8.encode(encodeScenarioBody(result.body));
    final responseHeaders = Map<String, String>.from(result.headers);
    final hasContentType = responseHeaders.keys.any(
      (key) => key.toLowerCase() == 'content-type',
    );
    if (!hasContentType) {
      responseHeaders['content-type'] = result.body is String
          ? 'text/plain; charset=utf-8'
          : 'application/json; charset=utf-8';
    }
    return http.StreamedResponse(
      Stream<List<int>>.value(responseBytes),
      result.statusCode,
      contentLength: responseBytes.length,
      request: request,
      headers: responseHeaders,
      reasonPhrase: _reasonPhrase(result.statusCode),
      isRedirect: result.statusCode >= 300 && result.statusCode < 400,
    );
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _innerClient.close();
  }
}

String _reasonPhrase(int statusCode) => switch (statusCode) {
      200 => 'OK',
      201 => 'Created',
      202 => 'Accepted',
      204 => 'No Content',
      301 => 'Moved Permanently',
      302 => 'Found',
      304 => 'Not Modified',
      400 => 'Bad Request',
      401 => 'Unauthorized',
      403 => 'Forbidden',
      404 => 'Not Found',
      408 => 'Request Timeout',
      409 => 'Conflict',
      422 => 'Unprocessable Entity',
      429 => 'Too Many Requests',
      500 => 'Internal Server Error',
      502 => 'Bad Gateway',
      503 => 'Service Unavailable',
      504 => 'Gateway Timeout',
      _ => 'Scenario Response',
    };
