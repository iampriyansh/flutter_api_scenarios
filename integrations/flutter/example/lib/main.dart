import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_dio.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios_http.dart';
import 'package:flutter_api_scenarios_flutter/flutter_api_scenarios_flutter.dart';
import 'package:http/http.dart' as http;

void main() => runApp(const ScenarioExampleApp());

class ScenarioExampleApp extends StatefulWidget {
  const ScenarioExampleApp({super.key});

  @override
  State<ScenarioExampleApp> createState() => _ScenarioExampleAppState();
}

class _ScenarioExampleAppState extends State<ScenarioExampleApp> {
  ApiScenarioController? _controller;
  Dio? _dio;
  ApiScenarioHttpClient? _httpClient;
  String _result = 'Choose a scenario, then make a request.';

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      final controller = ApiScenarioController(
        scenarios: [
          ApiScenario(name: 'success', routes: [
            ApiRoute.get('/users', response: {
              'users': [
                {'id': 1, 'name': 'Asha'}
              ]
            }),
          ]),
          ApiScenario(name: 'empty', routes: [
            ApiRoute.get('/users', response: {'users': []}),
          ]),
          ApiScenario(name: 'unauthorized', routes: [
            ApiRoute.get('/users',
                statusCode: 401, response: {'error': 'unauthorized'}),
          ]),
          ApiScenario(name: 'timeout', routes: [
            ApiRoute(
                method: 'GET',
                path: '/users',
                failure: ApiScenarioFailure.timeout),
          ]),
        ],
        initialScenario: 'success',
        fallback: ApiScenarioFallback.throwError,
        rejectActivationInRelease: true,
      );
      _controller = controller;
      _dio = Dio(BaseOptions(baseUrl: 'https://api.example.test'))
        ..interceptors.add(ApiScenarioDioInterceptor(controller));
      _httpClient = ApiScenarioHttpClient(
        controller,
        innerClient: http.Client(),
      );
    }
  }

  @override
  void dispose() {
    _httpClient?.close();
    _dio?.close(force: true);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _requestWithDio() async {
    try {
      final response = await _dio!.get<dynamic>('/users');
      setState(() => _result = 'Dio ${response.statusCode}: ${response.data}');
    } on DioException catch (error) {
      setState(() => _result = 'Dio ${error.type}: ${error.message}');
    }
  }

  Future<void> _requestWithHttp() async {
    try {
      final response = await _httpClient!.get(
        Uri.parse('https://api.example.test/users'),
      );
      setState(() => _result = 'http ${response.statusCode}: ${response.body}');
    } on ApiScenarioException catch (error) {
      setState(() => _result = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('API scenario example')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_result, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                Wrap(spacing: 12, children: [
                  ElevatedButton(
                      onPressed: controller == null ? null : _requestWithDio,
                      child: const Text('Request with Dio')),
                  ElevatedButton(
                      onPressed: controller == null ? null : _requestWithHttp,
                      child: const Text('Request with package:http')),
                ]),
              ],
            ),
          ),
        ),
      ),
      builder: (context, child) {
        if (controller == null) return child!;
        return ApiScenarioDebugPanel(controller: controller, child: child!);
      },
    );
  }
}
