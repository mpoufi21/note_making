// What the website knows about the browser it runs in. See browser.dart.
import 'package:web/web.dart' as web;

final _ua = web.window.navigator.userAgent;

/// iPhone or iPad in Safari (or another browser), not the Home Screen app.
/// iPads ask for desktop sites, so they look like a Mac with a touch screen.
final bool iosNotInstalled =
    (RegExp('iPhone|iPad|iPod').hasMatch(_ua) ||
        (_ua.contains('Macintosh') && web.window.navigator.maxTouchPoints > 1)) &&
    !web.window.matchMedia('(display-mode: standalone)').matches;

final bool isIpad = !_ua.contains('iPhone') && iosNotInstalled;

/// The iPhone/iPad browser, by name: 'Chrome', 'Edge', 'Firefox', or 'Safari'
/// (also for anything else).
final String iosBrowser = _ua.contains('CriOS')
    ? 'Chrome'
    : _ua.contains('EdgiOS')
    ? 'Edge'
    : _ua.contains('FxiOS')
    ? 'Firefox'
    : 'Safari';

/// Safari's version (26 on iOS 26: the OS part of the user agent stopped
/// changing at 18), or 0 when unknown.
final int iosVersion =
    int.tryParse(
      RegExp(r'Version/(\d+)').firstMatch(_ua)?.group(1) ??
          RegExp(r'OS (\d+)_').firstMatch(_ua)?.group(1) ??
          '',
    ) ??
    0;

/// Whether the page was opened with `?install` (the iPhone QR code). Removes it
/// from the address so the Home Screen app doesn't start with it.
bool takeInstallParam() {
  if (!Uri.base.queryParameters.containsKey('install')) return false;
  web.window.history.replaceState(null, '', Uri.base.path);
  return true;
}
