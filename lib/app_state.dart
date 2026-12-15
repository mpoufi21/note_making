import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'push.dart';
import 'repo.dart';
import 'util.dart';

/// Signed-in user's profile and the class list, shared by every screen.
class AppState extends ChangeNotifier {
  Profile? me;
  List<SchoolClass> classes = const [];
  bool loading = true;
  Object? error;

  /// Unread notifications, for the bell badge.
  final unread = ValueNotifier(0);

  RealtimeChannel? _channel;
  RealtimeChannel? _inbox;
  final _debounce = Debouncer();
  final _inboxDebounce = Debouncer();
  var _disposed = false;

  bool get isAdmin => me?.isAdmin ?? false;

  SchoolClass? classById(String id) {
    for (final c in classes) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<SchoolClass> classesOn(DateTime day) => [
    for (final c in classes)
      if (c.meetsOn(day)) c,
  ];

  void start() {
    load();
    // A failed background refresh keeps the current list.
    _channel = Repo.watch(['classes'], (_) => _debounce(() => reloadClasses().ignore()));
    refreshUnread();
    _inbox = Repo.watch(['notifications'], (_) => _inboxDebounce(refreshUnread));
  }

  /// A failed count keeps the last one; it is only a badge.
  Future<void> refreshUnread() async {
    try {
      final n = await Repo.unreadNotifications();
      if (_disposed) return;
      unread.value = n;
      Push.setBadge(n);
    } catch (_) {}
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final (profile, list) = await (Repo.fetchMe(), Repo.fetchClasses()).wait;
      me = profile;
      classes = list;
    } on ParallelWaitError<(Profile?, List<SchoolClass>?), (AsyncError?, AsyncError?)> catch (e) {
      error = e.errors.$1?.error ?? e.errors.$2?.error;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> reloadClasses() async {
    classes = await Repo.fetchClasses();
    notifyListeners();
  }

  Future<void> reloadMe() async {
    me = await Repo.fetchMe();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce.dispose();
    _inboxDebounce.dispose();
    unread.dispose();
    if (_channel case final c?) Repo.unwatch(c);
    if (_inbox case final c?) Repo.unwatch(c);
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// Rebuilds the caller when the state changes.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// For event handlers: no rebuild subscription.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
