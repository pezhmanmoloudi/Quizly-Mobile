class MockDeck {
  const MockDeck({
    required this.id,
    required this.name,
    required this.description,
    required this.cards,
    this.ownedByViewer = false,
    this.ownerUsername = 'quizly_team',
    this.ownerName = 'Quizly Team',
    this.password,
  });

  final int id;
  final String name;
  final String description;
  final List<(String, String)> cards;
  final bool ownedByViewer;
  final String ownerUsername;
  final String ownerName;
  final String? password;
}

const mockDecks = <MockDeck>[
  MockDeck(
    id: 1,
    name: 'European capitals',
    description: 'Countries and their capital cities.',
    ownedByViewer: true,
    cards: [
      ('France', 'Paris'),
      ('Spain', 'Madrid'),
      ('Italy', 'Rome'),
      ('Germany', 'Berlin'),
      ('Portugal', 'Lisbon'),
      ('Austria', 'Vienna'),
      ('Poland', 'Warsaw'),
      ('Greece', 'Athens'),
    ],
  ),
  MockDeck(
    id: 2,
    name: 'Spanish basics',
    description: 'Everyday Spanish words.',
    ownedByViewer: true,
    cards: [
      ('hello', 'hola'),
      ('thank you', 'gracias'),
      ('water', 'agua'),
      ('house', 'casa'),
      ('friend', 'amigo'),
      ('book', 'libro'),
    ],
  ),
  MockDeck(
    id: 3,
    name: 'Draft deck',
    description: 'No cards yet. Add cards on the Quizly website.',
    ownedByViewer: true,
    cards: [],
  ),
  MockDeck(
    id: 4,
    name: 'Chemical symbols',
    description: 'Elements and their symbols.',
    cards: [
      ('Oxygen', 'O'),
      ('Sodium', 'Na'),
      ('Iron', 'Fe'),
      ('Gold', 'Au'),
      ('Potassium', 'K'),
      ('Silver', 'Ag'),
      ('Helium', 'He'),
    ],
  ),
  MockDeck(
    id: 5,
    name: 'Programming terms',
    description: 'Core software vocabulary.',
    ownerUsername: 'ada',
    ownerName: 'Ada',
    cards: [
      ('Function that calls itself', 'Recursion'),
      ('Last in, first out structure', 'Stack'),
      ('First in, first out structure', 'Queue'),
      ('Safe to repeat without changing the result', 'Idempotent'),
      ('Records a snapshot of changes in git', 'Commit'),
    ],
  ),
  MockDeck(
    id: 6,
    name: 'Locked: Planets',
    description: 'Password-protected demo deck. The password is quizly123.',
    ownerUsername: 'ada',
    ownerName: 'Ada',
    password: 'quizly123',
    cards: [
      ('Largest planet', 'Jupiter'),
      ('Red planet', 'Mars'),
      ('Closest to the Sun', 'Mercury'),
      ('Has the most visible rings', 'Saturn'),
    ],
  ),
];
