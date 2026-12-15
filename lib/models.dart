import 'dart:typed_data';

import 'package:flutter/material.dart';

DateTime _parseTime(Object? v) => DateTime.parse(v as String).toLocal();

/// `date` columns come back as `yyyy-MM-dd`; keep them as local midnight.
DateTime _parseDate(Object? v) {
  final p = (v as String).split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

class Profile {
  const Profile({
    required this.id,
    required this.displayName,
    this.role = 'member',
    this.avatarPath,
  });

  final String id;
  final String displayName;
  final String role;

  /// Profile photo in the attachments bucket; null shows initials.
  final String? avatarPath;

  bool get isAdmin => role == 'admin';

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    id: j['id'] as String,
    displayName: j['display_name'] as String,
    role: (j['role'] as String?) ?? 'member',
    avatarPath: j['avatar_path'] as String?,
  );
}

class SchoolClass {
  const SchoolClass({
    required this.id,
    required this.name,
    required this.color,
    required this.weekdays,
  });

  final String id;
  final String name;
  final Color color;

  /// ISO weekdays, matching [DateTime.weekday]: 1 = Monday ... 7 = Sunday.
  final List<int> weekdays;

  bool meetsOn(DateTime day) => weekdays.contains(day.weekday);

  factory SchoolClass.fromJson(Map<String, dynamic> j) => SchoolClass(
    id: j['id'] as String,
    name: j['name'] as String,
    color: Color((j['color'] as num).toInt()),
    weekdays: [for (final d in j['weekdays'] as List) (d as num).toInt()]..sort(),
  );
}

class Attachment {
  const Attachment({
    required this.id,
    required this.storagePath,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.isImage,
  });

  final String id;
  final String storagePath;
  final String fileName;
  final String? mimeType;
  final int? sizeBytes;
  final bool isImage;

  factory Attachment.fromJson(Map<String, dynamic> j) => Attachment(
    id: j['id'] as String,
    storagePath: j['storage_path'] as String,
    fileName: j['file_name'] as String,
    mimeType: j['mime_type'] as String?,
    sizeBytes: (j['size_bytes'] as num?)?.toInt(),
    isImage: j['kind'] == 'image',
  );
}

class Note {
  const Note({
    required this.id,
    required this.classId,
    required this.classDate,
    required this.author,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    required this.attachments,
    required this.likedBy,
    required this.reactions,
    required this.commentCount,
  });

  final String id;
  final String classId;
  final DateTime classDate;
  final Profile author;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Attachment> attachments;
  final Set<String> likedBy;

  /// emoji -> ids of users who reacted with it, in a stable emoji order.
  final Map<String, Set<String>> reactions;
  final int commentCount;

  Iterable<Attachment> get images => attachments.where((a) => a.isImage);
  Iterable<Attachment> get files => attachments.where((a) => !a.isImage);
  bool get wasEdited => updatedAt.difference(createdAt).inSeconds > 30;

  factory Note.fromJson(Map<String, dynamic> j) {
    final reactions = <String, Set<String>>{};
    for (final r in (j['note_reactions'] as List? ?? const [])) {
      reactions.putIfAbsent(r['emoji'] as String, () => {}).add(r['user_id'] as String);
    }
    final counts = j['comments'] as List? ?? const [];
    final attachments = [
      for (final a in (j['note_attachments'] as List? ?? const []))
        Attachment.fromJson(a as Map<String, dynamic>),
    ]..sort((a, b) => a.storagePath.compareTo(b.storagePath)); // paths start with upload time
    return Note(
      id: j['id'] as String,
      classId: j['class_id'] as String,
      classDate: _parseDate(j['class_date']),
      author: Profile.fromJson(j['author'] as Map<String, dynamic>),
      title: j['title'] as String,
      body: j['body'] as String,
      createdAt: _parseTime(j['created_at']),
      updatedAt: _parseTime(j['updated_at']),
      attachments: attachments,
      likedBy: {for (final l in (j['note_likes'] as List? ?? const [])) l['user_id'] as String},
      reactions: {
        for (final e in kReactionEmojis)
          if (reactions[e] != null) e: reactions[e]!,
      },
      commentCount: counts.isEmpty ? 0 : (counts.first['count'] as num).toInt(),
    );
  }
}

class Comment {
  const Comment({
    required this.id,
    required this.noteId,
    required this.parentId,
    required this.author,
    required this.body,
    required this.createdAt,
    required this.likedBy,
  });

  final String id;
  final String noteId;
  final String? parentId;
  final Profile author;
  final String body;
  final DateTime createdAt;
  final Set<String> likedBy;

  factory Comment.fromJson(Map<String, dynamic> j) => Comment(
    id: j['id'] as String,
    noteId: j['note_id'] as String,
    parentId: j['parent_id'] as String?,
    author: Profile.fromJson(j['author'] as Map<String, dynamic>),
    body: j['body'] as String,
    createdAt: _parseTime(j['created_at']),
    likedBy: {for (final l in (j['comment_likes'] as List? ?? const [])) l['user_id'] as String},
  );
}

/// Something a classmate did that concerns the signed-in user.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.actor,
    required this.noteId,
    required this.noteTitle,
    required this.classId,
    required this.commentBody,
    required this.emoji,
    required this.createdAt,
    required this.read,
  });

  final String id;

  /// One of [NotificationKind.id].
  final String kind;
  final Profile actor;
  final String noteId;
  final String noteTitle;
  final String classId;

  /// The comment or reply, for comment, reply and comment-like notifications.
  final String? commentBody;

  /// Reaction emoji; null for a like.
  final String? emoji;
  final DateTime createdAt;
  final bool read;

  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final note = j['note'] as Map<String, dynamic>;
    return AppNotification(
      id: j['id'] as String,
      kind: j['kind'] as String,
      actor: Profile.fromJson(j['actor'] as Map<String, dynamic>),
      noteId: j['note_id'] as String,
      noteTitle: note['title'] as String,
      classId: note['class_id'] as String,
      commentBody: (j['comment'] as Map<String, dynamic>?)?['body'] as String?,
      emoji: j['emoji'] as String?,
      createdAt: _parseTime(j['created_at']),
      read: j['read_at'] != null,
    );
  }
}

/// Kinds of notification; must match the check constraint on `notifications.kind`.
enum NotificationKind {
  newNote('new_note', 'New notes', 'A classmate posts a note', Icons.edit_note_rounded),
  comment('comment', 'Comments', 'Someone comments on your note', Icons.chat_bubble_rounded),
  reply('reply', 'Replies', 'Someone replies to your comment', Icons.reply_rounded),
  reaction(
    'reaction',
    'Likes and reactions',
    'Someone likes or reacts to your note',
    Icons.add_reaction_rounded,
  ),
  commentLike(
    'comment_like',
    'Comment likes',
    'Someone likes your comment',
    Icons.favorite_rounded,
  );

  const NotificationKind(this.id, this.label, this.description, this.icon);

  final String id;
  final String label;
  final String description;
  final IconData icon;

  static NotificationKind fromId(String id) => values.firstWhere((k) => k.id == id);
}

/// Must match the check constraint on `note_reactions.emoji`.
const kReactionEmojis = ['👍', '😂', '😮', '🔥', '🙏', '💯'];

/// A file chosen on the device, waiting to be uploaded.
class PendingUpload {
  const PendingUpload({
    required this.name,
    required this.bytes,
    required this.mimeType,
    required this.isImage,
  });

  final String name;
  final Uint8List bytes;
  final String mimeType;
  final bool isImage;
}
