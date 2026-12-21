import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'abilities.dart';
import 'chat.dart';
import 'flock_bird.dart';
import 'link.dart';
import 'model_setup.dart';
import 'report_sheet.dart';
import 'widgets.dart';
import 'work_panel.dart';

/// A conversation with the flock.
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.chat,
    required this.link,
    required this.setup,
  });

  final FlockChat chat;
  final FlockLink link;
  final ModelSetup setup;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late final _focus = FocusNode(onKeyEvent: _onKey);

  /// Follow the answer, unless the user has scrolled up to read.
  bool _follow = true;

  FlockChat get _chat => widget.chat;
  bool get _handheld => widget.link.lender.phone.isHandheld;

  @override
  void initState() {
    super.initState();
    _chat.addListener(_stayAtEnd);
    _scroll.addListener(() {
      final position = _scroll.position;
      _follow = position.pixels >= position.maxScrollExtent - 60;
    });
  }

  @override
  void dispose() {
    _chat.removeListener(_stayAtEnd);
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _stayAtEnd() {
    if (!_follow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _follow && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  /// On a computer Enter sends, and Shift+Enter starts a new line.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_handheld ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        HardwareKeyboard.instance.isShiftPressed ||
        // Enter also confirms a word in many languages.
        _text.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    _send();
    return KeyEventResult.handled;
  }

  void _send([String? suggestion]) {
    final text = suggestion ?? _text.text;
    if (text.trim().isEmpty || _chat.isWriting || _chat.order.isEmpty) return;
    _text.clear();
    _follow = true;
    unawaited(_chat.send(text));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_chat, widget.link, widget.setup]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900;
        return Row(
          children: [
            if (wide) ...[
              SizedBox(width: 260, child: _History(_chat)),
              const VerticalDivider(width: 1, color: Brand.line),
            ],
            Expanded(
              child: Column(
                children: [
                  _bar(showHistory: !wide),
                  Expanded(
                    child: _chat.current.turns.isEmpty ? _empty() : _turns(),
                  ),
                  _input(),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _bar({required bool showHistory}) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
    child: Row(
      children: [
        if (showHistory)
          IconButton(
            tooltip: 'All chats',
            onPressed: Scaffold.of(context).openDrawer,
            icon: const Icon(Icons.menu_rounded),
          ),
        Expanded(child: _Partner(_chat)),
        IconButton(
          tooltip: 'New chat',
          onPressed: _chat.current.turns.isEmpty ? null : _chat.startNew,
          icon: const Icon(Icons.edit_square),
        ),
      ],
    ),
  );

  Widget _empty() {
    final canChat = _chat.order.isNotEmpty;
    // An expert alone cannot hold a conversation.
    final expert = canChat ? null : widget.link.model.chosen;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            children: [
              FlockBird(size: 92, awake: canChat ? 1 : 0),
              const SizedBox(height: 24),
              Text(
                canChat
                    ? 'What can I do for you?'
                    : expert != null
                    ? 'An expert needs a partner'
                    : 'Your own AI',
                textAlign: TextAlign.center,
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                canChat
                    ? 'Private: your words stay on devices you own.'
                    : expert != null
                    ? '${expert.name} is good at one thing, but not at '
                          'chatting. Lend it, and chat on a device with a '
                          'model for everything. Or choose one here.'
                    : 'Download a model once, and chat for free, even without '
                          'internet.',
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: Brand.mist),
              ),
              const SizedBox(height: 24),
              if (canChat)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final idea in const [
                      'Explain black holes to a child',
                      'Write a polite reminder email',
                      'Plan a simple dinner for four',
                      'Help me practice English',
                    ])
                      ActionChip(
                        label: Text(idea),
                        backgroundColor: Brand.card,
                        side: const BorderSide(color: Brand.line),
                        padding: const EdgeInsets.all(10),
                        onPressed: () => _send(idea),
                      ),
                  ],
                )
              else
                ModelCard(widget.setup, noun: widget.link.lender.phone.noun),
            ],
          ),
        ),
      ),
    );
  }

  Widget _turns() {
    final turns = _chat.current.turns;
    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(vertical: 16),
        itemCount: turns.length,
        itemBuilder: (context, i) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: turns[i].role == ChatRole.user
                  ? _Question(turns[i].text)
                  : _AnswerView(
                      turns[i],
                      question: i > 0 ? turns[i - 1].text : null,
                      isWriting: _chat.isWriting && i == turns.length - 1,
                      onRetry: !_chat.isWriting && i == turns.length - 1
                          ? _chat.retry
                          : null,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _input() {
    final canChat = _chat.order.isNotEmpty;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Column(
            children: [
              if (_chat.wantsToSearch case final query?)
                _AskForWeb(query, onAnswer: _chat.allowWeb),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Brand.card,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: Brand.line),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (canChat)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 6, 0, 6),
                        child: _WebSwitch(_chat),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        focusNode: _focus,
                        enabled: canChat,
                        autofocus: !_handheld,
                        minLines: 1,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: canChat
                              ? 'Ask anything'
                              : widget.link.model.isReady
                              ? 'Needs a model for chatting'
                              : 'Choose a model first',
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.fromLTRB(
                            canChat ? 6 : 20,
                            16,
                            8,
                            16,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: ValueListenableBuilder(
                        valueListenable: _text,
                        builder: (context, value, _) => IconButton.filled(
                          tooltip: _chat.isWriting ? 'Stop' : 'Send',
                          onPressed: _chat.isWriting
                              ? _chat.stop
                              : canChat && value.text.trim().isNotEmpty
                              ? _send
                              : null,
                          icon: Icon(
                            _chat.isWriting
                                ? Icons.stop_rounded
                                : Icons.arrow_upward_rounded,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Small models make mistakes. Check what matters.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.mist, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks once whether search words may leave the devices of the user.
class _AskForWeb extends StatelessWidget {
  const _AskForWeb(this.query, {required this.onAnswer});

  final String query;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
    decoration: BoxDecoration(
      color: Brand.card,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Brand.sky),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.public_rounded, color: Brand.sky, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Look this up in Wikipedia?',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'This would send the words “${query == 'NEWS' ? 'news of today' : query}” '
          'to Wikipedia, but never your chat. If you allow it, SmolFlock '
          'searches by itself when a question needs it.',
          style: const TextStyle(color: Brand.mist, height: 1.45),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: () => onAnswer(false),
                child: const Text('Stay offline'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => onAnswer(true),
                child: const Text('Allow'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Turns the web on and off.
class _WebSwitch extends StatelessWidget {
  const _WebSwitch(this.chat);

  final FlockChat chat;

  @override
  Widget build(BuildContext context) {
    final isOn = chat.settings.webSearch ?? false;
    return IconButton(
      tooltip: isOn ? 'Web search is on' : 'Web search is off',
      isSelected: isOn,
      color: isOn ? Brand.sky : Brand.mist,
      onPressed: chat.isWriting
          ? null
          : () {
              chat.allowWeb(!isOn);
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      isOn
                          ? 'Web search is off. Nothing is looked up.'
                          : chat.canSearch
                          ? 'Web search is on. When a question needs it, a few '
                                'words go to Wikipedia, but never your chat.'
                          : 'Web search is on, but needs a bigger model than '
                                'the smallest one.',
                    ),
                  ),
                );
            },
      icon: Icon(isOn ? Icons.public_rounded : Icons.public_off_rounded),
    );
  }
}

/// Who answers, with the possibility to choose.
class _Partner extends StatelessWidget {
  const _Partner(this.chat);

  final FlockChat chat;

  @override
  Widget build(BuildContext context) {
    final order = chat.order;
    if (order.isEmpty) return const SizedBox();
    final chosen = chat.settings.chatDevice;
    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<String>(
        tooltip: 'Who answers',
        onSelected: (name) => chat.choose(name.isEmpty ? null : name),
        itemBuilder: (_) => [
          CheckedPopupMenuItem(
            value: '',
            checked: chosen == null,
            child: Text(
              chat.hasExperts
                  ? 'The best for each question'
                  : 'Strongest device',
            ),
          ),
          for (final worker in chat.partners())
            CheckedPopupMenuItem(
              value: worker.name,
              checked: worker.name == chosen,
              child: Text('${worker.name} · ${worker.modelName}'),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                order.first.isComputer
                    ? Icons.computer_rounded
                    : Icons.smartphone_rounded,
                size: 18,
                color: Brand.sky,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: order.first.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                    children: [
                      TextSpan(
                        text: '  ${order.first.modelName}',
                        style: const TextStyle(
                          color: Brand.mist,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.expand_more_rounded, color: Brand.mist),
            ],
          ),
        ),
      ),
    );
  }
}

class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      margin: const EdgeInsets.only(left: 48),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: const BoxDecoration(
        color: Brand.dusk,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(22),
          bottomLeft: Radius.circular(22),
          bottomRight: Radius.circular(22),
          topRight: Radius.circular(5),
        ),
      ),
      child: Text(text, style: const TextStyle(fontSize: 16, height: 1.45)),
    ),
  );
}

class _AnswerView extends StatelessWidget {
  const _AnswerView(
    this.turn, {
    required this.isWriting,
    this.question,
    this.onRetry,
  });

  final ChatTurn turn;
  final String? question;
  final bool isWriting;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 2, right: 14),
        child: FlyingBird(size: 26, flies: isWriting),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (turn.search case final search?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.travel_explore_rounded,
                      size: 16,
                      color: Brand.sky,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        search == 'NEWS'
                            ? 'Looked up the news'
                            : 'Looked up “$search”',
                        style: const TextStyle(color: Brand.mist, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            if (turn.text.isEmpty && isWriting && turn.steps.isEmpty)
              Text(
                turn.planner != null
                    ? '${turn.planner} is finding the right experts'
                    : turn.device != null
                    ? '${turn.device} is thinking'
                    : turn.search == null
                    ? 'Thinking'
                    : turn.sources.isEmpty
                    ? 'Searching'
                    : 'Reading',
                style: const TextStyle(color: Brand.mist, fontSize: 16),
              ),
            if (turn.steps.isNotEmpty)
              for (final step in turn.steps)
                _StepView(step, isWriting: isWriting)
            else if (turn.text.isNotEmpty)
              _Markdown(turn.text),
            if (!isWriting && turn.calculation != null)
              _Calculation(turn.calculation!),
            if (!isWriting && turn.sources.isNotEmpty) _Sources(turn.sources),
            if (turn.problem case final problem? when problem != 'Stopped.')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  problem,
                  style: const TextStyle(color: Brand.coral),
                ),
              )
            else if (turn.problem != null)
              const Text('Stopped.', style: TextStyle(color: Brand.mist)),
            if (!isWriting) _footer(context),
          ],
        ),
      ),
    ],
  );

  Widget _footer(BuildContext context) => Row(
    children: [
      // Each step of a team already says who did it.
      if (turn.device case final device?
          when turn.text.isNotEmpty && turn.steps.isEmpty)
        Flexible(
          child: Text(
            device,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Brand.mist, fontSize: 12),
          ),
        ),
      if (turn.text.isNotEmpty)
        IconButton(
          tooltip: 'Copy',
          iconSize: 18,
          color: Brand.mist,
          onPressed: () => _copy(context, turn.text),
          icon: const Icon(Icons.copy_rounded),
        ),
      if (turn.text.isNotEmpty)
        IconButton(
          tooltip: 'Report this answer',
          iconSize: 18,
          color: Brand.mist,
          onPressed: () => unawaited(
            ReportSheet.open(context, answer: turn, question: question),
          ),
          icon: const Icon(Icons.flag_outlined),
        ),
      if (onRetry != null)
        IconButton(
          tooltip: 'Try again',
          iconSize: 18,
          color: Brand.mist,
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
        ),
    ],
  );
}

