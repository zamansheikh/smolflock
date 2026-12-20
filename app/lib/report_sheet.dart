import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'chat.dart';
import 'flock_bird.dart';
import 'updates.dart';

/// Lets the user tell us about a harmful answer, without leaving the app.
class ReportSheet extends StatefulWidget {
  const ReportSheet({
    super.key,
    required this.answer,
    required this.question,
    this.send = _send,
  });

  final ChatTurn answer;

  /// What the user had asked.
  final String? question;

  /// Replaces sending in tests.
  final Future<void> Function(AnswerReport report) send;

  static Future<void> _send(AnswerReport report) => report.send();

  static Future<void> open(
    BuildContext context, {
    required ChatTurn answer,
    required String? question,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ReportSheet(answer: answer, question: question),
  );

  @override
  State<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<ReportSheet> {
  final _note = TextEditingController();
  String? _reason;
  bool _withQuestion = false;
  bool _isSending = false;
  bool _isSent = false;
  String? _problem;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isSending = true;
      _problem = null;
    });
    try {
      await widget.send(
        AnswerReport(
          reason: _reason!,
          answer: widget.answer.text,
          model: widget.answer.model ?? '',
          version: appVersion,
          question: _withQuestion ? widget.question : null,
          note: _note.text,
        ),
      );
      if (mounted) setState(() => _isSent = true);
    } on ReportException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.headlineSmall
        ?.copyWith(fontWeight: FontWeight.w800);
    const padding = EdgeInsets.fromLTRB(24, 0, 24, 24);
    if (_isSent) {
      return Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Thank you', style: title),
            const SizedBox(height: 8),
            const Text(
              'Your report helps us to choose better models and to avoid such '
              'answers.',
              style: TextStyle(color: Brand.mist, height: 1.45),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      // Above the keyboard.
      padding: padding.add(
        EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      ),
      children: [
        Text('Report this answer', style: title),
        const SizedBox(height: 8),
        const Text(
          'Your chats stay on your devices. Only if you tap Send, this answer, '
          'the name of the model and the version of the app go to us. Nothing '
          'tells us who you are.',
          style: TextStyle(color: Brand.mist, height: 1.45),
        ),
        const SizedBox(height: 12),
        RadioGroup<String>(
          groupValue: _reason,
          onChanged: (reason) => setState(() => _reason = reason),
          child: Column(
            children: [
              for (final MapEntry(key: id, value: text)
                  in AnswerReport.reasons.entries)
                RadioListTile(
                  value: id,
                  title: Text(text),
                  contentPadding: EdgeInsets.zero,
                ),
            ],
          ),
        ),
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 4,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Anything to add? (optional)',
            counterText: '',
          ),
        ),
        if (widget.question != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Send my question too'),
            value: _withQuestion,
            onChanged: (value) => setState(() => _withQuestion = value),
          ),
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(problem, style: const TextStyle(color: Brand.coral)),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _reason == null || _isSending
              ? null
              : () => unawaited(_submit()),
          child: Text(_isSending ? 'Sending' : 'Send'),
        ),
      ],
    );
  }
}
