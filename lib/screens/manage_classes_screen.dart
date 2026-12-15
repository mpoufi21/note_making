import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../repo.dart';
import '../util.dart';
import '../widgets/common.dart';

const _classColors = [
  Color(0xFF5B5BD6),
  Color(0xFF0091FF),
  Color(0xFF12A594),
  Color(0xFF30A46C),
  Color(0xFFCA8A04),
  Color(0xFFF76B15),
  Color(0xFFE5484D),
  Color(0xFFD6409F),
  Color(0xFF8E4EC6),
  Color(0xFF6E56CF),
  Color(0xFF00A2C7),
  Color(0xFF8D8D86),
];

class ManageClassesScreen extends StatelessWidget {
  const ManageClassesScreen({super.key});

  Future<void> _edit(BuildContext context, [SchoolClass? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ClassEditor(existing: existing),
    );
    if (saved == true && context.mounted) await AppScope.read(context).reloadClasses();
  }

  Future<void> _delete(BuildContext context, SchoolClass c) async {
    final ok = await confirm(
      context,
      title: 'Delete ${c.name}?',
      message: 'All notes, files and comments in this class will be deleted for everyone.',
    );
    if (!ok || !context.mounted) return;
    try {
      await Repo.deleteClass(c.id);
      if (context.mounted) await AppScope.read(context).reloadClasses();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Manage classes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add),
        label: const Text('Add class'),
      ),
      body: app.classes.isEmpty
          ? const EmptyState(
              icon: Icons.class_outlined,
              title: 'No classes yet',
              message:
                  'Add a class and pick the weekdays it meets. '
                  'Those days get highlighted for everyone.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                for (final c in app.classes)
                  MaxWidth(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                          leading: CircleAvatar(backgroundColor: c.color, radius: 12),
                          title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(weekdaysLabel(c.weekdays)),
                          onTap: () => _edit(context, c),
                          trailing: IconButton(
                            tooltip: 'Delete',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _delete(context, c),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _ClassEditor extends StatefulWidget {
  const _ClassEditor({this.existing});

  final SchoolClass? existing;

  @override
  State<_ClassEditor> createState() => _ClassEditorState();
}

class _ClassEditorState extends State<_ClassEditor> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late Color _color = widget.existing?.color ?? _classColors.first;
  late final Set<int> _days = {...?widget.existing?.weekdays};
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showSnack(context, 'Give the class a name', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await Repo.saveClass(
        id: widget.existing?.id,
        name: _name.text,
        color: _color,
        weekdays: _days.toList()..sort(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.existing == null ? 'New class' : 'Edit class'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                autofocus: widget.existing == null,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Class name',
                  hintText: 'e.g. Biology',
                ),
              ),
              const SizedBox(height: 8),
              Text('Meets on', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(kWeekdayShort[d - 1]),
                      selected: _days.contains(d),
                      showCheckmark: false,
                      onSelected: (on) => setState(() => on ? _days.add(d) : _days.remove(d)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Color', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in _classColors)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color.toARGB32() == c.toARGB32()
                                ? theme.colorScheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: _color.toARGB32() == c.toARGB32()
                            ? const Icon(Icons.check, color: Colors.white, size: 18)
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
