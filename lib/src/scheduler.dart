import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'engine.dart';
import 'expert.dart';
import 'job.dart';
import 'worker.dart';

/// How a job ended.
enum Outcome {
  /// The answer passed every check the skill defines. The checks cover the
  /// form of an answer; they cannot prove that its facts are right.
  passed,

  /// Every try gave an answer that failed a check; the last one is kept.
  flagged,

  /// No device gave an answer.
  failed,
}

class JobResult {
  JobResult({
    required this.job,
    required this.outcome,
    required this.tries,
    this.answer,
    this.worker,
    this.problems = const [],
  });

  final Job job;
  final Outcome outcome;
  final int tries;
  final Answer? answer;

  /// Name of the device that gave the answer.
  final String? worker;

  /// Why the job was flagged or failed.
  final List<String> problems;
}

/// What one device contributed.
class WorkerStats {
  WorkerStats(this.name);

  final String name;
  int answers = 0;
  int rejected = 0;
  int lost = 0;
  int tokens = 0;
  Duration busy = Duration.zero;
}

class RunReport {
  RunReport({
    required this.results,
    required this.elapsed,
    required this.workers,
    required this.retries,
    required this.backups,
  });

  /// In the order of the jobs.
  final List<JobResult> results;
  final Duration elapsed;

  /// By device id.
  final Map<String, WorkerStats> workers;

  /// Jobs given out again after a failed check, an error or a lost device.
  final int retries;

  /// Extra copies of slow jobs, started on idle devices.
  final int backups;

  int count(Outcome outcome) =>
      results.where((r) => r.outcome == outcome).length;
}

class SchedulerOptions {
  const SchedulerOptions({
    this.lease = const Duration(seconds: 6),
    this.maxJobTime = const Duration(minutes: 5),
    this.maxTries = 4,
    this.noWorkersTimeout = const Duration(seconds: 30),
    this.backups = true,
  });

  /// A device that stays silent this long has lost the job.
  final Duration lease;

  /// The limit for one try, even if the device says it is still working.
  final Duration maxJobTime;
  final int maxTries;

  /// How long to wait, while no device is available, before giving up.
  final Duration noWorkersTimeout;

  /// Whether idle devices may race against a slow one at the end of a run.
  final bool backups;
}

/// Something to show the user while a run is going on.
typedef RunEvent = ({String message, int finished, int total});

/// Hands out jobs and makes sure each one ends with a checked answer.
///
/// - **Devices pull work.** A device gets its next job when it finishes one,
///   so a fast device does more and nobody has to guess speeds.
/// - **Experts.** A job goes to the devices that are good at it, if there are
///   any, and the best free one comes first.
/// - **Leases.** If a device goes silent, its job goes to another one.
/// - **Checks.** A bad answer is retried, on another device if there is one.
/// - **Backups.** When nothing is left to hand out, idle devices repeat the
///   slowest jobs and the first good answer wins.
class Scheduler {
  Scheduler({
    required this.workers,
    this.changes = const Stream.empty(),
    this.options = const SchedulerOptions(),
  });

  /// The devices available right now; read again whenever something changes.
  final List<Worker> Function() workers;

  /// Fires when [workers] may have changed.
  final Stream<void> changes;
  final SchedulerOptions options;

  /// Does all [jobs]. [onStart] is called for every try. After [cancel], the
  /// unfinished jobs count as failed.
  Future<RunReport> run(
    List<Job> jobs, {
    void Function(RunEvent event)? onEvent,
    void Function(Job job, Worker worker)? onStart,
    CancelToken? cancel,
  }) => _Run(this, jobs, onEvent, onStart).start(cancel);
}

class _Task {
  _Task(this.job);

  final Job job;
  final active = <_Try>{};

  /// Devices that already failed this job.
  final avoid = <String>{};
  int tries = 0;
  Answer? lastAnswer;
  String? lastWorker;
  List<String> problems = const [];
  JobResult? result;
}

class _Try {
  _Try(this.task, this.worker, this.attempt);

  final _Task task;
  final Worker worker;
  final Attempt attempt;
  final watch = Stopwatch()..start();
  // Cancelled in _Run._end, like the timers.
  // ignore: cancel_subscriptions
  StreamSubscription<void>? aliveSubscription;
  Timer? leaseTimer;
  Timer? limitTimer;
  bool over = false;
}

class _Run {
  _Run(this.scheduler, List<Job> jobs, this.onEvent, this.onStart)
    : tasks = [for (final job in jobs) _Task(job)];

  final Scheduler scheduler;
  final List<_Task> tasks;
  final void Function(RunEvent event)? onEvent;
  final void Function(Job job, Worker worker)? onStart;

  SchedulerOptions get options => scheduler.options;

  final _done = Completer<RunReport>();
  final _watch = Stopwatch()..start();
  final _queue = Queue<_Task>();
  final _tries = <_Try>{};
  final _stats = <String, WorkerStats>{};
  final _durations = <Duration>[];
  final _restUntil = <String, DateTime>{};
  final _strikes = <String, int>{};
  final _random = Random();

