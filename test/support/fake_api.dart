import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quizly_mobile/core/api_client.dart';

typedef Handler = http.Response Function(http.Request request);

class FakeApi {
  final List<http.Request> requests = [];
  final Map<String, Handler> routes = {};
  bool offline = false;
  String? token = 'test-token';

  void on(String method, String path, Handler handler) => routes['$method $path'] = handler;

  ApiClient client({void Function()? onUnauthorized}) => ApiClient(
        baseUrl: 'http://quizly.test',
        readToken: () async => token,
        onUnauthorized: onUnauthorized,
        httpClient: MockClient((request) async {
          if (offline) throw const SocketException('offline');
          requests.add(request);
          final handler = routes['${request.method} ${request.url.path}'];
          return handler == null ? json({'error': {'code': 'not_found', 'message': 'nope'}}, 404) : handler(request);
        }),
      );

  static http.Response json(Object body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
}

Map<String, dynamic> sessionJson({int currentIndex = 0, int score = 0, bool finished = false, int total = 3}) => {
      'id': 7,
      'deck_id': 1,
      'current_index': currentIndex,
      'questions_total': total,
      'score': score,
      'finished': finished,
      'accuracy': total == 0 ? 0 : (score * 100 ~/ total),
      'elapsed_seconds': 5,
      'started_at': '2026-12-29T10:00:00Z',
      'finished_at': null,
      'questions': [
        for (var i = 0; i < total; i++)
          {'index': i, 'type': 'written', 'prompt': 'Q$i', 'options': <String>[], 'flashcard_id': i},
      ],
    };

Map<String, dynamic> stateJson(int currentIndex, int score, {int total = 3}) =>
    Map.of(sessionJson(currentIndex: currentIndex, score: score, finished: currentIndex >= total, total: total))
      ..remove('questions');
