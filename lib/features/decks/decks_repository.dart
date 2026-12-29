import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/api_exception.dart';
import 'deck.dart';

class DecksRepository {
  DecksRepository(this._api, this._prefs);

  final ApiClient _api;
  final SharedPreferences _prefs;

  Future<DeckPage> fetch({required String scope, String query = '', int page = 1}) async {
    final cacheable = page == 1 && query.isEmpty;
    final cacheKey = 'cache.decks.$scope';
    try {
      final json = await _api.get('/decks', query: {
        'scope': scope,
        'page': '$page',
        if (query.isNotEmpty) 'q': query,
      });
      if (cacheable) await _prefs.setString(cacheKey, jsonEncode(json));
      return DeckPage.fromJson(json);
    } on NetworkException {
      final cached = cacheable ? _prefs.getString(cacheKey) : null;
      if (cached == null) rethrow;
      return DeckPage.fromJson(jsonDecode(cached) as Map<String, dynamic>, fromCache: true);
    }
  }
}
