import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_exception.dart';
import '../../core/providers.dart';
import 'quiz_models.dart';
import 'quiz_repository.dart';

final quizRepositoryProvider = Provider<QuizRepository>(
  (ref) => QuizRepository(ref.watch(apiClientProvider), ref.watch(sharedPreferencesProvider)),
);

final quizControllerProvider =
    NotifierProvider.autoDispose.family<QuizController, QuizState, int>(QuizController.new);

class AnswerFeedback {
  const AnswerFeedback({this.correct, this.correctAnswer, this.queued = false});

  final bool? correct;
  final String? correctAnswer;
  final bool queued;
}

class QuizState {
  const QuizState({
    this.session,
    this.localIndex = 0,
    this.pending = const [],
    this.feedback,
    this.loading = false,
    this.submitting = false,
    this.syncing = false,
    this.error,
    this.notice,
  });

  final TestSession? session;
  final int localIndex;
  final List<PendingAnswer> pending;
  final AnswerFeedback? feedback;
  final bool loading;
  final bool submitting;
  final bool syncing;
  final Object? error;
  final String? notice;

  bool get isComplete => session != null && localIndex >= session!.questionsTotal;
  bool get isSynced => pending.isEmpty;
  Question? get currentQuestion =>
      (session == null || isComplete) ? null : session!.questions[localIndex];

  QuizState copyWith({
    TestSession? session,
    int? localIndex,
    List<PendingAnswer>? pending,
    AnswerFeedback? Function()? feedback,
    bool? loading,
    bool? submitting,
    bool? syncing,
    Object? Function()? error,
    String? Function()? notice,
  }) =>
      QuizState(
        session: session ?? this.session,
        localIndex: localIndex ?? this.localIndex,
        pending: pending ?? this.pending,
        feedback: feedback != null ? feedback() : this.feedback,
        loading: loading ?? this.loading,
        submitting: submitting ?? this.submitting,
        syncing: syncing ?? this.syncing,
        error: error != null ? error() : this.error,
        notice: notice != null ? notice() : this.notice,
      );
}

class QuizController extends Notifier<QuizState> {
  QuizController(this.deckId);

  static const offlineNotice = 'You are offline. Answers are saved on this phone and will sync automatically.';
  static const syncInterval = Duration(seconds: 15);

  final int deckId;
  Timer? _syncTimer;

  QuizRepository get _repo => ref.read(quizRepositoryProvider);

  @override
  QuizState build() {
    ref.onDispose(() => _syncTimer?.cancel());
    return const QuizState();
  }

  Future<void> start({bool restart = false, String? password}) async {
    state = const QuizState(loading: true);
    try {
      final session = await _repo.start(deckId, restart: restart, password: password);
      if (!ref.mounted) return;
      final pending = _repo.loadPending(session.id).where((p) => p.questionIndex >= session.currentIndex).toList();
      state = QuizState(
        session: session,
        localIndex: session.currentIndex + pending.length,
        pending: pending,
      );
      if (pending.isNotEmpty) await sync();
    } catch (e) {
      if (ref.mounted) state = QuizState(error: e);
    }
  }

  Future<void> answer(String value) async {
    final session = state.session;
    final question = state.currentQuestion;
    if (session == null || question == null || state.submitting || state.feedback != null) return;

    final pendingAnswer = PendingAnswer(question.index, value);
    state = state.copyWith(submitting: true, notice: () => null);

    if (state.pending.isNotEmpty) {
      await _enqueue(pendingAnswer);
      await sync();
      return;
    }

    try {
      final result = await _repo.submit(session.id, pendingAnswer);
      if (!ref.mounted) return;
      final merged = session.mergeState(result.state);
      await _repo.saveSession(merged);
      state = result.outOfSync
          ? state.copyWith(
              session: merged,
              localIndex: merged.currentIndex,
              submitting: false,
              notice: () => 'This answer was already recorded. Your quiz is synced.',
            )
          : state.copyWith(
              session: merged,
              localIndex: state.localIndex + 1,
              submitting: false,
              feedback: () => AnswerFeedback(
                correct: result.correct,
                correctAnswer: readableAnswer(question, result.correctAnswer),
              ),
            );
    } on NetworkException {
      if (ref.mounted) await _enqueue(pendingAnswer);
    } catch (e) {
      if (ref.mounted) state = state.copyWith(submitting: false, notice: () => errorMessage(e));
    }
  }

  static String? readableAnswer(Question question, String? answer) {
    if (answer == null || question.type != QuestionType.matching) return answer;
    final pairs = jsonDecode(answer) as Map<String, dynamic>;
    final terms = {for (final t in question.terms) t.id: t.text};
    return pairs.entries.map((e) => '${terms[e.key] ?? e.key} → ${e.value}').join('\n');
  }

  void next() => state = state.copyWith(feedback: () => null);

  Future<void> sync() async {
    final session = state.session;
    if (session == null || state.pending.isEmpty || state.syncing) return;
    state = state.copyWith(syncing: true);

    var current = session;
    var pending = [...state.pending];
    String? notice;
    try {
      while (pending.isNotEmpty) {
        final result = await _repo.submit(current.id, pending.first);
        if (!ref.mounted) return;
        current = current.mergeState(result.state);
        pending = pending.where((p) => p.questionIndex >= current.currentIndex).toList();
        final gap = pending.isNotEmpty && pending.first.questionIndex > current.currentIndex;
        if (gap) pending = [];
        await _repo.saveSession(current);
        await _repo.savePending(current.id, pending);
        state = state.copyWith(session: current, pending: pending, localIndex: gap ? current.currentIndex : null);
      }
      _syncTimer?.cancel();
    } on NetworkException {
      notice = offlineNotice;
      _scheduleSync();
    } on ApiException catch (e) {
      notice = e.message;
    }
    if (ref.mounted) state = state.copyWith(syncing: false, notice: () => notice);
  }

  Future<void> _enqueue(PendingAnswer answer) async {
    final pending = [...state.pending, answer];
    await _repo.savePending(state.session!.id, pending);
    if (!ref.mounted) return;
    state = state.copyWith(
      pending: pending,
      localIndex: state.localIndex + 1,
      submitting: false,
      feedback: () => const AnswerFeedback(queued: true),
      notice: () => offlineNotice,
    );
    _scheduleSync();
  }

  void _scheduleSync() {
    if (_syncTimer?.isActive ?? false) return;
    _syncTimer = Timer.periodic(syncInterval, (_) => sync());
  }
}
