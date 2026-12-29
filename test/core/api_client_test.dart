import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:quizly_mobile/core/api_client.dart';
import 'package:quizly_mobile/core/api_exception.dart';

import '../support/fake_api.dart';

void main() {
  late FakeApi api;

  setUp(() => api = FakeApi());

  test('sends the bearer token and JSON body', () async {
    api.on('POST', '/api/v1/test_sessions/7/answers', (_) => FakeApi.json({'ok': true}));

    await api.client().post('/test_sessions/7/answers', body: {'answer': 'Paris', 'question_index': 0});

    final request = api.requests.single;
    expect(request.headers['Authorization'], 'Bearer test-token');
    expect(jsonDecode(request.body), {'answer': 'Paris', 'question_index': 0});
  });

  test('omits Authorization when there is no token', () async {
    api.token = null;
    api.on('GET', '/api/v1/decks', (_) => FakeApi.json({'decks': []}));

    await api.client().get('/decks');

    expect(api.requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test('maps API errors to ApiException with code and message', () async {
    api.on('POST', '/api/v1/decks/1/test_sessions',
        (_) => FakeApi.json({'error': {'code': 'locked', 'message': 'Locked deck'}}, 423));

    await expectLater(
      api.client().post('/decks/1/test_sessions'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'locked')
          .having((e) => e.message, 'message', 'Locked deck')
          .having((e) => e.isLocked, 'isLocked', isTrue)),
    );
  });

  test('calls onUnauthorized only for an expired or missing token', () async {
    var calls = 0;
    api.on('GET', '/api/v1/me', (_) => FakeApi.json({'error': {'code': 'unauthorized', 'message': 'x'}}, 401));
    api.on('POST', '/api/v1/session',
        (_) => FakeApi.json({'error': {'code': 'invalid_credentials', 'message': 'x'}}, 401));
    final client = api.client(onUnauthorized: () => calls++);

    await expectLater(client.get('/me'), throwsA(isA<ApiException>()));
    await expectLater(client.post('/session'), throwsA(isA<ApiException>()));

    expect(calls, 1);
  });

  test('throws NetworkException when the server is unreachable', () async {
    api.offline = true;
    await expectLater(api.client().get('/decks'), throwsA(isA<NetworkException>()));
  });

  test('explains when the server is a website without the mobile API (HTML 404)', () async {
    api.on('POST', '/api/v1/session', (_) => http.Response('<html>Not Found</html>', 404));

    await expectLater(
      api.client().post('/session'),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'unexpected_response')
          .having((e) => e.message, 'message', ApiClient.noApiMessage)),
    );
  });

  test('rejects an HTML page served with 200 instead of JSON', () async {
    api.on('GET', '/api/v1/decks', (_) => http.Response('<html>Login</html>', 200));
    await expectLater(api.client().get('/decks'), throwsA(isA<ApiException>()));
  });
}
