// Cloudflare Turnstile bot check on phones; the website uses captcha_web.dart.
// Import this file, not captcha_web.dart:
//   import 'captcha.dart' if (dart.library.js_interop) 'captcha_web.dart' as captcha;
import 'package:cloudflare_turnstile/cloudflare_turnstile.dart';

import 'config.dart';

const _failed = TurnstileException('Bot check failed');

/// A fresh Turnstile token for Supabase's CAPTCHA protection (sign-in, sign-up,
/// password reset). Each token works only once.
Future<String> token() async {
  // Each check runs in its own headless browser, freed right after.
  final turnstile = CloudflareTurnstile.invisible(
    siteKey: AppConfig.turnstileSiteKey,
    // The check loads as if from this address; its host must be in the widget's hostname list.
    baseUrl: AppConfig.webUrl,
  );
  try {
    final token = await turnstile.getToken().timeout(
      const Duration(seconds: 20),
      onTimeout: () => throw _failed,
    );
    return token ?? (throw _failed);
  } finally {
    await turnstile.dispose();
  }
}
