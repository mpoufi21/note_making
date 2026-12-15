import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../browser.dart' if (dart.library.js_interop) '../browser_web.dart' as browser;
import '../config.dart';

/// Step-by-step help for adding the website to an iPhone or iPad Home Screen,
/// which websites can't do themselves. Opens by itself the first time the site
/// is visited on an iPhone, and every time it's opened from the iPhone QR
/// code (`?install`).
class InstallGuideScreen extends StatelessWidget {
  const InstallGuideScreen({super.key});

  static const _seenKey = 'install_guide_seen';

  /// At startup: shows the guide if this is an iPhone/iPad browser and the
  /// person came from the QR code or hasn't seen it yet.
  static Future<void> maybeShow(NavigatorState navigator) async {
    final fromQr = browser.takeInstallParam();
    if (!browser.iosNotInstalled) return;
    final prefs = await SharedPreferences.getInstance();
    if (!fromQr && (prefs.getBool(_seenKey) ?? false)) return;
    await prefs.setBool(_seenKey, true);
    await navigator.push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const InstallGuideScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final onIos = browser.iosNotInstalled;
    final browserName = browser.iosBrowser;
    final safari = browserName == 'Safari';
    // Safari 26 moved Share into the ⋯ menu (unless the tab bar layout is changed).
    final menuFirst = safari && (!onIos || browser.iosVersion == 0 || browser.iosVersion >= 26);
    final steps = <(IconData, String, String?)>[
      if (!onIos)
        (
          Icons.qr_code_2_rounded,
          'On the iPhone, open the website in Safari or Chrome',
          'Scan the iPhone QR code (Profile → Share with classmates) or go to ${AppConfig.webUrl}',
        ),
      if (browserName == 'Chrome')
        (
          Icons.ios_share_rounded,
          'Tap Share',
          'The square with an arrow, at the right end of the address bar. '
              'Not there? Tap ⋯, then Share.',
        )
      else if (!safari)
        (
          Icons.more_horiz_rounded,
          'Open the $browserName menu, then tap Share',
          'The ⋯ or ☰ button.',
        )
      else if (menuFirst) ...[
        (
          Icons.more_horiz_rounded,
          'Tap ⋯',
          browser.isIpad
              ? 'Next to the address bar.'
              : 'At the bottom right, next to the address bar.',
        ),
        (
          Icons.ios_share_rounded,
          'Tap Share',
          'If you see the Share button straight away, tap it.',
        ),
      ] else
        (
          Icons.ios_share_rounded,
          'Tap Share',
          browser.isIpad ? 'At the top right of Safari.' : 'In the middle of Safari\'s bottom bar.',
        ),
      (
        Icons.add_box_outlined,
        'Tap "Add to Home Screen"',
        'Scroll down the list if you don\'t see it.',
      ),
      if (menuFirst)
        (Icons.toggle_on_outlined, 'Keep "Open as Web App" on, then tap Add', null)
      else
        (
          Icons.check_rounded,
          'Tap Add',
          safari ? null : 'If you see "Open as Web App", leave it on.',
        ),
      (
        Icons.touch_app_outlined,
        'Open Class Notes from the new icon',
        'Sign up or sign in there: the icon doesn\'t share $browserName\'s sign-in.',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 96),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // What they'll end up with: the app's icon on the Home Screen.
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F4F0),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.15),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Image.asset('assets/icon/logo.png'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppConfig.appName,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Add Class Notes to your Home Screen',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'It then opens like an app, full screen, and can send you notifications.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    for (final (i, (icon, title, detail)) in steps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: scheme.primary,
                                  foregroundColor: scheme.onPrimary,
                                  child: Text(
                                    '${i + 1}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: theme.textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (detail != null)
                                        Text(
                                          detail,
                                          style: theme.textTheme.bodySmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Icon(icon, color: scheme.primary),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(onIos ? 'Continue in $browserName' : 'Done'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Points at Safari's own bar, just below the page, on iPhone. Other
          // browsers' bars can be at the top or the bottom.
          if (onIos && safari && !browser.isIpad)
            Positioned(
              bottom: 8,
              right: menuFirst ? 20 : null,
              left: menuFirst ? null : 0,
              child: SizedBox(
                width: menuFirst ? null : MediaQuery.sizeOf(context).width,
                child: const _BouncingArrow(),
              ),
            ),
        ],
      ),
    );
  }
}

class _BouncingArrow extends StatefulWidget {
  const _BouncingArrow();

  @override
  State<_BouncingArrow> createState() => _BouncingArrowState();
}

class _BouncingArrowState extends State<_BouncingArrow> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 10 * Curves.easeInOut.transform(_controller.value)),
        child: child,
      ),
      child: Icon(Icons.arrow_downward_rounded, size: 40, color: color),
    );
  }
}
