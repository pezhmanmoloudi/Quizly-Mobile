import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_exception.dart';
import '../../core/mock/simulate_offline_button.dart';
import '../decks/deck.dart';
import 'question_view.dart';
import 'quiz_controller.dart';

class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, required this.deck});

  final Deck deck;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> with WidgetsBindingObserver {
  QuizController get _controller => ref.read(quizControllerProvider(widget.deck.id).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => _controller.start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) _controller.sync();
  }

  Future<void> _askPassword() async {
    final input = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Password required'),
        content: TextField(
          controller: input,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Deck password'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, input.text), child: const Text('Unlock')),
        ],
      ),
    );
    input.dispose();
    if (password != null && password.isNotEmpty) await _controller.start(password: password);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(quizControllerProvider(widget.deck.id));
    final session = state.session;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deck.name),
        actions: const [SimulateOfflineButton()],
        bottom: session == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(value: state.localIndex / session.questionsTotal),
              ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (state.notice != null)
              MaterialBanner(
                content: Text(state.notice!),
                leading: Icon(state.pending.isEmpty ? Icons.info_outline : Icons.cloud_off),
                actions: [
                  if (state.pending.isNotEmpty)
                    TextButton(
                      onPressed: state.syncing ? null : _controller.sync,
                      child: Text(state.syncing ? 'Syncing…' : 'Retry (${state.pending.length})'),
                    )
                  else
                    const SizedBox.shrink(),
                ],
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: _body(state),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(QuizState state) {
    if (state.loading || (state.session == null && state.error == null)) {
      return const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator()));
    }
    final error = state.error;
    if (error != null) return _StartError(error: error, onRetry: _controller.start, onUnlock: _askPassword);

    final session = state.session!;
    final feedback = state.feedback;
    if (feedback != null) return _FeedbackView(feedback: feedback, onNext: _controller.next);
    if (state.isComplete) {
      return _SummaryView(
        state: state,
        onSync: _controller.sync,
        onRetake: () => _controller.start(restart: true),
        onDone: () => Navigator.of(context).pop(),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Question ${state.localIndex + 1} of ${session.questionsTotal}',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 12),
        QuestionView(
          key: ValueKey(state.localIndex),
          question: state.currentQuestion!,
          enabled: !state.submitting,
          onAnswer: _controller.answer,
        ),
      ],
    );
  }
}

class _StartError extends StatelessWidget {
  const _StartError({required this.error, required this.onRetry, required this.onUnlock});

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final locked = error is ApiException && (error as ApiException).isLocked;
    return Column(
      children: [
        Icon(locked ? Icons.lock_outline : Icons.error_outline, size: 48),
        const SizedBox(height: 12),
        Text(errorMessage(error), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(onPressed: locked ? onUnlock : onRetry, child: Text(locked ? 'Enter password' : 'Retry')),
      ],
    );
  }
}

class _FeedbackView extends StatelessWidget {
  const _FeedbackView({required this.feedback, required this.onNext});

  final AnswerFeedback feedback;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color, title) = switch (feedback) {
      AnswerFeedback(queued: true) => (Icons.cloud_upload_outlined, scheme.secondary, 'Saved offline'),
      AnswerFeedback(correct: true) => (Icons.check_circle, Colors.green, 'Correct!'),
      _ => (Icons.cancel, scheme.error, 'Not quite'),
    };
    return Column(
      children: [
        Icon(icon, size: 64, color: color),
        const SizedBox(height: 12),
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        if (feedback.queued)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('It will be graded when you are back online.', textAlign: TextAlign.center),
          ),
        if (feedback.correct == false && feedback.correctAnswer != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Correct answer: ${feedback.correctAnswer}', textAlign: TextAlign.center),
          ),
        const SizedBox(height: 24),
        FilledButton(onPressed: onNext, child: const Text('Continue')),
      ],
    );
  }
}

class _SummaryView extends StatelessWidget {
  const _SummaryView({required this.state, required this.onSync, required this.onRetake, required this.onDone});

  final QuizState state;
  final VoidCallback onSync;
  final VoidCallback onRetake;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (!state.isSynced) {
      return Column(
        children: [
          const Icon(Icons.cloud_sync_outlined, size: 64),
          const SizedBox(height: 12),
          Text('All questions answered', style: text.headlineSmall),
          const SizedBox(height: 8),
          Text(
            '${state.pending.length} answer(s) are waiting to sync. Your score appears once they reach the server.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: state.syncing ? null : onSync, child: Text(state.syncing ? 'Syncing…' : 'Sync now')),
        ],
      );
    }
    final session = state.session!;
    return Column(
      children: [
        const Icon(Icons.emoji_events_outlined, size: 64),
        const SizedBox(height: 12),
        Text('Quiz complete', style: text.headlineSmall),
        const SizedBox(height: 16),
        Text('${session.score} / ${session.questionsTotal}', style: text.displaySmall),
        Text('${session.accuracy}% correct', style: text.titleMedium),
        const SizedBox(height: 24),
        FilledButton(onPressed: onRetake, child: const Text('Retake')),
        TextButton(onPressed: onDone, child: const Text('Back to decks')),
      ],
    );
  }
}
