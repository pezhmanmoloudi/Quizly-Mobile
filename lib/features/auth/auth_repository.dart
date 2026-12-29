import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/api_exception.dart';
import '../../core/token_storage.dart';
import 'user.dart';

class AuthRepository {
  AuthRepository(this._api, this._tokens, this._prefs);

  static const _userKey = 'auth.user';

  final ApiClient _api;
  final TokenStorage _tokens;
  final SharedPreferences _prefs;

  Future<User> login(String email, String password) =>
      _authenticate('/session', {'email_address': email, 'password': password});

  Future<User> register(String email, String password, String confirmation) =>
      _authenticate('/registration', {
        'email_address': email,
        'password': password,
        'password_confirmation': confirmation,
      });

  Future<User?> restore() async {
    if (await _tokens.read() == null) return null;
    try {
      final json = await _api.get('/me');
      return await _cacheUser(User.fromJson(json['user'] as Map<String, dynamic>));
    } on NetworkException {
      return cachedUser;
    } on ApiException catch (e) {
      if (!e.isUnauthorized) return cachedUser;
      await clearLocalData();
      return null;
    }
  }

  Future<void> logout() async {
    try {
      await _api.delete('/session');
    } on Exception {
      // Token is discarded locally even if the server is unreachable.
    }
    await clearLocalData();
  }

  Future<void> clearLocalData() async {
    await _tokens.clear();
    await _prefs.clear();
  }

  User? get cachedUser {
    final raw = _prefs.getString(_userKey);
    return raw == null ? null : User.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<User> _authenticate(String path, Map<String, dynamic> body) async {
    final json = await _api.post(path, body: body);
    await _tokens.write(json['token'] as String);
    return _cacheUser(User.fromJson(json['user'] as Map<String, dynamic>));
  }

  Future<User> _cacheUser(User user) async {
    await _prefs.setString(_userKey, jsonEncode(user.toJson()));
    return user;
  }
}
