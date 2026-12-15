import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';

/// Tells Android users when a newer APK is on the Releases page.
///
/// Every CI build is released as `build-<run number>` and compiled with that
/// same number as [AppConfig.appBuild], so a bigger tag means a newer app.
abstract final class AppUpdate {
  /// Build number of a newer APK, or null while this one is the newest.
  static final available = ValueNotifier<int?>(null);

  /// Only APKs built by CI know their build number.
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android && AppConfig.appBuild > 0;

  static DateTime? _lastCheck;
  static int? _prompted;

  /// Looks for a newer release at most once an hour: GitHub allows 60
  /// anonymous requests an hour per network, and a class may share one.
  static Future<void> check() async {
    if (!supported) return;
    final last = _lastCheck;
    if (last != null && DateTime.now().difference(last) < const Duration(hours: 1)) return;
    try {
      final res = await http
          .get(
            Uri.parse(AppConfig.latestReleaseApi),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return;
      _lastCheck = DateTime.now();
      final build = latestBuild(jsonDecode(res.body) as Map<String, dynamic>);
      if (build != null && build > AppConfig.appBuild) available.value = build;
    } on Exception {
      // Offline or rate-limited: the next time the app is opened tries again.
    }
  }

  /// Build number of a GitHub release whose APK has finished uploading.
  static int? latestBuild(Map<String, dynamic> release) {
    final assets = release['assets'] as List? ?? const [];
    if (!assets.any((a) => (a as Map)['name'] == 'ClassNotes.apk')) return null;
    final tag = RegExp(r'^build-(\d+)$').firstMatch(release['tag_name'] as String? ?? '');
    return tag == null ? null : int.parse(tag.group(1)!);
  }

  static Future<bool> download() =>
      launchUrl(Uri.parse(AppConfig.apkDownloadUrl), mode: LaunchMode.externalApplication);

  /// Asks once per newer build each time the app runs.
  static Future<void> prompt(BuildContext context) async {
    final build = available.value;
    if (build == null || build == _prompted) return;
    _prompted = build;
    final update = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.system_update_rounded),
        title: const Text('Update available'),
        content: Text(
          'A new version of ${AppConfig.appName} is ready '
          '(build $build, you have build ${AppConfig.appBuild}).\n\n'
          'Download it, open the file and tap Update. '
          'You stay signed in and nothing is lost.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    if (update == true) await download();
  }
}
