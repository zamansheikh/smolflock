import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'flock_bird.dart';
import 'pdf_text.dart';
import 'work.dart';

/// Whether this device can save text to a file, such as the results of
/// Work or a chat. Only a computer can: `file_selector` has no save
/// dialog on Android.
bool get canSaveToFile =>
    Platform.isLinux || Platform.isMacOS || Platform.isWindows;

/// Asks where to save [text] and writes it there. Returns false, and
/// writes nothing, if the dialog is cancelled.
Future<bool> saveTextFile(
  String text, {
  String suggestedName = 'smolflock-results.txt',
  List<String> extensions = const ['txt'],
  Future<FileSaveLocation?> Function()? chooseLocation,
}) async {
  final location =
      await (chooseLocation ??
          () => getSaveLocation(
            acceptedTypeGroups: [
              XTypeGroup(label: 'Text', extensions: extensions),
            ],
            suggestedName: suggestedName,
          ))();
  if (location == null) return false;
  await File(location.path).writeAsString(text);
  return true;
}

/// Choose a skill, add text or files, and watch the flock do it.
class WorkPanel extends StatefulWidget {
  const WorkPanel({super.key, required this.work, required this.onNoDevice});

  final FlockWork work;

  /// Shows where to lend or add a device.
  final VoidCallback onNoDevice;

  @override
  State<WorkPanel> createState() => _WorkPanelState();
}

class _WorkPanelState extends State<WorkPanel> {
  static const _looks = {
    'summarize': (Icons.short_text_rounded, 'Summarize'),
    'translate': (Icons.translate_rounded, 'Translate'),
    'proofread': (Icons.spellcheck_rounded, 'Proofread'),
    'classify': (Icons.label_outline_rounded, 'Label'),
    'extract': (Icons.data_object_rounded, 'Extract'),
    'simplify': (Icons.lightbulb_outline_rounded, 'Simplify'),
    'tone': (Icons.record_voice_over_outlined, 'Tone'),
    'quiz': (Icons.quiz_outlined, 'Quiz'),
  };
  static const _questions = {
    'sentences': ('Longest summary, in sentences', ''),
    'to': ('Into which language?', 'French'),
    'language': ('Which language is the text in?', 'English'),
    'labels': ('Which labels?', 'positive, negative, neutral'),
    'fields': ('What should it find?', 'name, city, email'),
    'tone': ('Which tone?', 'formal, or friendly'),
    'count': ('How many questions?', ''),
  };

  final _text = TextEditingController();
  final _params = <String, TextEditingController>{};
  final _files = <String, String>{};
  List<Skill> _skills = const [];
  Skill? _skill;
  String? _fileProblem;

  FlockWork get _work => widget.work;

  @override
  void initState() {
    super.initState();
    unawaited(
      loadSkills().then((skills) {
        if (!mounted) return;
        setState(() {
          _skills = skills;
          _choose(skills.first);
        });
      }),
    );
    _text.addListener(_changed);
  }

  @override
  void dispose() {
    _text.dispose();
    for (final controller in _params.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  void _choose(Skill skill) {
    _skill = skill;
    for (final MapEntry(key: name, :value) in skill.defaults.entries) {
      _params.putIfAbsent(
        name,
        () => TextEditingController(text: value)..addListener(_changed),
      );
    }
  }

  Map<String, String> get _inputs => {
    ..._files,
    if (_text.text.trim().isNotEmpty) 'Your text': _text.text,
  };

  bool get _canRun =>
      _skill != null &&
      _work.link.devices.isNotEmpty &&
      _inputs.isNotEmpty &&
      _skill!.defaults.keys.every((p) => _params[p]!.text.trim().isNotEmpty);

  Future<void> _addFiles() async {
    final files = await openFiles(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Text',
          extensions: ['txt', 'md', 'csv', 'json', 'log', 'pdf'],
          mimeTypes: ['text/*', 'application/json', 'application/pdf'],
          // An iPhone knows only these.
          uniformTypeIdentifiers: [
            'public.text',
            'public.json',
            'com.adobe.pdf',
          ],
        ),
      ],
    );
    await _read(files);
  }

  /// Files can also be dragged into the window, on a computer.
  static final _canDrop =
      Platform.isLinux || Platform.isMacOS || Platform.isWindows;
  bool _dragging = false;

  /// The files in a dropped folder, and in the folders inside it.
  static Iterable<XFile> _flat(Iterable<DropItem> items) sync* {
    for (final item in items) {
      if (item is DropItemDirectory) {
        yield* _flat(item.children);
      } else {
        yield item;
      }
    }
  }

