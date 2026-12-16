import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'app_state.dart';
import 'config.dart';
import 'models.dart';
import 'repo.dart';
import 'theme.dart';
import 'translation.dart';
import 'util.dart';

enum ExportFormat {
  pdf('PDF', 'pdf'),
  word('Word document', 'docx');

  const ExportFormat(this.label, this.extension);

  final String label;
  final String extension;
}

/// Builds a PDF or Word copy of [note] (text, photos, file list, comments)
/// and saves it: a browser download on the web, a "Save as" dialog on phones.
/// With [translation], the note's title and text are the translated ones; comments
/// in [commentTranslations] (by id) are translated too, the rest stay original.
Future<void> downloadNote(
  BuildContext context,
  Note note,
  ExportFormat format, {
  List<Comment>? comments,
  Translated? translation,
  Map<String, Translated> commentTranslations = const {},
}) async {
  final schoolClass = AppScope.read(context).classById(note.classId);
  try {
    final bytes = await withProgress(context, 'Preparing ${format.label}…', () async {
      final data = _ExportData(
        note: note,
        className: schoolClass?.name ?? 'Deleted class',
        accent: schoolClass?.color ?? kInk,
        comments: _threaded(comments ?? await Repo.comments(note.id)),
        images: [for (final img in await Future.wait(note.images.map(_loadImage))) ?img],
        translation: translation,
        commentTranslations: commentTranslations,
      );
      return switch (format) {
        ExportFormat.pdf => _buildPdf(data),
        ExportFormat.word => Future.value(_buildDocx(data)),
      };
    });
    if (!context.mounted) return;
    final saved = await FilePicker.saveFile(
      fileName: '${_fileBase(note, translation)}.${format.extension}',
      bytes: bytes,
    );
    if (!kIsWeb && saved != null && context.mounted) showSnack(context, '${format.label} saved');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _ExportData {
  const _ExportData({
    required this.note,
    required this.className,
    required this.accent,
    required this.comments,
    required this.images,
    required this.translation,
    required this.commentTranslations,
  });

  final Note note;
  final String className;
  final Color accent;
  final List<({Comment comment, bool isReply})> comments;
  final List<_Image> images;
  final Translated? translation;
  final Map<String, Translated> commentTranslations;

  String get title => translation?.texts[0] ?? note.title;
  String get body => translation?.texts[1] ?? note.body;

  /// "Translated from Greek to English", under the byline of a translated note.
  String? get translatedLine => switch (translation) {
    final t? => 'Translated from ${languageName(t.from)} to ${languageName(t.to)}',
    null => null,
  };

  String commentBody(Comment c) => commentTranslations[c.id]?.texts[0] ?? c.body;

  /// Time of a comment, plus where it was translated from if it was.
  String commentMeta(Comment c) => switch (commentTranslations[c.id]) {
    final t? => '${_commentTime(c)}  ·  translated from ${languageName(t.from)}',
    null => _commentTime(c),
  };

  String get dateLine => '$className  ·  ${DateFormat('EEEE, MMMM d, y').format(note.classDate)}';

  String get byline =>
      'Posted by ${note.author.displayName} on '
      '${DateFormat('MMM d, y, HH:mm').format(note.createdAt)}'
      '${note.wasEdited ? ' · edited' : ''}';

  String get stats {
    String count(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
    return '${count(note.likedBy.length, 'like')}  ·  ${count(comments.length, 'comment')}';
  }

  List<String> get bodyLines => body.isEmpty ? const [] : body.split('\n');
}

/// A photo ready to embed: PNG or JPEG bytes plus its pixel size.
class _Image {
  const _Image(this.bytes, this.width, this.height, {required this.isPng});

  final Uint8List bytes;
  final int width;
  final int height;
  final bool isPng;
}

/// Downloads a photo; formats other than PNG/JPEG are re-encoded as PNG.
/// Returns null for files that can't be decoded, so one bad photo doesn't
/// block the export.
Future<_Image?> _loadImage(Attachment a) async {
  try {
    final bytes = await Repo.downloadFile(a.storagePath);
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    try {
      final isPng = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      if (isPng || isJpeg) return _Image(bytes, image.width, image.height, isPng: isPng);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) return null;
      return _Image(png.buffer.asUint8List(), image.width, image.height, isPng: true);
    } finally {
      image.dispose();
      codec.dispose();
    }
  } catch (_) {
    return null;
  }
}

/// Top-level comments in order, each followed by its replies.
List<({Comment comment, bool isReply})> _threaded(List<Comment> comments) {
  final replies = <String, List<Comment>>{};
  for (final c in comments) {
    if (c.parentId case final p?) replies.putIfAbsent(p, () => []).add(c);
  }
  return [
    for (final root in comments.where((c) => c.parentId == null)) ...[
      (comment: root, isReply: false),
      for (final r in replies[root.id] ?? const <Comment>[]) (comment: r, isReply: true),
    ],
  ];
}

/// "Title - 2026-12-16", or "Translated title (English) - 2026-12-16".
String _fileBase(Note note, Translated? translation) {
  final raw = translation?.texts[0] ?? note.title;
  final title = raw.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_').trim();
  final short = title.length > 80 ? title.substring(0, 80).trim() : title;
  final language = translation == null ? '' : ' (${languageName(translation.to)})';
  return '${short.isEmpty ? 'Note' : short}$language - ${Repo.dateKey(note.classDate)}';
}

String _commentTime(Comment c) => DateFormat('MMM d, y, HH:mm').format(c.createdAt);

// --------------------------------------------------------------------- PDF

Future<Uint8List> _buildPdf(_ExportData d) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'));
  final emoji = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoEmoji.ttf'));
  final accent = PdfColor.fromInt(d.accent.toARGB32());
  const muted = PdfColors.grey700;
  final note = d.note;
  final files = note.files.toList();

  pw.Widget heading(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: accent),
    ),
  );

  // A section heading never ends a page on its own.
  pw.Widget keepWithNext(pw.Widget heading, pw.Widget first) => pw.Inseparable(
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [heading, first]),
  );

  pw.Widget fileBullet(Attachment f) => pw.Bullet(
    text: '${f.fileName}  (${fileSize(f.sizeBytes)})',
    style: const pw.TextStyle(fontSize: 10.5),
  );

  // Only text with `overflow: span` may continue on the next page; any other
  // widget taller than a page makes the whole export fail.
  const bodyStyle = pw.TextStyle(fontSize: 11.5, lineSpacing: 3);
  const commentStyle = pw.TextStyle(fontSize: 10.5);

  pw.Widget commentHeader(Comment c) => pw.RichText(
    text: pw.TextSpan(
      children: [
        pw.TextSpan(
          text: c.author.displayName,
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10.5),
        ),
        pw.TextSpan(
          text: '  ·  ${d.commentMeta(c)}',
          style: const pw.TextStyle(color: muted, fontSize: 9),
        ),
      ],
    ),
  );

  /// A short comment is one rounded box kept on a single page. A long one is
  /// its header followed by text that may continue on the next page.
  List<pw.Widget> comment(Comment c, bool isReply) {
    final indent = isReply ? 24.0 : 0.0;
    final text = d.commentBody(c);
    final short = text.length < 1200 && '\n'.allMatches(text).length < 25;
    if (!short) {
      return [
        pw.Padding(
          padding: pw.EdgeInsets.only(left: indent, top: 4, bottom: 3),
          child: commentHeader(c),
        ),
        pw.Padding(
          padding: pw.EdgeInsets.only(left: indent, bottom: 10),
          child: pw.Text(text, style: commentStyle, overflow: pw.TextOverflow.span),
        ),
      ];
    }
    return [
      pw.Inseparable(
        child: pw.Container(
          width: double.infinity,
          margin: pw.EdgeInsets.only(left: indent, bottom: 8),
          padding: const pw.EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: const pw.BoxDecoration(
            color: PdfColors.grey100,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              commentHeader(c),
              pw.SizedBox(height: 3),
              pw.Text(text, style: commentStyle),
            ],
          ),
        ),
      ),
    ];
  }

  final doc = pw.Document(
    title: d.title,
    author: note.author.displayName,
    creator: AppConfig.appName,
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(50, 48, 50, 40),
      theme: pw.ThemeData.withFont(base: regular, bold: bold, fontFallback: [emoji]),
      footer: (ctx) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12),
        child: pw.Row(
          children: [
            pw.Text(AppConfig.appName, style: const pw.TextStyle(color: muted, fontSize: 8)),
            pw.Spacer(),
            pw.Text(
              '${ctx.pageNumber} / ${ctx.pagesCount}',
              style: const pw.TextStyle(color: muted, fontSize: 8),
            ),
          ],
        ),
      ),
      build: (ctx) => [
        pw.Text(
          d.dateLine,
          style: pw.TextStyle(color: accent, fontWeight: pw.FontWeight.bold, fontSize: 10),
        ),
        pw.SizedBox(height: 6),
        pw.Text(d.title, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text(d.byline, style: const pw.TextStyle(color: muted, fontSize: 10)),
        if (d.translatedLine case final line?)
          pw.Text(line, style: const pw.TextStyle(color: muted, fontSize: 10)),
        pw.Divider(color: PdfColors.grey300, height: 24),
        for (final line in d.bodyLines)
          line.trim().isEmpty
              ? pw.SizedBox(height: 8)
              : pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Text(line, style: bodyStyle, overflow: pw.TextOverflow.span),
                ),
        for (final img in d.images)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 12),
            child: pw.Center(
              child: pw.ConstrainedBox(
                constraints: const pw.BoxConstraints(maxHeight: 340),
                child: pw.Image(pw.MemoryImage(img.bytes), fit: pw.BoxFit.contain),
              ),
            ),
          ),
        if (files.isNotEmpty) ...[
          keepWithNext(heading('Attached files'), fileBullet(files.first)),
          for (final f in files.skip(1)) fileBullet(f),
        ],
        pw.SizedBox(height: 14),
        pw.Text(d.stats, style: const pw.TextStyle(color: muted, fontSize: 10)),
        if (d.comments.isNotEmpty) ...[
          // Keeps the heading with the first comment's first piece.
          ...switch (comment(d.comments.first.comment, d.comments.first.isReply)) {
            [final first, ...final rest] => [keepWithNext(heading('Comments'), first), ...rest],
            _ => const <pw.Widget>[],
          },
          for (final c in d.comments.skip(1)) ...comment(c.comment, c.isReply),
        ],
      ],
    ),
  );
  return doc.save();
}

