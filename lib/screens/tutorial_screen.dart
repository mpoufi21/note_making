import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import '../config.dart';
import '../repo.dart';
import '../widgets/common.dart';

/// A short swipe-through tour of the app. Opens by itself the first time each
/// person signs in on a device, and again from Profile -> App tour.
class TutorialScreen extends StatefulWidget {
  const TutorialScreen({super.key});

  /// Shows the tour unless this person has already seen it on this device.
  static Future<void> maybeShow(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'tutorial_seen_${Repo.uid}';
    if (prefs.getBool(key) ?? false) return;
    await prefs.setBool(key, true);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const TutorialScreen()),
    );
  }

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

/// One page: a big icon, a title, what to do, and the buttons to look for.
typedef _Page = ({IconData icon, String title, String body, List<(IconData, String)> look});

class _TutorialScreenState extends State<TutorialScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_Page> _pages(bool admin) => [
    (
      icon: Icons.waving_hand_rounded,
      title: 'Welcome to ${AppConfig.appName}',
      body:
          'Every class, every day: notes your classmates share, all in one place. '
          'Here\'s a quick tour.',
      look: const [],
    ),
    (
      icon: Icons.calendar_today_rounded,
      title: 'Find notes by day',
      body:
          'The Days tab shows the week. Tap a day to see the notes for that day\'s classes, '
          'and tap a class name to show only that class.',
      look: const [(Icons.calendar_today, 'Days'), (Icons.chevron_right_rounded, 'Next week')],
    ),
    (
      icon: Icons.class_rounded,
      title: 'Or by class',
      body:
          'The Classes tab lists every class with all of its notes. '
          'Use search on the Days tab to find any note by its words.',
      look: const [(Icons.class_, 'Classes'), (Icons.search, 'Search')],
    ),
    (
      icon: Icons.edit_note_rounded,
      title: 'Share your notes',
      body:
          'Tap New note, pick the class and write. Add photos of the board, '
          'take a picture, or attach PDFs and other files.',
      look: const [
        (Icons.edit_note_rounded, 'New note'),
        (Icons.photo_library_outlined, 'Photos'),
        (Icons.attach_file, 'PDF / files'),
      ],
    ),
    (
      icon: Icons.forum_rounded,
      title: 'Like, react and comment',
      body:
          'Open a note to like it, add an emoji, or ask a question in the comments. '
          'Tap Reply under a comment to answer that person. '
          'You can also download a note as a PDF or Word file.',
      look: const [
        (Icons.favorite_border, 'Like'),
        (Icons.reply_rounded, 'Reply'),
        (Icons.download_rounded, 'Download'),
      ],
    ),
    (
      icon: Icons.notifications_rounded,
      title: 'Never miss a reply',
      body:
          'The bell shows new comments, replies and reactions on your notes. '
          'Choose what reaches your phone in Profile → Notification settings.',
      look: const [(Icons.notifications_outlined, 'Bell')],
    ),
    if (admin)
      (
        icon: Icons.admin_panel_settings_rounded,
        title: 'You\'re an admin',
        body:
            'Add classes and the days they meet in Profile → Manage classes. '
            'Classmates need the Join code to sign up: share it from Profile too.',
        look: const [(Icons.class_outlined, 'Manage classes'), (Icons.key_outlined, 'Join code')],
      ),
    (
      icon: Icons.person_rounded,
      title: 'Make it yours',
      body:
          'In Profile you can add a photo, pick a look, and show classmates a QR code '
          'to get the app. Want this tour again? It\'s in Profile → App tour.',
      look: const [
        (Icons.qr_code_2_rounded, 'Share with classmates'),
        (Icons.school_outlined, 'App tour'),
      ],
    ),
  ];

  void _next(int count) {
    if (_page == count - 1) {
      Navigator.pop(context);
      return;
    }
    _controller.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pages = _pages(AppScope.read(context).isAdmin);
    final last = _page == pages.length - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: AnimatedOpacity(
                  opacity: last ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: TextButton(
                    onPressed: last ? null : () => Navigator.pop(context),
                    child: const Text('Skip'),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final (i, page) in pages.indexed)
                    Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: MaxWidth(
                          width: 440,
                          child: Column(
                            children: [
                              if (i == 0)
                                const AppLogo(size: 112)
                              else
                                Container(
                                  width: 112,
                                  height: 112,
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(32),
                                  ),
                                  child: Icon(
                                    page.icon,
                                    size: 56,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                              const SizedBox(height: 32),
                              Text(
                                page.title,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                page.body,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                              if (page.look.isNotEmpty) ...[
                                const SizedBox(height: 24),
                                Text(
                                  'LOOK FOR',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final (icon, label) in page.look)
                                      Chip(avatar: Icon(icon, size: 18), label: Text(label)),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: MaxWidth(
                width: 440,
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < pages.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _page ? 22 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _page ? scheme.primary : scheme.outlineVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => _next(pages.length),
                        child: Text(last ? 'Get started' : 'Next'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
