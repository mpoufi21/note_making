import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../models.dart';
import '../repo.dart';
import '../util.dart';
import '../widgets/common.dart';

/// Opens the composer. Returns true when a note was created or saved.
Future<bool> composeNote(
  BuildContext context, {
  DateTime? date,
  String? classId,
  Note? edit,
}) async {
  final saved = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ComposerScreen(
        edit: edit,
        initialDate: edit?.classDate ?? date ?? dateOnly(DateTime.now()),
        initialClassId: edit?.classId ?? classId,
      ),
    ),
  );
  return saved ?? false;
}

const _maxFileBytes = 20 * 1024 * 1024;
const _fileExtensions = [
  'pdf',
  'doc',
  'docx',
  'ppt',
  'pptx',
  'xls',
  'xlsx',
  'txt',
  'jpg',
  'jpeg',
  'png',
  'webp',
  'gif',
];

class ComposerScreen extends StatefulWidget {
  const ComposerScreen({super.key, this.edit, required this.initialDate, this.initialClassId});

  final Note? edit;
  final DateTime initialDate;
  final String? initialClassId;

  @override
  State<ComposerScreen> createState() => _ComposerScreenState();
}

class _ComposerScreenState extends State<ComposerScreen> {
  late String? _classId = widget.initialClassId;
  late DateTime _date = widget.initialDate;
  late final _title = TextEditingController(text: widget.edit?.title);
  late final _body = TextEditingController(text: widget.edit?.body);
  late final List<Attachment> _existing = [...?widget.edit?.attachments];
  final _removed = <Attachment>[];
  final _newFiles = <PendingUpload>[];

  /// Set once the note row exists, so a retry after a failed upload doesn't duplicate it.
  late String? _noteId = widget.edit?.id;
  bool _saving = false;
  String? _progress;

  bool get _dirty =>
      _title.text.trim() != (widget.edit?.title ?? '') ||
      _body.text.trim() != (widget.edit?.body ?? '') ||
      _newFiles.isNotEmpty ||
      _removed.isNotEmpty;

  @override
  void initState() {
    super.initState();
    // Rebuild so the back-navigation guard sees typed text.
    _title.addListener(_onTextChanged);
    _body.addListener(_onTextChanged);
  }

  void _onTextChanged() => setState(() {});

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _addFiles(Iterable<PendingUpload> files) {
    final ok = <PendingUpload>[];
    var tooBig = 0;
    for (final f in files) {
      f.bytes.length > _maxFileBytes ? tooBig++ : ok.add(f);
    }
    setState(() => _newFiles.addAll(ok));
    if (tooBig > 0) {
      showSnack(context, '$tooBig file(s) skipped: over 20 MB', error: true);
    }
  }

