import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'abilities.dart';
import 'flock_bird.dart';
import 'lender.dart';
import 'link.dart';
import 'model_setup.dart';
import 'widgets.dart';

/// Lends this device and shows the others.
class DevicesScreen extends StatelessWidget {
  const DevicesScreen({
    super.key,
    required this.link,
    required this.setup,
    required this.version,
    required this.onAdd,
    required this.onAbout,
  });

  final FlockLink link;
  final ModelSetup setup;
  final String version;

  /// Shows the code for another device.
  final VoidCallback onAdd;
  final VoidCallback onAbout;

  Lender get _lender => link.lender;
  String get _noun => _lender.phone.noun;

  void _toggle(BuildContext context) {
    if (_lender.isOn) {
      unawaited(_lender.stop());
    } else if (!link.model.isReady) {
      unawaited(setup.ask(context, noun: _noun));
    } else {
      unawaited(
        _lender.start(
          link.flockKey,
          link.model.borrow,
          experts: link.model.experts,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([link, _lender, link.model, setup]),
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      final status = _lender.status;
      final problem = _lender.problem ?? link.problem;
      final handheld = _lender.phone.isHandheld;
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          Center(child: LivingBird(state: _lender.state)),
          const SizedBox(height: 24),
          Text(
            _lender.message,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            _summary(),
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: Brand.mist),
          ),
          if (_lender.isOn && !_lender.phone.worksInBackground) ...[
            const SizedBox(height: 6),
            Text(
              'Keep SmolFlock open. An iPhone pauses apps that are not on '
              'screen.',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: Brand.mist),
            ),
          ],
          if (problem != null) ...[const SizedBox(height: 16), Notice(problem)],
          const SizedBox(height: 24),
          if (_lender.isOn)
            OutlinedButton(
              onPressed: () => _toggle(context),
              child: Text('Take this $_noun back'),
            )
          else
            FilledButton(
              onPressed: setup.downloading == null
                  ? () => _toggle(context)
                  : null,
              child: Text(
                link.model.isReady
                    ? 'Lend this $_noun'
                    : 'Choose a model to start',
              ),
            ),
          const SizedBox(height: 24),
          ModelCard(setup, noun: _noun),
          const SizedBox(height: 12),
          _Others(link, onAdd: onAdd),
          const SizedBox(height: 12),
          if (link.others.isNotEmpty) ...[
            FlockAbilities(
              team: link.team,
              onMissing: () => unawaited(setup.ask(context, noun: _noun)),
            ),
            const SizedBox(height: 12),
          ],
          _Internet(link),
          if (handheld) ...[
            const SizedBox(height: 12),
            BrandCard(
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 4,
                ),
                title: const Text('Lend only while charging'),
                subtitle: const Text('Recommended. Saves the battery.'),
                value: _lender.settings.onlyWhileCharging,
                onChanged: (value) {
                  _lender.settings.onlyWhileCharging = value;
                  _lender.rulesChanged();
                },
              ),
            ),
          ],
          if (status != null && handheld) ...[
            const SizedBox(height: 12),
            BrandCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  children: [
                    _Fact(
                      '${status.battery}%',
                      status.charging ? 'charging' : 'battery',
                    ),
                    if (status.celsius case final celsius?)
                      _Fact('${celsius.round()}°C', 'temperature'),
                    _Fact('${_lender.settings.jobsDone}', 'jobs so far'),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          BrandCard(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 4,
              ),
              title: const Text('About SmolFlock'),
              subtitle: Text('Version $version'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: onAbout,
            ),
          ),
        ],
      );
    },
  );

  String _summary() => switch (_lender.state) {
    LendingState.off => 'This $_noun is not lent to your flock.',
    LendingState.starting => 'This can take a moment.',
    LendingState.ready when _lender.jobsNow == 0 =>
      'Your other devices can use this $_noun now.',
    LendingState.resting => 'It continues by itself.',
    _ =>
      '${_lender.jobsNow} ${_lender.jobsNow == 1 ? 'job' : 'jobs'} '
          'done this time',
  };
}

class _Others extends StatelessWidget {
  const _Others(this.link, {required this.onAdd});

  final FlockLink link;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => BrandCard(
    child: Column(
      children: [
        for (final device in link.others)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            leading: Icon(
              device.isComputer
                  ? Icons.computer_rounded
                  : Icons.smartphone_rounded,
              color: Brand.sky,
            ),
            title: Text(device.name),
            subtitle: Text(
              device is RemoteWorker && device.isRemote
                  ? '${device.modelName} · over the internet'
                  : device.modelName,
            ),
          ),
        if (link.others.isEmpty && link.strangersNearby)
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Text(
              'SmolFlock runs on another device near you, but in a different '
              'flock. Is it yours? Add it here, then choose "Join another '
              'flock" in its menu and scan the code.',
              style: TextStyle(color: Brand.sun),
            ),
          ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 4,
          ),
          leading: const Icon(Icons.add_rounded, color: Brand.sun),
          title: const Text('Add another device'),
          subtitle: link.others.isEmpty
              ? const Text('Phones and computers you own')
              : null,
          onTap: onAdd,
        ),
      ],
    ),
  );
}

/// The switch for connections over the internet.
class _Internet extends StatelessWidget {
  const _Internet(this.link);

  final FlockLink link;

  /// Where the devices meet if the user does not run a relay.
  static const _usualRelay = String.fromEnvironment(
    'SMOLFLOCK_RELAY',
    defaultValue: 'wss://smolflock.zamansheikh.com',
  );

  Future<void> _turn(BuildContext context, bool on) async {
    if (!on) return link.useRelay(null);
    final url = _usualRelay.isEmpty
        ? await showDialog<String>(
            context: context,
            builder: (_) => const _RelayDialog(),
          )
        : _usualRelay;
    if (url != null) await link.useRelay(Uri.parse(url));
  }

  @override
  Widget build(BuildContext context) {
    final url = link.relayUrl;
    return BrandCard(
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        title: const Text('Connect over the internet'),
        subtitle: Text(
          url == null
              ? 'Reach your devices when you are away. Turn it on on each of '
                    'them.'
              : link.isRelayConnected
              ? 'On. ${url.host} passes on your data, but cannot read it.'
              : 'Connecting to ${url.host}',
        ),
        value: url != null,
        onChanged: (on) => unawaited(_turn(context, on)),
      ),
    );
  }
}

class _RelayDialog extends StatefulWidget {
  const _RelayDialog();

  @override
  State<_RelayDialog> createState() => _RelayDialogState();
}

class _RelayDialogState extends State<_RelayDialog> {
  final _url = TextEditingController(text: 'wss://');
  String? _problem;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _submit() {
    final url = Uri.tryParse(_url.text.trim());
    if (url == null || !url.isScheme('wss') || url.host.isEmpty) {
      setState(() => _problem = 'It has to look like wss://relay.example.com');
    } else {
      Navigator.of(context).pop('$url');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Which relay?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'A relay passes data between your devices and cannot read it. You can '
          'run your own with "smolflock relay".',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _url,
          autofocus: true,
          autocorrect: false,
          keyboardType: TextInputType.url,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(errorText: _problem, errorMaxLines: 2),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _submit, child: const Text('Connect')),
    ],
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.mist, fontSize: 13),
        ),
      ],
    ),
  );
}
