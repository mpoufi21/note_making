// Cloudflare Turnstile bot check on the website. See captcha.dart.
//
// The cloudflare_turnstile package is not used here: on the web its widget
// stops passing tokens to the app after the first one, so each check renders a
// new widget and removes it through Turnstile's own API.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:cloudflare_turnstile/cloudflare_turnstile.dart' show TurnstileException;
import 'package:web/web.dart' as web;

import 'config.dart';

const _failed = TurnstileException('Bot check failed');
const _wait = Duration(seconds: 20);

extension type _Turnstile._(JSObject _) implements JSObject {
  external String? render(web.HTMLElement container, JSObject options);
  external void remove(String widgetId);
}

@JS('turnstile')
external _Turnstile get _turnstile;

Future<void>? _script;

/// Loads Cloudflare's script once; a failed load is retried on the next check.
Future<void> _loadScript() => _script ??= () {
  final loaded = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'
    ..async = true;
  script
    ..onload = ((web.Event _) => loaded.complete()).toJS
    ..onerror = ((web.Event _) {
      _script = null;
      script.remove();
      loaded.completeError(_failed);
    }).toJS;
  web.document.head!.append(script);
  return loaded.future;
}();

/// A fresh Turnstile token for Supabase's CAPTCHA protection (sign-in, sign-up,
/// password reset). Each token works only once.
Future<String> token() async {
  await _loadScript().timeout(_wait, onTimeout: () => throw _failed);
  final done = Completer<String>();
  final options = JSObject()
    ..['sitekey'] = AppConfig.turnstileSiteKey.toJS
    ..['callback'] = ((JSString token) {
      if (!done.isCompleted) done.complete(token.toDart);
    }).toJS
    ..['error-callback'] = ((JSAny? _) {
      if (!done.isCompleted) done.completeError(_failed);
      return true; // handled: keeps Turnstile from logging it as uncaught
    }).toJS;
  final box = web.HTMLDivElement();
  web.document.body!.append(box);
  final id = _turnstile.render(box, options);
  try {
    return await done.future.timeout(_wait, onTimeout: () => throw _failed);
  } finally {
    if (id != null) _turnstile.remove(id);
    box.remove();
  }
}
