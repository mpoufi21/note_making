import 'package:flutter/material.dart';

import '../export.dart';
import '../models.dart';
import '../translation.dart';

/// Download icon that offers the note as a PDF or a Word document.
class DownloadNoteButton extends StatelessWidget {
  const DownloadNoteButton({
    super.key,
    required this.note,
    this.comments,
    this.translation,
    this.commentTranslations = const {},
    this.compact = false,
  });

  final Note note;

  /// Already-loaded comments; fetched on demand when null.
  final List<Comment>? comments;

  /// The note's translation shown on screen, used in the file instead of the original.
  final Translated? translation;

  /// Comment translations shown on screen, by comment id.
  final Map<String, Translated> commentTranslations;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<ExportFormat>(
      tooltip: 'Download',
      icon: Icon(
        Icons.download_rounded,
        size: compact ? 20 : null,
        color: compact ? Theme.of(context).colorScheme.onSurfaceVariant : null,
      ),
      style: compact ? IconButton.styleFrom(visualDensity: VisualDensity.compact) : null,
      onSelected: (format) => downloadNote(
        context,
        note,
        format,
        comments: comments,
        translation: translation,
        commentTranslations: commentTranslations,
      ),
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: ExportFormat.pdf,
          child: ListTile(
            leading: Icon(Icons.picture_as_pdf_outlined),
            title: Text('Download as PDF'),
          ),
        ),
        PopupMenuItem(
          value: ExportFormat.word,
          child: ListTile(
            leading: Icon(Icons.description_outlined),
            title: Text('Download as Word (.docx)'),
          ),
        ),
      ],
    );
  }
}
