// Push on the website and the iPhone home-screen app, with the browser's own
// Web Push. web/sw.js shows the notifications and handles taps.
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'config.dart';

const platform = 'web';

final _navigator = web.window.navigator;

bool get supported =>
    _navigator.has('serviceWorker') &&
    globalContext.has('PushManager') &&
    globalContext.has('Notification');

/// iPhone and iPad Safari only offer push to sites added to the Home Screen.
bool get needsInstall =>
    RegExp('iPhone|iPad|iPod').hasMatch(_navigator.userAgent) &&
    !web.window.matchMedia('(display-mode: standalone)').matches;

Future<void> init({
  required void Function(String noteId) onOpen,
  required void Function(String token) onNewToken,
}) async {
  // Tapping a notification opens the site at ?note=<id> when it was closed...
  if (Uri.base.queryParameters['note'] case final id?) {
    onOpen(id);
    web.window.history.replaceState(null, '', Uri.base.path);
  }
  // ...or messages the open app.
  if (!_navigator.has('serviceWorker')) return;
  _navigator.serviceWorker.addEventListener(
    'message',
    (web.MessageEvent e) {
      if (e.data.dartify() case {'type': 'open-note', 'noteId': final String id}) onOpen(id);
    }.toJS,
  );
}

Future<String> permission() async => web.Notification.permission;

Future<bool> requestPermission() async =>
    (await web.Notification.requestPermission().toDart).toDart == 'granted';

Future<({String token, Map<String, dynamic>? subscription})?> token() async {
  final pushManager = (await _registration()).pushManager;
  final key = base64Url.decode(base64Url.normalize(AppConfig.vapidPublicKey));
  var sub = await pushManager.getSubscription().toDart;
  // A subscription made with an older server key can't receive our messages.
  final oldKey = sub?.options.applicationServerKey?.toDart.asUint8List();
  if (sub != null && (oldKey == null || base64Url.encode(oldKey) != base64Url.encode(key))) {
    await sub.unsubscribe().toDart;
    sub = null;
  }
  sub ??= await pushManager
      .subscribe(
        web.PushSubscriptionOptionsInit(userVisibleOnly: true, applicationServerKey: key.toJS),
      )
      .toDart;
  final text = web.window['JSON'].callMethod<JSString>('stringify'.toJS, sub.toJSON()).toDart;
  return (token: sub.endpoint, subscription: jsonDecode(text) as Map<String, dynamic>);
}

Future<void> deleteToken() async {
  final sub = await (await _registration()).pushManager.getSubscription().toDart;
  await sub?.unsubscribe().toDart;
}

void setBadge(int count) => _setBadge(count).catchError((Object _) {});

Future<void> _setBadge(int count) async {
  if (count > 0) {
    if (_navigator.has('setAppBadge')) await _navigator.setAppBadge(count).toDart;
    return;
  }
  if (_navigator.has('clearAppBadge')) await _navigator.clearAppBadge().toDart;
  // Everything was read in the app: tidy up notifications still on screen.
  if (!supported) return;
  final shown = await (await _registration()).getNotifications().toDart;
  for (final n in shown.toDart) {
    n.close();
  }
}

/// The worker is registered by web/flutter_bootstrap.js; register it here too
/// in case that hasn't happened (e.g. `flutter run`).
Future<web.ServiceWorkerRegistration> _registration() async {
  final container = _navigator.serviceWorker;
  if (await container.getRegistration().toDart == null) {
    await container.register('sw.js'.toJS).toDart;
  }
  return container.ready.toDart;
}
