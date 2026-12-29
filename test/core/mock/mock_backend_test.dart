import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quizly_mobile/core/api_client.dart';
import 'package:quizly_mobile/core/api_exception.dart';
import 'package:quizly_mobile/core/mock/mock_backend.dart';
import 'package:quizly_mobile/core/mock/mock_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late MockBackend backend;
  late ApiClient api;
  String? token;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    backend = MockBackend(prefs, latency: Duration.zero, random: Random(1));
    token = null;
    api = ApiClient(baseUrl: 'https://mock.quizly.invalid', readToken: () async => token, httpClient: backend.client);
  });

  Future<void> signIn() async {
    final json = await api.post('/session', body: {'email_address': 'demo@quizly.app', 'password': 'password123'});
    token = json['token'] as String;
  }

  String correctAnswer(int sessionId, int index) {
    final state = jsonDecode(prefs.getString('mock.backend')!) as Map<String, dynamic>;
    return state['sessions']['$sessionId']['questions'][index]['correct_answer'] as String;
  }

  group('auth', () {
    test('accepts any email with an 8+ character password', () async {
      final json = await api.post('/session', body: {'email_address': 'Me@Example.com', 'password': 'password123'});
      expect(json['token'], startsWith('mock-'));
      expect(json['user']['email_address'], 'me@example.com');
    });

    test('rejects a short password with 401 invalid_credentials', () async {
      await expectLater(
        api.post('/session', body: {'email_address': 'me@example.com', 'password': 'short'}),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'invalid_credentials')),
      );
    });

    test('returns field errors on invalid registration', () async {
      await expectLater(
        api.post('/registration', body: {'email_address': 'x@y.z', 'password': 'password123', 'password_confirmation': 'nope'}),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'status', 422)
            .having((e) => e.body['error']['fields'], 'fields', contains('password_confirmation'))),
      );
    });

    test('requires a token and revokes it on logout', () async {
      await expectLater(api.get('/me'), throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)));
      await signIn();
      expect((await api.get('/me'))['user']['username'], 'demo');

      await api.delete('/session');
      await expectLater(api.get('/me'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'unauthorized')));
    });
  });

  group('decks', () {
    setUp(signIn);

    test('splits my decks and explore decks', () async {
      final mine = await api.get('/decks', query: {'scope': 'mine'});
      final explore = await api.get('/decks', query: {'scope': 'explore'});

      expect((mine['decks'] as List).map((d) => d['name']), ['European capitals', 'Spanish basics', 'Draft deck']);
      expect((explore['decks'] as List).every((d) => d['owned'] == false), isTrue);
      expect(explore['meta'], {'page': 1, 'next_page': null, 'count': 3});
    });

    test('searches by name', () async {
      final json = await api.get('/decks', query: {'scope': 'mine', 'q': 'spanish'});
      expect((json['decks'] as List).single['name'], 'Spanish basics');
    });
  });

  group('test sessions', () {
    setUp(signIn);

    test('starts with all cards as questions and hides correct answers', () async {
      final session = (await api.post('/decks/1/test_sessions'))['test_session'] as Map<String, dynamic>;

      expect(session['questions_total'], 8);
      expect((session['questions'] as List).map((q) => q['index']), List.generate(8, (i) => i));
      expect((session['questions'] as List).any((q) => (q as Map).containsKey('correct_answer')), isFalse);
      expect(correctAnswer(session['id'] as int, 0), isNotEmpty);
    });

    test('resumes the unfinished session and restarts on request', () async {
      final first = (await api.post('/decks/1/test_sessions'))['test_session']['id'];
      final resumed = (await api.post('/decks/1/test_sessions'))['test_session']['id'];
      final restarted = (await api.post('/decks/1/test_sessions', body: {'restart': true}))['test_session']['id'];

      expect(resumed, first);
      expect(restarted, isNot(first));
    });

    test('requires the password for a locked deck', () async {
      await expectLater(api.post('/decks/6/test_sessions'),
          throwsA(isA<ApiException>().having((e) => e.isLocked, 'locked', isTrue)));
      final json = await api.post('/decks/6/test_sessions', body: {'password': 'quizly123'});
      expect(json['test_session']['questions_total'], 4);
    });

    test('rejects an empty deck with 422 empty_deck', () async {
      await expectLater(api.post('/decks/3/test_sessions'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'empty_deck')));
    });

    test('grades answers, rejects replays with 409, and finishes', () async {
      final session = (await api.post('/decks/2/test_sessions'))['test_session'] as Map<String, dynamic>;
      final id = session['id'] as int;
      final total = session['questions_total'] as int;

      final first = await api.post('/test_sessions/$id/answers', body: {'answer': correctAnswer(id, 0), 'question_index': 0});
      expect(first['correct'], isTrue);
      expect(first['test_session']['score'], 1);

      await expectLater(
        api.post('/test_sessions/$id/answers', body: {'answer': correctAnswer(id, 0), 'question_index': 0}),
        throwsA(isA<ApiException>()
            .having((e) => e.isConflict, 'conflict', isTrue)
            .having((e) => e.body['test_session']['score'], 'score', 1)),
      );

      Map<String, dynamic> last = first;
      for (var i = 1; i < total; i++) {
        last = await api.post('/test_sessions/$id/answers', body: {'answer': 'wrong', 'question_index': i});
      }
      expect(last['test_session']['finished'], isTrue);
      expect(last['test_session']['accuracy'], (100 / total).round());
    });

    test('throws NetworkException while simulating offline', () async {
      backend.offline = true;
      await expectLater(api.get('/decks'), throwsA(isA<NetworkException>()));
    });
  });

  group('question generation (mirrors Quizly QuestionEngine)', () {
    List<String> typesFor(int cardCount) {
      final deck = MockDeck(id: 99, name: 'x', description: '', cards: [for (var i = 0; i < cardCount; i++) ('f$i', 'b$i')]);
      return [for (var run = 0; run < 30; run++) ...backend.generateQuestions(deck).map((q) => q['type'] as String)];
    }

    test('uses only written and true/false with fewer than 4 cards', () {
      expect(typesFor(3).toSet(), everyElement(isIn(['written', 'true_false'])));
    });

    test('uses only written with a single card', () {
      expect(typesFor(1).toSet(), {'written'});
    });

    test('caps a quiz at 20 questions', () {
      final deck = MockDeck(id: 98, name: 'x', description: '', cards: [for (var i = 0; i < 25; i++) ('f$i', 'b$i')]);
      expect(backend.generateQuestions(deck).length, 20);
    });
  });

  group('checkAnswer', () {
    test('written ignores case and extra spaces', () {
      expect(MockBackend.checkAnswer({'type': 'written', 'correct_answer': 'New  York'}, ' new york '), isTrue);
    });

    test('matching compares all pairs', () {
      final q = {'type': 'matching', 'correct_answer': '{"1":"a","2":"b"}'};
      expect(MockBackend.checkAnswer(q, '{"2":"b","1":"a"}'), isTrue);
      expect(MockBackend.checkAnswer(q, '{"1":"b","2":"a"}'), isFalse);
      expect(MockBackend.checkAnswer(q, 'not json'), isFalse);
    });

    test('choices must match exactly after trimming', () {
      expect(MockBackend.checkAnswer({'type': 'true_false', 'correct_answer': 'true'}, 'true'), isTrue);
      expect(MockBackend.checkAnswer({'type': 'multiple_choice', 'correct_answer': 'Paris'}, 'paris'), isFalse);
    });
  });
}
