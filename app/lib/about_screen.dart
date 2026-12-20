import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'flock_bird.dart';
import 'phone_model.dart';
import 'update_view.dart';
import 'updates.dart';
import 'widgets.dart';

/// What this is, which version it is, and where to find more.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, required this.updates, required this.models});

  final Updates updates;

  /// They are not ours, so the licenses name them.
  final List<PhoneModel> models;

  static Future<void> open(
    BuildContext context, {
    required Updates updates,
    required List<PhoneModel> models,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AboutScreen(updates: updates, models: models),
    ),
  );

  static const _repository = 'https://github.com/zamansheikh/smolflock';

  static const _links = [
    (Icons.public_rounded, 'Website', 'https://smolflock.zamansheikh.com'),
    (Icons.code_rounded, 'Source code', _repository),
    (
      Icons.auto_awesome_rounded,
      'What is new',
      '$_repository/blob/main/CHANGELOG.md',
    ),
    (
      Icons.lock_outline_rounded,
      'Privacy',
      'https://smolflock.zamansheikh.com/privacy/',
    ),
    (
      Icons.bug_report_outlined,
      'Report a problem',
      '$_repository/issues/new/choose',
    ),
  ];

  static const _promises = [
    'Your words stay on devices you own.',
    'No account, no ads, no tracking.',
    'It works without internet.',
  ];

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException {
      // There may be no browser.
    }
    if (opened) return;
    await Clipboard.setData(ClipboardData(text: url));
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('No browser here. Address copied.')),
      );
  }

  void _showLicenses(BuildContext context) => showLicensePage(
    context: context,
    applicationName: 'SmolFlock',
    applicationVersion: updates.version,
    applicationIcon: const Padding(
      padding: EdgeInsets.all(12),
      child: FlockBird(size: 56),
    ),
    applicationLegalese: 'Apache License 2.0',
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: Brand.background,
      child: Scaffold(
        appBar: AppBar(title: const Text('About')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              children: [
                const Center(child: FlockBird(size: 96)),
                const SizedBox(height: 20),
                Text(
                  'SmolFlock',
                  textAlign: TextAlign.center,
                  style: text.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  'Version ${updates.version}${kDebugMode ? ', debug' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Brand.mist, fontSize: 16),
                ),
                const SizedBox(height: 20),
                Text(
                  'Your phones and computers, one AI team.',
                  textAlign: TextAlign.center,
                  style: text.titleMedium,
                ),
                const SizedBox(height: 24),
                BrandCard(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                    child: Column(
                      children: [
                        for (final promise in _promises)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_rounded,
                                  color: Brand.sun,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: Text(promise)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (!isFromStore) ...[
                  UpdateCard(updates),
                  const SizedBox(height: 12),
                ],
                BrandCard(
                  child: Column(
                    children: [
                      for (final (icon, title, url) in _links)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                          ),
                          leading: Icon(icon, color: Brand.sky),
                          title: Text(title),
                          trailing: const Icon(
                            Icons.open_in_new_rounded,
                            size: 18,
                            color: Brand.mist,
                          ),
                          onTap: () => unawaited(_open(context, url)),
                        ),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                        ),
                        leading: const Icon(
                          Icons.description_outlined,
                          color: Brand.sky,
                        ),
                        title: const Text('Licenses'),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: Brand.mist,
                        ),
                        onTap: () => _showLicenses(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Free and open source, Apache License 2.0. The models are '
                  'made by others and have their own licenses:\n'
                  '${[for (final m in models) '${m.name}: ${m.license}'].join('\n')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Brand.mist,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