  /// A file dropped on a Mac may only be read while the app holds its bookmark.
  static Future<List<int>> _bytes(XFile file) async {
    final bookmark = file is DropItem ? file.extraAppleBookmark : null;
    if (bookmark == null || bookmark.isEmpty) return file.readAsBytes();
    final drop = DesktopDrop.instance;
    await drop.startAccessingSecurityScopedResource(bookmark: bookmark);
    try {
      return await file.readAsBytes();
    } finally {
      await drop.stopAccessingSecurityScopedResource(bookmark: bookmark);
    }
  }

  /// Adds chosen or dropped files, and names those that are not text.
  Future<void> _read(Iterable<XFile> files) async {
    final unreadable = <String>[];
    final scanned = <String>[];
    for (final file in files) {
      try {
        var name = file.name;
        for (var i = 2; _files.containsKey(name); i++) {
          name = '${file.name} ($i)';
        }
        final bytes = await _bytes(file);
        if (!isPdf(bytes)) {
          _files[name] = utf8.decode(bytes);
          continue;
        }
        final text = await pdfText(Uint8List.fromList(bytes));
        if (text.trim().isEmpty) {
          scanned.add(file.name);
        } else {
          _files[name] = text;
        }
      } on FormatException {
        unreadable.add(file.name);
      } on FileSystemException {
        // Such as a folder that arrives without its files.
        unreadable.add(file.name);
      }
    }
    if (!mounted) return;
    setState(
      () => _fileProblem = [
        if (unreadable.isNotEmpty) 'Not a text file: ${unreadable.join(', ')}',
        if (scanned.isNotEmpty)
          'No text in ${scanned.join(', ')}. A scanned page is a picture, '
              'and SmolFlock cannot read pictures yet.',
      ].join('\n').ifEmpty,
    );
  }

  void _run() => unawaited(
    _work.run(_skill!, _inputs, {
      for (final name in _skill!.defaults.keys)
        name: _params[name]!.text.trim(),
    }),
  );

  @override
  Widget build(BuildContext context) {
    final page = _page(context);
    if (!_canDrop) return page;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = !_work.isRunning),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        if (!_work.isRunning) unawaited(_read(_flat(details.files)));
      },
      child: Stack(
        children: [
          page,
          if (_dragging) const Positioned.fill(child: _DropHere()),
        ],
      ),
    );
  }

  Widget _page(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_work, _work.link]),
    builder: (context, _) {
      final skill = _skill;
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          _Devices(_work.link.devices, onNone: widget.onNoDevice),
          const SizedBox(height: 22),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final s in _skills)
                ChoiceChip(
                  avatar: Icon(
                    _looks[s.name]?.$1,
                    color: s == skill ? Brand.ink : Brand.cream,
                  ),
                  showCheckmark: false,
                  label: Text(_looks[s.name]?.$2 ?? s.name),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: s == skill ? Brand.ink : Brand.cream,
                  ),
                  padding: const EdgeInsets.all(10),
                  selected: s == skill,
                  selectedColor: Brand.sun,
                  backgroundColor: Brand.card,
                  side: const BorderSide(color: Brand.line),
                  onSelected: _work.isRunning
                      ? null
                      : (_) => setState(() => _choose(s)),
                ),
            ],
          ),
          if (skill != null) ...[
            const SizedBox(height: 10),
            Text(skill.description, style: const TextStyle(color: Brand.mist)),
            for (final name in skill.defaults.keys) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _params[name],
                enabled: !_work.isRunning,
                decoration: _field(
                  _questions[name]?.$1 ?? name,
                  _questions[name]?.$2,
                ),
              ),
            ],
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            enabled: !_work.isRunning,
            minLines: 5,
            maxLines: 12,
            decoration: _field('Text', 'Paste text here, or add files below'),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final name in _files.keys)
                InputChip(
                  label: Text(name),
                  backgroundColor: Brand.card,
                  side: const BorderSide(color: Brand.line),
                  onDeleted: _work.isRunning
                      ? null
                      : () => setState(() => _files.remove(name)),
                ),
              TextButton.icon(
                onPressed: _work.isRunning ? null : _addFiles,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add files'),
              ),
            ],
          ),
          if (_fileProblem ?? _work.problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(problem, style: const TextStyle(color: Brand.coral)),
            ),
          const SizedBox(height: 16),
          if (_work.progress case final progress?)
            _Progress(progress, _work.message, onCancel: _work.cancel)
          else
            FilledButton(
              onPressed: _canRun ? _run : null,
              child: const Text('Start'),
            ),
          if (_work.report case final report?) _Results(report),
        ],
      );
    },
  );

  static InputDecoration _field(String label, String? hint) => InputDecoration(
    labelText: label,
    hintText: hint,
    alignLabelWithHint: true,
    filled: true,
    fillColor: Brand.card,
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Brand.line),
    ),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
  );
}

