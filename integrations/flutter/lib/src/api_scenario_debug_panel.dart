import 'package:flutter/foundation.dart';
// Keep this import to support the package's Flutter 3.19 minimum version.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_api_scenarios/flutter_api_scenarios.dart';

/// Adds a debug-only floating control that opens the scenario selector and log.
///
/// This widget is inert in release builds unless [showInRelease] is explicitly
/// set. Prefer leaving that option false and also guard engine construction.
class ApiScenarioDebugPanel extends StatefulWidget {
  const ApiScenarioDebugPanel({
    super.key,
    required this.controller,
    required this.child,
    this.showInRelease = false,
    this.buttonAlignment = Alignment.bottomRight,
  });

  final ApiScenarioController controller;
  final Widget child;
  final bool showInRelease;
  final Alignment buttonAlignment;

  @override
  State<ApiScenarioDebugPanel> createState() => ApiScenarioDebugPanelState();
}

/// State API for opening the panel from an application-owned [GlobalKey].
class ApiScenarioDebugPanelState extends State<ApiScenarioDebugPanel> {
  void open() => _showPanel();

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode && !widget.showInRelease) return widget.child;
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        Align(
          alignment: widget.buttonAlignment,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FloatingActionButton.small(
                heroTag: 'api-scenario-panel',
                tooltip: 'API scenarios',
                onPressed: _showPanel,
                child: const Icon(Icons.science_outlined),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showPanel() {
    if (!kDebugMode && !widget.showInRelease) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ScenarioSheet(controller: widget.controller),
    );
  }
}

class _ScenarioSheet extends StatelessWidget {
  const _ScenarioSheet({required this.controller});
  final ApiScenarioController controller;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: Column(
            children: [
              StreamBuilder<String>(
                stream: controller.scenarioStream,
                initialData: controller.activeScenario,
                builder: (context, snapshot) => ListTile(
                  title: const Text(
                    'API scenarios',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('Active: ${snapshot.data}'),
                  trailing: IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
              StreamBuilder<String>(
                stream: controller.scenarioStream,
                initialData: controller.activeScenario,
                builder: (context, snapshot) => SizedBox(
                  height: 64,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: controller.scenarios
                        .map(
                          (scenario) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              label: Text(scenario.name),
                              selected: scenario.name == snapshot.data,
                              onSelected: (_) =>
                                  controller.setScenario(scenario.name),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('Recent requests'),
                trailing: TextButton.icon(
                  onPressed: controller.clearLogs,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Clear'),
                ),
              ),
              Expanded(
                child: StreamBuilder<List<ApiScenarioLogEntry>>(
                  stream: controller.logsStream,
                  initialData: controller.logs,
                  builder: (context, snapshot) {
                    final logs = snapshot.data ?? const <ApiScenarioLogEntry>[];
                    if (logs.isEmpty) {
                      return const Center(
                          child: Text('No requests recorded yet.'));
                    }
                    return ListView.builder(
                      itemCount: logs.length,
                      itemBuilder: (context, index) {
                        final entry = logs[logs.length - index - 1];
                        final label = entry.failure?.name ??
                            (entry.statusCode == null
                                ? 'pass-through'
                                : '${entry.statusCode}');
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            entry.mocked ? Icons.bolt : Icons.swap_horiz,
                            color: entry.mocked
                                ? Theme.of(context).colorScheme.primary
                                : null,
                          ),
                          title: Text(
                            '${entry.method} ${entry.path}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${entry.scenario} · ${entry.duration.inMilliseconds} ms',
                          ),
                          trailing: Text(label),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
}
