import 'dart:async';

import 'package:cloudflare_turnstile/cloudflare_turnstile.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Monday of the week containing [d].
DateTime weekStart(DateTime d) => dateOnly(d).subtract(Duration(days: d.weekday - 1));

const kWeekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String weekdaysLabel(List<int> days) =>
    days.isEmpty ? 'No set days' : days.map((d) => kWeekdayShort[d - 1]).join(' · ');

String dayTitle(DateTime d) {
  final today = dateOnly(DateTime.now());
  if (isSameDay(d, today)) return 'Today';
  if (isSameDay(d, today.subtract(const Duration(days: 1)))) return 'Yesterday';
  if (isSameDay(d, today.add(const Duration(days: 1)))) return 'Tomorrow';
  return DateFormat('EEEE').format(d);
}

String longDate(DateTime d) =>
    DateFormat(d.year == DateTime.now().year ? 'EEEE, MMMM d' : 'EEEE, MMMM d, y').format(d);

String shortDate(DateTime d) =>
    DateFormat(d.year == DateTime.now().year ? 'EEE, MMM d' : 'MMM d, y').format(d);

String timeAgo(DateTime t) {
  final diff = DateTime.now().difference(t);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return DateFormat(t.year == DateTime.now().year ? 'MMM d' : 'MMM d, y').format(t);
}

String fileSize(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

const _mimeByExt = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'txt': 'text/plain',
};

String mimeForName(String name) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  return _mimeByExt[ext] ?? 'application/octet-stream';
}

IconData fileIcon(String? mime) {
  if (mime == null) return Icons.insert_drive_file_outlined;
  if (mime == 'application/pdf') return Icons.picture_as_pdf_outlined;
  if (mime.contains('presentation') || mime.contains('powerpoint')) return Icons.slideshow_outlined;
  if (mime.contains('sheet') || mime.contains('excel')) return Icons.table_chart_outlined;
  if (mime.contains('word') || mime.startsWith('text/')) return Icons.description_outlined;
  return Icons.insert_drive_file_outlined;
}

/// Turns backend errors into something a classmate can act on.
String friendlyError(Object e) {
  final text = switch (e) {
    AuthException(:final message) => message,
    PostgrestException(:final message) => message,
    StorageException(:final message) => message,
    _ => e.toString(),
  };
  if (text.contains('INVALID_JOIN_CODE') || text.contains('Database error saving new user')) {
    return 'That join code is not right. Ask whoever runs the app for the current code.';
  }
  if (e is TurnstileException || text.contains('captcha')) {
    return 'Couldn\'t confirm you\'re not a bot. Check your internet connection and try again.';
  }
  if (text.contains('Invalid login credentials')) return 'Wrong email or password.';
  if (text.contains('Email not confirmed')) {
    return 'Confirm your email first: open the link we sent you.';
  }
  if (text.contains('User already registered')) {
    return 'An account with this email already exists. Sign in instead.';
  }
  if (text.contains('SocketException') ||
      text.contains('Failed host lookup') ||
      text.contains('ClientException') ||
      text.contains('XMLHttpRequest')) {
    return 'Can\'t reach the server. Check your internet connection.';
  }
  if (text.contains('row-level security')) return 'You don\'t have permission to do that.';
  if (text.contains('exceeded the maximum allowed size') || text.contains('Payload too large')) {
    return 'That file is too big (20 MB max).';
  }
  return text;
}

void showSnack(BuildContext context, String message, {bool error = false, SnackBarAction? action}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? scheme.error : null,
        action: action,
      ),
    );
}

void showError(BuildContext context, Object e) => showSnack(context, friendlyError(e), error: true);

/// Runs [task] behind a blocking "working" dialog that shows [label].
Future<T> withProgress<T>(BuildContext context, String label, Future<T> Function() task) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator()),
            const SizedBox(width: 20),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    ),
  );
  try {
    return await task();
  } finally {
    navigator.pop();
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Delete',
  bool destructive = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(c).colorScheme.error,
                  foregroundColor: Theme.of(c).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Collapses bursts of realtime events into one reload.
class Debouncer {
  Debouncer([this.delay = const Duration(milliseconds: 350)]);

  final Duration delay;
  Timer? _timer;

  void call(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void dispose() => _timer?.cancel();
}
