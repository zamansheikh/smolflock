import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'about_screen.dart';
import 'chat.dart';
import 'chat_screen.dart';
import 'devices_screen.dart';
import 'flock_bird.dart';
import 'l10n/app_localizations.dart';
import 'lender.dart';
import 'link.dart';
import 'local_model.dart';
import 'model_setup.dart';
import 'update_view.dart';
import 'updates.dart';
import 'widgets.dart';
import 'work.dart';
import 'work_panel.dart';

/// Chat, work and devices, for a device that is in a flock.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.flockKey,
    required this.lender,
    required this.model,
    required this.chats,
    required this.updates,
    required this.onLeave,
  });

  final FlockKey flockKey;
  final Lender lender;
  final LocalModel model;
  final ChatStore chats;
  final Updates updates;
  final VoidCallback onLeave;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<(IconData, IconData, String)> _tabs(AppLocalizations l) => [
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, l.chat),
    (Icons.checklist_rounded, Icons.checklist_rounded, l.work),
    (Icons.devices_rounded, Icons.devices_rounded, l.devices),
  ];

  late final _link = FlockLink(
    flockKey: widget.flockKey,
    lender: widget.lender,
    model: widget.model,
    discover: widget.lender.announce,
  );
  late final _work = FlockWork(_link);
  late final _chat = FlockChat(
    store: widget.chats,
    settings: widget.lender.settings,
    team: () => _link.team,
    teamChanges: () => _link.teamChanges,
  );
  late final _setup = ModelSetup(
    widget.model,
    beforeChange: _stopWork,
    others: () => _link.others,
  );
  late final AppLifecycleListener _lifecycle;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_link.open());
    _lifecycle = AppLifecycleListener(
      onHide: () {
        unawaited(_link.hearOthers(on: false));
        // An app may not use the graphics chip once it is out of sight.
        if (!widget.lender.phone.worksInBackground) _chat.stop();
        widget.lender.pause();
      },
      onShow: () {
        unawaited(_link.hearOthers(on: true));
        unawaited(widget.lender.resume());
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _setup.dispose();
    _chat.dispose();
    _work.dispose();
    unawaited(_link.close().whenComplete(_link.dispose));
    super.dispose();
  }

  Future<void> _stopWork() async {
    _chat.stop();
    await widget.lender.stop();
  }

  void _showAbout() => unawaited(
    AboutScreen.open(
      context,
      updates: widget.updates,
      models: widget.model.store.models,
    ),
  );

  void _showCode() => unawaited(
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CodeSheet(invite: _link.invite),
    ),
  );

  Future<void> _confirmLeave() async {
    final noun = widget.lender.phone.noun;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).joinAnotherFlockQuestion),
        content: Text(AppLocalizations.of(context).leavesFlock(noun)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context).stay),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context).leave),
          ),
        ],
      ),
    );
    if (leave ?? false) widget.onLeave();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final l = AppLocalizations.of(context);
      final wide = box.maxWidth >= 720;
      final tabs = IndexedStack(
        index: _tab,
        children: [
          ChatScreen(chat: _chat, link: _link, setup: _setup),
          _page(l.work, WorkPanel(work: _work, onNoDevice: () => _go(2)), 720),
          _page(
            l.devices,
            DevicesScreen(
              link: _link,
              setup: _setup,
              version: widget.updates.version,
              onAdd: _showCode,
              onAbout: _showAbout,
            ),
            520,
            menu: true,
          ),
        ],
      );
      final pages = Column(
        children: [
          UpdateBanner(widget.updates, prepare: _stopWork),
          Expanded(child: tabs),
        ],
      );
      return Scaffold(
        // Swiping it open would get in the way on the other pages.
        drawer: _tab == 0
            ? ChatDrawer(
                _chat,
                version: widget.updates.version,
                onAbout: _showAbout,
              )
            : null,
        body: SafeArea(
          child: wide
              ? Row(
                  children: [
                    NavigationRail(
                      backgroundColor: Colors.transparent,
                      indicatorColor: Brand.sun,
                      labelType: NavigationRailLabelType.all,
                      leading: const Padding(
                        padding: EdgeInsets.fromLTRB(0, 12, 0, 20),
                        child: FlockBird(size: 34),
                      ),
                      trailing: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextButton(
                          onPressed: _showAbout,
                          style: TextButton.styleFrom(
                            foregroundColor: Brand.mist,
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.info_outline_rounded, size: 20),
                              const SizedBox(height: 4),
                              Text(
                                widget.updates.version,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
                      selectedIndex: _tab,
                      onDestinationSelected: _go,
                      destinations: [
                        for (final (icon, selected, label) in _tabs(l))
                          NavigationRailDestination(
                            icon: Icon(icon),
                            selectedIcon: Icon(selected, color: Brand.ink),
                            label: Text(label),
                          ),
                      ],
                    ),
                    const VerticalDivider(width: 1, color: Brand.line),
                    Expanded(child: pages),
                  ],
                )
              : pages,
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                height: 64,
                backgroundColor: Brand.ink,
                indicatorColor: Brand.sun,
                selectedIndex: _tab,
                onDestinationSelected: _go,
                destinations: [
                  for (final (icon, selected, label) in _tabs(l))
                    NavigationDestination(
                      icon: Icon(icon),
                      selectedIcon: Icon(selected, color: Brand.ink),
                      label: label,
                    ),
                ],
              ),
      );
    },
  );

  void _go(int tab) => setState(() => _tab = tab);

  Widget _page(String title, Widget child, double width, {bool menu = false}) =>
      Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (menu)
                    PopupMenuButton<VoidCallback>(
                      tooltip: AppLocalizations.of(context).more,
                      onSelected: (action) => action(),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _showCode,
                          child: Text(
                            AppLocalizations.of(context).showJoinCode,
                          ),
                        ),
                        PopupMenuItem(
                          value: _confirmLeave,
                          child: Text(
                            AppLocalizations.of(context).joinAnotherFlock,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: child,
              ),
            ),
          ),
        ],
      );
}