/// What one expert of a team does or has done.
class _StepView extends StatelessWidget {
  const _StepView(this.step, {required this.isWriting});

  final ChatStep step;

  /// Whether the team is still at work.
  final bool isWriting;

  @override
  Widget build(BuildContext context) {
    final look = lookOf(step.ability);
    final isWorking = isWriting && !step.isDone && step.device != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (isWorking)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Brand.sun,
                  ),
                )
              else
                Icon(
                  look.icon,
                  size: 18,
                  color: step.isDone ? Brand.sun : Brand.mist,
                ),
              const SizedBox(width: 10),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    text: step.to == null
                        ? look.name
                        : '${look.name} into ${step.to}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: step.isDone || isWorking
                          ? Brand.cream
                          : Brand.mist,
                    ),
                    children: [
                      if (step.device case final device?)
                        TextSpan(
                          text: '  $device',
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
          if (step.text case final text? when text.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (step.result case final result?) ...[
              Text(
                result,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              _Working(text),
            ] else
              _Markdown(text),
          ],
          if (step.problem != null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'This did not pass our checks. Please look twice.',
                style: TextStyle(color: Brand.coral, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

/// The way to a result, for those who want to see it.
class _Working extends StatefulWidget {
  const _Working(this.text);

  final String text;

  @override
  State<_Working> createState() => _WorkingState();
}

class _WorkingState extends State<_Working> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: Brand.sky,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
        ),
        onPressed: () => setState(() => _isOpen = !_isOpen),
        icon: Icon(
          _isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded,
        ),
        label: Text(_isOpen ? 'Hide the steps' : 'Show the steps'),
      ),
      if (_isOpen) _Markdown(widget.text),
    ],
  );
}

