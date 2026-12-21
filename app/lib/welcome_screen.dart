import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart' hide Phone;
import 'package:smolflock/smolflock.dart';

import 'flock_bird.dart';
import 'l10n/app_localizations.dart';
import 'phone.dart';

/// Shown until this phone is in a flock.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.phone, required this.onJoin});

  final Phone phone;
  final void Function(FlockInvite invite) onJoin;

  Future<void> _scan(BuildContext context) async {
    final key = await Navigator.of(
      context,
    ).push<FlockInvite>(MaterialPageRoute(builder: (_) => const ScanScreen()));
    if (key != null) onJoin(key);
  }

  Future<void> _type(BuildContext context) async {
    final key = await showDialog<FlockInvite>(
      context: context,
      builder: (_) => const JoinCodeDialog(),
    );
    if (key != null) onJoin(key);
  }

  Future<void> _create() async =>
      onJoin(FlockInvite(await FlockKey.generate()));

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context);
    final handheld = phone.isHandheld;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 520,
                  minHeight: (box.maxHeight - 56).clamp(0, double.infinity),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FlockBird(size: 132),
                        const SizedBox(height: 36),
                        Text(
                          l.welcomeTitle,
                          style: text.headlineLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l.welcomeLead(phone.noun),
                          style: text.bodyLarge?.copyWith(
                            color: Brand.mist,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 36),
                      child: Column(
                        children: [
                          FilledButton(
                            onPressed: _create,
                            child: Text(l.start),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () =>
                                handheld ? _scan(context) : _type(context),
                            child: Text(l.joinMyDevices),
                          ),
                          if (handheld) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => _type(context),
                              child: Text(l.typeAJoinCode),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Finds a join code with the camera.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _camera = MobileScannerController(formats: [BarcodeFormat.qrCode]);
  bool _done = false;
  bool _unrelated = false;

  @override
  void dispose() {
    unawaited(_camera.dispose());
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    for (final code in capture.barcodes) {
      final text = code.rawValue;
      if (text == null || _done) continue;
      try {
        final key = await FlockInvite.parse(text);
        if (_done || !mounted) return;
        _done = true;
        Navigator.of(context).pop(key);
        return;
      } on FormatException {
        if (mounted) setState(() => _unrelated = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: AppBar(),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _camera,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? AppLocalizations.of(context).cameraNotAllowed
                    : AppLocalizations.of(context).cameraMissing,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Brand.ink,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                _unrelated
                    ? AppLocalizations.of(context).notOurCode
                    : AppLocalizations.of(context).scanHint,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class JoinCodeDialog extends StatefulWidget {
  const JoinCodeDialog({super.key});

  @override
  State<JoinCodeDialog> createState() => _JoinCodeDialogState();
}

class _JoinCodeDialogState extends State<JoinCodeDialog> {
  final _code = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    try {
      final key = await FlockInvite.parse(_code.text);
      if (mounted) Navigator.of(context).pop(key);
    } on FormatException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(AppLocalizations.of(context).typeTheJoinCode),
    content: TextField(
      controller: _code,
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.characters,
      minLines: 1,
      maxLines: 2,
      inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
      textInputAction: TextInputAction.done,
      onChanged: (_) {
        if (_problem != null) setState(() => _problem = null);
      },
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        hintText: 'XXXXX-XXXXX-XXXXX-XXXXX-XXXXX',
        errorText: _problem,
        errorMaxLines: 3,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(AppLocalizations.of(context).cancel),
      ),
      TextButton(
        onPressed: _submit,
        child: Text(AppLocalizations.of(context).join),
      ),
    ],
  );
}