// -------------------------------------------------------------- Word (.docx)

const _wordNs =
    'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"';

/// Text run inside a Word paragraph. [size] is in points.
typedef _Run = ({String text, bool bold, double? size, String? color});

_Run _run(String text, {bool bold = false, double? size, String? color}) =>
    (text: text, bold: bold, size: size, color: color);

String _xml(String s) => s
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

Uint8List _buildDocx(_ExportData d) {
  const muted = '666666';
  final accent = _hex(d.accent);
  final note = d.note;
  final body = StringBuffer();

  void para(List<_Run> runs, {int after = 80, int before = 0, int indent = 0, String? shade}) {
    body.write('<w:p><w:pPr><w:spacing w:before="$before" w:after="$after"/>');
    if (indent > 0) body.write('<w:ind w:left="$indent"/>');
    if (shade != null) body.write('<w:shd w:val="clear" w:color="auto" w:fill="$shade"/>');
    body.write('</w:pPr>');
    for (final r in runs) {
      body.write('<w:r><w:rPr>');
      if (r.bold) body.write('<w:b/>');
      if (r.color case final c?) body.write('<w:color w:val="$c"/>');
      if (r.size case final s?) {
        final half = (s * 2).round();
        body.write('<w:sz w:val="$half"/><w:szCs w:val="$half"/>');
      }
      body.write('</w:rPr><w:t xml:space="preserve">${_xml(r.text)}</w:t></w:r>');
    }
    body.write('</w:p>');
  }

  void heading(String text) =>
      para([_run(text, bold: true, size: 13, color: accent)], before: 280, after: 120);

  para([_run(d.dateLine, bold: true, size: 10, color: accent)], after: 60);
  para([_run(d.title, bold: true, size: 22)], after: 60);
  if (d.translatedLine case final line?) {
    para([_run(d.byline, size: 10, color: muted)], after: 0);
    para([_run(line, size: 10, color: muted)], after: 240);
  } else {
    para([_run(d.byline, size: 10, color: muted)], after: 240);
  }

  for (final line in d.bodyLines) {
    para([_run(line, size: 11.5)], after: 60);
  }

  // Page width minus margins (1134 twips each side), in EMU (635 per twip).
  const maxWidthEmu = (11906 - 2 * 1134) * 635;
  const maxHeightEmu = 3800000; // about 10 cm
  final media = <String, Uint8List>{};
  final imageRels = StringBuffer();
  for (final (i, img) in d.images.indexed) {
    final n = i + 1;
    final name = 'image$n.${img.isPng ? 'png' : 'jpeg'}';
    media['word/media/$name'] = img.bytes;
    imageRels.write(
      '<Relationship Id="rIdImg$n" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
      'Target="media/$name"/>',
    );
    // 9525 EMU per pixel at 96 dpi, shrunk to fit the page.
    final w = img.width * 9525.0;
    final h = img.height * 9525.0;
    final scale = [1.0, maxWidthEmu / w, maxHeightEmu / h].reduce((a, b) => a < b ? a : b);
    final cx = (w * scale).round();
    final cy = (h * scale).round();
    body.write(
      '<w:p><w:pPr><w:spacing w:before="200" w:after="120"/><w:jc w:val="center"/></w:pPr>'
      '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
      '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$n" name="Picture $n"/>'
      '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>'
      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<pic:pic><pic:nvPicPr><pic:cNvPr id="$n" name="$name"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="rIdImg$n"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
      '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>',
    );
  }

  final files = note.files.toList();
  if (files.isNotEmpty) {
    heading('Attached files');
    for (final f in files) {
      para([_run('•  ${f.fileName}  (${fileSize(f.sizeBytes)})', size: 10.5)], indent: 240);
    }
  }

  para([_run(d.stats, size: 10, color: muted)], before: 240);

  if (d.comments.isNotEmpty) {
    heading('Comments');
    for (final (:comment, :isReply) in d.comments) {
      final indent = isReply ? 600 : 0;
      para(
        [
          _run(comment.author.displayName, bold: true, size: 10.5),
          _run('  ·  ${d.commentMeta(comment)}', size: 9, color: muted),
        ],
        before: 160,
        after: 0,
        indent: indent,
        shade: 'F2F2F2',
      );
      for (final line in d.commentBody(comment).split('\n')) {
        para([_run(line, size: 10.5)], after: 0, indent: indent, shade: 'F2F2F2');
      }
    }
  }

  final document =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document $_wordNs><w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" '
      'w:header="708" w:footer="708" w:gutter="0"/></w:sectPr>'
      '</w:body></w:document>';

  const styles =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:docDefaults><w:rPrDefault><w:rPr>'
      '<w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/>'
      '<w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr><w:spacing w:after="80" w:line="276" w:lineRule="auto"/></w:pPr>'
      '</w:pPrDefault></w:docDefaults>'
      '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
      '</w:styles>';

  const contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Default Extension="jpeg" ContentType="image/jpeg"/>'
      '<Override PartName="/word/document.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '<Override PartName="/docProps/core.xml" '
      'ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
      '</Types>';

  const rootRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
      'Target="word/document.xml"/>'
      '<Relationship Id="rId2" '
      'Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" '
      'Target="docProps/core.xml"/>'
      '</Relationships>';

  final documentRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rIdStyles" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
      'Target="styles.xml"/>'
      '$imageRels</Relationships>';

  final core =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<cp:coreProperties '
      'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/">'
      '<dc:title>${_xml(d.title)}</dc:title>'
      '<dc:creator>${_xml(note.author.displayName)}</dc:creator>'
      '</cp:coreProperties>';

  final archive = Archive()
    ..addFile(ArchiveFile.string('[Content_Types].xml', contentTypes))
    ..addFile(ArchiveFile.string('_rels/.rels', rootRels))
    ..addFile(ArchiveFile.string('docProps/core.xml', core))
    ..addFile(ArchiveFile.string('word/document.xml', document))
    ..addFile(ArchiveFile.string('word/styles.xml', styles))
    ..addFile(ArchiveFile.string('word/_rels/document.xml.rels', documentRels));
  for (final MapEntry(:key, :value) in media.entries) {
    archive.addFile(ArchiveFile.bytes(key, value));
  }
  return ZipEncoder().encodeBytes(archive);
}
