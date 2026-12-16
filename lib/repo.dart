import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'captcha.dart' if (dart.library.js_interop) 'captcha_web.dart' as captcha;
import 'config.dart';
import 'models.dart';
import 'push.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Every call the app makes to Supabase.
abstract final class Repo {
  static const _bucket = 'attachments';
  static const _profileCols = 'id,display_name,role,avatar_path';
  // `!author_id` picks the author foreign key; profiles are also reachable
  // through the likes/reactions tables, which would make the embed ambiguous.
  static const _noteSelect =
      '*, author:profiles!author_id($_profileCols), '
      'note_attachments(*), note_likes(user_id), note_reactions(user_id,emoji), comments(count)';
  static const _commentSelect =
      '*, author:profiles!author_id($_profileCols), comment_likes(user_id)';
  static const _notificationSelect =
      '*, actor:profiles!actor_id($_profileCols), note:notes(title,class_id), comment:comments(body)';

  static final _dayFormat = DateFormat('yyyy-MM-dd');
  static String dateKey(DateTime d) => _dayFormat.format(d);

  static String get uid => _db.auth.currentUser!.id;

  // ---------------------------------------------------------------- auth

  static Stream<AuthState> get authChanges => _db.auth.onAuthStateChange;
  static Session? get session => _db.auth.currentSession;
  static String? get email => _db.auth.currentUser?.email;

  static Future<void> signIn(String email, String password) async => _db.auth.signInWithPassword(
    email: email.trim(),
    password: password,
    captchaToken: await captcha.token(),
  );

