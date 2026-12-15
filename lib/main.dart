import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'config.dart';
import 'push.dart';
import 'repo.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'screens/install_guide_screen.dart';
import 'screens/profile_screen.dart';
import 'theme.dart';
import 'util.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.load();
  if (AppConfig.isConfigured) {
    await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
    unawaited(Push.init());
  }
  runApp(const ClassNotesApp());
}

/// Follows the Supabase session: sign-in screen when signed out, the app when
/// signed in. [AppScope] sits above [MaterialApp] so every pushed page can use it.
class ClassNotesApp extends StatefulWidget {
  const ClassNotesApp({super.key});

  @override
  State<ClassNotesApp> createState() => _ClassNotesAppState();
}

class _ClassNotesAppState extends State<ClassNotesApp> {
  StreamSubscription<AuthState>? _sub;
  String? _uid;
  AppState? _app;
  // Replaced per user: a reused key would carry the old navigation stack over.
  var _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    if (!AppConfig.isConfigured) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_navigatorKey.currentState case final nav?) InstallGuideScreen.maybeShow(nav);
    });
    _setUser(Repo.session?.user.id);
    _sub = Repo.authChanges.listen(
      (state) {
        setState(() => _setUser(state.session?.user.id));
        if (state.event == AuthChangeEvent.passwordRecovery) {
          // Opened from a "reset password" email: ask for the new password right away.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final ctx = _navigatorKey.currentContext;
            if (ctx != null) showChangePasswordDialog(ctx);
          });
        }
      },
      onError: (Object e) {
        final ctx = _navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) showError(ctx, e);
      },
    );
  }

  void _setUser(String? uid) {
    if (uid == _uid) return; // e.g. token refresh
    _uid = uid;
    _navigatorKey = GlobalKey<NavigatorState>();
    final old = _app;
    // The old scope is still mounted until the next frame.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _app = uid == null ? null : (AppState()..start());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _app?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: ThemeController.mode,
      builder: (context, mode, _) {
        final app = MaterialApp(
          // A new user starts with a fresh navigation stack.
          key: ValueKey(_uid),
          title: AppConfig.appName,
          navigatorKey: _navigatorKey,
          debugShowCheckedModeBanner: false,
          theme: mode == Appearance.pop
              ? buildTheme(popScheme, pop: popStyle)
              : buildTheme(paperScheme),
          darkTheme: buildTheme(inkScheme),
          themeMode: mode.themeMode,
          home: !AppConfig.isConfigured
              ? const _NotConfiguredScreen()
              : _app == null
              ? const AuthScreen()
              : const _SignedInHome(),
        );
        final state = _app;
        return state == null ? app : AppScope(state: state, child: app);
      },
    );
  }
}

class _SignedInHome extends StatelessWidget {
  const _SignedInHome();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.me == null && state.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (state.me == null) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Couldn\'t load your account',
          message: friendlyError(state.error ?? 'Unknown error'),
          action: Wrap(
            spacing: 12,
            children: [
              FilledButton(onPressed: state.load, child: const Text('Try again')),
              OutlinedButton(onPressed: Repo.signOut, child: const Text('Sign out')),
            ],
          ),
        ),
      );
    }
    return const HomeShell();
  }
}

class _NotConfiguredScreen extends StatelessWidget {
  const _NotConfiguredScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: EmptyState(
        icon: Icons.settings_suggest_outlined,
        title: 'Almost there',
        message:
            'Add your Supabase URL and key to lib/config.dart, '
            'then rebuild the app. See README.md, step 1.',
      ),
    );
  }
}
