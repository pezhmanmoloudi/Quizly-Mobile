import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mock_data.dart';

class MockBackend {
  MockBackend(this._prefs, {this.latency = const Duration(milliseconds: 250), Random? random})
      : _random = random ?? Random();

  static const maxQuestions = 20;
  static const perPage = 20;
  static const _stateKey = 'mock.backend';

  final SharedPreferences _prefs;
  final Duration latency;
  final Random _random;
  bool offline = false;

  http.Client get client => MockClient(_handle);

  Future<http.Response> _handle(http.Request request) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (offline) throw const SocketException('Simulated offline');

    final path = request.url.path.replaceFirst('/api/v1', '');
    final body = request.body.isEmpty ? <String, dynamic>{} : jsonDecode(request.body) as Map<String, dynamic>;
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    final route = '${request.method} ${segments.map((s) => int.tryParse(s) == null ? s : ':id').join('/')}';

    if (route == 'POST session') return _login(body);
    if (route == 'POST registration') return _register(body);

    final state = _load();
    final userId = _userIdFor(state, request.headers['Authorization']);
    if (userId == null) return _error(401, 'unauthorized', 'Sign in to continue.');
    final user = (state['users'] as Map)['$userId'] as Map<String, dynamic>;
    int id(int i) => int.parse(segments[i]);

