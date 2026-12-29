import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'quiz_models.dart';

class QuestionView extends StatelessWidget {
  const QuestionView({super.key, required this.question, required this.enabled, required this.onAnswer});

  final Question question;
  final bool enabled;
  final ValueChanged<String> onAnswer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(question.prompt, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 24),
        switch (question.type) {
          QuestionType.multipleChoice => _Choices(options: question.options, enabled: enabled, onAnswer: onAnswer),
          QuestionType.trueFalse => _Choices(
              options: question.options,
              labels: const {'true': 'True', 'false': 'False'},
              enabled: enabled,
              onAnswer: onAnswer,
            ),
          QuestionType.written => _WrittenAnswer(key: ValueKey(question.index), enabled: enabled, onAnswer: onAnswer),
          QuestionType.matching =>
            _MatchingAnswer(key: ValueKey(question.index), question: question, enabled: enabled, onAnswer: onAnswer),
        },
      ],
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices({required this.options, required this.enabled, required this.onAnswer, this.labels = const {}});

  final List<String> options;
  final Map<String, String> labels;
  final bool enabled;
  final ValueChanged<String> onAnswer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final option in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16)),
              onPressed: enabled ? () => onAnswer(option) : null,
              child: Text(labels[option] ?? option, textAlign: TextAlign.center),
            ),
          ),
      ],
    );
  }
}

class _WrittenAnswer extends StatefulWidget {
  const _WrittenAnswer({super.key, required this.enabled, required this.onAnswer});

  final bool enabled;
  final ValueChanged<String> onAnswer;

  @override
  State<_WrittenAnswer> createState() => _WrittenAnswerState();
}

class _WrittenAnswerState extends State<_WrittenAnswer> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.trim().isEmpty) return;
    widget.onAnswer(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('written-answer'),
          controller: _controller,
          enabled: widget.enabled,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'Your answer', border: OutlineInputBorder()),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: widget.enabled ? _submit : null, child: const Text('Check')),
      ],
    );
  }
}

class _MatchingAnswer extends StatefulWidget {
  const _MatchingAnswer({super.key, required this.question, required this.enabled, required this.onAnswer});

  final Question question;
  final bool enabled;
  final ValueChanged<String> onAnswer;

  @override
  State<_MatchingAnswer> createState() => _MatchingAnswerState();
}

class _MatchingAnswerState extends State<_MatchingAnswer> {
  final Map<String, String> _pairs = {};

  bool get _complete => _pairs.length == widget.question.terms.length;

  @override
  Widget build(BuildContext context) {
    final definitions = widget.question.definitions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final term in widget.question.terms)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _pairs[term.id],
              isExpanded: true,
              decoration: InputDecoration(labelText: term.text, border: const OutlineInputBorder()),
              items: [
                for (final d in definitions)
                  DropdownMenuItem(value: d.text, child: Text(d.text, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: widget.enabled ? (v) => setState(() => _pairs[term.id] = v!) : null,
            ),
          ),
        FilledButton(
          onPressed: widget.enabled && _complete ? () => widget.onAnswer(jsonEncode(_pairs)) : null,
          child: const Text('Check'),
        ),
      ],
    );
  }
}
