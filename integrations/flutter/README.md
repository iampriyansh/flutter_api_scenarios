# flutter_api_scenarios_flutter

An optional Flutter debug panel for [`flutter_api_scenarios`](https://pub.dev/packages/flutter_api_scenarios). The panel lets you switch the controller's active named scenario and inspect its bounded request log.

## Install

```sh
flutter pub add flutter_api_scenarios_flutter
```

The companion depends on `flutter_api_scenarios: ^0.1.1`. The repository's `pubspec_overrides.yaml` files point to the sibling core package for local development only; they are excluded from the published package archive.

## Use

```dart
import 'package:flutter/material.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_dio.dart';
import 'package:flutter_api_scenarios_flutter/flutter_api_scenarios_flutter.dart';
import 'package:dio/dio.dart';

final controller = ApiScenarioController(
  scenarios: [
    ApiScenario(name: 'success', routes: [
      ApiRoute.get('/users', response: {'users': [{'id': 1}]}),
    ]),
    ApiScenario(name: 'empty', routes: [
      ApiRoute.get('/users', response: {'users': []}),
    ]),
  ],
  initialScenario: 'success',
  fallback: ApiScenarioFallback.throwError,
);
final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'))
  ..interceptors.add(ApiScenarioDioInterceptor(controller));

MaterialApp(
  home: ApiScenarioDebugPanel(
    controller: controller,
    child: Scaffold(
      appBar: AppBar(title: const Text('Scenario demo')),
      body: Center(
        child: ElevatedButton(
          onPressed: () async {
            final response = await dio.get('/users');
            debugPrint('${response.data}');
          },
          child: const Text('Load users'),
        ),
      ),
    ),
  ),
)
```

The same `controller` must be passed to the panel and the Dio interceptor (or `ApiScenarioHttpClient`). Selecting a chip calls `setScenario` immediately. Hiding the panel only hides its UI; it does not disable interception. The default `passThrough` fallback sends unmatched requests to the real client. Use `throwError` as above to prevent unmatched requests from reaching the network during tests.

The panel is hidden in release mode by default, but hiding the panel is not a transport safety boundary. Construct the controller and install the interceptor/client only inside `if (kDebugMode) { ... }` to exclude scenario interception from release builds. `rejectActivationInRelease` is an opt-in backstop, not a replacement for guarding setup.

See [`example/`](example/) for a runnable app. Core matching, failure, and lifecycle behavior are documented in the core package README.
