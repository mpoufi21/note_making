// What the website knows about the browser it runs in. See browser.dart.
import 'package:web/web.dart' as web;

final _ua = web.window.navigator.userAgent;

/// iPhone or iPad in Safari (or another browser), not the Home Screen app.
/// iPads ask for desktop sites, so they look like a Mac with a touch screen.
final bool iosNotInstalled =
    (RegExp('iPhone|iPad|iPod').hasMatch(_ua) ||
        (_ua.contains('Macintosh') && web.window.navigator.maxTouchPoints > 1)) &&
    !web.window.matchMedia('(display-mode: standalone)').matches;
