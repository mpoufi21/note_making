/// Connection settings for your Supabase project.
///
/// Find both values in Supabase Dashboard -> Project Settings -> API.
/// The publishable ("anon") key is safe to ship inside the app: every table is
/// protected by the database's row level security rules.
///
/// They can also be passed at build time:
/// `flutter build web --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...`
abstract final class AppConfig {
  static const appName = 'Class Notes';

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://igejecjoagtgakfgflwk.supabase.co',
  );

  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_MsYvYoVoHrNuf8IVwyCPMg_2jKIdfwt',
  );

  /// Public address of the website, used for password-reset links opened from
  /// the phone app.
  static const webUrl = String.fromEnvironment(
    'WEB_URL',
    defaultValue: 'https://mpoufi21.github.io/note_making/',
  );

  /// Where classmates download the Android app (built by GitHub Actions).
  static const apkUrl = 'https://github.com/mpoufi21/note_making/releases/latest';

  /// Direct link to the newest APK file.
  static const apkDownloadUrl =
      'https://github.com/mpoufi21/note_making/releases/latest/download/ClassNotes.apk';

  /// GitHub API for the newest release; its tag is `build-<number>`.
  static const latestReleaseApi =
      'https://api.github.com/repos/mpoufi21/note_making/releases/latest';

  /// Build number of this APK, set by GitHub Actions with
  /// `--dart-define=APP_BUILD=<run number>`. Local builds have 0, which turns
  /// the update check off.
  static const appBuild = int.fromEnvironment('APP_BUILD');

  /// Public half of the Web Push key pair (browsers and the iPhone home-screen
  /// app). The private half is the `VAPID_KEYS` secret of the `push` Edge Function.
  static const vapidPublicKey =
      'BOFqa0qB5yrPifREu0N4S8idOS0eh2tkygryXNfrB27qAcdm-xk9VvnHH8evPdVITBHdfvi98QHiswCbcddVn18';

  /// Cloudflare Turnstile site key (public). Its secret half is set only in
  /// Supabase -> Authentication -> Attack Protection. The widget allows the
  /// hostname mpoufi21.github.io; for a local web build use Cloudflare's test key:
  /// `--dart-define=TURNSTILE_SITE_KEY=1x00000000000000000000AA`
  static const turnstileSiteKey = String.fromEnvironment(
    'TURNSTILE_SITE_KEY',
    defaultValue: '0x4AAAAAAGyGU41uCPobIomg',
  );

  static bool get isConfigured =>
      !supabaseUrl.contains('YOUR-PROJECT-REF') && !supabaseKey.startsWith('YOUR-');
}
