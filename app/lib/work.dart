import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:smolflock/smolflock.dart';

import 'link.dart';

/// The skills that come with the app, in the order they are shown.
Future<List<Skill>> loadSkills() async => [
  for (final name in [
    'summarize',
    'translate',
    'proofread',
    'classify',
    'extract',
    'simplify',
    'tone',
    'quiz',
  ])
    Skill.parse(
      await rootBundle.loadString('packages/smolflock/skills/$name/skill.yaml'),
    ),
];

/// Gives the flock work and follows how it goes.
class FlockWork extends ChangeNotifier {
  FlockWork(this.link);

  final FlockLink link;
  CancelToken? _cancel;
  bool _disposed = false;

  /// Finished and all jobs of the current run, or null if there is none.
  ({int finished, int total})? progress;

  /// What happened last, for the user.
  String? message;
  SkillReport? report;
  String? problem;

  bool get isRunning => _cancel != null;

  Future<void> run(
    Skill skill,
    Map<String, String> inputs,
    Map<String, String> params,
  ) async {
    final flock = link.flock;
    if (flock == null || isRunning) return;
    final cancel = _cancel = CancelToken();
    report = null;
    problem = null;
    message = null;
    progress = (finished: 0, total: 1);
    notifyListeners();
    try {
      final result = await runSkill(
        skill: skill,
        inputs: inputs,
        params: params,
        scheduler: Scheduler(
          workers: () => flock.workers,
          changes: flock.changes,
        ),
        cancel: cancel,
        onEvent: (event) {
          progress = (finished: event.finished, total: event.total);
          message = event.message;
          if (!_disposed) notifyListeners();
        },
      );
      if (!cancel.isCancelled) report = result;
    } on FormatException catch (e) {
      problem = e.message;
    } finally {
      _cancel = null;
      progress = null;
      if (!_disposed) notifyListeners();
    }
  }

  void cancel() => _cancel?.cancel();

  @override
  void dispose() {
    _disposed = true;
    cancel();
    super.dispose();
  }
}
