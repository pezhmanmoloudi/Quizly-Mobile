import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quizly_mobile/app.dart';
import 'package:quizly_mobile/core/mock/mock_backend.dart';
import 'package:quizly_mobile/core/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('demo mode: sign in, open a deck, answer offline, then sync', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        mockBackendProvider.overrideWithValue(MockBackend(prefs, latency: Duration.zero, random: Random(2))),
      ],
      child: const QuizlyApp(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Demo mode'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('European capitals'), findsOneWidget);
    await tester.tap(find.text('Spanish basics'));
    await tester.pumpAndSettle();
    expect(find.text('Question 1 of 6'), findsOneWidget);

    await tester.tap(find.byKey(const Key('simulate-offline')));
    await tester.pump();
    expect(find.byType(OutlinedButton), findsNWidgets(4));
    await tester.tap(find.byType(OutlinedButton).first);
    await tester.pumpAndSettle();

    expect(find.text('Saved offline'), findsOneWidget);
    expect(find.text('Retry (1)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('simulate-offline')));
    await tester.tap(find.text('Retry (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Retry ('), findsNothing);
  });
}
