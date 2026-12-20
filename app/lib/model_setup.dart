import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'abilities.dart';
import 'flock_bird.dart';
import 'local_model.dart';
import 'phone_model.dart';
import 'practice_engine.dart';
import 'widgets.dart';

/// Chooses the model of this device and downloads it if needed. It goes on
/// while the user is on another screen.
class ModelSetup extends ChangeNotifier {
  ModelSetup(this.model, {required this.beforeChange, required this.others});

  final LocalModel model;

  /// The other devices, to tell which experts are missing.
  final List<Worker> Function() others;

  /// Stops everything that uses the current model.
  final Future<void> Function() beforeChange;

  StreamSubscription<double>? _download;

  /// The model on its way, or null.
  PhoneModel? downloading;

  /// From 0 to 1.
  double progress = 0;

  /// Why the download stopped, for the user.
  String? problem;

  Future<void> choose(Object choice) async {
    if (choice is! PhoneModel) return _use(PracticeEngine.id);
    if (model.store.has(choice)) return _use(choice.id);
    unawaited(_download?.cancel());
    downloading = choice;
    progress = 0;
    problem = null;
    notifyListeners();
    _download = model.store
        .download(choice)
        .listen(
          (value) {
            progress = value;
            notifyListeners();
          },
          onError: (Object e) {
            problem = '$e';
            notifyListeners();
          },
          onDone: () {
            if (!model.store.has(choice)) return;
            downloading = null;
            notifyListeners();
            unawaited(_use(choice.id));
          },
          cancelOnError: true,
        );
  }

  Future<void> _use(String id) async {
    await beforeChange();
    await model.choose(id);
  }

  void cancel() {
    unawaited(_download?.cancel());
    downloading = null;
    problem = null;
    notifyListeners();
  }

  /// Lets the user choose a model.
  Future<void> ask(BuildContext context, {required String noun}) async {
    final choice = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ModelSheet(
        store: model.store,
        current: model.chosen,
        noun: noun,
        others: others(),
      ),
    );
    if (choice != null) await choose(choice);
  }

  @override
  void dispose() {
    unawaited(_download?.cancel());
    super.dispose();
  }
}

/// Shows the model of this device, or how far its download is.
class ModelCard extends StatelessWidget {
  const ModelCard(this.setup, {super.key, required this.noun});

  final ModelSetup setup;
  final String noun;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([setup, setup.model]),
    builder: (context, _) {
      final downloading = setup.downloading;
      if (downloading != null) return _progress(downloading);
      final model = setup.model;
      return BrandCard(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 4,
          ),
          title: Text(model.name ?? 'Choose a model'),
          subtitle: Text(
            model.isPractice
                ? 'Debug builds only. Gives no real answers.'
                : model.chosen == null
                ? 'This $noun needs one to answer by itself.'
                : model.chosen!.isGeneral
                ? 'On this $noun · ${model.chosen!.size}'
                : 'An expert for your flock · ${model.chosen!.size}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => setup.ask(context, noun: noun),
        ),
      );
    },
  );

  Widget _progress(PhoneModel model) {
    final problem = setup.problem;
    return BrandCard(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              problem == null ? 'Downloading ${model.name}' : 'Download paused',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: setup.progress,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: Brand.line,
            ),
            const SizedBox(height: 10),
            Text(
              problem ??
                  (setup.progress >= 0.998
                      ? 'Checking the file'
                      : '${(setup.progress * 100).round()}% of ${model.size}'),
              style: const TextStyle(color: Brand.mist),
            ),
            Wrap(
              spacing: 8,
              children: [
                if (problem != null)
                  TextButton(
                    onPressed: () => setup.choose(model),
                    child: const Text('Continue'),
                  ),
                TextButton(
                  onPressed: setup.cancel,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelSheet extends StatefulWidget {
  const _ModelSheet({
    required this.store,
    required this.current,
    required this.noun,
    required this.others,
  });

  final ModelStore store;
  final PhoneModel? current;
  final String noun;
  final List<Worker> others;

  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  /// The best answers that this kind of device usually has the memory for.
  String get _recommended =>
      widget.noun == 'computer' ? 'gemma-4-e2b' : 'qwen3.5-2b';

  /// Why to take [model] or not, next to what it is.
  (String, Color)? _hint(PhoneModel model) {
    if (model.id == _recommended) {
      return ('Recommended for this ${widget.noun}', Brand.sun);
    }
    final expert = model.expert;
    if (model.isGeneral || expert == null || widget.others.isEmpty) return null;
    for (final ability in shownAbilities([expert])) {
      final best = bestAt(ability, widget.others);
      if (best == null) return ('Missing in your flock', Brand.sun);
      if (best.scoreFor(ability) >= expert.abilities[ability]!) {
        return ('${best.name} is as good at this', Brand.mist);
      }
    }
    return ('Better than what your flock has', Brand.sun);
  }

  @override
  Widget build(BuildContext context) {
    final models = widget.store.models;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        Text(
          'Choose a model',
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Downloaded once from Hugging Face. After that it works without '
          'internet.',
          style: TextStyle(color: Brand.mist),
        ),
        const SizedBox(height: 16),
        for (final model in models)
          if (model.isGeneral) _tile(model),
        const SizedBox(height: 14),
        const Text(
          'Experts',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Good at one thing, but not for chatting. Lend one, and it helps when '
          'you chat on another device with a model from above.',
          style: const TextStyle(color: Brand.mist, height: 1.4),
        ),
        const SizedBox(height: 14),
        for (final model in models)
          if (!model.isGeneral) _tile(model),
        if (kDebugMode)
          TextButton(
            onPressed: () => Navigator.of(context).pop(PracticeEngine.id),
            child: const Text('Use the practice model (debug build)'),
          ),
      ],
    );
  }

  Widget _tile(PhoneModel model) {
    final hint = _hint(model);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BrandCard(
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
          title: Text(
            model.name,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text.rich(
            TextSpan(
              children: [
                if (hint case (final text, final color))
                  TextSpan(
                    text: '$text\n',
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                TextSpan(
                  text: '${model.advice}\n${model.size} · ${model.license}',
                ),
              ],
            ),
          ),
          trailing: !widget.store.has(model)
              ? const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Icon(Icons.download_rounded, color: Brand.sun),
                )
              : widget.current?.id == model.id
              ? const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: Icon(Icons.check_circle_rounded, color: Brand.sun),
                )
              : IconButton(
                  tooltip: 'Remove ${model.name}',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    await widget.store.delete(model);
                    if (mounted) setState(() {});
                  },
                ),
          onTap: () => Navigator.of(context).pop(model),
        ),
      ),
    );
  }
}
