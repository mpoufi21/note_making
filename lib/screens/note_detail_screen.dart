import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../models.dart';
import '../repo.dart';
import '../translation.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/download_menu.dart';
import '../widgets/reactions.dart';
import '../widgets/translate.dart';
import 'composer_screen.dart';

class NoteDetailScreen extends StatefulWidget {
  const NoteDetailScreen({super.key, required this.noteId, this.initial});

  final String noteId;
  final Note? initial;

  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen> {
  late Note? _note = widget.initial;
  List<Comment>? _comments;
  bool _deleted = false;

  /// Translations shown instead of the original until "Show original"; downloads use them too.
  Translated? _noteTranslation;
  final _commentTranslations = <String, Translated>{};
  Object? _error;

  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  Comment? _replyTo;
  bool _sending = false;

  late final RealtimeChannel _channel;
  final _debounce = Debouncer();

  @override
  void initState() {
    super.initState();
    _load();
    _channel = Repo.watch(
      ['notes', 'note_attachments', 'note_likes', 'note_reactions', 'comments', 'comment_likes'],
      (change) {
        if (_relevant(change)) _debounce(_load);
      },
    );
  }

  @override
  void dispose() {
    _debounce.dispose();
    Repo.unwatch(_channel);
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  bool _relevant(PostgresChangePayload change) {
    final row = change.newRecord.isNotEmpty ? change.newRecord : change.oldRecord;
    final noteRef = change.table == 'notes' ? row['id'] : row['note_id'];
    if (noteRef != null) return noteRef == widget.noteId;
    if (change.table == 'comment_likes') {
      return _comments?.any((c) => c.id == row['comment_id']) ?? true;
    }
    return true; // Deletes may only carry the primary key.
  }

  Future<void> _load() async {
    try {
      final (note, comments) = await (
        Repo.fetchNote(widget.noteId),
        Repo.comments(widget.noteId),
      ).wait;
      if (!mounted) return;
      setState(() {
        // Edited: the translation no longer matches.
        if (note?.updatedAt != _note?.updatedAt) _noteTranslation = null;
        _note = note;
        _deleted = note == null;
        _comments = comments;
        _error = null;
      });
    } on ParallelWaitError<(Note?, List<Comment>?), (AsyncError?, AsyncError?)> catch (e) {
      if (mounted) setState(() => _error = e.errors.$1?.error ?? e.errors.$2?.error);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await Repo.addComment(
        widget.noteId,
        text,
        parentId: _replyTo?.parentId ?? _replyTo?.id,
        replyToId: _replyTo?.id,
      );
      _input.clear();
      setState(() => _replyTo = null);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showCommentTranslation(String id, Translated? t) => setState(() {
    if (t == null) {
      _commentTranslations.remove(id);
    } else {
      _commentTranslations[id] = t;
    }
  });

  void _startReply(Comment c) {
    setState(() => _replyTo = c);
    if (c.parentId != null && _input.text.isEmpty) {
      _input.text = '@${c.author.displayName} ';
    }
    _inputFocus.requestFocus();
  }

  Future<void> _deleteComment(Comment c) async {
    final ok = await confirm(
      context,
      title: 'Delete comment?',
      message: c.parentId == null ? 'Replies to it will be deleted too.' : 'This can\'t be undone.',
    );
    if (!ok) return;
    try {
      await Repo.deleteComment(c.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _edit(Note note) async {
    if (await composeNote(context, edit: note)) _load();
  }

  Future<void> _delete(Note note) async {
    final ok = await confirm(
      context,
      title: 'Delete note?',
      message: 'The note, its files and all comments will be removed for everyone.',
    );
    if (!ok || !mounted) return;
    try {
      await Repo.deleteNote(note);
      if (!mounted) return;
      showSnack(context, 'Note deleted');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final note = _note;

    if (_deleted) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(icon: Icons.delete_outline, title: 'This note was deleted'),
      );
    }
    if (note == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn\'t load this note',
                message: friendlyError(_error!),
                action: FilledButton(onPressed: _load, child: const Text('Try again')),
              ),
      );
    }

    final canEdit = note.author.id == Repo.uid || app.isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Note'),
        actions: [
          DownloadNoteButton(
            note: note,
            comments: _comments,
            translation: _noteTranslation,
            commentTranslations: _commentTranslations,
          ),
          if (canEdit)
            PopupMenuButton<String>(
              onSelected: (v) => v == 'edit' ? _edit(note) : _delete(note),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Edit')),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete')),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: [
                  MaxWidth(
                    child: _NoteBody(
                      note: note,
                      schoolClass: app.classById(note.classId),
                      translation: _noteTranslation,
                      onTranslation: (t) => setState(() => _noteTranslation = t),
                    ),
                  ),
                  MaxWidth(child: _commentsSection(app)),
                ],
              ),
            ),
          ),
          _composer(),
        ],
      ),
    );
  }

  Widget _commentsSection(AppState app) {
    final comments = _comments;
    final theme = Theme.of(context);
    if (comments == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final roots = comments.where((c) => c.parentId == null).toList();
    final replies = <String, List<Comment>>{};
    for (final c in comments) {
      if (c.parentId case final p?) replies.putIfAbsent(p, () => []).add(c);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(comments.isEmpty ? 'Comments' : 'Comments · ${comments.length}'),
        if (comments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'No comments yet. Ask a question or say thanks!',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        for (final root in roots) ...[
          _CommentTile(
            comment: root,
            translation: _commentTranslations[root.id],
            onTranslation: (t) => _showCommentTranslation(root.id, t),
            canDelete: root.author.id == Repo.uid || app.isAdmin,
            onReply: () => _startReply(root),
            onDelete: () => _deleteComment(root),
          ),
          for (final r in replies[root.id] ?? const <Comment>[])
            Padding(
              padding: const EdgeInsets.only(left: 46),
              child: _CommentTile(
                comment: r,
                translation: _commentTranslations[r.id],
                onTranslation: (t) => _showCommentTranslation(r.id, t),
                small: true,
                canDelete: r.author.id == Repo.uid || app.isAdmin,
                onReply: () => _startReply(r),
                onDelete: () => _deleteComment(r),
              ),
            ),
        ],
      ],
    );
  }

  Widget _composer() {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: MaxWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_replyTo case final r?)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 4),
                    child: Row(
                      children: [
                        Icon(Icons.reply_rounded, size: 16, color: scheme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Replying to ${r.author.displayName}',
                            style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Cancel reply',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() {
                            _replyTo = null;
                            _input.clear();
                          }),
                        ),
                      ],
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        focusNode: _inputFocus,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 2000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: _replyTo == null ? 'Add a comment…' : 'Write a reply…',
                          counterText: '',
                          fillColor: scheme.surface,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      tooltip: 'Send',
                      onPressed: _sending ? null : _send,
                      icon: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteBody extends StatelessWidget {
  const _NoteBody({
    required this.note,
    required this.schoolClass,
    required this.translation,
    required this.onTranslation,
  });

  final Note note;
  final SchoolClass? schoolClass;

  /// Shown instead of the original title and text; null shows the original.
  final Translated? translation;
  final ValueChanged<Translated?> onTranslation;

  @override
  Widget build(BuildContext context) {
    final shown = translation;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final images = note.images.toList();
    final files = note.files.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ClassTag(schoolClass: schoolClass),
            Text(
              longDate(note.classDate),
              style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SelectableText(
                shown?.texts[0] ?? note.title,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            TranslateButton(
              kind: 'note',
              id: note.id,
              version: note.updatedAt.toIso8601String(),
              texts: [note.title, note.body],
              onTranslated: onTranslation,
            ),
          ],
        ),
        if (shown != null)
          TranslatedLabel(from: shown.from, onShowOriginal: () => onTranslation(null)),
        const SizedBox(height: 14),
        Row(
          children: [
            UserAvatar(profile: note.author, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.author.displayName,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Posted ${timeAgo(note.createdAt)}${note.wasEdited ? ' · edited' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (note.body.isNotEmpty) ...[
          const SizedBox(height: 18),
          SelectableText(
            shown?.texts[1] ?? note.body,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
          ),
        ],
        if (images.isNotEmpty) ...[const SizedBox(height: 18), _ImageGrid(images: images)],
        if (files.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final f in files)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Icon(fileIcon(f.mimeType), color: scheme.primary, size: 30),
                  title: Text(f.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(fileSize(f.sizeBytes)),
                  trailing: const Icon(Icons.open_in_new_rounded),
                  onTap: () => openAttachment(context, f),
                ),
              ),
            ),
        ],
        const SizedBox(height: 12),
        const Divider(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LikeButton(likedBy: note.likedBy, onSet: (liked) => Repo.setNoteLiked(note.id, liked)),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ReactionBar(noteId: note.id, reactions: note.reactions),
              ),
            ),
          ],
        ),
        const Divider(),
      ],
    );
  }
}

