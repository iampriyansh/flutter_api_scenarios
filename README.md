# flutter_api_scenarios

Named, switchable API responses for Dart and Flutter. This package lets you build realistic loading, empty, error, offline, and delayed states without editing application code or changing the API server. The same controller can drive Dio and `package:http`; the optional Flutter companion adds a debug panel for switching scenarios at runtime.

## Install

```sh
dart pub add flutter_api_scenarios
```

Add the HTTP client your app uses, plus the companion package if you want its Flutter panel:

```yaml
dependencies:
  flutter_api_scenarios: ^0.1.1
  dio: ^5.11.1 # if using Dio
  http: ^1.2.2 # if using package:http
  flutter_api_scenarios_flutter: ^0.1.0 # optional Flutter UI
```

```dart
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_dio.dart';
// Or, for package:http:
import 'package:flutter_api_scenarios/flutter_api_scenarios_http.dart';
```

The core requires Dart 3.3 or newer. The package currently depends on both Dio and `http` so either adapter is available from the same core package. Its `http` range starts at 1.2.2 because later compatible releases may require a newer Dart SDK.

## Define and switch scenarios

```dart
final scenarios = ApiScenarioController(
  scenarios: [
    ApiScenario(name: 'success', routes: [
      ApiRoute.get('/users', response: {
        'users': [{'id': 1, 'name': 'Asha'}],
      }),
    ]),
    ApiScenario(name: 'empty', routes: [
      ApiRoute.get('/users', response: {'users': []}),
    ]),
    ApiScenario(name: 'unauthorized', routes: [
      ApiRoute.get('/users', statusCode: 401,
          response: {'error': 'unauthorized'}),
    ]),
    ApiScenario(name: 'serverError', routes: [
      ApiRoute.get('/users', statusCode: 500,
          response: {'error': 'server_error'}),
    ]),
  ],
  initialScenario: 'success',
  fallback: ApiScenarioFallback.throwError,
);

scenarios.setScenario('empty');
```

`ApiRoute.get`, `.post`, `.put`, and `.delete` are shortcuts. For any method, construct `ApiRoute(method: 'PATCH', path: '/users/1', response: ...)`. Methods compare without regard to case. Paths compare exactly, including the leading slash and any trailing slash: `/users` does not match `/users/`. A route's query constraints compare only the listed keys and values; extra request query keys are allowed. Repeated query values are compared as a list. Body comparison is disabled by default; pass `matchRequestBody: true` and `requestBody` to enable structural JSON matching.

Callbacks can generate a response from the request. `responseBuilder` may return a value or a `Future`:

```dart
ApiRoute.post(
  '/users',
  queryParameters: {'source': 'signup'},
  matchRequestBody: true,
  requestBody: {'name': 'Asha'},
  responseBuilder: (request) => {
    'id': 2,
    'name': (request.body as Map)['name'],
  },
)
```

Static response values and route configuration collections are copied and made unmodifiable. `ApiScenarioFixtures` can load JSON through a caller-provided loader, such as Flutter's `rootBundle.loadString`; fixtures do not need to be files on the host filesystem.

## Dio

```dart
import 'package:dio/dio.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_dio.dart';

final scenarios = ApiScenarioController(
  scenarios: [
    ApiScenario(name: 'success', routes: [
      ApiRoute.get('/users', response: {'users': []}),
    ]),
    ApiScenario(name: 'unauthorized', routes: [
      ApiRoute.get('/users', statusCode: 401,
          response: {'error': 'unauthorized'}),
    ]),
  ],
  initialScenario: 'success',
  fallback: ApiScenarioFallback.throwError,
);
final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'))
  ..interceptors.add(ApiScenarioDioInterceptor(scenarios));

final response = await dio.get('/users');
scenarios.setScenario('unauthorized');
try {
  await dio.get('/users');
} on DioException catch (error) {
  print(error.response?.statusCode); // 401 with Dio's default validateStatus
}
```

