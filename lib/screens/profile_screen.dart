import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../app_update.dart';
import '../config.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'manage_classes_screen.dart';
import 'notifications_screen.dart';
import 'share_app_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _rename(BuildContext context, Profile me) async {
    final name = await _promptText(
      context,
      title: 'Your name',
      initial: me.displayName,
      maxLength: 40,
      action: 'Save',
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      await Repo.renameMe(name);
      if (context.mounted) await AppScope.read(context).reloadMe();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _changePhoto(BuildContext context, Profile me) async {
    final scheme = Theme.of(context).colorScheme;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose a photo'),
              onTap: () => Navigator.pop(c, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(c, 'camera'),
            ),
            if (me.avatarPath != null)
              ListTile(
                leading: Icon(Icons.delete_outline, color: scheme.error),
                title: Text('Remove photo', style: TextStyle(color: scheme.error)),
                onTap: () => Navigator.pop(c, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final app = AppScope.read(context);
    try {
      if (choice == 'remove') {
        await withProgress(context, 'Removing photo…', () => Repo.removeAvatar(me.avatarPath!));
      } else {
        final picked = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          preferredCameraDevice: CameraDevice.front,
          maxWidth: 512,
          maxHeight: 512,
          imageQuality: 85,
        );
        if (picked == null || !context.mounted) return;
        final photo = PendingUpload(
          name: picked.name,
          bytes: await picked.readAsBytes(),
          mimeType: picked.mimeType ?? mimeForName(picked.name),
          isImage: true,
        );
        if (!context.mounted) return;
        await withProgress(
          context,
          'Uploading photo…',
          () => Repo.setAvatar(photo, previous: me.avatarPath),
        );
      }
      await app.reloadMe();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final me = app.me!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          MaxWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Tooltip(
                          message: 'Change photo',
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _changePhoto(context, me),
                            child: Stack(
                              children: [
                                UserAvatar(profile: me, size: 72),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: scheme.primary,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: scheme.surface, width: 2),
                                    ),
                                    child: Icon(
                                      Icons.photo_camera_rounded,
                                      size: 14,
                                      color: scheme.onPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                me.displayName,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                Repo.email ?? '',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              if (me.isAdmin) ...[
                                const SizedBox(height: 6),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  avatar: const Icon(Icons.shield_outlined, size: 16),
                                  label: const Text('Admin'),
                                  backgroundColor: scheme.primaryContainer,
                                  side: BorderSide.none,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SectionHeader('Account'),
                _Group(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.account_circle_outlined),
                      title: const Text('Profile photo'),
                      onTap: () => _changePhoto(context, me),
                    ),
                    ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: const Text('Change name'),
                      onTap: () => _rename(context, me),
                    ),
                    ListTile(
                      leading: const Icon(Icons.password_outlined),
                      title: const Text('Change password'),
                      onTap: () => showChangePasswordDialog(context),
                    ),
                  ],
                ),
                const SectionHeader('Notifications'),
                _Group(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('Notification settings'),
                      subtitle: const Text('Choose what you are notified about'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()),
                      ),
                    ),
                  ],
                ),
                const SectionHeader('Appearance'),
                const _AppearancePicker(),
                if (me.isAdmin) ...[
                  const SectionHeader('Admin'),
                  _Group(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.class_outlined),
                        title: const Text('Manage classes'),
                        subtitle: const Text('Names, colors and class days'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ManageClassesScreen()),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.key_outlined),
                        title: const Text('Join code'),
                        subtitle: const Text('Classmates need it to sign up'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showJoinCode(context),
                      ),
                      ListTile(
                        leading: const Icon(Icons.group_outlined),
                        title: const Text('Members'),
                        subtitle: const Text('See who joined, make co-admins'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const _MembersScreen()),
                        ),
                      ),
                    ],
                  ),
                ],
                const SectionHeader('Get the app'),
                _Group(
                  children: [
                    ValueListenableBuilder(
                      valueListenable: AppUpdate.available,
                      builder: (context, update, _) => update == null
                          ? ListTile(
                              leading: const Icon(Icons.android),
                              title: const Text('Android app'),
                              subtitle: Text(
                                AppUpdate.supported
                                    ? 'Up to date (build ${AppConfig.appBuild})'
                                    : 'Download the latest APK',
                              ),
                              trailing: const Icon(Icons.open_in_new_rounded),
                              onTap: () => launchUrl(
                                Uri.parse(AppConfig.apkUrl),
                                mode: LaunchMode.externalApplication,
                              ),
                            )
                          : ListTile(
                              leading: Badge(
                                child: Icon(Icons.system_update_rounded, color: scheme.primary),
                              ),
                              title: const Text('Update available'),
                              subtitle: Text(
                                'Tap to download build $update '
                                '(you have build ${AppConfig.appBuild})',
                              ),
                              trailing: const Icon(Icons.download_rounded),
                              onTap: AppUpdate.download,
                            ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.phone_iphone),
                      title: const Text('iPhone / iPad'),
                      subtitle: const Text('Add the website to your Home Screen'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showIosInstall(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.qr_code_2_rounded),
                      title: const Text('Share with classmates'),
                      subtitle: const Text('Show a QR code they can scan'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ShareAppScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                  onPressed: () async {
                    if (await confirm(
                      context,
                      title: 'Sign out?',
                      message: 'You can sign back in any time.',
                      action: 'Sign out',
                    )) {
                      await Repo.signOut();
                    }
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                ),
                const SizedBox(height: 16),
                Text(
                  AppConfig.appName,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 56),
          children[i],
        ],
      ],
    ),
  );
}

