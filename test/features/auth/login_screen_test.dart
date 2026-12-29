import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quizly_mobile/app.dart';
import 'package:quizly_mobile/core/providers.dart';
import 'package:quizly_mobile/core/token_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_api.dart';

void main() {
  late FakeApi api;
  late TokenStorage tokens;

  Future<void> pumpApp(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(tokens),
        apiClientProvider.overrideWithValue(api.client()),
      ],
      child: const QuizlyApp(),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    tokens = TokenStorage();
    api = FakeApi()..token = null;
    api.on('GET', '/api/v1/decks', (_) => FakeApi.json({'decks': [], 'meta': {'page': 1, 'next_page': null}}));
  });

  testWidgets('shows the server error for wrong credentials', (tester) async {
    api.on('POST', '/api/v1/session',
        (_) => FakeApi.json({'error': {'code': 'invalid_credentials', 'message': 'Try another email address or password.'}}, 401));
    await pumpApp(tester);

    await tester.enterText(find.byKey(const Key('email')), 'me@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'password123');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Try another email address or password.'), findsOneWidget);
  });

  testWidgets('stores the token securely and opens the deck list after login', (tester) async {
    api.on('POST', '/api/v1/session', (_) => FakeApi.json({
          'token': 'abc',
          'user': {'id': 1, 'email_address': 'me@example.com', 'username': 'me', 'display_name': 'Me'},
        }, 201));
    await pumpApp(tester);

    await tester.enterText(find.byKey(const Key('email')), 'me@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'password123');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(await tokens.read(), 'abc');
    expect(await const FlutterSecureStorage().read(key: 'quizly.api_token'), 'abc');
    expect(find.text('My decks'), findsOneWidget);
  });

  testWidgets('validates the form before calling the API', (tester) async {
    await pumpApp(tester);
    await tester.enterText(find.byKey(const Key('email')), '');

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(api.requests, isEmpty);
  });
}
