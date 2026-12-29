import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:test/test.dart';

void main() {
  group('ApiRoute', () {
    test('matches method, path, selected query values, and optional body', () {
      final route = ApiRoute.post(
        '/users',
        queryParameters: {'source': 'signup'},
        requestBody: {'name': 'Asha'},
        matchRequestBody: true,
      );

      expect(
        route.matches(
          ApiScenarioRequest(
            method: 'POST',
            uri: Uri.parse('https://example.test/users?source=signup&extra=1'),
            body: {'name': 'Asha'},
          ),
        ),
        isTrue,
      );
      expect(
        route.matches(
          ApiScenarioRequest(
            method: 'POST',
            uri: Uri.parse('https://example.test/users?source=other'),
            body: {'name': 'Asha'},
          ),
        ),
        isFalse,
      );
    });
  });

  group('ApiScenarioController', () {
    test('switches scenario, builds responses, and bounds request logs',
        () async {
      final controller = ApiScenarioController(
        scenarios: [
          ApiScenario(
            name: 'first',
            routes: [
              ApiRoute.get(
                '/users',
                responseBuilder: (request) => {'uri': request.uri.path},
              ),
            ],
          ),
          ApiScenario(
            name: 'second',
            routes: [
              ApiRoute.get('/users', response: {'users': []})
            ],
          ),
        ],
        initialScenario: 'first',
        maxLogEntries: 1,
      );
      addTearDown(controller.dispose);

      final first = await controller.resolve(
        ApiScenarioRequest(method: 'GET', uri: Uri.parse('/users')),
      );
      controller.setScenario('second');
      final second = await controller.resolve(
        ApiScenarioRequest(method: 'GET', uri: Uri.parse('/users')),
      );

      expect(first?.body, {'uri': '/users'});
      expect(second?.body, {'users': []});
      expect(controller.activeScenario, 'second');
      expect(controller.logs, hasLength(1));
      expect(controller.logs.single.scenario, 'second');
    });

    test('passThrough records an unmatched request and returns null', () async {
      final controller = ApiScenarioController(
        scenarios: [ApiScenario(name: 'empty', routes: const [])],
        initialScenario: 'empty',
      );
      addTearDown(controller.dispose);

      final result = await controller.resolve(
        ApiScenarioRequest(method: 'GET', uri: Uri.parse('/missing')),
      );

      expect(result, isNull);
      expect(controller.logs.single.mocked, isFalse);
    });

    test('mockResponse handles unmatched requests', () async {
      final controller = ApiScenarioController(
        scenarios: [ApiScenario(name: 'empty', routes: const [])],
        initialScenario: 'empty',
        fallback: ApiScenarioFallback.mockResponse,
        fallbackResponse: ApiScenarioResponse(
          statusCode: 404,
          body: {'error': 'missing'},
        ),
      );
      addTearDown(controller.dispose);

      final result = await controller.resolve(
        ApiScenarioRequest(method: 'GET', uri: Uri.parse('/missing')),
      );

      expect(result?.statusCode, 404);
      expect(controller.logs.single.mocked, isTrue);
    });

    test('throwError describes unmatched requests', () async {
      final controller = ApiScenarioController(
        scenarios: [ApiScenario(name: 'empty', routes: const [])],
        initialScenario: 'empty',
        fallback: ApiScenarioFallback.throwError,
      );
      addTearDown(controller.dispose);

      await expectLater(
        controller.resolve(
          ApiScenarioRequest(method: 'GET', uri: Uri.parse('/missing')),
        ),
        throwsA(isA<ApiScenarioException>().having(
          (error) => error.message,
          'message',
          contains('GET /missing'),
        )),
      );
    });

    test('simulates a failure and records it', () async {
      final controller = ApiScenarioController(
        scenarios: [
          ApiScenario(
            name: 'offline',
            routes: [
              ApiRoute(
                method: 'GET',
                path: '/users',
                failure: ApiScenarioFailure.timeout,
              ),
            ],
          ),
        ],
        initialScenario: 'offline',
      );
      addTearDown(controller.dispose);

      await expectLater(
        controller.resolve(
          ApiScenarioRequest(method: 'GET', uri: Uri.parse('/users')),
        ),
        throwsA(isA<ApiScenarioException>()),
      );
      expect(controller.logs.single.failure, ApiScenarioFailure.timeout);
    });

    test('release guard rejects construction and scenario changes', () {
      final scenarios = [ApiScenario(name: 'one', routes: const [])];
      expect(
        () => ApiScenarioController(
          scenarios: scenarios,
          initialScenario: 'one',
          rejectActivationInRelease: true,
          isReleaseMode: () => true,
        ),
        throwsStateError,
      );

      final controller = ApiScenarioController(
        scenarios: scenarios,
        initialScenario: 'one',
      );
      addTearDown(controller.dispose);
      expect(() => controller.setScenario('one'), returnsNormally);

      var releaseMode = false;
      final guarded = ApiScenarioController(
        scenarios: [
          ApiScenario(name: 'one', routes: const []),
          ApiScenario(name: 'two', routes: const []),
        ],
        initialScenario: 'one',
        rejectActivationInRelease: true,
        isReleaseMode: () => releaseMode,
      );
      addTearDown(guarded.dispose);
      releaseMode = true;
      expect(() => guarded.setScenario('two'), throwsStateError);
    });
  });

  test('loads JSON fixture and includes path in parse errors', () async {
    final fixtures = ApiScenarioFixtures((path) async {
      if (path == 'bad.json') return '{';
      return '{"ok":true}';
    });

    expect(await fixtures.loadJson('good.json'), {'ok': true});
    await expectLater(
      fixtures.loadJson('bad.json'),
      throwsA(isA<FormatException>().having(
        (error) => error.message,
        'message',
        contains('bad.json'),
      )),
    );
  });

  test('dispose closes scenario and log streams', () async {
    final controller = ApiScenarioController(
      scenarios: [ApiScenario(name: 'one', routes: const [])],
      initialScenario: 'one',
    );
    final scenarioDone = expectLater(controller.scenarioStream, emitsDone);
    final logsDone = expectLater(controller.logsStream, emitsDone);
    await controller.dispose();
    await Future.wait([scenarioDone, logsDone]);
    await controller.dispose();
  });
}
