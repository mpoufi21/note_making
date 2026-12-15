import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_state.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/note_card.dart';
import 'composer_screen.dart';
import 'manage_classes_screen.dart';
import 'notifications_screen.dart';
import 'search_screen.dart';

/// Home tab: pick a day of the week, see what everyone shared for that day's classes.
class DaysScreen extends StatefulWidget {
  const DaysScreen({super.key});

  @override
  State<DaysScreen> createState() => _DaysScreenState();
}

class _DaysScreenState extends State<DaysScreen> {
  DateTime _day = dateOnly(DateTime.now());
  String? _classFilter;
  List<Note>? _notes;
  Object? _error;
  Set<DateTime> _noteDates = const {};
  int _loadSeq = 0;

  late final RealtimeChannel _channel;
  final _debounce = Debouncer();

  @override
  void initState() {
    super.initState();
    _load();
    _channel = Repo.watch([
      'notes',
      'note_attachments',
      'note_likes',
      'note_reactions',
      'comments',
    ], (_) => _debounce(_load));
  }

  @override
  void dispose() {
    _debounce.dispose();
    Repo.unwatch(_channel);
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    final day = _day;
    final start = weekStart(day);
    try {
      final (notes, dates) = await (
        Repo.notesForDay(day),
        Repo.datesWithNotes(start, start.add(const Duration(days: 6))),
      ).wait;
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _notes = notes;
        _noteDates = dates;
        _error = null;
      });
    } on ParallelWaitError<(List<Note>?, Set<DateTime>?), (AsyncError?, AsyncError?)> catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = e.errors.$1?.error ?? e.errors.$2?.error);
    }
  }

  void _select(DateTime day) {
    if (isSameDay(day, _day)) return;
    setState(() {
      _day = dateOnly(day);
      _classFilter = null;
      _notes = null;
      _error = null;
    });
    _load();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) _select(picked);
  }

  Future<void> _compose() async {
    final app = AppScope.read(context);
    final todays = app.classesOn(_day);
    final posted = await composeNote(
      context,
      date: _day,
      classId: _classFilter ?? (todays.length == 1 ? todays.first.id : null),
    );
    if (posted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final notes = _notes;

    // Classes scheduled today, plus any class someone posted under for this day.
    final dayClasses = {
      for (final c in app.classesOn(_day)) c.id: c,
      for (final n in notes ?? const <Note>[])
        if (app.classById(n.classId) case final c?) c.id: c,
    }.values.toList();
    final visible = _classFilter == null
        ? notes
        : notes?.where((n) => n.classId == _classFilter).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Class days'),
        actions: [
          IconButton(
            tooltip: 'Search notes',
            icon: const Icon(Icons.search),
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
          ),
          const NotificationBell(),
          if (!isSameDay(_day, DateTime.now()))
            TextButton(onPressed: () => _select(DateTime.now()), child: const Text('Today')),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: app.classes.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _compose,
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('New note'),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: MaxWidth(
                child: _WeekStrip(
                  selected: _day,
                  classes: app.classes,
                  noteDates: _noteDates,
                  onSelect: _select,
                  onPickDate: _pickDate,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dayTitle(_day),
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        longDate(_day),
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      if (dayClasses.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: const Text('All'),
                                selected: _classFilter == null,
                                onSelected: (_) => setState(() => _classFilter = null),
                              ),
                              for (final c in dayClasses) ...[
                                const SizedBox(width: 8),
                                ChoiceChip(
                                  avatar: CircleAvatar(backgroundColor: c.color, radius: 5),
                                  label: Text(c.name),
                                  selected: _classFilter == c.id,
                                  onSelected: (on) =>
                                      setState(() => _classFilter = on ? c.id : null),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            ..._content(app, dayClasses, visible),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(AppState app, List<SchoolClass> dayClasses, List<Note>? visible) {
    Widget fill(Widget child) =>
        SliverFillRemaining(hasScrollBody: false, child: MaxWidth(child: child));

    if (_error != null && visible == null) {
      return [
        fill(
          EmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn\'t load notes',
            message: friendlyError(_error!),
            action: FilledButton(onPressed: _load, child: const Text('Try again')),
          ),
        ),
      ];
    }
    if (visible == null) {
      return [fill(const Center(child: CircularProgressIndicator()))];
    }
    if (app.classes.isEmpty) {
      return [
        fill(
          EmptyState(
            icon: Icons.class_outlined,
            title: 'No classes yet',
            message: app.isAdmin
                ? 'Add your classes and the days they meet. Notes are organized by them.'
                : 'Ask the admin to add your classes.',
            action: app.isAdmin
                ? FilledButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ManageClassesScreen()),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Add classes'),
                  )
                : null,
          ),
        ),
      ];
    }
    if (visible.isEmpty) {
      if (dayClasses.isEmpty) {
        return [
          fill(
            EmptyState(
              icon: Icons.weekend_outlined,
              title: 'No class on ${DateFormat('EEEE').format(_day)}',
              message: 'Highlighted days in the week bar are class days.',
            ),
          ),
        ];
      }
      final names =
          (_classFilter == null ? dayClasses : dayClasses.where((c) => c.id == _classFilter))
              .map((c) => c.name)
              .join(', ');
      return [
        fill(
          EmptyState(
            icon: Icons.edit_note_rounded,
            title: 'No notes yet',
            message: 'Be the first to share notes from $names.',
            action: FilledButton.icon(
              onPressed: _compose,
              icon: const Icon(Icons.add),
              label: const Text('Add notes'),
            ),
          ),
        ),
      ];
    }
    return [
      SliverList.builder(
        itemCount: visible.length,
        itemBuilder: (context, i) => MaxWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: NoteCard(note: visible[i], showClass: _classFilter == null),
          ),
        ),
      ),
    ];
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.selected,
    required this.classes,
    required this.noteDates,
    required this.onSelect,
    required this.onPickDate,
  });

  final DateTime selected;
  final List<SchoolClass> classes;
  final Set<DateTime> noteDates;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final start = weekStart(selected);
    final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 200) return;
        onSelect(selected.add(Duration(days: v < 0 ? 7 : -7)));
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: onPickDate,
                  icon: const Icon(Icons.calendar_month_outlined, size: 20),
                  label: Text(
                    DateFormat('MMMM y').format(selected),
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Previous week',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => onSelect(selected.subtract(const Duration(days: 7))),
                ),
                IconButton(
                  tooltip: 'Next week',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => onSelect(selected.add(const Duration(days: 7))),
                ),
              ],
            ),
            Row(
              children: [
                for (final d in days)
                  Expanded(
                    child: _DayCell(
                      day: d,
                      selected: isSameDay(d, selected),
                      today: isSameDay(d, DateTime.now()),
                      classColors: [
                        for (final c in classes)
                          if (c.meetsOn(d)) c.color,
                      ],
                      hasNotes: noteDates.contains(d),
                      onTap: () => onSelect(d),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.selected,
    required this.today,
    required this.classColors,
    required this.hasNotes,
    required this.onTap,
  });

  final DateTime day;
  final bool selected;
  final bool today;
  final List<Color> classColors;
  final bool hasNotes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final classDay = classColors.isNotEmpty;
    final pop = theme.extension<PopStyle>();
    final gradient = selected ? pop?.accent : null;
    final fg = selected
        ? scheme.onPrimary
        : classDay
        ? scheme.onSurface
        : scheme.onSurfaceVariant.withValues(alpha: 0.7);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Material(
        color: selected
            ? scheme.primary
            : classDay
            // Over the Girly pop gradient a pink tint disappears; use frosted white.
            ? pop == null
                  ? scheme.primaryContainer.withValues(alpha: 0.45)
                  : scheme.surfaceContainerLowest.withValues(alpha: 0.6)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: today && !selected
              ? BorderSide(color: scheme.primary, width: 1.5)
              : BorderSide.none,
        ),
        child: Ink(
          decoration: gradient == null
              ? null
              : BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(16)),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  Text(
                    kWeekdayShort[day.weekday - 1],
                    style: theme.textTheme.labelSmall?.copyWith(color: fg),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${day.day}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: fg,
                      fontWeight: classDay || selected ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 6,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final c in classColors.take(3))
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                              color: selected ? scheme.onPrimary : c,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Icon(
                    Icons.sticky_note_2_rounded,
                    size: 12,
                    color: hasNotes
                        ? (selected ? scheme.onPrimary : scheme.primary)
                        : Colors.transparent,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