/// The sum a calculator worked out for the answer, so that it can be checked.
class _Calculation extends StatelessWidget {
  const _Calculation(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Tooltip(
      message: 'Worked out exactly by a calculator',
      child: Chip(
        avatar: const Icon(
          Icons.calculate_outlined,
          size: 16,
          color: Brand.sun,
        ),
        label: Text(
          text.replaceAll('*', ' × ').replaceAll('/', ' ÷ '),
          style: const TextStyle(fontSize: 13),
        ),
        backgroundColor: Brand.card,
        side: const BorderSide(color: Brand.line),
        visualDensity: VisualDensity.compact,
      ),
    ),
  );
}

/// Where an answer comes from. Nothing is opened or loaded: a tap copies the
/// address.
class _Sources extends StatelessWidget {
  const _Sources(this.sources);

  final List<({String title, String url})> sources;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final source in sources)
          ActionChip(
            tooltip: 'Copy the address',
            avatar: const Icon(Icons.link_rounded, size: 16, color: Brand.sky),
            label: Text(
              source.title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
            backgroundColor: Brand.card,
            side: const BorderSide(color: Brand.line),
            visualDensity: VisualDensity.compact,
            onPressed: () => _copy(context, source.url),
          ),
      ],
    ),
  );
}

Future<void> _copy(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(const SnackBar(content: Text('Copied')));
}

