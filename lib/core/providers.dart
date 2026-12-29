import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/auth/auth_controller.dart';
import 'api_client.dart';
import 'config.dart';
import 'mock/mock_backend.dart';
import 'token_storage.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Override sharedPreferencesProvider in main()'),
);

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());

final mockBackendProvider = Provider<MockBackend>((ref) => MockBackend(ref.watch(sharedPreferencesProvider)));

final simulateOfflineProvider = NotifierProvider<SimulateOffline, bool>(SimulateOffline.new);

class SimulateOffline extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() {
    state = !state;
    ref.read(mockBackendProvider).offline = state;
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final tokens = ref.watch(tokenStorageProvider);
  return ApiClient(
    baseUrl: AppConfig.isMock ? 'https://mock.quizly.invalid' : AppConfig.apiBaseUrl,
    readToken: tokens.read,
    httpClient: AppConfig.isMock ? ref.watch(mockBackendProvider).client : null,
    onUnauthorized: () => ref.read(authControllerProvider.notifier).handleUnauthorized(),
  );
});
