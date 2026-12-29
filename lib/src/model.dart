import 'dart:async';
import 'dart:convert';

/// Behavior when a request has no route in the active scenario.
enum ApiScenarioFallback { passThrough, mockResponse, throwError }

/// A simulated transport failure instead of an HTTP response.
enum ApiScenarioFailure { connection, timeout }

/// A client-neutral request passed to matchers and response callbacks.
class ApiScenarioRequest {
  ApiScenarioRequest({
    required this.method,
    required this.uri,
    Map<String, String> headers = const {},
    this.body,
  }) : headers = Map.unmodifiable(headers);
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final Object? body;
  String get path => uri.path.isEmpty ? '/' : uri.path;
}

/// A response produced by a route or configured as a mock fallback.
class ApiScenarioResponse {
  ApiScenarioResponse({
    required Object? body,
    this.statusCode = 200,
    Map<String, String> headers = const {},
  })  : body = _freeze(body),
        headers = Map.unmodifiable(headers) {
    if (statusCode < 100 || statusCode > 599) {
      throw ArgumentError.value(statusCode, 'statusCode', 'Must be 100–599.');
    }
  }
  final Object? body;
  final int statusCode;
  final Map<String, String> headers;
}

typedef ApiScenarioBodyBuilder = FutureOr<Object?> Function(
  ApiScenarioRequest request,
);

/// One method/path matcher and its mocked response or transport behavior.
class ApiRoute {
  ApiRoute({
    required this.method,
    required this.path,
    Object? response,
    this.responseBuilder,
    this.statusCode = 200,
    Map<String, String> headers = const {},
    this.delay = Duration.zero,
    this.failure,
    Map<String, Object?>? queryParameters,
    Object? requestBody,
    this.matchRequestBody = false,
  })  : response = _freeze(response),
        headers = Map.unmodifiable(headers),
        queryParameters = queryParameters == null
            ? null
            : Map.unmodifiable({
                for (final entry in queryParameters.entries)
                  entry.key: _freeze(entry.value),
              }),
        requestBody = _freeze(requestBody) {
    if (method.trim().isEmpty) throw ArgumentError.value(method, 'method');
    if (!path.startsWith('/')) {
      throw ArgumentError.value(path, 'path', 'Must start with /.');
    }
    if (response != null && responseBuilder != null) {
      throw ArgumentError('Provide response or responseBuilder, not both.');
    }
    if (statusCode < 100 || statusCode > 599) {
      throw ArgumentError.value(statusCode, 'statusCode', 'Must be 100–599.');
    }
    if (delay.isNegative) throw ArgumentError.value(delay, 'delay');
    if (failure != null && (response != null || responseBuilder != null)) {
      throw ArgumentError('A failed route cannot also provide a response.');
    }
  }

  factory ApiRoute.get(
    String path, {
    Object? response,
    ApiScenarioBodyBuilder? responseBuilder,
    int statusCode = 200,
    Map<String, String> headers = const {},
    Duration delay = Duration.zero,
    Map<String, Object?>? queryParameters,
  }) =>
      ApiRoute(
        method: 'GET',
        path: path,
        response: response,
        responseBuilder: responseBuilder,
        statusCode: statusCode,
        headers: headers,
        delay: delay,
        queryParameters: queryParameters,
      );

  factory ApiRoute.post(
    String path, {
    Object? response,
    ApiScenarioBodyBuilder? responseBuilder,
    int statusCode = 200,
    Map<String, String> headers = const {},
    Duration delay = Duration.zero,
    Map<String, Object?>? queryParameters,
    Object? requestBody,
    bool matchRequestBody = false,
  }) =>
      ApiRoute(
        method: 'POST',
        path: path,
        response: response,
        responseBuilder: responseBuilder,
        statusCode: statusCode,
        headers: headers,
        delay: delay,
        queryParameters: queryParameters,
        requestBody: requestBody,
        matchRequestBody: matchRequestBody,
      );

