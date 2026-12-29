class Deck {
  const Deck({
    required this.id,
    required this.name,
    required this.description,
    required this.flashcardsCount,
    required this.passwordProtected,
    required this.owned,
    required this.ownerName,
  });

  factory Deck.fromJson(Map<String, dynamic> json) => Deck(
        id: json['id'] as int,
        name: json['name'] as String,
        description: (json['description'] as String?) ?? '',
        flashcardsCount: (json['flashcards_count'] as int?) ?? 0,
        passwordProtected: (json['password_protected'] as bool?) ?? false,
        owned: (json['owned'] as bool?) ?? false,
        ownerName: ((json['owner'] as Map?)?['display_name'] as String?) ?? '',
      );

  final int id;
  final String name;
  final String description;
  final int flashcardsCount;
  final bool passwordProtected;
  final bool owned;
  final String ownerName;

  bool get canTakeQuiz => flashcardsCount > 0;
}

class DeckPage {
  const DeckPage({required this.decks, required this.nextPage, this.fromCache = false});

  factory DeckPage.fromJson(Map<String, dynamic> json, {bool fromCache = false}) => DeckPage(
        decks: (json['decks'] as List).map((d) => Deck.fromJson(d as Map<String, dynamic>)).toList(),
        nextPage: (json['meta'] as Map?)?['next_page'] as int?,
        fromCache: fromCache,
      );

  final List<Deck> decks;
  final int? nextPage;
  final bool fromCache;
}
