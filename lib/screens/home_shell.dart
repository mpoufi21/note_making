import 'package:flutter/material.dart';

import '../app_state.dart';
import '../app_update.dart';
import '../config.dart';
import '../push.dart';
import '../widgets/common.dart';
import 'classes_screen.dart';
import 'days_screen.dart';
import 'note_detail_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'tutorial_screen.dart';

/// Bottom navigation on phones, side rail on tablets and laptops.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;

  static const _destinations = [
    (icon: Icons.calendar_today_outlined, selected: Icons.calendar_today, label: 'Days'),
    (icon: Icons.class_outlined, selected: Icons.class_, label: 'Classes'),
    (icon: Icons.person_outline, selected: Icons.person, label: 'Profile'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppUpdate.available.addListener(_onUpdate);
    AppUpdate.check();
    Push.openNote.addListener(_openNote);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openNote();
      _start();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppUpdate.available.removeListener(_onUpdate);
    Push.openNote.removeListener(_openNote);
    super.dispose();
  }

  /// A tapped push notification names the note to show.
  void _openNote() {
    final id = Push.openNote.value;
    if (id == null || !mounted) return;
    Push.openNote.value = null;
    Navigator.push(context, MaterialPageRoute(builder: (_) => NoteDetailScreen(noteId: id)));
  }

  /// The tour on a first sign-in, then the offer to turn on phone notifications.
  Future<void> _start() async {
    final resumed = Push.resume();
    await TutorialScreen.maybeShow(context);
    await resumed;
    if (mounted && await Push.shouldOffer() && mounted) await offerPush(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    AppUpdate.check();
    // Live updates may have dropped while the app was in the background.
    AppScope.read(context).refreshUnread();
  }

  void _onUpdate() {
    if (!mounted) return;
    setState(() {});
    AppUpdate.prompt(context);
  }

  /// The Profile tab shows a dot while an app update is waiting there.
  Widget _icon(int index, IconData icon) =>
      index == 2 && AppUpdate.available.value != null ? Badge(child: Icon(icon)) : Icon(icon);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final body = IndexedStack(
      index: _tab,
      children: const [DaysScreen(), ClassesScreen(), ProfileScreen()],
    );

    if (width < 840) {
      return Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            for (final (i, d) in _destinations.indexed)
              NavigationDestination(
                icon: _icon(i, d.icon),
                selectedIcon: _icon(i, d.selected),
                label: d.label,
              ),
          ],
        ),
      );
    }

    final extended = width >= 1200;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppLogo(size: 36),
                  if (extended) ...[
                    const SizedBox(width: 10),
                    Text(
                      AppConfig.appName,
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ],
              ),
            ),
            destinations: [
              for (final (i, d) in _destinations.indexed)
                NavigationRailDestination(
                  icon: _icon(i, d.icon),
                  selectedIcon: _icon(i, d.selected),
                  label: Text(d.label),
                ),
            ],
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