Future<String?> _promptText(
  BuildContext context, {
  required String title,
  String? initial,
  String? label,
  String? helper,
  int? maxLength,
  bool obscure = false,
  String action = 'OK',
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: obscure,
        maxLength: maxLength,
        decoration: InputDecoration(labelText: label, helperText: helper),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
          onPressed: () => Navigator.pop(c, controller.text),
          child: Text(action),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

Future<void> showChangePasswordDialog(BuildContext context) async {
  final password = await _promptText(
    context,
    title: 'New password',
    label: 'Password',
    helper: 'At least 6 characters',
    obscure: true,
    action: 'Change',
  );
  if (password == null || !context.mounted) return;
  if (password.length < 6) {
    showSnack(context, 'Password must be at least 6 characters', error: true);
    return;
  }
  try {
    await Repo.changePassword(password);
    if (context.mounted) showSnack(context, 'Password changed');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

Future<void> _showJoinCode(BuildContext context) async {
  final String code;
  try {
    code = await Repo.getJoinCode();
  } catch (e) {
    if (context.mounted) showError(context, e);
    return;
  }
  if (!context.mounted) return;
  final change = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Join code'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Share this with classmates so they can create an account.'),
          const SizedBox(height: 16),
          SelectableText(
            code,
            style: Theme.of(
              c,
            ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 2),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Change')),
        FilledButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: code));
            Navigator.pop(c, false);
            showSnack(context, 'Join code copied');
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
      ],
    ),
  );
  if (change != true || !context.mounted) return;
  final next = await _promptText(
    context,
    title: 'New join code',
    initial: code,
    helper: 'Old code stops working. Existing accounts are not affected.',
    action: 'Save',
  );
  if (next == null || !context.mounted) return;
  try {
    await Repo.setJoinCode(next);
    if (context.mounted) showSnack(context, 'Join code updated');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

void _showIosInstall(BuildContext context) {
  final steps = [
    if (!kIsWeb) 'On your iPhone, open ${AppConfig.webUrl} in Safari.',
    'Tap the Share button (square with an arrow).',
    'Scroll down and tap "Add to Home Screen".',
    'Tap "Add". The app now has its own icon and opens full screen.',
  ];
  showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.phone_iphone),
      title: const Text('Install on iPhone'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 11,
                    child: Text('${i + 1}', style: const TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(steps[i])),
                ],
              ),
            ),
        ],
      ),
      actions: [
        if (!kIsWeb)
          TextButton(
            onPressed: () => Clipboard.setData(const ClipboardData(text: AppConfig.webUrl)),
            child: const Text('Copy link'),
          ),
        FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Got it')),
      ],
    ),
  );
}

class _MembersScreen extends StatefulWidget {
  const _MembersScreen();

  @override
  State<_MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<_MembersScreen> {
  List<Profile>? _members;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await Repo.fetchMembers();
      if (mounted) setState(() => (_members = m, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _setRole(Profile p, String role) async {
    try {
      await Repo.setRole(p.id, role);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = _members;
    return Scaffold(
      appBar: AppBar(title: Text(members == null ? 'Members' : 'Members · ${members.length}')),
      body: switch ((members, _error)) {
        (null, final Object e) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Couldn\'t load members',
          message: friendlyError(e),
          action: FilledButton(onPressed: _load, child: const Text('Try again')),
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<Profile> list, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            MaxWidth(
              child: _Group(
                children: [
                  for (final p in list)
                    ListTile(
                      leading: UserAvatar(profile: p),
                      title: Text(p.displayName),
                      subtitle: Text(p.isAdmin ? 'Admin' : 'Member'),
                      trailing: p.id == Repo.uid
                          ? const Text('You')
                          : PopupMenuButton<String>(
                              onSelected: (role) => _setRole(p, role),
                              itemBuilder: (_) => [
                                if (p.isAdmin)
                                  const PopupMenuItem(value: 'member', child: Text('Remove admin'))
                                else
                                  const PopupMenuItem(value: 'admin', child: Text('Make admin')),
                              ],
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

/// One preview tile per [Appearance], painted in that look's own colours.
class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker();

  static const _options = [
    (Appearance.system, 'Auto'),
    (Appearance.light, 'Light'),
    (Appearance.dark, 'Dark'),
    (Appearance.pop, 'Girly pop'),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: ThemeController.mode,
      builder: (context, mode, _) => Row(
        children: [
          for (final (value, label) in _options)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _AppearanceTile(
                  label: label,
                  schemes: switch (value) {
                    Appearance.system => [paperScheme, inkScheme],
                    Appearance.light => [paperScheme],
                    Appearance.dark => [inkScheme],
                    Appearance.pop => [popScheme],
                  },
                  pop: value == Appearance.pop,
                  selected: mode == value,
                  onTap: () => ThemeController.set(value),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppearanceTile extends StatelessWidget {
  const _AppearanceTile({
    required this.label,
    required this.schemes,
    required this.selected,
    required this.onTap,
    this.pop = false,
  });

  final String label;
  final List<ColorScheme> schemes;
  final bool selected;
  final VoidCallback onTap;

  /// Previews the Girly pop gradient instead of a flat colour.
  final bool pop;

  Widget _backdrop(ColorScheme s, Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      color: pop ? null : s.surface,
      gradient: pop ? popStyle.backdrop : null,
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Column(
          children: [
            Container(
              height: 64,
              clipBehavior: Clip.antiAlias,
              decoration: ShapeDecoration(
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 2.5 : 1,
                  ),
                ),
              ),
              child: Stack(
                children: [
                  Row(
                    children: [
                      for (final s in schemes)
                        Expanded(
                          child: _backdrop(
                            s,
                            Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final c in [s.primary, s.secondary, s.tertiary])
                                      Container(
                                        width: 12,
                                        height: 12,
                                        margin: const EdgeInsets.symmetric(horizontal: 2),
                                        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (selected)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Icon(Icons.check_circle, size: 16, color: scheme.primary),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
