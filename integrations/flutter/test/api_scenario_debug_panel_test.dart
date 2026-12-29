// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';
import 'package:flutter_api_scenarios_flutter/flutter_api_scenarios_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('panel switches the scenario on its shared controller',
      (tester) async {
    final controller = ApiScenarioController(
      scenarios: [
        ApiScenario(name: 'success', routes: const []),
        ApiScenario(name: 'empty', routes: const []),
      ],
      initialScenario: 'success',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(
      home: ApiScenarioDebugPanel(
        controller: controller,
        child: const Scaffold(body: Text('Application')),
      ),
    ));
    expect(find.text('Application'), findsOneWidget);
    await tester.tap(find.byTooltip('API scenarios'));
    await tester.pumpAndSettle();
    expect(find.text('Active: success'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'empty'));
    await tester.pumpAndSettle();
    expect(controller.activeScenario, 'empty');
    expect(find.text('Active: empty'), findsOneWidget);
  });
}
