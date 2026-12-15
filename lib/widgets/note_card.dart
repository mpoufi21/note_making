import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../repo.dart';
import '../screens/note_detail_screen.dart';
import '../util.dart';
import 'common.dart';
import 'download_menu.dart';
import 'reactions.dart';

class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note, this.showClass = true, this.showDate = false});

  final Note note;
  final bool showClass;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final schoolClass = AppScope.of(context).classById(note.classId);
    final images = note.images.toList();
    final files = note.files.toList();

    return Card(
      child: InkWell(
        onTap: () => openNote(context, note),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  UserAvatar(profile: note.author),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          note.author.displayName,
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          [
                            if (showDate) shortDate(note.classDate),
                            timeAgo(note.createdAt),
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showClass) ClassTag(schoolClass: schoolClass),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                note.title,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (note.body.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  note.body,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              if (images.isNotEmpty) ...[const SizedBox(height: 12), _ImageStrip(images: images)],
              if (files.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final f in files.take(2))
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(fileIcon(f.mimeType), size: 18),
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(f.fileName, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    if (files.length > 2)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('+${files.length - 2} more'),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  LikeButton(
                    likedBy: note.likedBy,
                    compact: true,
                    onSet: (liked) => Repo.setNoteLiked(note.id, liked),
                  ),
                  const SizedBox(width: 4),
                  ReactionSummary(reactions: note.reactions),
                  const Spacer(),
                  Icon(Icons.chat_bubble_outline_rounded, size: 19, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(
                    note.commentCount == 0 ? 'Comment' : '${note.commentCount}',
                    style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 4),
                  DownloadNoteButton(note: note, compact: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImageStrip extends StatelessWidget {
  const _ImageStrip({required this.images});

  final List<Attachment> images;

  @override
  Widget build(BuildContext context) {
    final shown = images.take(3).toList();
    final extra = images.length - shown.length;
    return SizedBox(
      height: shown.length == 1 ? 200 : 120,
      child: Row(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    StorageImage(path: shown[i].storagePath),
                    if (extra > 0 && i == shown.length - 1)
                      ColoredBox(
                        color: Colors.black45,
                        child: Center(
                          child: Text(
                            '+$extra',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the detail page for [note].
Future<void> openNote(BuildContext context, Note note) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => NoteDetailScreen(noteId: note.id, initial: note),
  ),
);