class _Devices extends StatelessWidget {
  const _Devices(this.devices, {required this.onNone});

  final List<Worker> devices;
  final VoidCallback onNone;

  @override
  Widget build(BuildContext context) => devices.isEmpty
      ? Row(
          children: [
            const Expanded(
              child: Text(
                'No device is lent to your flock yet.',
                style: TextStyle(color: Brand.mist),
              ),
            ),
            TextButton(onPressed: onNone, child: const Text('Lend one')),
          ],
        )
      : Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            for (final (i, device) in devices.indexed)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FlockBird(
                    size: 22,
                    // Out of step, like a real flock.
                    beat: i * 0.17 % 1,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        text: device.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        children: [
                          TextSpan(
                            text: '  ${device.engineName}',
                            style: const TextStyle(
                              color: Brand.mist,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
          ],
        );
}

class _Progress extends StatelessWidget {
  const _Progress(this.progress, this.message, {required this.onCancel});

  final ({int finished, int total}) progress;
  final String? message;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LinearProgressIndicator(
        value: progress.finished == 0
            ? null
            : progress.finished / progress.total,
        minHeight: 10,
        borderRadius: BorderRadius.circular(5),
        backgroundColor: Brand.line,
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: Text(
              message ?? 'Sharing the work',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Brand.mist),
            ),
          ),
          TextButton(onPressed: onCancel, child: const Text('Cancel')),
        ],
      ),
    ],
  );
}

class _Results extends StatelessWidget {
  const _Results(this.report);

  final SkillReport report;

  String get _all => [
    for (final d in report.documents)
      report.documents.length == 1 ? d.text : '# ${d.source}\n\n${d.text}',
  ].join('\n\n');

  String get _summary {
    final devices = <String, int>{};
    var ms = 0;
    for (final run in report.runs) {
      ms += run.elapsed.inMilliseconds;
      for (final w in run.workers.values) {
        devices[w.name] = (devices[w.name] ?? 0) + w.answers;
      }
    }
    return 'Done in ${(ms / 1000).toStringAsFixed(1)} s. '
        '${devices.entries.map((e) => '${e.key}: ${e.value}').join(', ')}';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 24),
      Row(
        children: [
          Expanded(
            child: Text(_summary, style: const TextStyle(color: Brand.mist)),
          ),
          if (canSaveToFile)
            TextButton.icon(
              onPressed: () async {
                try {
                  if (!await saveTextFile(_all)) return;
                } on FileSystemException catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Could not save: ${e.message}')),
                  );
                  return;
                }
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Saved')));
              },
              icon: const Icon(Icons.save_alt_rounded, size: 18),
              label: const Text('Save'),
            ),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _all));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Copied')));
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy'),
          ),
        ],
      ),
      for (final document in report.documents) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Brand.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: document.outcome == Outcome.passed
                  ? Brand.line
                  : Brand.coral,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report.documents.length > 1) ...[
                Text(
                  document.source,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
              ],
              SelectableText(
                document.text.trim().isEmpty ? 'No answer.' : document.text,
                style: const TextStyle(height: 1.5),
              ),
              if (document.outcome != Outcome.passed) ...[
                const SizedBox(height: 12),
                Text(
                  'Please check this one: '
                  '${document.problems.values.expand((p) => p).toSet().join('; ')}',
                  style: const TextStyle(color: Brand.coral),
                ),
              ],
            ],
          ),
        ),
      ],
    ],
  );
}

/// Shows that the Work screen takes the files being dragged over it.
class _DropHere extends StatelessWidget {
  const _DropHere();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Brand.ink.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Brand.sun, width: 2),
      ),
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.file_download_outlined, size: 44, color: Brand.sun),
          SizedBox(height: 12),
          Text(
            'Drop text or PDF files to add them',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
  );
}

extension on String {
  /// Null instead of an empty text.
  String? get ifEmpty => isEmpty ? null : this;
}
