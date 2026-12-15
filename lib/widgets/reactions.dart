import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../repo.dart';
import '../util.dart';

/// Heart toggle with an optimistic count; reverts if the server says no.
class LikeButton extends StatefulWidget {
  const LikeButton({super.key, required this.likedBy, required this.onSet, this.compact = false});

  final Set<String> likedBy;
  final Future<void> Function(bool liked) onSet;
  final bool compact;

  @override
  State<LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<LikeButton> {
  late bool _liked;
  late int _count;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(LikeButton old) {
    super.didUpdateWidget(old);
    if (!_busy) _sync();
  }

  void _sync() {
    _liked = widget.likedBy.contains(Repo.uid);
    _count = widget.likedBy.length;
  }

  Future<void> _toggle() async {
    if (_busy) return;
    HapticFeedback.lightImpact();
    final next = !_liked;
    setState(() {
      _busy = true;
      _liked = next;
      _count += next ? 1 : -1;
    });
    try {
      await widget.onSet(next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _liked = !next;
        _count += next ? -1 : 1;
      });
      showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const likedColor = Color(0xFFE5484D);
    final size = widget.compact ? 20.0 : 24.0;
    return InkWell(
      onTap: _toggle,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: widget.compact ? 6 : 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) => ScaleTransition(
                scale: Tween(
                  begin: 0.6,
                  end: 1.0,
                ).animate(CurvedAnimation(parent: anim, curve: Curves.elasticOut)),
                child: child,
              ),
              child: Icon(
                _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(_liked),
                size: size,
                color: _liked ? likedColor : scheme.onSurfaceVariant,
              ),
            ),
            if (_count > 0) ...[
              const SizedBox(width: 6),
              Text(
                '$_count',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _liked ? likedColor : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Read-only summary for feed cards: "🔥😂 5".
class ReactionSummary extends StatelessWidget {
  const ReactionSummary({super.key, required this.reactions});

  final Map<String, Set<String>> reactions;

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();
    final sorted = reactions.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final total = reactions.values.fold(0, (sum, s) => sum + s.length);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '${sorted.take(3).map((e) => e.key).join()} $total',
        style: Theme.of(context).textTheme.labelMedium,
      ),
    );
  }
}

/// Emoji chips under a note: tap to toggle yours, "+" to add a new one.
class ReactionBar extends StatefulWidget {
  const ReactionBar({super.key, required this.noteId, required this.reactions});

  final String noteId;
  final Map<String, Set<String>> reactions;

  @override
  State<ReactionBar> createState() => _ReactionBarState();
}

class _ReactionBarState extends State<ReactionBar> {
  late Map<String, Set<String>> _reactions;
  final _pending = <String>{};

  @override
  void initState() {
    super.initState();
    _reactions = _copy(widget.reactions);
  }

  @override
  void didUpdateWidget(ReactionBar old) {
    super.didUpdateWidget(old);
    if (_pending.isEmpty) _reactions = _copy(widget.reactions);
  }

  static Map<String, Set<String>> _copy(Map<String, Set<String>> m) => {
    for (final e in m.entries) e.key: {...e.value},
  };

  Future<void> _toggle(String emoji) async {
    if (_pending.contains(emoji)) return;
    HapticFeedback.selectionClick();
    final on = !(_reactions[emoji]?.contains(Repo.uid) ?? false);
    void apply(bool add) => setState(() {
      final set = _reactions.putIfAbsent(emoji, () => {});
      add ? set.add(Repo.uid) : set.remove(Repo.uid);
      if (set.isEmpty) _reactions.remove(emoji);
    });
    apply(on);
    _pending.add(emoji);
    try {
      await Repo.setReaction(widget.noteId, emoji, on);
    } catch (e) {
      if (mounted) {
        apply(!on);
        showError(context, e);
      }
    } finally {
      _pending.remove(emoji);
    }
  }

  Future<void> _pick() async {
    final emoji = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in kReactionEmojis)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.pop(c, e),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(e, style: const TextStyle(fontSize: 34)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (emoji != null && !(_reactions[emoji]?.contains(Repo.uid) ?? false)) {
      await _toggle(emoji);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final emoji in kReactionEmojis)
          if (_reactions[emoji] case final users? when users.isNotEmpty)
            _ReactionChip(
              emoji: emoji,
              count: users.length,
              mine: users.contains(Repo.uid),
              onTap: () => _toggle(emoji),
            ),
        Tooltip(
          message: 'Add reaction',
          child: InkWell(
            onTap: _pick,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Icon(Icons.add_reaction_outlined, size: 20, color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    required this.emoji,
    required this.count,
    required this.mine,
    required this.onTap,
  });

  final String emoji;
  final int count;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: mine ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: mine ? scheme.primary : Colors.transparent),
        ),
        child: Text(
          '$emoji  $count',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: mine ? scheme.onPrimaryContainer : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