  /// Returns true when Supabase wants the email confirmed before first login.
  static Future<bool> signUp({
    required String name,
    required String email,
    required String password,
    required String joinCode,
  }) async {
    final res = await _db.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'display_name': name.trim(), 'join_code': joinCode.trim()},
      emailRedirectTo: _redirectUrl,
      captchaToken: await captcha.token(),
    );
    return res.session == null;
  }

  static Future<void> sendPasswordReset(String email) async => _db.auth.resetPasswordForEmail(
    email.trim(),
    redirectTo: _redirectUrl,
    captchaToken: await captcha.token(),
  );

  static Future<void> changePassword(String password) =>
      _db.auth.updateUser(UserAttributes(password: password));

  static Future<void> signOut() async {
    await Push.forgetDevice();
    await _db.auth.signOut();
  }

  static String get _redirectUrl =>
      kIsWeb ? '${Uri.base.origin}${Uri.base.path}' : AppConfig.webUrl;

  static Future<bool> checkJoinCode(String code) async =>
      await _db.rpc('check_join_code', params: {'code': code}) as bool;

  static Future<String> getJoinCode() async => await _db.rpc('get_join_code') as String;

  static Future<void> setJoinCode(String code) => _db.rpc('set_join_code', params: {'code': code});

  // ------------------------------------------------------------- profiles

  static Future<Profile> fetchMe() async =>
      Profile.fromJson(await _db.from('profiles').select(_profileCols).eq('id', uid).single());

  static Future<void> renameMe(String name) =>
      _db.from('profiles').update({'display_name': name.trim()}).eq('id', uid);

  /// Uploads a new profile photo, then deletes [previous] if there was one.
  static Future<void> setAvatar(PendingUpload photo, {String? previous}) async {
    final ext = switch (photo.mimeType) {
      'image/png' => 'png',
      'image/webp' => 'webp',
      'image/gif' => 'gif',
      _ => 'jpg',
    };
    final path = '$uid/avatar/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await _db.storage
        .from(_bucket)
        .uploadBinary(path, photo.bytes, fileOptions: FileOptions(contentType: photo.mimeType));
    try {
      await _db.from('profiles').update({'avatar_path': path}).eq('id', uid);
    } catch (_) {
      await _removeFiles([path]);
      rethrow;
    }
    // A leftover old photo is harmless; don't fail the change over it.
    if (previous != null) _removeFiles([previous]).ignore();
  }

  static Future<void> removeAvatar(String path) async {
    await _db.from('profiles').update({'avatar_path': null}).eq('id', uid);
    await _removeFiles([path]);
  }

  static Future<List<Profile>> fetchMembers() async {
    final rows = await _db
        .from('profiles')
        .select(_profileCols)
        .order('display_name', ascending: true);
    final members = rows.map(Profile.fromJson).toList();
    _prefetchAvatars(members);
    return members;
  }

  static void _prefetchAvatars(Iterable<Profile> people) =>
      prefetchUrls([for (final p in people) ?p.avatarPath]);

  static Future<void> setRole(String memberId, String role) =>
      _db.rpc('set_member_role', params: {'member': memberId, 'new_role': role});

  // -------------------------------------------------------------- classes

  static Future<List<SchoolClass>> fetchClasses() async {
    final rows = await _db.from('classes').select().order('name', ascending: true);
    return rows.map(SchoolClass.fromJson).toList();
  }

  static Future<void> saveClass({
    String? id,
    required String name,
    required Color color,
    required List<int> weekdays,
  }) async {
    final row = {'name': name.trim(), 'color': color.toARGB32(), 'weekdays': weekdays};
    if (id == null) {
      await _db.from('classes').insert(row);
    } else {
      await _db.from('classes').update(row).eq('id', id);
    }
  }

  /// Deletes the class, its notes, and the uploaded files of those notes.
  static Future<void> deleteClass(String id) async {
    final rows = await _db
        .from('note_attachments')
        .select('storage_path, notes!inner(class_id)')
        .eq('notes.class_id', id);
    await _removeFiles([for (final r in rows) r['storage_path'] as String]);
    await _db.from('classes').delete().eq('id', id);
  }

  // ---------------------------------------------------------------- notes

  static Future<List<Note>> notesForDay(DateTime day) async {
    final rows = await _db
        .from('notes')
        .select(_noteSelect)
        .eq('class_date', dateKey(day))
        .order('created_at', ascending: false);
    return _toNotes(rows);
  }

  static Future<List<Note>> notesForClass(String classId) async {
    final rows = await _db
        .from('notes')
        .select(_noteSelect)
        .eq('class_id', classId)
        .order('class_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(300);
    return _toNotes(rows);
  }

  static Future<List<Note>> searchNotes(String query) async {
    final q = query.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();
    if (q.isEmpty) return const [];
    final rows = await _db
        .from('notes')
        .select(_noteSelect)
        .or('title.ilike.%$q%,body.ilike.%$q%')
        .order('class_date', ascending: false)
        .limit(50);
    return _toNotes(rows);
  }

  /// Null when the note was deleted.
  static Future<Note?> fetchNote(String id) async {
    final row = await _db.from('notes').select(_noteSelect).eq('id', id).maybeSingle();
    if (row == null) return null;
    return _toNotes([row]).single;
  }

  /// Dates in [from, to] that have at least one note.
  static Future<Set<DateTime>> datesWithNotes(DateTime from, DateTime to) async {
    final rows = await _db
        .from('notes')
        .select('class_date')
        .gte('class_date', dateKey(from))
        .lte('class_date', dateKey(to));
    return {for (final r in rows) DateTime.parse(r['class_date'] as String)};
  }

  static List<Note> _toNotes(List<Map<String, dynamic>> rows) {
    final notes = rows.map(Note.fromJson).toList();
    prefetchUrls([
      for (final n in notes) ...[?n.author.avatarPath, for (final a in n.images) a.storagePath],
    ]);
    return notes;
  }

  static Future<String> createNote({
    required String classId,
    required DateTime date,
    required String title,
    required String body,
  }) async {
    final row = await _db
        .from('notes')
        .insert({
          'class_id': classId,
          'class_date': dateKey(date),
          'title': title.trim(),
          'body': body.trim(),
        })
        .select('id')
        .single();
    return row['id'] as String;
  }

  static Future<void> updateNote(
    String id, {
    required String classId,
    required DateTime date,
    required String title,
    required String body,
  }) => _db
      .from('notes')
      .update({
        'class_id': classId,
        'class_date': dateKey(date),
        'title': title.trim(),
        'body': body.trim(),
      })
      .eq('id', id);

  static Future<void> deleteNote(Note note) async {
    await _removeFiles([for (final a in note.attachments) a.storagePath]);
    await _db.from('notes').delete().eq('id', note.id);
  }

  // ---------------------------------------------------------- attachments

  static Future<void> addAttachment(String noteId, PendingUpload file) async {
    final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '$uid/$noteId/${DateTime.now().microsecondsSinceEpoch}_$safeName';
    await _db.storage
        .from(_bucket)
        .uploadBinary(path, file.bytes, fileOptions: FileOptions(contentType: file.mimeType));
    await _db.from('note_attachments').insert({
      'note_id': noteId,
      'storage_path': path,
      'file_name': file.name,
      'mime_type': file.mimeType,
      'size_bytes': file.bytes.length,
      'kind': file.isImage ? 'image' : 'file',
    });
  }

  static Future<void> removeAttachment(Attachment a) async {
    await _db.from('note_attachments').delete().eq('id', a.id);
    await _removeFiles([a.storagePath]);
  }

  /// Raw bytes of a stored file (used to build PDF / Word exports).
  static Future<Uint8List> downloadFile(String path) => _db.storage.from(_bucket).download(path);

  static Future<void> _removeFiles(List<String> paths) async {
    for (var i = 0; i < paths.length; i += 100) {
      await _db.storage.from(_bucket).remove(paths.sublist(i, (i + 100).clamp(0, paths.length)));
    }
  }

  static const _urlTtl = Duration(hours: 2);
  static final _urls = <String, ({Future<String> url, DateTime expires})>{};

  /// Signed download link for a private file; cached until shortly before expiry.
  static Future<String> signedUrl(String path) {
    final hit = _urls[path];
    if (hit != null && hit.expires.isAfter(DateTime.now())) return hit.url;
    final url = _db.storage.from(_bucket).createSignedUrl(path, _urlTtl.inSeconds);
    _remember([path], {path: url});
    return url;
  }

  /// Fetches links for many files in one request.
  static void prefetchUrls(Iterable<String> paths) {
    final now = DateTime.now();
    final missing = {
      for (final p in paths)
        if (!(_urls[p]?.expires.isAfter(now) ?? false)) p,
    }.toList();
    if (missing.isEmpty) return;
    final batch = _db.storage.from(_bucket).createSignedUrlsResult(missing, _urlTtl.inSeconds);
    _remember(missing, {
      for (final p in missing)
        p: batch.then(
          (list) => switch (list.firstWhere((s) => s.path == p)) {
            SignedUrlSuccess(:final signedUrl) => signedUrl,
            SignedUrlFailure(:final error) => throw StorageException(error),
          },
        ),
    });
  }

  static void _remember(List<String> paths, Map<String, Future<String>> futures) {
    final expires = DateTime.now().add(_urlTtl - const Duration(minutes: 10));
    for (final p in paths) {
      final f = futures[p]!;
      _urls[p] = (url: f, expires: expires);
      // A failed lookup must not stay cached; the error still reaches awaiting widgets.
      f.then(
        (_) {},
        onError: (Object _) {
          if (identical(_urls[p]?.url, f)) _urls.remove(p);
        },
      );
    }
  }

  // ------------------------------------------------- likes and reactions

  static Future<void> setNoteLiked(String noteId, bool liked) async {
    if (liked) {
      await _db.from('note_likes').upsert({
        'note_id': noteId,
        'user_id': uid,
      }, ignoreDuplicates: true);
    } else {
      await _db.from('note_likes').delete().match({'note_id': noteId, 'user_id': uid});
    }
  }

  static Future<void> setReaction(String noteId, String emoji, bool on) async {
    final row = {'note_id': noteId, 'user_id': uid, 'emoji': emoji};
    if (on) {
      await _db.from('note_reactions').upsert(row, ignoreDuplicates: true);
    } else {
      await _db.from('note_reactions').delete().match(row);
    }
  }

  static Future<void> setCommentLiked(String commentId, bool liked) async {
    final row = {'comment_id': commentId, 'user_id': uid};
    if (liked) {
      await _db.from('comment_likes').upsert(row, ignoreDuplicates: true);
    } else {
      await _db.from('comment_likes').delete().match(row);
    }
  }

  // ------------------------------------------------------------- comments

  static Future<List<Comment>> comments(String noteId) async {
    final rows = await _db
        .from('comments')
        .select(_commentSelect)
        .eq('note_id', noteId)
        .order('created_at', ascending: true);
    final comments = rows.map(Comment.fromJson).toList();
    _prefetchAvatars(comments.map((c) => c.author));
    return comments;
  }

  /// A reply hangs under the thread's first comment ([parentId]); [replyToId]
  /// is the comment answered, whose author is notified.
  static Future<void> addComment(
    String noteId,
    String body, {
    String? parentId,
    String? replyToId,
  }) => _db.from('comments').insert({
    'note_id': noteId,
    'parent_id': parentId,
    'reply_to_id': replyToId,
    'body': body.trim(),
  });

  static Future<void> deleteComment(String id) => _db.from('comments').delete().eq('id', id);

  // ---------------------------------------------------------- translation

  /// Translates a note (`kind: 'note'`: title and text) or a comment into [to]
  /// (`el`, `en` or `it`). See supabase/functions/translate; nothing is stored.
  static Future<Map<String, dynamic>> translate(String kind, String id, String to) async {
    final res = await _db.functions.invoke('translate', body: {'kind': kind, 'id': id, 'to': to});
    return res.data as Map<String, dynamic>;
  }

  // -------------------------------------------------------- notifications

  static Future<List<AppNotification>> notifications() async {
    final rows = await _db
        .from('notifications')
        .select(_notificationSelect)
        .order('created_at', ascending: false)
        .limit(80);
    final list = rows.map(AppNotification.fromJson).toList();
    _prefetchAvatars(list.map((n) => n.actor));
    return list;
  }

  static Future<int> unreadNotifications() =>
      _db.from('notifications').count(CountOption.exact).isFilter('read_at', null);

  static Future<void> markNotificationsRead() => _db
      .from('notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .eq('user_id', uid)
      .isFilter('read_at', null);

  static Future<void> deleteNotification(String id) =>
      _db.from('notifications').delete().eq('id', id);

  static Future<void> clearNotifications() => _db.from('notifications').delete().eq('user_id', uid);

  /// Ids of the [NotificationKind]s the user turned off.
  static Future<Set<String>> mutedNotificationKinds() async {
    final row = await _db
        .from('notification_prefs')
        .select('muted')
        .eq('user_id', uid)
        .maybeSingle();
    return {...?(row?['muted'] as List?)?.cast<String>()};
  }

  static Future<void> setMutedNotificationKinds(Set<String> kinds) =>
      _db.from('notification_prefs').upsert({'user_id': uid, 'muted': kinds.toList()});

  /// [platform] is `android` or `web`; web devices also send their subscription.
  static Future<void> registerPushToken(
    String token,
    String platform,
    Map<String, dynamic>? subscription,
  ) => _db.rpc(
    'register_push_token',
    params: {'token': token, 'platform': platform, 'subscription': subscription},
  );

  static Future<void> unregisterPushToken(String token) =>
      _db.rpc('unregister_push_token', params: {'token': token});

  // ------------------------------------------------------------- realtime

  static var _channelSeq = 0;

  /// Calls [onChange] for every insert/update/delete on [tables].
  static RealtimeChannel watch(
    List<String> tables,
    void Function(PostgresChangePayload change) onChange,
  ) {
    final channel = _db.channel('watch-${_channelSeq++}');
    for (final t in tables) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: t,
        callback: onChange,
      );
    }
    return channel..subscribe();
  }

  static Future<void> unwatch(RealtimeChannel channel) => _db.removeChannel(channel);
}
