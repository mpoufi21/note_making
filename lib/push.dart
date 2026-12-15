import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'browser.dart' if (dart.library.js_interop) 'browser_web.dart' as browser;
import 'push_android.dart' if (dart.library.js_interop) 'push_web.dart' as device;
import 'repo.dart';

enum PushState {
  /// This platform or browser can't receive push notifications.
  unsupported,

  /// iPhone/iPad browser: only works after Share -> Add to Home Screen.
  needsInstall,

  /// The person said no; only the phone's or browser's settings can undo it.
  blocked,
  off,
  on,
}

/// Push notifications on this phone or browser. The server sends one for every
/// row in `notifications`; this registers the device to receive them.
abstract final class Push {
  static const _prefKey = 'push_enabled';

  static final state = ValueNotifier(PushState.unsupported);

  /// Set when a notification is tapped; the home screen opens that note.
  static final openNote = ValueNotifier<String?>(null);

  /// This device's token while it is registered for the signed-in account.
  static String? _token;

  static Future<void>? _init;

  /// Started at launch without waiting: it must not delay the first frame.
  static Future<void> init() => _init ??= device
      .init(onOpen: (id) => openNote.value = id, onNewToken: _onNewToken)
      .catchError((Object e) => debugPrint('Push unavailable: $e'));

  /// After sign-in: re-register (tokens change, and the device may have been
  /// used by someone else) if push was turned on here.
  static Future<void> resume() async {
    await init();
    final permission = await _permission();
    final wanted = (await SharedPreferences.getInstance()).getBool(_prefKey) ?? false;
    if (permission == 'granted' && wanted) {
      await _register();
    } else {
      state.value = _stateFor(permission);
    }
  }

  /// Push could be turned on but nobody has decided yet on this device.
  static Future<bool> shouldOffer() async =>
      state.value == PushState.off &&
      (await SharedPreferences.getInstance()).getBool(_prefKey) == null;

  /// Asks for permission (call straight from a button tap: iPhone requires it),
  /// then registers this device. Returns whether push is now on.
  static Future<bool> enable() async {
    // Before any other await, while the tap still counts as the user's action.
    final granted = await device.requestPermission();
    final prefs = await SharedPreferences.getInstance();
    if (!granted) {
      await prefs.setBool(_prefKey, false);
      // A browser prompt closed without answering can be shown again; Android
      // can't tell, so point to its settings.
      final dismissed = device.platform == 'web' && await _permission() == 'default';
      state.value = dismissed ? PushState.off : PushState.blocked;
      return false;
    }
    await prefs.setBool(_prefKey, true);
    await _register();
    return state.value == PushState.on;
  }

  static Future<void> disable() async {
    await (await SharedPreferences.getInstance()).setBool(_prefKey, false);
    await forgetDevice();
    await device.deleteToken();
    state.value = PushState.off;
  }

  /// "Not now" on the offer: don't ask again on this device.
  static Future<void> decline() async =>
      (await SharedPreferences.getInstance()).setBool(_prefKey, false);

  /// Before signing out: stop this device getting the account's notifications.
  /// The choice stays, so the next sign-in here registers again.
  static Future<void> forgetDevice() async {
    final token = _token;
    _token = null;
    if (token == null) return;
    try {
      await Repo.unregisterPushToken(token);
    } catch (e) {
      debugPrint('Could not unregister push token: $e');
    }
  }

  /// App icon badge (installed web app); 0 also clears shown notifications.
  static void setBadge(int count) => device.setBadge(count);

  static Future<String> _permission() async =>
      device.supported ? await device.permission() : 'unsupported';

  static PushState _stateFor(String permission) => switch (permission) {
    'granted' || 'default' => PushState.off,
    'denied' => PushState.blocked,
    // iPhone and iPad only offer push to sites added to the Home Screen.
    _ => browser.iosNotInstalled ? PushState.needsInstall : PushState.unsupported,
  };

  static Future<void> _register() async {
    try {
      final t = await device.token();
      if (t == null) {
        state.value = PushState.off;
        return;
      }
      await Repo.registerPushToken(t.token, device.platform, t.subscription);
      _token = t.token;
      state.value = PushState.on;
    } catch (e) {
      debugPrint('Push registration failed: $e');
      state.value = PushState.off;
    }
  }

  static void _onNewToken(String token) {
    if (_token == null || token == _token) return;
    Repo.registerPushToken(token, device.platform, null).then((_) => _token = token).ignore();
  }
}
