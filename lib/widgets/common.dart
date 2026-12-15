import 'package:flutter/material.dart';

import '../models.dart';
import '../repo.dart';

/// The bunny logo as a rounded tile, like the app icon.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.26),
    child: Image.asset('assets/icon/logo.png', width: size, height: size),
  );
}

/// Keeps content readable on wide screens (website on a laptop).
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.width = 760});

  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: scheme.primary),
            ),
            const SizedBox(height: 20),
            Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

const _avatarPalette = [
  Color(0xFF5B5BD6),
  Color(0xFF0E9F6E),
  Color(0xFFE3693E),
  Color(0xFFD6409F),
  Color(0xFF0091FF),
  Color(0xFF8E4EC6),
  Color(0xFFCA8A04),
  Color(0xFF12A594),
];

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.profile, this.size = 36});

  final Profile profile;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = _initials();
    if (profile.avatarPath case final path?) {
      return ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: StorageImage(path: path, placeholder: initials, error: initials),
        ),
      );
    }
    return initials;
  }

  Widget _initials() {
    final color = _avatarPalette[profile.id.hashCode.abs() % _avatarPalette.length];
    final parts = profile.displayName.trim().split(RegExp(r'\s+'));
    final initials = parts.length > 1
        ? '${parts.first.characters.first}${parts.last.characters.first}'
        : parts.first.characters.take(2).toString();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.black, 0.25)!],
        ),
      ),
      child: Text(
        initials.toUpperCase(),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.38),
      ),
    );
  }
}

class ClassTag extends StatelessWidget {
  const ClassTag({super.key, required this.schoolClass});

  final SchoolClass? schoolClass;

  @override
  Widget build(BuildContext context) {
    final c = schoolClass;
    final color = c?.color ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              c?.name ?? 'Deleted class',
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An image from the private attachments bucket.
class StorageImage extends StatelessWidget {
  const StorageImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.error,
  });

  final String path;
  final BoxFit fit;

  /// Shown while loading; defaults to a plain tile.
  final Widget? placeholder;

  /// Shown when the image can't load; defaults to a broken-image icon.
  final Widget? error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = this.placeholder ?? ColoredBox(color: scheme.surfaceContainerHighest);
    Widget broken() =>
        error ??
        ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: Center(child: Icon(Icons.broken_image_outlined, color: scheme.outline)),
        );
    return FutureBuilder(
      future: Repo.signedUrl(path),
      builder: (context, snap) {
        if (snap.hasError) return broken();
        final url = snap.data;
        if (url == null) return placeholder;
        return Image.network(
          url,
          fit: fit,
          gaplessPlayback: true,
          loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
          errorBuilder: (context, error, stack) => broken(),
        );
      },
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
