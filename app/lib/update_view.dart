import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'flock_bird.dart';
import 'updates.dart';
import 'widgets.dart';

/// Tells the user about a new version, and installs it with one tap.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner(this.updates, {super.key, required this.prepare});

  final Updates updates;

  /// Stops all work before the app is replaced.
  final Future<void> Function() prepare;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final release = updates.release;
      final progress = updates.progress;
      if (release == null || !updates.hasNews) return const SizedBox();
      final megabytes = ((updates.file?.bytes ?? 0) / 1e6).round();
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Material(
              color: Brand.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Brand.sun),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(
                      children: [
                        const FlockBird(size: 26),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: () => _showNews(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SmolFlock ${release.version}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  switch (progress) {
                                    null => 'See what is new',
                                    < 1 =>
                                      'Downloading, '
                                          '${(progress * 100).floor()}% of '
                                          '$megabytes MB',
                                    _ => 'Installing',
                                  },
                                  style: const TextStyle(
                                    color: Brand.mist,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (progress == null) ...[
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              textStyle: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () =>
                                unawaited(updates.install(prepare)),
                            child: const Text('Update'),
                          ),
                          IconButton(
                            tooltip: 'Later',
                            color: Brand.mist,
                            onPressed: updates.later,
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (updates.problem case final problem?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text(
                        '$problem You can also get it from '
                        'smolflock.zamansheikh.com.',
                        style: const TextStyle(color: Brand.coral),
                      ),
                    ),
                  if (progress != null)
                    LinearProgressIndicator(
                      value: progress > 0 && progress < 1 ? progress : null,
                      minHeight: 3,
                      backgroundColor: Brand.line,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  void _showNews(BuildContext context) {
    final release = updates.release;
    if (release == null) return;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          children: [
            Text(
              'New in ${release.version}',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            for (final line in release.news)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 3, right: 12),
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        size: 16,
                        color: Brand.sun,
                      ),
                    ),
                    Expanded(
                      child: Text(line, style: const TextStyle(height: 1.45)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Looks for a new version, now or every day.
class UpdateCard extends StatefulWidget {
  const UpdateCard(this.updates, {super.key});

  final Updates updates;

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  Updates get _updates => widget.updates;
  bool _isLooking = false;
  bool _hasLooked = false;

  Future<void> _look() async {
    setState(() => _isLooking = true);
    await _updates.look(asked: true);
    if (!mounted) return;
    setState(() {
      _isLooking = false;
      _hasLooked = true;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _updates,
    builder: (context, _) {
      final canUpdate = _updates.installer != null;
      return BrandCard(
        child: Column(
          children: [
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 4,
              ),
              title: const Text('Look for updates every day'),
              subtitle: Text(
                canUpdate
                    ? 'Asks GitHub if there is a new version, and sends nothing '
                          'else.'
                    : 'This copy was built from the code and cannot update '
                          'itself.',
              ),
              value: _updates.isOn && canUpdate,
              onChanged: canUpdate ? (on) => _updates.turn(on: on) : null,
            ),
            if (canUpdate)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                title: Text(
                  _isLooking
                      ? 'Looking'
                      : _updates.release != null
                      ? 'SmolFlock ${_updates.release!.version} is ready. Go '
                            'back to install it.'
                      : _hasLooked
                      ? _updates.couldAsk
                            ? 'You have the newest version.'
                            : 'GitHub cannot be reached right now.'
                      : 'Look now',
                ),
                trailing: _isLooking
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, color: Brand.sun),
                onTap: _isLooking ? null : _look,
              ),
          ],
        ),
      );
    },
  );
}
