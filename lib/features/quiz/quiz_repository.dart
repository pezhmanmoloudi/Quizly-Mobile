import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/api_exception.dart';
import 'quiz_models.dart';

class QuizRepository {
  QuizRepository(this._api, this._prefs);

  final ApiClient _api;
  final SharedPreferences _prefs;

  Future<TestSession> start(int deckId, {bool restart = false, String? password}) async {
    try {
      final json = await _api.post('/decks/$deckId/test_sessions', body: {
        if (restart) 'restart': true,
        'password': ?password,
      });
      final session = TestSession.fromJson(json['test_session'] as Map<String, dynamic>);
      await _activate(session);
      return session;
    } on NetworkException {
      final cached = restart ? null : cachedSessionForDeck(deckId);
      if (cached == null || (cached.finished && loadPending(cached.id).isEmpty)) rethrow;
      return cached;
    }
  }

  Future<AnswerResult> submit(int sessionId, PendingAnswer answer) async {
    try {
      final json = await _api.post('/test_sessions/$sessionId/answers', body: answer.toJson());
      return AnswerResult(
        state: json['test_session'] as Map<String, dynamic>,
        correct: json['correct'] as bool?,
        correctAnswer: json['correct_answer']?.toString(),
      );
    } on ApiException catch (e) {
      final state = e.body['test_session'];
      if (!e.isConflict || state is! Map<String, dynamic>) rethrow;
      return AnswerResult(state: state, outOfSync: true);
    }
  }

  TestSession? cachedSessionForDeck(int deckId) {
    final id = _prefs.getInt('quiz.active.$deckId');
    final raw = id == null ? null : _prefs.getString('quiz.session.$id');
    return raw == null ? null : TestSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveSession(TestSession session) =>
      _prefs.setString('quiz.session.${session.id}', jsonEncode(session.raw));

  List<PendingAnswer> loadPending(int sessionId) {
    final raw = _prefs.getString('quiz.pending.$sessionId');
    if (raw == null) return const [];
    return (jsonDecode(raw) as List).map((e) => PendingAnswer.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> savePending(int sessionId, List<PendingAnswer> pending) => pending.isEmpty
      ? _prefs.remove('quiz.pending.$sessionId')
      : _prefs.setString('quiz.pending.$sessionId', jsonEncode(pending.map((p) => p.toJson()).toList()));

  Future<void> _activate(TestSession session) async {
    final key = 'quiz.active.${session.deckId}';
    final previous = _prefs.getInt(key);
    if (previous != null && previous != session.id) {
      await _prefs.remove('quiz.session.$previous');
      await _prefs.remove('quiz.pending.$previous');
    }
    await _prefs.setInt(key, session.id);
    await saveSession(session);
  }
}