/// Turns simple LaTeX formulas, which many models write, into plain text.
///
/// Amounts of money such as "$5 and $6" stay as they are: a formula has no space
/// next to its dollar signs.
String plainFormulas(String text) {
  String plain(String formula) => formula
      .replaceAllMapped(
        RegExp(r'\\d?frac\{([^{}]*)\}\{([^{}]*)\}'),
        (m) => '${m[1]}/${m[2]}',
      )
      .replaceAllMapped(
        RegExp(r'\\(?:text|mathrm|mathbf)\{([^{}]*)\}'),
        (m) => m[1]!,
      )
      .replaceAll(RegExp(r'\\(times|cdot)\b'), '×')
      .replaceAll(RegExp(r'\\div\b'), '÷')
      .replaceAll(RegExp(r'\\approx\b'), '≈')
      .replaceAll(RegExp(r'\\leq?\b'), '≤')
      .replaceAll(RegExp(r'\\geq?\b'), '≥')
      .replaceAllMapped(RegExp(r'\\boxed\{([^{}]*)\}'), (m) => '**${m[1]}**')
      .replaceAll('^2', '²')
      .replaceAll('^3', '³')
      .replaceAll(r'\%', '%')
      .replaceAll(RegExp(r'\\[,;! ]'), ' ')
      .trim();

  String outsideCode(String text) => text
      // Over several lines, such as a formula on its own.
      .replaceAllMapped(
        RegExp(r'\\\[(.+?)\\\]|\$\$(.+?)\$\$', dotAll: true),
        (m) =>
            plain((m[1] ?? m[2]!).trim().replaceAll(RegExp(r'\s*\n\s*'), ' ')),
      )
      .split('\n')
      .map((line) {
        if (line.contains('`')) return line;
        return line
            .replaceAllMapped(
              RegExp(r'\$(?=\S)([^$]*[^$\s])\$(?!\d)|\\\((.+?)\\\)'),
              (m) => plain(m[1] ?? m[2]!),
            )
            // Some models mark their result like this, formula or not.
            .replaceAllMapped(
              RegExp(r'\\boxed\{([^{}]*)\}'),
              (m) => '**${m[1]}**',
            );
      })
      .join('\n');

  // Every second part is a block of code, and the last one may still be open.
  return [
    for (final (i, part) in text.split('```').indexed)
      i.isOdd ? part : outsideCode(part),
  ].join('```');
}

