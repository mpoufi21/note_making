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

  static bool get isConfigured =>
      !supabaseUrl.contains('YOUR-PROJECT-REF') && !supabaseKey.startsWith('YOUR-');
}
