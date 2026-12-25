import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_dio.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_http.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  test('http client returns a mocked response', () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(
          name: 'success',
          routes: [
            ApiRoute.get('/users', response: {'users': []}, statusCode: 201),
          ],
        ),
      ],
      initialScenario: 'success',
    );
    addTearDown(controller.dispose);
    final client = ApiScenarioHttpClient(
      controller,
      innerClient: MockClient((_) async => http.Response('real', 200)),
    );

    final response = await client.get(Uri.parse('https://api.test/users'));
    client.close();

    expect(response.statusCode, 201);
    expect(jsonDecode(response.body), {'users': []});
  });

  test('http client forwards unmatched request method, headers, and bytes',
      () async {
    var wasForwarded = false;
    final controller = ApiScenarioController(
      scenarios: [ApiScenario(name: 'empty', routes: const [])],
      initialScenario: 'empty',
    );
    addTearDown(controller.dispose);
    final client = ApiScenarioHttpClient(
      controller,
      innerClient: MockClient((request) async {
        wasForwarded = true;
        expect(request.method, 'POST');
        expect(request.headers['x-test'], 'yes');
        expect(request.bodyBytes, [1, 2, 3]);
        return http.Response('forwarded', 200);
      }),
    );
    final request = http.Request('POST', Uri.parse('https://api.test/upload'))
      ..headers['x-test'] = 'yes'
      ..bodyBytes = [1, 2, 3];

    final response = await client.send(request);
    final result = await response.stream.bytesToString();
    client.close();

    expect(wasForwarded, isTrue);
    expect(result, 'forwarded');
  });

  test('Dio interceptor returns mocked response and maps HTTP errors',
      () async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(
          name: 'responses',
          routes: [
            ApiRoute.get('/ok', response: {'ok': true}),
            ApiRoute.get('/missing',
                statusCode: 404, response: {'error': true}),
          ],
        ),
      ],
      initialScenario: 'responses',
    );
    addTearDown(controller.dispose);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..interceptors.add(ApiScenarioDioInterceptor(controller));

    final response = await dio.get('/ok');
    expect(response.data, {'ok': true});
    await expectLater(
      dio.get('/missing'),
      throwsA(isA<DioException>().having(
        (error) => error.response?.statusCode,
        'statusCode',
        404,
      )),
    );
  });
}
