import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_state.dart';
import '../models.dart';
import '../repo.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/note_card.dart';
import 'composer_screen.dart';
import 'manage_classes_screen.dart';
import 'notifications_screen.dart';

class ClassesScreen extends StatelessWidget {
  const ClassesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    void manage() =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ManageClassesScreen()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Classes'),
        actions: [
          if (app.isAdmin)
            IconButton(tooltip: 'Manage classes', icon: const Icon(Icons.tune), onPressed: manage),
          const NotificationBell(),
          const SizedBox(width: 8),
        ],
      ),
      body: app.classes.isEmpty
          ? EmptyState(
              icon: Icons.class_outlined,
              title: 'No classes yet',
              message: app.isAdmin
                  ? 'Add each class with the days it meets.'
                  : 'Ask the admin to add your classes.',
              action: app.isAdmin
                  ? FilledButton.icon(
                      onPressed: manage,
                      icon: const Icon(Icons.add),
                      label: const Text('Add classes'),
                    )
                  : null,
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: app.classes.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final c = app.classes[i];
                return MaxWidth(
                  child: Card(
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ClassNotesScreen(classId: c.id)),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(width: 6, color: c.color),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: c.color.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  c.name.characters.first.toUpperCase(),
                                  style: TextStyle(
                                    color: c.color,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.name,
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    weekdaysLabel(c.weekdays),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.only(right: 12),
                              child: Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// All notes of one class, newest class day first.
class ClassNotesScreen extends StatefulWidget {
  const ClassNotesScreen({super.key, required this.classId});

  final String classId;

  @override
  State<ClassNotesScreen> createState() => _ClassNotesScreenState();
}

class _ClassNotesScreenState extends State<ClassNotesScreen> {
  List<Note>? _notes;
  Object? _error;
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
    try {
      final notes = await Repo.notesForClass(widget.classId);
      if (mounted) setState(() => (_notes = notes, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Most recent day (today or earlier) this class met.
  DateTime _lastMeeting(SchoolClass c) {
    final today = dateOnly(DateTime.now());
    for (var i = 0; i < 7; i++) {
      final d = today.subtract(Duration(days: i));
      if (c.meetsOn(d)) return d;
    }
    return today;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = app.classById(widget.classId);
    if (c == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(icon: Icons.delete_outline, title: 'This class was removed'),
      );
    }
    final theme = Theme.of(context);
    final notes = _notes;

    // Group by class day, keeping the newest-first order from the query.
    final groups = <DateTime, List<Note>>{};
    for (final n in notes ?? const <Note>[]) {
      groups.putIfAbsent(n.classDate, () => []).add(n);
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c.name),
            Text(
              weekdaysLabel(c.weekdays),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: Container(height: 3, color: c.color),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (await composeNote(context, classId: c.id, date: _lastMeeting(c))) _load();
        },
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('New note'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: switch ((notes, _error)) {
          (null, final Object e) => ListView(
            children: [
              const SizedBox(height: 80),
              EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn\'t load notes',
                message: friendlyError(e),
                action: FilledButton(onPressed: _load, child: const Text('Try again')),
              ),
            ],
          ),
          (null, _) => const Center(child: CircularProgressIndicator()),
          (final List<Note> list, _) when list.isEmpty => ListView(
            children: const [
              SizedBox(height: 80),
              EmptyState(
                icon: Icons.edit_note_rounded,
                title: 'No notes yet',
                message: 'Notes shared for this class will show up here, grouped by day.',
              ),
            ],
          ),
          _ => ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            children: [
              for (final entry in groups.entries) ...[
                MaxWidth(child: SectionHeader(longDate(entry.key))),
                for (final n in entry.value)
                  MaxWidth(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: NoteCard(note: n, showClass: false),
                    ),
                  ),
              ],
            ],
          ),
        },
      ),
    );
  }
}
