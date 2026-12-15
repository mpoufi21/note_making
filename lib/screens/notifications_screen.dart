import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_state.dart';
import '../models.dart';
import '../push.dart';
import '../repo.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'install_guide_screen.dart';
import 'note_detail_screen.dart';

const _likeRed = Color(0xFFE5484D);

/// App-bar bell with the unread count; opens [NotificationsScreen].
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: AppScope.read(context).unread,
      builder: (context, count, _) => IconButton(
        tooltip: count == 0 ? 'Notifications' : '$count new notifications',
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text(count > 99 ? '99+' : '$count'),
          child: Icon(count > 0 ? Icons.notifications_rounded : Icons.notifications_outlined),
        ),
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
      ),
    );
  }
}

/// One-time suggestion after sign-in to turn on push for this device.
Future<void> offerPush(BuildContext context) async {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final turnedOn = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                child: Icon(Icons.notifications_active_rounded, size: 36, color: scheme.primary),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Get notified?',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Know when classmates post notes, and when someone comments on, '
              'replies to or reacts to yours, even when the app is closed.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              // Push.enable asks for permission first thing: iPhone only allows
              // that straight from a tap.
              onPressed: () async {
                final on = await Push.enable();
                if (c.mounted) Navigator.pop(c, on);
              },
              icon: const Icon(Icons.notifications_rounded),
              label: const Text('Turn on notifications'),
            ),
            const SizedBox(height: 4),
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          ],
        ),
      ),
    ),
  );
  if (turnedOn != true) {
    await Push.decline();
  } else if (context.mounted) {
    showSnack(context, 'Notifications are on for this device');
  }
}

/// Push on this device: a switch, or why it isn't available.
class _PushTile extends StatelessWidget {
  const _PushTile();

  Future<void> _set(BuildContext context, bool on) async {
    if (!on) return Push.disable();
    if (!await Push.enable() && context.mounted && Push.state.value == PushState.off) {
      showSnack(context, 'Couldn\'t turn on notifications. Try again.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: Push.state,
      builder: (context, state, _) => switch (state) {
        PushState.on || PushState.off => SwitchListTile(
          secondary: const Icon(Icons.notifications_active_outlined),
          title: const Text('Push notifications'),
          subtitle: const Text('On this device, even when the app is closed'),
          value: state == PushState.on,
          onChanged: (on) => _set(context, on),
        ),
        PushState.needsInstall => ListTile(
          leading: const Icon(Icons.ios_share),
          title: const Text('Add Class Notes to your Home Screen'),
          subtitle: const Text(
            'iPhone only allows notifications for the installed app. Tap to see how.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const InstallGuideScreen()),
          ),
        ),
        PushState.blocked => ListTile(
          leading: const Icon(Icons.notifications_off_outlined),
          title: const Text('Notifications are blocked'),
          subtitle: Text(
            kIsWeb
                ? 'Allow notifications for this site in your browser\'s settings, '
                      'then reload the page.'
                : 'Allow them in Settings → Apps → Class Notes → Notifications.',
          ),
        ),
        PushState.unsupported => const ListTile(
          leading: Icon(Icons.notifications_off_outlined),
          title: Text('Push notifications aren\'t available here'),
          subtitle: Text('Use the Android app, or Chrome, Edge, Firefox or Safari.'),
        ),
      },
    );
  }
}

/// Everything classmates did that concerns you, newest first. Opening it marks
/// everything read; what was new stays highlighted until you leave.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification>? _items;
  Object? _error;
  final _fresh = <String>{};
  late final RealtimeChannel _channel;
  final _debounce = Debouncer();

  @override
  void initState() {
    super.initState();
    _load();
    _channel = Repo.watch(['notifications'], (_) => _debounce(_load));
  }

  @override
  void dispose() {
    _debounce.dispose();
    Repo.unwatch(_channel);
    super.dispose();
  }