/// Formatted text from a model.
///
/// It never loads anything from the internet: a picture is shown as its
/// description, and tapping a link only copies it.
class _Markdown extends StatelessWidget {
  const _Markdown(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(
      fontFamily: 'Plus Jakarta Sans',
      color: Brand.cream,
      fontSize: 16,
      height: 1.55,
    );
    TextStyle heading(double size) =>
        body.copyWith(fontSize: size, fontWeight: FontWeight.w800, height: 1.3);
    const code = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
      color: Brand.cream,
      fontSize: 14,
      height: 1.5,
    );
    return MarkdownBody(
      data: plainFormulas(text),
      imageBuilder: (uri, title, alt) =>
          Text(alt ?? '', style: const TextStyle(color: Brand.mist)),
      onTapLink: (text, href, title) {
        if (href != null) unawaited(_copy(context, href));
      },
      styleSheet: MarkdownStyleSheet(
        p: body,
        a: body.copyWith(color: Brand.sky),
        strong: const TextStyle(fontWeight: FontWeight.w800),
        em: const TextStyle(fontStyle: FontStyle.italic),
        del: const TextStyle(decoration: TextDecoration.lineThrough),
        h1: heading(22),
        h2: heading(20),
        h3: heading(18),
        h4: heading(16),
        h5: heading(16),
        h6: heading(16),
        listBullet: body,
        code: code.copyWith(backgroundColor: Brand.card),
        codeblockPadding: const EdgeInsets.all(16),
        codeblockDecoration: BoxDecoration(
          color: Brand.night,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Brand.line),
        ),
        blockquote: body.copyWith(color: Brand.mist),
        blockquotePadding: const EdgeInsets.only(left: 14),
        blockquoteDecoration: const BoxDecoration(
          border: Border(left: BorderSide(color: Brand.sun, width: 3)),
        ),
        tableBorder: TableBorder.all(color: Brand.line),
        tableBody: body.copyWith(fontSize: 15),
        tableHead: body.copyWith(fontSize: 15, fontWeight: FontWeight.w800),
        tableCellsPadding: const EdgeInsets.all(10),
        tableColumnWidth: const IntrinsicColumnWidth(),
        horizontalRuleDecoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Brand.line)),
        ),
        blockSpacing: 12,
      ),
    );
  }
}

