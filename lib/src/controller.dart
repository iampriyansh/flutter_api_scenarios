import 'dart:async';

import 'model.dart';

/// Controls the active scenario and resolves requests without depending on a client.
class ApiScenarioController {
  ApiScenarioController({
    required List<ApiScenario> scenarios,
    required String initialScenario,
    this.fallback = ApiScenarioFallback.passThrough,
    this.fallbackResponse,
    this.maxLogEntries = 100,
    this.rejectActivationInRelease = false,
    bool Function()? isReleaseMode,
  })  : scenarios = List.unmodifiable(scenarios),
        _isReleaseMode = isReleaseMode ??
            (() => const bool.fromEnvironment('dart.vm.product')) {
    if (maxLogEntries < 1) {
      throw ArgumentError.value(maxLogEntries, 'maxLogEntries');
    }
    final names = this.scenarios.map((scenario) => scenario.name).toList();
    if (names.toSet().length != names.length) {
      throw ArgumentError('Scenario names must be unique.');
    }
    if (this.scenarios.isEmpty) {
      throw ArgumentError('At least one scenario is required.');
    }
    if (fallback == ApiScenarioFallback.mockResponse &&
        fallbackResponse == null) {
      throw ArgumentError(
        'fallbackResponse is required for mockResponse fallback.',
      );
    }
    if (!names.contains(initialScenario)) {
      throw ArgumentError.value(
        initialScenario,
        'initialScenario',
        'No scenario with this name exists.',
      );
    }
    _activeScenario = initialScenario;
    _checkReleaseGuard();
  }

  final List<ApiScenario> scenarios;
  final ApiScenarioFallback fallback;
  final ApiScenarioResponse? fallbackResponse;
  final int maxLogEntries;
  final bool rejectActivationInRelease;
  final bool Function() _isReleaseMode;
  final StreamController<List<ApiScenarioLogEntry>> _logsController =
      StreamController<List<ApiScenarioLogEntry>>.broadcast();
  final StreamController<String> _scenarioController =
      StreamController<String>.broadcast();
  final List<ApiScenarioLogEntry> _logs = [];
  late String _activeScenario;

  String get activeScenario => _activeScenario;
  List<ApiScenarioLogEntry> get logs => List.unmodifiable(_logs);
  Stream<List<ApiScenarioLogEntry>> get logsStream => _logsController.stream;
  Stream<String> get scenarioStream => _scenarioController.stream;
  List<String> get scenarioNames =>
      scenarios.map((scenario) => scenario.name).toList(growable: false);

  void setScenario(String name) {
    _checkReleaseGuard();
    if (!scenarioNames.contains(name)) {
      throw ArgumentError.value(name, 'name', 'Unknown scenario.');
    }
    _activeScenario = name;
    if (!_scenarioController.isClosed) _scenarioController.add(name);
  }

  void clearLogs() {
    _logs.clear();
    _notifyLogs();
  }

  /// Returns null only when explicit [ApiScenarioFallback.passThrough] is active.
  Future<ApiScenarioResponse?> resolve(ApiScenarioRequest request) async {
    final started = DateTime.now();
    final scenarioName = _activeScenario;
    final scenario = scenarios.firstWhere((item) => item.name == scenarioName);
    ApiRoute? route;
    for (final candidate in scenario.routes) {
      if (candidate.matches(request)) {
        route = candidate;
        break;
      }
    }
    if (route == null) {
      switch (fallback) {
        case ApiScenarioFallback.passThrough:
          _record(request, scenarioName, null, started, mocked: false);
          return null;
        case ApiScenarioFallback.throwError:
          final error = ApiScenarioException(
            'No scenario route matched ${request.method.toUpperCase()} ${request.uri} '
            'in "$scenarioName". Add a route or select a different fallback policy.',
          );
          _record(request, scenarioName, null, started, mocked: true);
          throw error;
        case ApiScenarioFallback.mockResponse:
          final response = fallbackResponse!;
          _record(
            request,
            scenarioName,
            response.statusCode,
            started,
            mocked: true,
          );
          return response;
      }
    }
    if (route.failure case final failure?) {
      if (route.delay > Duration.zero) await Future<void>.delayed(route.delay);
      _record(
        request,
        scenarioName,
        null,
        started,
        mocked: true,
        failure: failure,
      );
      throw ApiScenarioException(
        'Scenario "$scenarioName" simulated a ${failure.name} failure for '
        '${request.method.toUpperCase()} ${request.uri}.',
        failure: failure,
      );
    }
    if (route.delay > Duration.zero) await Future<void>.delayed(route.delay);
    final body = route.responseBuilder == null
        ? route.response
        : await route.responseBuilder!(request);
    final response = ApiScenarioResponse(
      body: body,
      statusCode: route.statusCode,
      headers: route.headers,
    );
    _record(request, scenarioName, response.statusCode, started, mocked: true);
    return response;
  }

  void _checkReleaseGuard() {
    if (rejectActivationInRelease && _isReleaseMode()) {
      throw StateError(
        'API scenarios are disabled in release mode. Remove the scenario integration '
        'or disable rejectActivationInRelease only in a trusted development build.',
      );
    }
  }

  void _record(
    ApiScenarioRequest request,
    String scenario,
    int? status,
    DateTime started, {
    required bool mocked,
    ApiScenarioFailure? failure,
  }) {
    _logs.add(
      ApiScenarioLogEntry(
        scenario: scenario,
        method: request.method.toUpperCase(),
        path: request.uri.path.isEmpty ? '/' : request.uri.path,
        statusCode: status,
        duration: DateTime.now().difference(started),
        mocked: mocked,
        failure: failure,
      ),
    );
    if (_logs.length > maxLogEntries) {
      _logs.removeRange(0, _logs.length - maxLogEntries);
    }
    _notifyLogs();
  }

  void _notifyLogs() {
    if (!_logsController.isClosed) _logsController.add(logs);
  }

  /// Closes the log stream. The controller cannot be used afterward for listening.
  Future<void> dispose() async {
    await _logsController.close();
    await _scenarioController.close();
  }
}