  factory ApiRoute.put(
    String path, {
    Object? response,
    ApiScenarioBodyBuilder? responseBuilder,
    int statusCode = 200,
    Map<String, String> headers = const {},
    Duration delay = Duration.zero,
    Map<String, Object?>? queryParameters,
    Object? requestBody,
    bool matchRequestBody = false,
  }) =>
      ApiRoute(
        method: 'PUT',
        path: path,
        response: response,
        responseBuilder: responseBuilder,
        statusCode: statusCode,
        headers: headers,
        delay: delay,
        queryParameters: queryParameters,
        requestBody: requestBody,
        matchRequestBody: matchRequestBody,
      );

  factory ApiRoute.delete(
    String path, {
    Object? response,
    ApiScenarioBodyBuilder? responseBuilder,
    int statusCode = 200,
    Map<String, String> headers = const {},
    Duration delay = Duration.zero,
    Map<String, Object?>? queryParameters,
  }) =>
      ApiRoute(
        method: 'DELETE',
        path: path,
        response: response,
        responseBuilder: responseBuilder,
        statusCode: statusCode,
        headers: headers,
        delay: delay,
        queryParameters: queryParameters,
      );

  final String method;
  final String path;
  final Object? response;
  final ApiScenarioBodyBuilder? responseBuilder;
  final int statusCode;
  final Map<String, String> headers;
  final Duration delay;
  final ApiScenarioFailure? failure;
  final Map<String, Object?>? queryParameters;
  final Object? requestBody;
  final bool matchRequestBody;

  bool matches(ApiScenarioRequest request) {
    if (request.method.toUpperCase() != method.toUpperCase() ||
        request.path != path) {
      return false;
    }
    if (queryParameters != null) {
      for (final entry in queryParameters!.entries) {
        if (!_deepEquals(_queryValue(request.uri, entry.key), entry.value)) {
          return false;
        }
      }
    }
    return !matchRequestBody || _deepEquals(request.body, requestBody);
  }

  Object? _queryValue(Uri uri, String key) {
    final values = uri.queryParametersAll[key];
    if (values == null) return null;
    return values.length == 1 ? values.single : values;
  }
}

/// An immutable named set of routes.
class ApiScenario {
  ApiScenario({required this.name, required List<ApiRoute> routes})
      : routes = List.unmodifiable(routes) {
    if (name.trim().isEmpty) throw ArgumentError.value(name, 'name');
  }
  final String name;
  final List<ApiRoute> routes;
}

/// Observable request history entry. Request bodies and headers are not retained.
class ApiScenarioLogEntry {
  const ApiScenarioLogEntry({
    required this.scenario,
    required this.method,
    required this.path,
    required this.statusCode,
    required this.duration,
    required this.mocked,
    this.failure,
  });
  final String scenario;
  final String method;
  final String path;
  final int? statusCode;
  final Duration duration;
  final bool mocked;
  final ApiScenarioFailure? failure;
}

/// A descriptive fallback or simulated transport error.
class ApiScenarioException implements Exception {
  const ApiScenarioException(this.message, {this.failure});
  final String message;
  final ApiScenarioFailure? failure;
  @override
  String toString() => 'ApiScenarioException: $message';
}

String encodeScenarioBody(Object? body) {
  if (body == null) return '';
  if (body is String) return body;
  return jsonEncode(body);
}

bool _deepEquals(Object? a, Object? b) => _canonical(a) == _canonical(b);

String _canonical(Object? value) {
  if (value is Map) {
    final entries = value.entries.toList()
      ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
    return '{${entries.map((entry) => '${jsonEncode(entry.key.toString())}:${_canonical(entry.value)}').join(',')}}';
  }
  if (value is Iterable) return '[${value.map(_canonical).join(',')}]';
  return jsonEncode(value);
}

Object? _freeze(Object? value) {
  if (value is Map) {
    return Map.unmodifiable({
      for (final entry in value.entries) entry.key: _freeze(entry.value),
    });
  }
  if (value is List) return List.unmodifiable(value.map(_freeze));
  if (value is Set) return Set.unmodifiable(value.map(_freeze));
  return value;
}
