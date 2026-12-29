class User {
  const User({
    required this.id,
    required this.email,
    required this.username,
    required this.displayName,
    this.currentStreak = 0,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as int,
        email: json['email_address'] as String,
        username: json['username'] as String,
        displayName: (json['display_name'] as String?) ?? '',
        currentStreak: (json['current_streak'] as int?) ?? 0,
      );

  final int id;
  final String email;
  final String username;
  final String displayName;
  final int currentStreak;

  Map<String, dynamic> toJson() => {
        'id': id,
        'email_address': email,
        'username': username,
        'display_name': displayName,
        'current_streak': currentStreak,
      };
}