class _ImageGrid extends StatelessWidget {
  const _ImageGrid({required this.images});

  final List<Attachment> images;

  @override
  Widget build(BuildContext context) {
    void open(int i) => Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ImageGallery(images: images, initialIndex: i),
      ),
    );

    Widget tile(int i) => ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Material(
        child: InkWell(
          onTap: () => open(i),
          child: Hero(
            tag: images[i].storagePath,
            child: StorageImage(path: images[i].storagePath),
          ),
        ),
      ),
    );

    if (images.length == 1) {
      return AspectRatio(aspectRatio: 4 / 3, child: tile(0));
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: images.length,
      itemBuilder: (_, i) => tile(i),
    );
  }
}

/// Full-screen, swipeable, pinch-to-zoom photo viewer.
class ImageGallery extends StatefulWidget {
  const ImageGallery({super.key, required this.images, this.initialIndex = 0});

  final List<Attachment> images;
  final int initialIndex;

  @override
  State<ImageGallery> createState() => _ImageGalleryState();
}

class _ImageGalleryState extends State<ImageGallery> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.images[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${_index + 1} / ${widget.images.length}',
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Open original',
            icon: const Icon(Icons.download_rounded),
            onPressed: () => openAttachment(context, current),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Hero(
              tag: widget.images[i].storagePath,
              child: StorageImage(path: widget.images[i].storagePath, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens a file in the browser / system viewer (PDFs, slides, full-size photos).
Future<void> openAttachment(BuildContext context, Attachment a) async {
  try {
    final url = await Repo.signedUrl(a.storagePath);
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) showSnack(context, 'No app can open this file', error: true);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.translation,
    required this.onTranslation,
    required this.canDelete,
    required this.onReply,
    required this.onDelete,
    this.small = false,
  });

  final Comment comment;

  /// Shown instead of the original text; null shows the original.
  final Translated? translation;
  final ValueChanged<Translated?> onTranslation;
  final bool canDelete;
  final bool small;
  final VoidCallback onReply;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final shown = translation;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(profile: comment.author, size: small ? 28 : 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(18),
                      topLeft: Radius.circular(4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              comment.author.displayName,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            timeAgo(comment.createdAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        shown?.texts[0] ?? comment.body,
                        style: theme.textTheme.bodyMedium,
                      ),
                      if (shown != null)
                        TranslatedLabel(
                          from: shown.from,
                          onShowOriginal: () => onTranslation(null),
                        ),
                    ],
                  ),
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    LikeButton(
                      likedBy: comment.likedBy,
                      compact: true,
                      onSet: (liked) => Repo.setCommentLiked(comment.id, liked),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: onReply,
                      child: const Text('Reply'),
                    ),
                    TranslateButton(
                      kind: 'comment',
                      id: comment.id,
                      texts: [comment.body],
                      compact: true,
                      onTranslated: onTranslation,
                    ),
                    if (canDelete)
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: scheme.error,
                        ),
                        onPressed: onDelete,
                        child: const Text('Delete'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