Mock responses follow the request's `validateStatus`. With Dio's default, 2xx resolves normally and 401/500 throw a `DioException` of type `badResponse`, with the mocked response attached. A custom `validateStatus` can accept those statuses. `ApiScenarioFailure.timeout` and `.connection` simulate transport failures; they are distinct from returning an HTTP 408/500 response. A route `delay` waits before returning its response and is useful for loading UI checks.

## package:http

```dart
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_http.dart';
import 'package:http/http.dart' as http;

final scenarios = ApiScenarioController(
  scenarios: [
    ApiScenario(name: 'empty', routes: [
      ApiRoute.get('/users', response: {'users': []}),
    ]),
  ],
  initialScenario: 'empty',
  fallback: ApiScenarioFallback.throwError,
);
final client = ApiScenarioHttpClient(scenarios, innerClient: http.Client());
try {
  final response = await client.get(
    Uri.parse('https://api.example.test/users'),
  );
  print(response.statusCode); // 200
} finally {
  client.close();
  await scenarios.dispose();
}
```

`ApiScenarioHttpClient` implements `http.Client` and owns/closes its wrapped client. If no `innerClient` is supplied, it creates a default client. For unmatched pass-through requests, it buffers the outgoing body to inspect it and forwards the method, URL, headers, bytes, and standard request flags; streaming uploads therefore do not remain streaming.

## Fallback and release safety

An unmatched request always uses the configured `fallback`:

* `passThrough` is the default and sends the unmatched request to the real API via the underlying client.
* `mockResponse` returns `fallbackResponse` for unmatched requests.
* `throwError` throws `ApiScenarioException`. Choose it in tests and local scenarios when you need to ensure unmatched requests never reach a real server.

The Flutter panel only hides its UI in release mode. If its controller remains attached to a client, interception continues. Exclude scenario setup and client wrapping from release builds:

```dart
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_dio.dart';
import 'package:flutter_api_scenarios_flutter/flutter_api_scenarios_flutter.dart';

final dio = Dio();
ApiScenarioController? scenarios;
if (kDebugMode) {
  final controller = ApiScenarioController(
    scenarios: [
      ApiScenario(name: 'success', routes: [
        ApiRoute.get('/users', response: {'users': []}),
      ]),
    ],
    initialScenario: 'success',
    fallback: ApiScenarioFallback.throwError,
    rejectActivationInRelease: true,
  );
  scenarios = controller;
  dio.interceptors.add(ApiScenarioDioInterceptor(controller));
}

Widget buildApp(Widget home) {
  final controller = scenarios;
  if (controller == null) return MaterialApp(home: home);
  return MaterialApp(
    home: ApiScenarioDebugPanel(controller: controller, child: home),
  );
}
```

`rejectActivationInRelease` is opt-in. It checks `dart.vm.product` at controller construction and scenario activation, and throws `StateError` when true. It does not remove an already-installed interceptor, prevent direct route resolution, detect every custom release-like build, or protect a build where the guard is disabled. `kDebugMode`-guarded setup is the primary release boundary. The guard accepts an injectable mode check for tests.

## Logs and lifecycle

`controller.logs` is an immutable snapshot; `logsStream` and `scenarioStream` publish updates. Logs are capped by `maxLogEntries` (default 100) and do not retain request headers or bodies. Their duration measures scenario resolution, including configured delay and response callbacks; for pass-through requests it does not measure network time. Call `controller.dispose()` when finished, close `ApiScenarioHttpClient`, and close owned Dio instances according to your app's lifecycle.

## Validate locally

```sh
dart pub get
dart format --set-exit-if-changed lib test
dart analyze
dart test
dart pub publish --dry-run
```

The Flutter panel is a separate package in `integrations/flutter`. It has a complete example and widget test under that directory. Its sibling path overrides are only for repository development and are not included in the pub archives.
