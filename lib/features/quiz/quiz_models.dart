enum QuestionType { multipleChoice, written, trueFalse, matching }

class MatchItem {
  const MatchItem(this.id, this.text);

  final String id;
  final String text;
}

class Question {
  const Question({
    required this.index,
    required this.type,
    required this.prompt,
    this.options = const [],
    this.terms = const [],
    this.definitions = const [],
  });

  factory Question.fromJson(Map<String, dynamic> json) {
    final type = switch (json['type']) {
      'multiple_choice' => QuestionType.multipleChoice,
      'true_false' => QuestionType.trueFalse,
      'matching' => QuestionType.matching,
      _ => QuestionType.written,
    };
    final options = json['options'];
    List<MatchItem> items(String key) => options is Map
        ? (options[key] as List)
            .map((e) => MatchItem(e['id'].toString(), e['text'].toString()))
            .toList()
        : const [];
    return Question(
      index: json['index'] as int,
      type: type,
      prompt: json['prompt'].toString(),
      options: options is List ? options.map((e) => e.toString()).toList() : const [],
      terms: items('terms'),
      definitions: items('definitions'),
    );
  }

  final int index;
  final QuestionType type;
  final String prompt;
  final List<String> options;
  final List<MatchItem> terms;
  final List<MatchItem> definitions;
}

class TestSession {
  TestSession._(this.raw, this.questions);

  factory TestSession.fromJson(Map<String, dynamic> json) => TestSession._(
        Map<String, dynamic>.unmodifiable(json),
        ((json['questions'] as List?) ?? const [])
            .map((q) => Question.fromJson(q as Map<String, dynamic>))
            .toList(),
      );

  final Map<String, dynamic> raw;
  final List<Question> questions;

  int get id => raw['id'] as int;
  int get deckId => raw['deck_id'] as int;
  int get currentIndex => raw['current_index'] as int;
  int get questionsTotal => raw['questions_total'] as int;
  int get score => raw['score'] as int;
  bool get finished => raw['finished'] as bool;
  int get accuracy => raw['accuracy'] as int;
  int get elapsedSeconds => raw['elapsed_seconds'] as int;

  TestSession mergeState(Map<String, dynamic> state) =>
      TestSession.fromJson({...raw, ...state, 'questions': raw['questions']});
}

class PendingAnswer {
  const PendingAnswer(this.questionIndex, this.answer);

  factory PendingAnswer.fromJson(Map<String, dynamic> json) =>
      PendingAnswer(json['question_index'] as int, json['answer'] as String);

  final int questionIndex;
  final String answer;

  Map<String, dynamic> toJson() => {'question_index': questionIndex, 'answer': answer};
}

class AnswerResult {
  const AnswerResult({required this.state, this.correct, this.correctAnswer, this.outOfSync = false});

  final Map<String, dynamic> state;
  final bool? correct;
  final String? correctAnswer;
  final bool outOfSync;
}
