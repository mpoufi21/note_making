import 'package:flutter/material.dart';

import '../models.dart';
import '../repo.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/note_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _debounce = Debouncer(const Duration(milliseconds: 400));
  String _query = '';
  List<Note>? _results;
  Object? _error;
  bool _busy = false;
  int _seq = 0;

  @override
  void dispose() {
    _debounce.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _query = text.trim();
    _debounce(_search);
  }

  Future<void> _search() async {
    final seq = ++_seq;
    final q = _query;
    if (q.length < 2) {
      setState(() => (_results = null, _error = null, _busy = false));
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await Repo.searchNotes(q);
      if (mounted && seq == _seq) setState(() => (_results = r, _error = null, _busy = false));
    } catch (e) {
      if (mounted && seq == _seq) setState(() => (_error = e, _busy = false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          autofocus: true,
          onChanged: _onChanged,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: const InputDecoration(
            hintText: 'Search titles and text',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        actions: const [SizedBox(width: 16)],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: switch ((results, _error)) {
        (_, final Object e) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Search failed',
          message: friendlyError(e),
        ),
        (null, _) => const EmptyState(
          icon: Icons.manage_search_rounded,
          title: 'Find any note',
          message: 'Type at least 2 letters.',
        ),
        (final List<Note> r, _) when r.isEmpty => EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Nothing found for "$_query"',
        ),
        (final List<Note> r, _) => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: r.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) => MaxWidth(child: NoteCard(note: r[i], showDate: true)),
        ),
      },
    );
  }
}
