class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.body = const {},
  });

  final int statusCode;
  final String code;
  final String message;
  final Map<String, dynamic> body;

  bool get isUnauthorized => statusCode == 401;
  bool get isConflict => statusCode == 409;
  bool get isLocked => statusCode == 423;

  @override
  String toString() => message;
}

class NetworkException implements Exception {
  const NetworkException([
    this.message = 'Cannot reach the Quizly server. Check your connection and try again.',
  ]);

  final String message;

  @override
  String toString() => message;
}

String errorMessage(Object error) => switch (error) {
      ApiException e => e.message,
      NetworkException e => e.message,
      _ => 'Something went wrong. Please try again.',
    };
