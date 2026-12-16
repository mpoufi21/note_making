import 'package:flutter/material.dart';

import '../translation.dart';
import '../util.dart';

/// Opens a menu with Ελληνικά, English and Italiano and translates a note or comment.
class TranslateButton extends StatefulWidget {
  const TranslateButton({
    super.key,
    required this.kind,
    required this.id,
    this.version = '',
    required this.texts,
    required this.onTranslated,
    this.compact = false,
  });

  /// `note` or `comment`.
  final String kind;
  final String id;

  /// Changes when the text is edited, so an edit is translated again.
  final String version;

  /// The original texts, sent to Google Translate when the app can't translate.
  final List<String> texts;
  final ValueChanged<Translated> onTranslated;

  /// A "Translate" text button (comments) instead of an icon (notes).
  final bool compact;

  @override
  State<TranslateButton> createState() => _TranslateButtonState();
}

class _TranslateButtonState extends State<TranslateButton> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Translation.loadLastLanguage();
  }

  Future<void> _pick(String to) async {
    setState(() => _busy = true);
    try {
      final result = await Translation.translate(
        kind: widget.kind,
        id: widget.id,
        version: widget.version,
        to: to,
      );
      if (!mounted) return;
      switch (result) {
        case Translated():
          widget.onTranslated(result);
        case AlreadyInLanguage(:final from):
          showSnack(context, 'This ${widget.kind} is already in ${languageName(from)}.');
        case NotTranslated(:final quotaUsedUp):
          showSnack(
            context,
            quotaUsedUp
                ? 'Free translations are used up for this month.'
                : 'Couldn\'t translate this here.',
            action: SnackBarAction(
              label: 'Google Translate',
              onPressed: () => Translation.openGoogleTranslate(widget.texts, to),
            ),
          );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const spinner = SizedBox(
      width: 16,
      height: 16,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    return ValueListenableBuilder(
      valueListenable: Translation.lastLanguage,
      builder: (context, last, _) => MenuAnchor(
        menuChildren: [
          for (final MapEntry(key: code, value: name) in kTranslationLanguages.entries)
            MenuItemButton(
              leadingIcon: Icon(code == last ? Icons.check : null),
              onPressed: () => _pick(code),
              child: Text(name),
            ),
        ],
        builder: (context, menu, _) {
          final onPressed = _busy ? null : () => menu.isOpen ? menu.close() : menu.open();
          if (widget.compact) {
            return TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: onPressed,
              child: _busy ? spinner : const Text('Translate'),
            );
          }
          return IconButton(
            tooltip: 'Translate',
            onPressed: onPressed,
            icon: _busy ? spinner : const Icon(Icons.translate),
          );
        },
      ),
    );
  }
}

/// "Translated from Greek · Show original", shown with a translated note or comment.
class TranslatedLabel extends StatelessWidget {
  const TranslatedLabel({super.key, required this.from, required this.onShowOriginal});

  final String from;
  final VoidCallback onShowOriginal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Icon(Icons.translate, size: 14, color: muted),
        const SizedBox(width: 6),
        Text(
          'Translated from ${languageName(from)}',
          style: theme.textTheme.labelMedium?.copyWith(color: muted),
        ),
        TextButton(
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          onPressed: onShowOriginal,
          child: const Text('Show original'),
        ),
      ],
    );
  }
}
