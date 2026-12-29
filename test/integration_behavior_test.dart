import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_dio.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_http.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('http handles empty and arbitrary status responses', () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(name: 'responses', routes: [
          ApiRoute.get('/empty'),
          ApiRoute.get('/unauthorized',
              statusCode: 401, response: {'error': 'auth'}),
          ApiRoute.get('/server-error',
              statusCode: 500, response: {'error': 'server'}),
        ]),
      ],
      initialScenario: 'responses',
      fallback: ApiScenarioFallback.throwError,
    );
    addTearDown(controller.dispose);
    final client = ApiScenarioHttpClient(
      controller,
      innerClient: MockClient((_) async => http.Response('real', 200)),
    );
    addTearDown(client.close);

    expect(
        (await client.get(Uri.parse('https://api.test/empty'))).body, isEmpty);
    final unauthorized =
        await client.get(Uri.parse('https://api.test/unauthorized'));
    expect(unauthorized.statusCode, 401);
    expect(jsonDecode(unauthorized.body), {'error': 'auth'});
    expect(
        (await client.get(Uri.parse('https://api.test/server-error')))
            .statusCode,
        500);
  });

  test('http mockResponse fallback answers unmatched requests', () async {
    final controller = ApiScenarioController(
      scenarios: [ApiScenario(name: 'empty', routes: const [])],
      initialScenario: 'empty',
      fallback: ApiScenarioFallback.mockResponse,
      fallbackResponse: ApiScenarioResponse(statusCode: 418, body: 'mocked'),
    );
    addTearDown(controller.dispose);
    final client = ApiScenarioHttpClient(
      controller,
      innerClient: MockClient((_) async => http.Response('real', 200)),
    );
    addTearDown(client.close);

    final response = await client.get(Uri.parse('https://api.test/unmatched'));
    expect(response.statusCode, 418);
    expect(response.body, 'mocked');
  });

  test('http handles delayed responses and simulated transport failures',
      () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(name: 'network', routes: [
          ApiRoute.get('/slow',
              response: 'ready', delay: const Duration(milliseconds: 5)),
          ApiRoute.get('/callback',
              responseBuilder: (_) async => {'generated': true}),
          ApiRoute(
              method: 'GET',
              path: '/timeout',
              failure: ApiScenarioFailure.timeout),
          ApiRoute(
              method: 'GET',
              path: '/offline',
              failure: ApiScenarioFailure.connection),
        ]),
      ],
      initialScenario: 'network',
    );
    addTearDown(controller.dispose);
    final client = ApiScenarioHttpClient(
      controller,
      innerClient: MockClient((_) async => http.Response('real', 200)),
    );
    addTearDown(client.close);

    expect(
        (await client.get(Uri.parse('https://api.test/slow'))).body, 'ready');
    expect(
        jsonDecode(
            (await client.get(Uri.parse('https://api.test/callback'))).body),
        {'generated': true});
    await expectLater(
      client.get(Uri.parse('https://api.test/timeout')),
      throwsA(isA<ApiScenarioException>().having(
        (error) => error.failure,
        'failure',
        ApiScenarioFailure.timeout,
      )),
    );
    await expectLater(
      client.get(Uri.parse('https://api.test/offline')),
      throwsA(isA<ApiScenarioException>().having(
        (error) => error.failure,
        'failure',
        ApiScenarioFailure.connection,
      )),
    );
  });

  test('http preserves request flags when passing through', () async {
    final controller = ApiScenarioController(
      scenarios: [ApiScenario(name: 'none', routes: const [])],
      initialScenario: 'none',
    );
    addTearDown(controller.dispose);
    final client = ApiScenarioHttpClient(
      controller,
      innerClient: MockClient((request) async {
        expect(request.persistentConnection, isFalse);
        expect(request.followRedirects, isFalse);
        expect(request.maxRedirects, 3);
        expect(request.bodyBytes, [1, 2, 3]);
        return http.Response('forwarded', 200);
      }),
    );
    addTearDown(client.close);
    final request = http.Request('POST', Uri.parse('https://api.test/upload'))
      ..persistentConnection = false
      ..followRedirects = false
      ..maxRedirects = 3
      ..bodyBytes = [1, 2, 3];
    expect((await client.send(request)).statusCode, 200);
  });

  test('exact slash, query, and JSON body matching work in package:http',
      () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(name: 'matched', routes: [
          ApiRoute.post('/users/',
              queryParameters: {'source': 'signup'},
              requestBody: {'name': 'Asha'},
              matchRequestBody: true,
              response: {'matched': true}),
        ]),
      ],
      initialScenario: 'matched',
      fallback: ApiScenarioFallback.throwError,
    );
    addTearDown(controller.dispose);
    final client = ApiScenarioHttpClient(
      controller,
      innerClient: MockClient((_) async => http.Response('real', 200)),
    );
    addTearDown(client.close);

    final response = await client.post(
      Uri.parse('https://api.test/users/?source=signup&extra=1'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'name': 'Asha'}),
    );
    expect(jsonDecode(response.body), {'matched': true});
    await expectLater(
      client.get(Uri.parse('https://api.test/users?source=signup')),
      throwsA(isA<ApiScenarioException>()),
    );
    await expectLater(
      client.post(
        Uri.parse('https://api.test/users/?source=signup'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'name': 'Other'}),
      ),
      throwsA(isA<ApiScenarioException>()),
    );
  });

  test('Dio validateStatus determines whether mocked HTTP errors throw',
      () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(name: 'errors', routes: [
          ApiRoute.get('/unauthorized',
              statusCode: 401, response: {'error': 'auth'}),
          ApiRoute.get('/server-error',
              statusCode: 500, response: {'error': 'server'}),
        ]),
      ],
      initialScenario: 'errors',
    );
    addTearDown(controller.dispose);
    final dio = Dio(BaseOptions(
      baseUrl: 'https://api.test',
      validateStatus: (status) => status != null && status < 600,
    ))
      ..interceptors.add(ApiScenarioDioInterceptor(controller));

    expect((await dio.get('/unauthorized')).statusCode, 401);
    expect((await dio.get('/server-error')).statusCode, 500);

    final defaultValidation = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..interceptors.add(ApiScenarioDioInterceptor(controller));
    for (final path in ['/unauthorized', '/server-error']) {
      await expectLater(
        defaultValidation.get(path),
        throwsA(isA<DioException>().having(
          (error) => error.type,
          'type',
          DioExceptionType.badResponse,
        )),
      );
    }
  });

  test('Dio passThrough uses its adapter; throwError prevents adapter access',
      () async {
    var calls = 0;
    final passThrough = ApiScenarioController(
      scenarios: [ApiScenario(name: 'empty', routes: const [])],
      initialScenario: 'empty',
    );
    addTearDown(passThrough.dispose);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = _CountingAdapter(() => calls++)
      ..interceptors.add(ApiScenarioDioInterceptor(passThrough));
    expect((await dio.get('/unmatched')).data, {'via': 'adapter'});
    expect(calls, 1);

    final throwError = ApiScenarioController(
      scenarios: [ApiScenario(name: 'empty', routes: const [])],
      initialScenario: 'empty',
      fallback: ApiScenarioFallback.throwError,
    );
    addTearDown(throwError.dispose);
    dio.interceptors
      ..clear()
      ..add(ApiScenarioDioInterceptor(throwError));
    await expectLater(dio.get('/unmatched'), throwsA(isA<DioException>()));
    expect(calls, 1);
  });

  test('Dio maps transport failures and returns delayed responses', () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(name: 'network', routes: [
          ApiRoute(
              method: 'GET',
              path: '/timeout',
              failure: ApiScenarioFailure.timeout),
          ApiRoute(
              method: 'GET',
              path: '/offline',
              failure: ApiScenarioFailure.connection),
          ApiRoute.get('/slow',
              response: 'done', delay: const Duration(milliseconds: 5)),
          ApiRoute.get('/callback',
              responseBuilder: (_) async => {'generated': true}),
        ]),
      ],
      initialScenario: 'network',
    );
    addTearDown(controller.dispose);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..interceptors.add(ApiScenarioDioInterceptor(controller));

    await expectLater(
        dio.get('/timeout'),
        throwsA(isA<DioException>().having(
          (error) => error.type,
          'type',
          DioExceptionType.connectionTimeout,
        )));
    await expectLater(
        dio.get('/offline'),
        throwsA(isA<DioException>().having(
          (error) => error.type,
          'type',
          DioExceptionType.connectionError,
        )));
    expect((await dio.get('/slow')).data, 'done');
    expect((await dio.get('/callback')).data, {'generated': true});
  });

  test('switching is immediate and log bounds are maintained', () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(name: 'one', routes: [ApiRoute.get('/value', response: 1)]),
        ApiScenario(name: 'two', routes: [ApiRoute.get('/value', response: 2)]),
      ],
      initialScenario: 'one',
      maxLogEntries: 1,
    );
    addTearDown(controller.dispose);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..interceptors.add(ApiScenarioDioInterceptor(controller));
    expect((await dio.get('/value')).data, 1);
    controller.setScenario('two');
    expect((await dio.get('/value')).data, 2);
    expect(controller.logs, hasLength(1));
    expect(controller.logs.single.scenario, 'two');
  });
}

class _CountingAdapter implements HttpClientAdapter {
  _CountingAdapter(this.onFetch);
  final void Function() onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    onFetch();
    return ResponseBody.fromString('{"via":"adapter"}', 200, headers: {
      'content-type': ['application/json']
    });
  }

  @override
  void close({bool force = false}) {}
}