  /// Time since a device last showed any progress.
  final _stalled = Stopwatch()..start();
  int _finished = 0;
  int _retries = 0;
  int _backups = 0;

  Future<RunReport> start(CancelToken? cancel) async {
    _queue.addAll(tasks);
    unawaited(cancel?.whenCancelled.then((_) => _giveUp('cancelled')));
    final subscription = scheduler.changes.listen((_) => _handOut());
    final ticker = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => _handOut(),
    );
    _handOut();
    _finishIfDone();
    try {
      return await _done.future;
    } finally {
      ticker.cancel();
      await subscription.cancel();
    }
  }

  void _handOut() {
    if (_done.isCompleted) return;
    final workers = scheduler.workers();
    // A device that rests after an error is not a stall: its job still has
    // tries left or is about to be settled with the real reason.
    final recovering = workers.any((w) => (_strikes[w.id] ?? 0) > 0);
    if (_tries.isEmpty &&
        !recovering &&
        _stalled.elapsed >= options.noWorkersTimeout) {
      _giveUp(
        workers.isEmpty
            ? 'no device was available'
            : _queue.every((t) => _candidates(t, workers).isEmpty)
            ? 'no device here has a model for this'
            : 'every device was busy',
      );
      return;
    }

    final now = DateTime.now();
    final ready = [
      for (final worker in workers)
        if (!now.isBefore(_restUntil[worker.id] ?? DateTime(0))) worker,
    ];
    // One job per device and round, so that no device hoards the queue.
    for (var progress = true; progress;) {
      progress = false;
      for (final worker in ready) {
        if (!_isFree(worker)) continue;
        final task =
            _nextFor(worker, workers, ready) ?? _slowestFor(worker, workers);
        if (task == null) continue;
        _try(task, worker);
        progress = true;
      }
    }
  }

  /// Ends the run with whatever there is.
  void _giveUp(String reason) {
    for (final task in tasks) {
      if (task.result != null) continue;
      if (task.lastAnswer == null) task.problems = [...task.problems, reason];
      _settle(task, task.lastAnswer == null ? Outcome.failed : Outcome.flagged);
    }
    _finishIfDone();
  }

  bool _isFree(Worker worker) =>
      _tries.where((t) => t.worker.id == worker.id).length < worker.slots;

  /// The devices that may do [task] now, the best first.
  List<Worker> _candidates(_Task task, List<Worker> workers) {
    final ability = task.job.ability;
    final able = [
      for (final w in workers)
        if (w.can(ability) || w.isGeneral) w,
    ];
    // Prefer a device that has not failed this job, if there is one.
    final fresh = [
      for (final w in able)
        if (!task.avoid.contains(w.id)) w,
    ];
    return suited(ability, fresh.isEmpty ? able : fresh);
  }

  _Task? _nextFor(Worker worker, List<Worker> workers, List<Worker> ready) {
    // Jobs that nobody has tried yet only differ in the ability they take.
    final notMine = <String>{};
    for (final task in _queue) {
      final ability = task.job.ability;
      if (task.avoid.isEmpty && notMine.contains(ability)) continue;
      final candidates = _candidates(task, workers);
      final isMine =
          candidates.any((w) => w.id == worker.id) &&
          !candidates.any(
            (w) =>
                w.scoreFor(ability) > worker.scoreFor(ability) &&
                ready.contains(w) &&
                _isFree(w),
          );
      if (!isMine) {
        if (task.avoid.isEmpty) notMine.add(ability);
        continue;
      }
      _queue.remove(task);
      return task;
    }
    return null;
  }

  _Task? _slowestFor(Worker worker, List<Worker> workers) {
    if (!options.backups || _queue.isNotEmpty || _durations.isEmpty) {
      return null;
    }
    final sorted = [..._durations]..sort();
    final slow = sorted[sorted.length ~/ 2] * 1.5;
    _Try? slowest;
    for (final t in _tries) {
      if (t.task.active.length == 1 &&
          t.worker.id != worker.id &&
          !t.task.avoid.contains(worker.id) &&
          _candidates(t.task, workers).any((w) => w.id == worker.id) &&
          t.watch.elapsed > slow &&
          t.watch.elapsed > (slowest?.watch.elapsed ?? Duration.zero)) {
        slowest = t;
      }
    }
    if (slowest == null) return null;
    _backups++;
    _say(
      '${worker.name} is racing ${slowest.worker.name} '
      'on ${slowest.task.job.id}',
    );
    return slowest.task;
  }

  void _try(_Task task, Worker worker) {
    task.tries++;
    final Attempt attempt;
    try {
      attempt = worker.start(
        worker.expertFor(task.job.ability)?.fit(task.job) ?? task.job,
        seed: _random.nextInt(1 << 31),
        lease: options.lease,
      );
    } on ArgumentError catch (e) {
      task.problems = ['${e.message}'];
      _settle(task, Outcome.failed);
      scheduleMicrotask(_finishIfDone);
      return;
    }
    onStart?.call(task.job, worker);
    final t = _Try(task, worker, attempt);
    task.active.add(t);
    _tries.add(t);

    void renew() {
      t.leaseTimer?.cancel();
      t.leaseTimer = Timer(
        options.lease,
        () => _onError(t, 'the device went silent', lost: true),
      );
    }

    renew();
    t.aliveSubscription = attempt.alive.listen((_) {
      _stalled.reset();
      renew();
    });
    t.limitTimer = Timer(
      options.maxJobTime,
      () => _onError(t, 'the job took too long'),
    );
    attempt.answer.then(
      (answer) => _onAnswer(t, answer),
      onError: (Object e) =>
          _onError(t, '$e', lost: e is WorkerLost, busy: e is WorkerBusy),
    );
  }

  /// Ends a try; false if it was already over.
  bool _end(_Try t, {bool cancel = false}) {
    if (t.over) return false;
    t.over = true;
    t.leaseTimer?.cancel();
    t.limitTimer?.cancel();
    t.aliveSubscription?.cancel().ignore();
    t.task.active.remove(t);
    _tries.remove(t);
    if (cancel) t.attempt.cancel();
    _statsOf(t.worker).busy += t.watch.elapsed;
    return true;
  }

  WorkerStats _statsOf(Worker worker) =>
      _stats.putIfAbsent(worker.id, () => WorkerStats(worker.name));

  void _onAnswer(_Try t, Answer answer) {
    if (!_end(t)) return;
    _stalled.reset();
    final task = t.task;
    final problems = task.job.problemsWith(answer.text);
    _strikes.remove(t.worker.id);
    _durations.add(t.watch.elapsed);
    final stats = _statsOf(t.worker)..tokens += answer.tokens;
    task
      ..lastAnswer = answer
      ..lastWorker = t.worker.name
      ..problems = problems;
    if (problems.isEmpty) {
      stats.answers++;
      _settle(task, Outcome.passed);
    } else {
      stats.rejected++;
      task.avoid.add(t.worker.id);
      _say(
        '${t.worker.name}: ${task.job.id} failed a check '
        '(${problems.join('; ')})',
      );
      _retry(task);
    }
    _finishIfDone();
    _handOut();
  }

  void _onError(_Try t, String reason, {bool lost = false, bool busy = false}) {
    if (!_end(t, cancel: true)) return;
    final task = t.task;
    final id = t.worker.id;
    final strikes = busy ? 0 : (_strikes[id] ?? 0) + 1;
    _strikes[id] = strikes;
    // A device that keeps failing rests longer each time, up to 16 s.
    _restUntil[id] = DateTime.now().add(
      Duration(milliseconds: busy ? 500 : 500 * (1 << min(strikes, 5))),
    );
    if (busy) {
      task.tries--;
      if (task.active.isEmpty) _queue.addFirst(task);
      return;
    }
    _stalled.reset();
    if (lost) _statsOf(t.worker).lost++;
    task.avoid.add(id);
    if (task.lastAnswer == null) task.problems = [reason];
    _say('${t.worker.name}: ${task.job.id} stopped ($reason)');
    _retry(task);
    _finishIfDone();
    _handOut();
  }

  void _retry(_Task task) {
    // Another device is still working on it.
    if (task.active.isNotEmpty) return;
    if (task.tries >= options.maxTries) {
      _settle(task, task.lastAnswer == null ? Outcome.failed : Outcome.flagged);
      return;
    }
    _retries++;
    _queue.addFirst(task);
  }

  void _settle(_Task task, Outcome outcome) {
    for (final other in [...task.active]) {
      _end(other, cancel: true);
    }
    _queue.remove(task);
    _finished++;
    task.result = JobResult(
      job: task.job,
      outcome: outcome,
      tries: task.tries,
      answer: task.lastAnswer,
      worker: task.lastWorker,
      problems: task.problems,
    );
    _say(switch (outcome) {
      Outcome.passed => '${task.lastWorker} finished ${task.job.id}',
      Outcome.flagged =>
        '${task.job.id} is flagged after ${task.tries} tries '
            '(${task.problems.join('; ')})',
      Outcome.failed => '${task.job.id} failed (${task.problems.join('; ')})',
    });
  }

  void _say(String message) => onEvent?.call((
    message: message,
    finished: _finished,
    total: tasks.length,
  ));

  void _finishIfDone() {
    if (_done.isCompleted || _finished < tasks.length) return;
    _done.complete(
      RunReport(
        results: [for (final task in tasks) task.result!],
        elapsed: _watch.elapsed,
        workers: _stats,
        retries: _retries,
        backups: _backups,
      ),
    );
  }
}
