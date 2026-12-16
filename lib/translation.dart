import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'repo.dart';

/// Languages notes and comments can be translated into, as shown in the menu.
const kTranslationLanguages = {'el': 'Ελληνικά', 'en': 'English', 'it': 'Italiano'};

const _englishNames = {'el': 'Greek', 'en': 'English', 'it': 'Italian'};

/// "Greek" for `el`, for "Translated from …".
String languageName(String code) =>
    _englishNames[code] ?? (code.isEmpty ? 'another language' : code.toUpperCase());

sealed class TranslationResult {}

final class Translated extends TranslationResult {
  Translated(this.from, this.to, this.texts);

  /// Detected language of the original.
  final String from;

  /// Language it was translated into.
  final String to;

  /// Same order as asked: `[title, body]` for a note, `[body]` for a comment.
  final List<String> texts;
}

final class AlreadyInLanguage extends TranslationResult {
  AlreadyInLanguage(this.from);

  final String from;
}

/// Azure couldn't translate (free quota used up, down, too slow): offer Google Translate.
final class NotTranslated extends TranslationResult {
  NotTranslated({required this.quotaUsedUp});

  final bool quotaUsedUp;
}

/// Translates notes and comments on request, through the `translate` Edge Function.
/// Results are kept in memory while the app runs, so showing the same translation
/// again doesn't use the free monthly quota.
abstract final class Translation {
  static const _prefKey = 'translate_to';

  /// Google rejects links over about 16,000 characters (tested). Greek letters take
  /// 6 characters each once encoded, so this fits about 2,000 Greek letters.
  static const _linkMaxEncoded = 12000;

  static final _cache = <String, Future<TranslationResult>>{};
  static bool _loaded = false;

  /// The language last picked on this device; every translate menu marks it.
  static final lastLanguage = ValueNotifier<String?>(null);

  static Future<void> loadLastLanguage() async {
    if (_loaded) return;
    _loaded = true;
    final saved = (await SharedPreferences.getInstance()).getString(_prefKey);
    lastLanguage.value ??= saved; // A language picked while loading wins.
  }

  /// [kind] is `note` or `comment`. [version] changes when the text is edited,
  /// so an edited note is translated again.
  static Future<TranslationResult> translate({
    required String kind,
    required String id,
    String version = '',
    required String to,
  }) async {
    if (lastLanguage.value != to) {
      lastLanguage.value = to;
      SharedPreferences.getInstance().then((p) => p.setString(_prefKey, to));
    }
    final key = '$kind:$id:$version:$to';
    final pending = _cache[key] ??= _fetch(kind, id, to);
    try {
      final result = await pending;
      // Azure may work again on the next try.
      if (result is NotTranslated) _cache.remove(key);
      return result;
    } catch (_) {
      _cache.remove(key);
      rethrow;
    }
  }

  static Future<TranslationResult> _fetch(String kind, String id, String to) async {
    final Map<String, dynamic> data;
    try {
      data = await Repo.translate(kind, id, to);
    } on FunctionException {
      // Function not deployed, a server error, or the note was just deleted.
      return NotTranslated(quotaUsedUp: false);
    }
    return switch (data['status']) {
      'ok' => Translated(data['from'] as String, to, List<String>.from(data['texts'] as List)),
      'same' => AlreadyInLanguage(data['from'] as String),
      _ => NotTranslated(quotaUsedUp: data['reason'] == 'quota'),
    };
  }

  /// Opens Google Translate in the browser with [texts] and [to] filled in.
  static Future<bool> openGoogleTranslate(List<String> texts, String to) {
    var text = texts.where((t) => t.trim().isNotEmpty).join('\n\n');
    while (Uri.encodeQueryComponent(text).length > _linkMaxEncoded) {
      text = text.substring(0, text.length * 9 ~/ 10);
    }
    final uri = Uri.https('translate.google.com', '/', {
      'sl': 'auto',
      'tl': to,
      'text': text,
      'op': 'translate',
    });
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
