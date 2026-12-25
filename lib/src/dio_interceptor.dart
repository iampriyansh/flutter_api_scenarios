import 'dart:convert';

import 'package:dio/dio.dart';

import 'controller.dart';
import 'model.dart';

/// Intercepts requests and turns active scenario results into Dio responses/errors.
class ApiScenarioDioInterceptor extends Interceptor {
  ApiScenarioDioInterceptor(this.controller);
  final ApiScenarioController controller;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final request = ApiScenarioRequest(
      method: options.method,
      uri: options.uri,
      headers: options.headers.map((key, value) => MapEntry(key, '$value')),
      body: _normalizeRequestBody(options.data),
    );
    try {
      final result = await controller.resolve(request);
      if (result == null) {
        handler.next(options);
        return;
      }
      final headers = Headers.fromMap(
        result.headers.map((key, value) => MapEntry(key, [value])),
      );
      final response = Response<dynamic>(
        requestOptions: options,
        data: result.body,
        statusCode: result.statusCode,
        headers: headers,
      );
      final valid = options.validateStatus(result.statusCode);
      if (!valid) {
        handler.reject(
          DioException(
            requestOptions: options,
            response: response,
            type: DioExceptionType.badResponse,
            message:
                'Scenario "${controller.activeScenario}" returned HTTP ${result.statusCode}.',
          ),
        );
        return;
      }
      handler.resolve(response);
    } on ApiScenarioException catch (error) {
      final type = switch (error.failure) {
        ApiScenarioFailure.connection => DioExceptionType.connectionError,
        ApiScenarioFailure.timeout => DioExceptionType.connectionTimeout,
        null => DioExceptionType.unknown,
      };
      handler.reject(
        DioException(
          requestOptions: options,
          type: type,
          message: error.message,
          error: error,
        ),
      );
    } catch (error) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.unknown,
          message: 'API scenario processing failed: $error',
          error: error,
        ),
      );
    }
  }

  Object? _normalizeRequestBody(Object? body) {
    if (body is String) {
      try {
        return jsonDecode(body);
      } on FormatException {
        return body;
      }
    }
    return body;
  }
}
