import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizly_mobile/core/api_exception.dart';
import 'package:quizly_mobile/core/providers.dart';
import 'package:quizly_mobile/features/quiz/quiz_controller.dart';
import 'package:quizly_mobile/features/quiz/quiz_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_api.dart';

void main() {
  late FakeApi api;
  late SharedPreferences prefs;
  late ProviderContainer container;
  var serverIndex = 0;
  var serverScore = 0;

  QuizController controller() => container.read(quizControllerProvider(1).notifier);
  QuizState state() => container.read(quizControllerProvider(1));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    api = FakeApi();
    serverIndex = 0;
    serverScore = 0;
    api.on('POST', '/api/v1/decks/1/test_sessions',
        (_) => FakeApi.json({'test_session': sessionJson(currentIndex: serverIndex, score: serverScore)}, 201));
    api.on('POST', '/api/v1/test_sessions/7/answers', (request) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['question_index'] != serverIndex) {
        return FakeApi.json({
          'error': {'code': 'out_of_sync', 'message': 'Already recorded'},
          'test_session': stateJson(serverIndex, serverScore),
        }, 409);
      }
      final correct = body['answer'] == 'A${body['question_index']}';
      if (correct) serverScore++;
      serverIndex++;
      return FakeApi.json({
        'correct': correct,
        'correct_answer': 'A${body['question_index']}',
        'test_session': stateJson(serverIndex, serverScore),
      });
    });

    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(api.client()),
      ],
    );
    container.listen(quizControllerProvider(1), (_, _) {});
  });

  tearDown(() => container.dispose());

  test('grades an online answer and shows feedback', () async {
    await controller().start();
    await controller().answer('A0');

    expect(state().feedback?.correct, isTrue);
    expect(state().localIndex, 1);
    expect(state().session?.score, 1);
  });

  test('queues the answer offline, persists it, and keeps going', () async {
    await controller().start();
    api.offline = true;

    await controller().answer('A0');

    expect(state().feedback?.queued, isTrue);
    expect(state().localIndex, 1);
    expect(state().pending.single.questionIndex, 0);
    expect(prefs.getString('quiz.pending.7'), contains('A0'));
    expect(state().notice, QuizController.offlineNotice);
  });

  test('syncs queued answers in order once back online', () async {
    await controller().start();
    api.offline = true;
    await controller().answer('A0');
    controller().next();
    await controller().answer('wrong');

    api.offline = false;
    await controller().sync();

    expect(state().pending, isEmpty);
    expect(prefs.getString('quiz.pending.7'), isNull);
    expect(state().session?.currentIndex, 2);
    expect(state().session?.score, 1);
    expect(state().localIndex, 2);
  });

  test('drops a queued answer the server already recorded (409) without double scoring', () async {
    await controller().start();
    api.offline = true;
    await controller().answer('A0');
    serverIndex = 1;
    serverScore = 1;

    api.offline = false;
    await controller().sync();

    expect(state().pending, isEmpty);
    expect(state().session?.score, 1);
  });

  test('resumes from the cached session and pending answers when offline at start', () async {
    await controller().start();
    api.offline = true;
    await controller().answer('A0');

    container.invalidate(quizControllerProvider(1));
    container.listen(quizControllerProvider(1), (_, _) {});
    await controller().start();

    expect(state().session?.id, 7);
    expect(state().localIndex, 1);
    expect(state().pending.length, 1);
  });

  test('shows the start error when offline with nothing cached', () async {
    api.offline = true;
    await controller().start();

    expect(state().error, isA<NetworkException>());
  });

  test('finishes after the last answer', () async {
    await controller().start();
    for (var i = 0; i < 3; i++) {
      await controller().answer('A$i');
      controller().next();
    }

    expect(state().isComplete, isTrue);
    expect(state().session?.finished, isTrue);
    expect(state().session?.score, 3);
  });

  test('formats a matching correct answer with term names', () {
    const question = Question(
      index: 0,
      type: QuestionType.matching,
      prompt: 'Match',
      terms: [MatchItem('91', 'Spain'), MatchItem('90', 'France')],
    );

    expect(
      QuizController.readableAnswer(question, '{"91":"Madrid","90":"Paris"}'),
      'Spain → Madrid\nFrance → Paris',
    );
  });
}