/// All chats, for screens without room for them next to the chat.
class ChatDrawer extends StatelessWidget {
  const ChatDrawer(
    this.chat, {
    super.key,
    required this.version,
    required this.onAbout,
  });

  final FlockChat chat;
  final String version;
  final VoidCallback onAbout;

  @override
  Widget build(BuildContext context) {
    final close = Scaffold.of(context).closeDrawer;
    return Drawer(
      backgroundColor: Brand.ink,
      child: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 16, 12),
              child: Row(
                children: [
                  FlockBird(size: 34),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'SmolFlock',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _History(chat, onOpened: close)),
            const Divider(height: 1, color: Brand.line),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('About'),
              trailing: Text(
                version,
                style: const TextStyle(color: Brand.mist),
              ),
              onTap: () {
                close();
                onAbout();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _History extends StatefulWidget {
  const _History(this.chat, {this.onOpened});

  final FlockChat chat;
  final VoidCallback? onOpened;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  final _search = TextEditingController();

  String get _query => _search.text;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  FlockChat get chat => widget.chat;
  VoidCallback? get onOpened => widget.onOpened;

  Future<void> _delete(BuildContext context, Conversation c) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this chat?'),
        content: Text(c.title, maxLines: 3, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure ?? false) chat.delete(c);
  }

  Future<void> _rename(BuildContext context, Conversation c) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(c),
    );
    if (name != null) chat.rename(c, name);
  }

  Future<void> _save(BuildContext context, Conversation c) async {
    try {
      if (!await saveTextFile(
        c.asMarkdown(),
        suggestedName: 'smolflock-chat.md',
        extensions: const ['md', 'txt'],
      )) {
        return;
      }
    } on FileSystemException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save: ${e.message}')));
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: chat,
    builder: (context, _) {
      final shown = [
        for (final c in chat.history)
          if (c.matches(_query)) c,
      ];
      return ListView(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 20),
        children: [
          ListTile(
            leading: const Icon(Icons.add_rounded, color: Brand.sun),
            title: const Text('New chat'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            onTap: () {
              chat.startNew();
              onOpened?.call();
            },
          ),
          if (chat.history.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: 'Search chats',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(_search.clear),
                        ),
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          if (chat.history.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Your chats are kept here, on this device only.',
                style: TextStyle(color: Brand.mist),
              ),
            ),
          if (chat.history.isNotEmpty && shown.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No chat matches your search.',
                style: TextStyle(color: Brand.mist),
              ),
            ),
          for (final c in shown)
            ListTile(
              contentPadding: const EdgeInsets.only(left: 16, right: 4),
              selected: c == chat.current,
              selectedTileColor: Brand.card,
              selectedColor: Brand.cream,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              title: Text(
                c.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Only a computer can save to a file, as in Work.
                  if (canSaveToFile)
                    IconButton(
                      tooltip: 'Save to a file',
                      iconSize: 18,
                      color: Brand.mist,
                      icon: const Icon(Icons.save_alt_rounded),
                      onPressed: () => _save(context, c),
                    ),
                  IconButton(
                    tooltip: 'Rename',
                    iconSize: 18,
                    color: Brand.mist,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _rename(context, c),
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    iconSize: 18,
                    color: Brand.mist,
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _delete(context, c),
                  ),
                ],
              ),
              onTap: () {
                chat.open(c);
                onOpened?.call();
              },
            ),
        ],
      );
    },
  );
}

/// Asks for a new name for a chat. An empty name brings back the first
/// question.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog(this.chat);

  final Conversation chat;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.chat.name ?? '');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_name.text);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename this chat'),
    content: TextField(
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        hintText: 'Name',
        helperText: 'Leave empty to use the first question.',
      ),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