  Future<void> _load() async {
    final app = AppScope.read(context);
    try {
      final items = await Repo.notifications();
      if (!mounted) return;
      final unread = [
        for (final n in items)
          if (!n.read) n.id,
      ];
      setState(() {
        _items = items;
        _error = null;
        _fresh.addAll(unread);
      });
      if (unread.isNotEmpty) {
        await Repo.markNotificationsRead();
        await app.refreshUnread();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _remove(AppNotification n) async {
    setState(() => _items = [...?_items]..remove(n));
    try {
      await Repo.deleteNotification(n.id);
    } catch (e) {
      if (mounted) showError(context, e);
      _load();
    }
  }

  Future<void> _clearAll() async {
    if (!await confirm(
      context,
      title: 'Clear all notifications?',
      message: 'This removes them from this list on all your devices.',
      action: 'Clear all',
    )) {
      return;
    }
    try {
      await Repo.clearNotifications();
      if (mounted) setState(() => _items = const []);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _open(AppNotification n) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => NoteDetailScreen(noteId: n.noteId)),
  );

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final fresh = [...?items?.where((n) => _fresh.contains(n.id))];
    final earlier = [...?items?.where((n) => !_fresh.contains(n.id))];

    Widget tile(AppNotification n) => Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _remove(n),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
      ),
      child: _NotificationTile(n, fresh: _fresh.contains(n.id), onTap: () => _open(n)),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (items != null && items.isNotEmpty)
            IconButton(
              tooltip: 'Clear all',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _clearAll,
            ),
          IconButton(
            tooltip: 'Notification settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: switch ((items, _error)) {
        (null, final Object e) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Couldn\'t load notifications',
          message: friendlyError(e),
          action: FilledButton(onPressed: _load, child: const Text('Try again')),
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<AppNotification> list, _) when list.isEmpty => const EmptyState(
          icon: Icons.notifications_none_rounded,
          title: 'You\'re all caught up',
          message:
              'New notes, comments on your notes, replies, likes and reactions '
              'will show up here.',
        ),
        _ => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              MaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Suggest push until it is on (or impossible) on this device.
                    ValueListenableBuilder(
                      valueListenable: Push.state,
                      builder: (context, state, _) => state == PushState.off
                          ? const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: Card(child: _PushTile()),
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (fresh.isNotEmpty) ...[const SectionHeader('New'), ...fresh.map(tile)],
                    if (earlier.isNotEmpty) ...[
                      SectionHeader(fresh.isEmpty ? 'Recent' : 'Earlier'),
                      ...earlier.map(tile),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      },
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile(this.n, {required this.fresh, required this.onTap});

  final AppNotification n;
  final bool fresh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final className = AppScope.of(context).classById(n.classId)?.name;
    final kind = NotificationKind.fromId(n.kind);

    final action = switch (kind) {
      NotificationKind.newNote => className == null ? ' posted a note' : ' posted in $className',
      NotificationKind.comment => ' commented on your note',
      NotificationKind.reply => ' replied to your comment',
      NotificationKind.reaction =>
        n.emoji == null ? ' liked your note' : ' reacted ${n.emoji} to your note',
      NotificationKind.commentLike => ' liked your comment',
    };
    final detail = switch (n.commentBody) {
      final body? => '“$body”',
      null => n.noteTitle,
    };

    // Small badge on the avatar: the emoji itself, or an icon for the kind.
    final Widget badgeChild;
    final Color badgeColor;
    switch (kind) {
      case NotificationKind.reaction when n.emoji != null:
        badgeColor = scheme.surfaceContainerHighest;
        badgeChild = Text(n.emoji!, style: const TextStyle(fontSize: 11, height: 1.1));
      case NotificationKind.reaction || NotificationKind.commentLike:
        badgeColor = _likeRed;
        badgeChild = const Icon(Icons.favorite_rounded, size: 11, color: Colors.white);
      case NotificationKind.newNote:
        badgeColor = scheme.primary;
        badgeChild = Icon(kind.icon, size: 13, color: scheme.onPrimary);
      case NotificationKind.comment || NotificationKind.reply:
        badgeColor = scheme.secondary;
        badgeChild = Icon(kind.icon, size: 11, color: scheme.onSecondary);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: fresh
          ? Color.alphaBlend(
              scheme.primaryContainer.withValues(alpha: 0.5),
              theme.cardTheme.color ?? scheme.surfaceContainerLow,
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  UserAvatar(profile: n.actor, size: 44),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.surface, width: 2),
                      ),
                      child: badgeChild,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: n.actor.displayName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: action),
                        ],
                      ),
                      style: theme.textTheme.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      timeAgo(n.createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
                    ),
                  ],
                ),
              ),
              if (fresh)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 4),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Which kinds of notification you get. Turned-off kinds are not created at
/// all, so they show up neither in the list nor as push notifications.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  Set<String>? _muted;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final muted = await Repo.mutedNotificationKinds();
      if (mounted) {
        setState(() {
          _muted = muted;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _set(NotificationKind kind, bool on) async {
    final before = _muted!;
    final next = {...before};
    if (on) {
      next.remove(kind.id);
    } else {
      next.add(kind.id);
    }
    setState(() => _muted = next);
    try {
      await Repo.setMutedNotificationKinds(next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _muted = before);
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = _muted;
    return Scaffold(
      appBar: AppBar(title: const Text('Notification settings')),
      body: switch ((muted, _error)) {
        (null, final Object e) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Couldn\'t load your settings',
          message: friendlyError(e),
          action: FilledButton(onPressed: _load, child: const Text('Try again')),
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final Set<String> muted, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            MaxWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader('This device'),
                  const Card(child: _PushTile()),
                  const SectionHeader('Notify me about'),
                  Card(
                    child: Column(
                      children: [
                        for (final (i, kind) in NotificationKind.values.indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 56),
                          SwitchListTile(
                            secondary: Icon(kind.icon),
                            title: Text(kind.label),
                            subtitle: Text(kind.description),
                            value: !muted.contains(kind.id),
                            onChanged: (on) => _set(kind, on),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                    child: Text(
                      'These follow your account on every device. Turned-off kinds '
                      'don\'t appear in the list or as push notifications.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      },
    );
  }
}
