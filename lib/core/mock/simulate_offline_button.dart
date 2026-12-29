import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../providers.dart';

class SimulateOfflineButton extends ConsumerWidget {
  const SimulateOfflineButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!AppConfig.isMock) return const SizedBox.shrink();
    return IconButton(
      key: const Key('simulate-offline'),
      tooltip: 'Simulate offline',
      isSelected: ref.watch(simulateOfflineProvider),
      icon: const Icon(Icons.wifi),
      selectedIcon: const Icon(Icons.wifi_off),
      onPressed: () => ref.read(simulateOfflineProvider.notifier).toggle(),
    );
  }
}
