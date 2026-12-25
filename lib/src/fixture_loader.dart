import 'dart:convert';

import 'model.dart';

/// Async text source, for example `(path) => rootBundle.loadString(path)`.
typedef ApiFixtureLoader = Future<String> Function(String path);

/// Loads and decodes a JSON fixture with errors that include its path.
class ApiScenarioFixtures {
  const ApiScenarioFixtures(this.loader);
  final ApiFixtureLoader loader;

  Future<Object?> loadJson(String path) async {
    try {
      final source = await loader(path);
      return jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException(
        'Invalid JSON fixture "$path": ${error.message}',
        path,
        error.offset,
      );
    } catch (error) {
      throw StateError('Could not load fixture "$path": $error');
    }
  }

  Future<ApiRoute> route({
    required String method,
    required String path,
    required String fixturePath,
    int statusCode = 200,
    Map<String, String> headers = const {},
    Duration delay = Duration.zero,
  }) async {
    final body = await loadJson(fixturePath);
    return ApiRoute(
      method: method,
      path: path,
      response: body,
      statusCode: statusCode,
      headers: headers,
      delay: delay,
    );
  }
}