    return switch (route) {
      'DELETE session' => _logout(state, request.headers['Authorization']!),
      'GET me' => _json({'user': _userJson(user)}),
      'GET decks' => _decks(user, request.url.queryParameters),
      'GET decks/:id' => _deck(user, id(1)),
      'POST decks/:id/test_sessions' => _startSession(state, user, id(1), body),
      'GET test_sessions/:id' => _showSession(state, userId, id(1)),
      'POST test_sessions/:id/answers' => _answer(state, userId, id(1), body),
      _ => _error(404, 'not_found', 'This item could not be found.'),
    };
  }

  http.Response _login(Map<String, dynamic> body) {
    final email = body['email_address']?.toString().trim().toLowerCase() ?? '';
    final password = body['password']?.toString() ?? '';
    if (!email.contains('@') || password.length < 8) {
      return _error(401, 'invalid_credentials', 'Try another email address or password.');
    }
    return _issueToken(email, 201);
  }

  http.Response _register(Map<String, dynamic> body) {
    final password = body['password']?.toString() ?? '';
    final errors = <String, List<String>>{
      if (!(body['email_address']?.toString().contains('@') ?? false)) 'email_address': ['is invalid'],
      if (password.length < 8) 'password': ['is too short (minimum is 8 characters)'],
      if (body['password_confirmation'] != password) 'password_confirmation': ["doesn't match Password"],
    };
    if (errors.isNotEmpty) {
      final message = errors.entries.map((e) => '${e.key.replaceAll('_', ' ')} ${e.value.first}').join(', ');
      return _json({
        'error': {'code': 'validation_failed', 'message': message, 'fields': errors},
      }, 422);
    }
    return _issueToken(body['email_address'].toString().trim().toLowerCase(), 201);
  }

  http.Response _issueToken(String email, int status) {
    final state = _load();
    final users = (state['users'] as Map).cast<String, dynamic>();
    var user = users.values.cast<Map<String, dynamic>>().where((u) => u['email_address'] == email).firstOrNull;
    if (user == null) {
      final id = users.length + 1;
      final username = email.split('@').first.replaceAll(RegExp(r'[^a-z0-9_]'), '_');
      user = {'id': id, 'email_address': email, 'username': username, 'display_name': _capitalize(username)};
      users['$id'] = user;
    }
    final token = 'mock-${user['id']}-${_random.nextInt(1 << 32).toRadixString(16)}';
    (state['tokens'] as Map)[token] = user['id'];
    _save(state);
    return _json({'token': token, 'user': _userJson(user)}, status);
  }

  http.Response _logout(Map<String, dynamic> state, String header) {
    (state['tokens'] as Map).remove(header.replaceFirst('Bearer ', ''));
    _save(state);
    return http.Response('', 204);
  }

  http.Response _decks(Map<String, dynamic> user, Map<String, String> query) {
    final explore = query['scope'] == 'explore';
    final q = (query['q'] ?? '').toLowerCase().trim();
    final page = int.tryParse(query['page'] ?? '') ?? 1;
    final matches = mockDecks
        .where((d) => explore ? (!d.ownedByViewer && d.cards.isNotEmpty) : d.ownedByViewer)
        .where((d) => q.isEmpty || d.name.toLowerCase().contains(q) || d.description.toLowerCase().contains(q))
        .toList();
    final pageItems = matches.skip((page - 1) * perPage).take(perPage);
    return _json({
      'decks': pageItems.map((d) => _deckJson(d, user)).toList(),
      'meta': {'page': page, 'next_page': page * perPage < matches.length ? page + 1 : null, 'count': matches.length},
    });
  }

  http.Response _deck(Map<String, dynamic> user, int deckId) {
    final deck = _findDeck(deckId);
    return deck == null ? _notFound() : _json({'deck': _deckJson(deck, user)});
  }

  http.Response _startSession(Map<String, dynamic> state, Map<String, dynamic> user, int deckId, Map<String, dynamic> body) {
    final deck = _findDeck(deckId);
    if (deck == null) return _notFound();
    if (deck.password != null && body['password'] != deck.password) {
      return _error(423, 'locked', 'This deck is password-protected. Enter its password to continue.');
    }
    if (deck.cards.isEmpty) return _error(422, 'empty_deck', 'Add flashcards to this deck before taking a test.');

    final sessions = (state['sessions'] as Map).cast<String, dynamic>();
    if (body['restart'] != true) {
      final existing = sessions.values.cast<Map<String, dynamic>>().where((s) =>
          s['user_id'] == user['id'] && s['deck_id'] == deckId && s['finished_at'] == null);
      if (existing.isNotEmpty) return _json({'test_session': _sessionJson(existing.last)}, 201);
    }

    final questions = generateQuestions(deck);
    final id = (state['next_session_id'] as int);
    final session = {
      'id': id,
      'user_id': user['id'],
      'deck_id': deckId,
      'current_index': 0,
      'questions_total': questions.length,
      'score': 0,
      'started_at': DateTime.now().toUtc().toIso8601String(),
      'finished_at': null,
      'questions': questions,
    };
    sessions['$id'] = session;
    state['next_session_id'] = id + 1;
    _save(state);
    return _json({'test_session': _sessionJson(session)}, 201);
  }

  http.Response _showSession(Map<String, dynamic> state, int userId, int sessionId) {
    final session = _findSession(state, userId, sessionId);
    return session == null ? _notFound() : _json({'test_session': _sessionJson(session)});
  }

  http.Response _answer(Map<String, dynamic> state, int userId, int sessionId, Map<String, dynamic> body) {
    final session = _findSession(state, userId, sessionId);
    if (session == null) return _notFound();
    if (body['question_index'] == null) {
      return _json({'error': {'code': 'bad_request', 'message': 'Some required information is missing.', 'param': 'question_index'}}, 400);
    }
    final index = session['current_index'] as int;
    final total = session['questions_total'] as int;
    if (session['finished_at'] != null || body['question_index'] != index) {
      return _json({
        'error': {'code': 'out_of_sync', 'message': 'This answer was already recorded. Your quiz has been synced.'},
        'test_session': _sessionJson(session, withQuestions: false),
      }, 409);
    }

    final question = (session['questions'] as List)[index] as Map<String, dynamic>;
    final correct = checkAnswer(question, body['answer']?.toString() ?? '');
    if (correct) session['score'] = (session['score'] as int) + 1;
    session['current_index'] = index + 1;
    if (index + 1 >= total) session['finished_at'] = DateTime.now().toUtc().toIso8601String();
    _save(state);

    return _json({
      'correct': correct,
      'correct_answer': question['correct_answer'],
      'test_session': _sessionJson(session, withQuestions: false),
    });
  }

  List<Map<String, dynamic>> generateQuestions(MockDeck deck) {
    final cards = [for (var i = 0; i < deck.cards.length; i++) (id: deck.id * 100 + i, front: deck.cards[i].$1, back: deck.cards[i].$2)];
    final pool = [...cards]..shuffle(_random);
    return pool.take(min(cards.length, maxQuestions)).map((card) {
      final types = ['multiple_choice', 'written', 'true_false', 'matching'];
      if (cards.length < 4) types.removeWhere((t) => t == 'multiple_choice' || t == 'matching');
      if (cards.length < 2) types.remove('true_false');
      final others = [...cards]..remove(card)..shuffle(_random);
      final base = {'flashcard_id': card.id, 'prompt': card.front};

      switch (types[_random.nextInt(types.length)]) {
        case 'multiple_choice':
          return {...base, 'type': 'multiple_choice', 'correct_answer': card.back,
            'options': ([card.back, ...others.take(3).map((c) => c.back)]..shuffle(_random))};
        case 'true_false':
          final truthful = _random.nextBool();
          return {...base, 'type': 'true_false', 'prompt': '${card.front} → ${truthful ? card.back : others.first.back}',
            'correct_answer': '$truthful', 'options': ['true', 'false']};
        case 'matching':
          final pairs = [card, ...others.take(3)];
          return {...base, 'type': 'matching', 'prompt': 'Match each term to its definition',
            'correct_answer': jsonEncode({for (final c in pairs) '${c.id}': c.back}),
            'options': {
              'terms': [for (final c in pairs) {'id': '${c.id}', 'text': c.front}],
              'definitions': [for (final c in pairs) {'id': '${c.id}', 'text': c.back}]..shuffle(_random),
            }};
        default:
          return {...base, 'type': 'written', 'correct_answer': card.back, 'options': <String>[]};
      }
    }).toList();
  }

  static bool checkAnswer(Map<String, dynamic> question, String answer) {
    final correct = question['correct_answer'].toString();
    String normalize(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    switch (question['type']) {
      case 'written':
        return normalize(answer) == normalize(correct);
      case 'matching':
        try {
          Map<String, String> pairs(String s) =>
              (jsonDecode(s) as Map).map((k, v) => MapEntry(k.toString(), v.toString().trim()));
          final given = pairs(answer);
          final expected = pairs(correct);
          return given.length == expected.length && expected.entries.every((e) => given[e.key] == e.value);
        } on FormatException {
          return false;
        }
      default:
        return answer.trim() == correct.trim();
    }
  }

  Map<String, dynamic> _load() {
    final raw = _prefs.getString(_stateKey);
    if (raw != null) return jsonDecode(raw) as Map<String, dynamic>;
    return {'users': <String, dynamic>{}, 'tokens': <String, dynamic>{}, 'sessions': <String, dynamic>{}, 'next_session_id': 1};
  }

  void _save(Map<String, dynamic> state) => _prefs.setString(_stateKey, jsonEncode(state));

  int? _userIdFor(Map<String, dynamic> state, String? header) {
    if (header == null || !header.startsWith('Bearer ')) return null;
    return (state['tokens'] as Map)[header.substring(7)] as int?;
  }

  MockDeck? _findDeck(int id) => mockDecks.where((d) => d.id == id).firstOrNull;

  Map<String, dynamic>? _findSession(Map<String, dynamic> state, int userId, int id) {
    final session = (state['sessions'] as Map)['$id'] as Map<String, dynamic>?;
    return session?['user_id'] == userId ? session : null;
  }

  Map<String, dynamic> _deckJson(MockDeck deck, Map<String, dynamic> user) => {
        'id': deck.id,
        'name': deck.name,
        'description': deck.description,
        'flashcards_count': deck.cards.length,
        'visibility': deck.ownedByViewer ? 'private' : 'public',
        'password_protected': deck.password != null,
        'owned': deck.ownedByViewer,
        'owner': deck.ownedByViewer
            ? {'username': user['username'], 'display_name': user['display_name']}
            : {'username': deck.ownerUsername, 'display_name': deck.ownerName},
      };

  Map<String, dynamic> _sessionJson(Map<String, dynamic> s, {bool withQuestions = true}) {
    final total = s['questions_total'] as int;
    final score = s['score'] as int;
    final started = DateTime.parse(s['started_at'] as String);
    final finishedAt = s['finished_at'] as String?;
    final end = finishedAt == null ? DateTime.now().toUtc() : DateTime.parse(finishedAt);
    return {
      for (final key in ['id', 'deck_id', 'current_index', 'questions_total', 'score', 'started_at', 'finished_at']) key: s[key],
      'finished': finishedAt != null,
      'accuracy': total == 0 ? 0 : (score / total * 100).round(),
      'elapsed_seconds': end.difference(started).inSeconds,
      if (withQuestions)
        'questions': [
          for (final (i, q) in (s['questions'] as List).cast<Map<String, dynamic>>().indexed)
            {for (final e in q.entries) if (e.key != 'correct_answer') e.key: e.value, 'index': i},
        ],
    };
  }

  Map<String, dynamic> _userJson(Map<String, dynamic> u) =>
      {...u, 'locale': 'en', 'current_streak': 0, 'longest_streak': 0};

  http.Response _notFound() => _error(404, 'not_found', 'This item could not be found.');

  http.Response _error(int status, String code, String message) =>
      _json({'error': {'code': code, 'message': message}}, status);

  http.Response _json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