  Future<void> _pickPhotos({bool camera = false}) async {
    try {
      final picker = ImagePicker();
      final picked = camera
          ? [?await picker.pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 85)]
          : await picker.pickMultiImage(maxWidth: 2400, imageQuality: 85);
      final files = <PendingUpload>[];
      for (final x in picked) {
        files.add(
          PendingUpload(
            name: x.name,
            bytes: await x.readAsBytes(),
            mimeType: x.mimeType ?? mimeForName(x.name),
            isImage: true,
          ),
        );
      }
      _addFiles(files);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: true,
        withData: true,
        type: FileType.custom,
        allowedExtensions: _fileExtensions,
      );
      if (result == null) return;
      _addFiles([
        for (final f in result.files)
          if (f.bytes case final bytes?)
            PendingUpload(
              name: f.name,
              bytes: bytes,
              mimeType: mimeForName(f.name),
              isImage: mimeForName(f.name).startsWith('image/'),
            ),
      ]);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final classId = _classId;
    if (classId == null) {
      showSnack(context, 'Pick the class these notes are for', error: true);
      return;
    }
    if (_title.text.trim().isEmpty) {
      showSnack(context, 'Give your note a title', error: true);
      return;
    }
    setState(() {
      _saving = true;
      _progress = 'Saving…';
    });
    try {
      var id = _noteId;
      if (id == null) {
        id = await Repo.createNote(
          classId: classId,
          date: _date,
          title: _title.text,
          body: _body.text,
        );
        _noteId = id;
      } else {
        await Repo.updateNote(
          id,
          classId: classId,
          date: _date,
          title: _title.text,
          body: _body.text,
        );
      }
      while (_removed.isNotEmpty) {
        await Repo.removeAttachment(_removed.first);
        _removed.removeAt(0);
      }
      final total = _newFiles.length;
      while (_newFiles.isNotEmpty) {
        setState(() => _progress = 'Uploading ${total - _newFiles.length + 1} of $total…');
        await Repo.addAttachment(id, _newFiles.first);
        setState(() => _newFiles.removeAt(0));
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _progress = null;
        });
        showError(context, e);
      }
    }
  }

  Future<void> _onBack(bool didPop, Object? _) async {
    if (didPop || _saving) return;
    final discard = await confirm(
      context,
      title: 'Discard changes?',
      message: 'What you wrote will be lost.',
      action: 'Discard',
    );
    if (discard && mounted) Navigator.pop(context, _noteId != null && widget.edit == null);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selectedClass = _classId == null ? null : app.classById(_classId!);
    final editing = widget.edit != null;
    final images = [
      for (final a in _existing)
        if (a.isImage && !_removed.contains(a)) a,
    ];
    final docs = [
      for (final a in _existing)
        if (!a.isImage && !_removed.contains(a)) a,
    ];

    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: _onBack,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(editing ? 'Edit note' : 'New note'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(84, 40)),
                onPressed: _saving ? null : _save,
                child: Text(editing ? 'Save' : 'Post'),
              ),
            ),
          ],
          bottom: _saving
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(30),
                  child: Column(
                    children: [
                      Text(_progress ?? '', style: theme.textTheme.labelMedium),
                      const SizedBox(height: 6),
                      const LinearProgressIndicator(minHeight: 3),
                    ],
                  ),
                )
              : null,
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              MaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedClass?.id,
                      decoration: const InputDecoration(
                        labelText: 'Class',
                        prefixIcon: Icon(Icons.class_outlined),
                      ),
                      items: [
                        for (final c in app.classes)
                          DropdownMenuItem(
                            value: c.id,
                            child: Row(
                              children: [
                                CircleAvatar(backgroundColor: c.color, radius: 6),
                                const SizedBox(width: 10),
                                Flexible(child: Text(c.name, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _classId = v),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(14),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Class day',
                          prefixIcon: const Icon(Icons.event_outlined),
                          suffixIcon: const Icon(Icons.arrow_drop_down),
                          helperText: selectedClass != null && !selectedClass.meetsOn(_date)
                              ? '${selectedClass.name} doesn\'t usually meet on this day'
                              : null,
                          helperStyle: TextStyle(color: scheme.tertiary),
                        ),
                        child: Text(longDate(_date)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _title,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.titleMedium,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'e.g. Chapter 4: Derivatives',
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _body,
                      minLines: 8,
                      maxLines: null,
                      maxLength: 20000,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'What was covered? Key points, homework, exam dates…',
                        alignLabelWithHint: true,
                        counterText: '',
                      ),
                    ),
                    SectionHeader('Attachments'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _pickPhotos,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Photos'),
                        ),
                        if (!kIsWeb)
                          OutlinedButton.icon(
                            onPressed: () => _pickPhotos(camera: true),
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: const Text('Camera'),
                          ),
                        OutlinedButton.icon(
                          onPressed: _pickFiles,
                          icon: const Icon(Icons.attach_file_rounded),
                          label: const Text('PDF / files'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in images)
                          _Thumb(
                            image: StorageImage(path: a.storagePath),
                            onRemove: () => setState(() => _removed.add(a)),
                          ),
                        for (final f in _newFiles.where((f) => f.isImage))
                          _Thumb(
                            image: Image.memory(f.bytes, fit: BoxFit.cover),
                            onRemove: () => setState(() => _newFiles.remove(f)),
                          ),
                      ],
                    ),
                    for (final a in docs)
                      _FileRow(
                        name: a.fileName,
                        size: a.sizeBytes,
                        mime: a.mimeType,
                        onRemove: () => setState(() => _removed.add(a)),
                      ),
                    for (final f in _newFiles.where((f) => !f.isImage))
                      _FileRow(
                        name: f.name,
                        size: f.bytes.length,
                        mime: f.mimeType,
                        onRemove: () => setState(() => _newFiles.remove(f)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.image, required this.onRemove});

  final Widget image;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      height: 104,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(14), child: image),
          Positioned(
            top: 4,
            right: 4,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 16, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.name,
    required this.size,
    required this.mime,
    required this.onRemove,
  });

  final String name;
  final int? size;
  final String? mime;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Card(
        child: ListTile(
          leading: Icon(fileIcon(mime), color: Theme.of(context).colorScheme.primary),
          title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(fileSize(size)),
          trailing: IconButton(
            tooltip: 'Remove',
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
        ),
      ),
    );
  }
}
