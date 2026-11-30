import 'package:material_ui/material_ui.dart';
import 'package:sync_engine/sync_engine.dart';

import '../tasks/task.dart';

/// Someone's focus session: a countdown they set, and the tasks they've
/// picked to get through while it runs. Kept on this Mac only, per
/// profile ([FocusRepository]): it's what they're doing right now, not
/// part of any project.
final class FocusSession {
  const FocusSession({
    this.taskIds = const [],
    this.minutes = defaultMinutes,
    this.endsAt,
    this.left,
    this.notify = true,
    this.repeat = false,
    this.editing = false,
  });

  /// Being changed in the form ([edit]): paused, its time kept, until
  /// Start begins it afresh.
  final bool editing;

  /// A macOS notification when the time's up.
  final bool notify;

  /// Starting again by itself each time it reaches zero (see [rollOver]).
  final bool repeat;

  static const defaultMinutes = 25;
  static const minMinutes = 1, maxMinutes = 180;

  /// The lengths offered, in minutes.
  static const presets = [15, 25, 45, 60];

  /// What + sets: the next multiple of five (1 → 5, 7 → 10, 10 → 15),
  /// never past [maxMinutes].
  static int stepUp(int minutes) =>
      ((minutes ~/ 5 + 1) * 5).clamp(minMinutes, maxMinutes);

  /// What − sets: the multiple of five below (12 → 10, 10 → 5), and from
  /// 5 or less, [minMinutes].
  static int stepDown(int minutes) =>
      ((minutes - 1) ~/ 5 * 5).clamp(minMinutes, maxMinutes);

  /// The tasks picked, in the order they're to be done.
  final List<String> taskIds;

  /// How long the timer is set for.
  final int minutes;

  /// While it runs: when it reaches zero.
  final DateTime? endsAt;

  /// While paused: what was left. Null when it hasn't started (or was
  /// reset): the whole [minutes].
  final Duration? left;

  Duration get length => Duration(minutes: minutes);

  /// When to show the "time's up" notification: its end while it runs,
  /// if [notify] is on.
  DateTime? get notifyAt => notify ? endsAt : null;

  bool get running => endsAt != null;

  /// Started and stopped part way, not reset.
  bool get paused => endsAt == null && left != null;

  /// Time left at [now]: never below zero.
  Duration remaining(DateTime now) {
    if (endsAt case final end?) {
      final d = end.difference(now);
      return d.isNegative ? Duration.zero : d;
    }
    return left ?? length;
  }

  /// It ran down to zero (and hasn't been reset).
  bool finished(DateTime now) =>
      (running && !now.isBefore(endsAt!)) || left == Duration.zero;

  /// How much of it has gone, 0 to 1.
  double progress(DateTime now) {
    final total = length.inMilliseconds;
    if (total == 0) return 1;
    return (1 - remaining(now).inMilliseconds / total).clamp(0.0, 1.0);
  }

  /// Running from [now]: carrying on from a pause, or from the start
  /// (also after it ran out).
  FocusSession start(DateTime now) {
    // Out of the form: afresh, with what was set there.
    if (editing) {
      return _copy(endsAt: now.add(length), left: null, editing: false);
    }
    if (running && !finished(now)) return this;
    final rest = finished(now) ? length : remaining(now);
    return _copy(endsAt: now.add(rest), left: null);
  }

  /// Stopped at [now], keeping what's left.
  FocusSession pause(DateTime now) =>
      running ? _copy(endsAt: null, left: remaining(now)) : this;

  /// Back to the whole [minutes], stopped.
  FocusSession reset() => _copy(endsAt: null, left: null, editing: false);

  /// Opened in the form to change it: paused at [now] (what's left kept,
  /// as the sidebar shows), until [start] begins it afresh.
  FocusSession edit(DateTime now) {
    final stopped = pause(now);
    // Run out: nothing left to keep.
    final left = finished(now) ? null : stopped.left;
    return stopped._copy(left: left, editing: left != null);
  }

  /// Set for [value] minutes (kept within [minMinutes]..[maxMinutes]),
  /// stopped and from the start.
  /// While [editing], the paused time stays until Start.
  FocusSession withMinutes(int value) => FocusSession(
    taskIds: taskIds,
    minutes: value.clamp(minMinutes, maxMinutes),
    notify: notify,
    repeat: repeat,
    editing: editing,
    left: editing ? left : null,
  );

  FocusSession withNotify(bool value) => _copy(notify: value);
  FocusSession withRepeat(bool value) => _copy(repeat: value);

  /// Repeating and run out by [now]: the next round, running, ending a
  /// whole [length] after the last (as many rounds on as have gone by, so
  /// it keeps time while the app was closed). Otherwise as it is.
  FocusSession rollOver(DateTime now) {
    final end = endsAt;
    if (!repeat || end == null || now.isBefore(end) || minutes <= 0) {
      return this;
    }
    final rounds =
        now.difference(end).inMicroseconds ~/ length.inMicroseconds + 1;
    return _copy(endsAt: end.add(length * rounds));
  }

  /// With [id] at the end (no change if it's there already).
  FocusSession add(String id) =>
      taskIds.contains(id) ? this : _copy(taskIds: [...taskIds, id]);

  FocusSession remove(String id) => _copy(
    taskIds: [
      for (final t in taskIds)
        if (t != id) t,
    ],
  );

  /// With no tasks picked (Clear all).
  FocusSession clear() => taskIds.isEmpty ? this : _copy(taskIds: const []);

  /// [id] moved to [index] (counted without it).
  FocusSession move(String id, int index) {
    if (!taskIds.contains(id)) return this;
    final ids = [...taskIds]..remove(id);
    ids.insert(index.clamp(0, ids.length), id);
    return _copy(taskIds: ids);
  }

  /// Without the ids of tasks that are gone (deleted, or no longer
  /// [tasks]).
  FocusSession keepOnly(Iterable<String> tasks) {
    final known = tasks.toSet();
    if (taskIds.every(known.contains)) return this;
    return _copy(
      taskIds: [
        for (final t in taskIds)
          if (known.contains(t)) t,
      ],
    );
  }

  static const _keep = Object();

  FocusSession _copy({
    List<String>? taskIds,
    Object? endsAt = _keep,
    Object? left = _keep,
    bool? notify,
    bool? repeat,
    bool? editing,
  }) => FocusSession(
    taskIds: taskIds ?? this.taskIds,
    minutes: minutes,
    notify: notify ?? this.notify,
    repeat: repeat ?? this.repeat,
    editing: editing ?? this.editing,
    endsAt: identical(endsAt, _keep) ? this.endsAt : endsAt as DateTime?,
    left: identical(left, _keep) ? this.left : left as Duration?,
  );

  Map<String, Object?> toJson() => {
    'taskIds': taskIds,
    'minutes': minutes,
    if (endsAt case final e?) 'endsAt': e.toUtc().toIso8601String(),
    if (left case final l?) 'leftMs': l.inMilliseconds,
    'notify': notify,
    'repeat': repeat,
    if (editing) 'editing': true,
  };

  static FocusSession fromJson(Map<String, Object?>? json) {
    if (json == null) return const FocusSession();
    return FocusSession(
      taskIds: [...?(json['taskIds'] as List?)?.whereType<String>()],
      minutes: ((json['minutes'] as num?)?.toInt() ?? defaultMinutes).clamp(
        minMinutes,
        maxMinutes,
      ),
      endsAt: DateTime.tryParse(json['endsAt'] as String? ?? ''),
      left: switch (json['leftMs']) {
        final num ms => Duration(milliseconds: ms.toInt()),
        _ => null,
      },
      notify: json['notify'] as bool? ?? true,
      repeat: json['repeat'] as bool? ?? false,
      editing: json['editing'] as bool? ?? false,
    );
  }
}

/// The focus tasks [profileId] can pick from: assigned to them, not
/// checked off (in their origin project), not picked already; soonest due
/// first, then the rest by title.
List<Task> focusCandidates(
  Iterable<Task> tasks, {
  required String? profileId,
  Iterable<String> picked = const [],
}) {
  if (profileId == null) return const [];
  final taken = picked.toSet();
  int byDue(Task a, Task b) => switch ((a.dueDate, b.dueDate)) {
    (final x?, final y?) => x.compareTo(y),
    (_?, null) => -1,
    (null, _?) => 1,
    _ => 0,
  };
  return [
    for (final t in tasks)
      if (t.assigneeId == profileId &&
          !t.isCompletedIn(t.originId) &&
          !taken.contains(t.id))
        t,
  ]..sort((a, b) {
    final due = byDue(a, b);
    return due != 0
        ? due
        : a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });
}

/// "25:00", "4:05", "1:00:00": what's left, rounded up to the second (so
/// it reads 0:00 only once it's done).
String formatCountdown(Duration d) {
  final secs = (d.inMilliseconds / 1000).ceil();
  final h = secs ~/ 3600, m = secs ~/ 60 % 60, s = secs % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// Each profile's focus session, kept on this Mac (`ui/focus:<profile>`,
/// not synced).
class FocusRepository {
  FocusRepository(this._store);

  static const _collection = 'ui';
  final LocalStore _store;

  static String _key(String profileId) => 'focus:$profileId';

  FocusSession of(String profileId) =>
      FocusSession.fromJson(_store.get(_collection, _key(profileId)));

  /// [profileId]'s session. Updates live.
  Stream<FocusSession> watch(String profileId) => _store
      .watch(_collection)
      .map((all) => FocusSession.fromJson(all[_key(profileId)]))
      .distinct((a, b) => _same(a.toJson(), b.toJson()));

  void save(String profileId, FocusSession session) =>
      _store.put(_collection, _key(profileId), session.toJson());

  /// Applies [change] to [profileId]'s session and saves it.
  FocusSession update(
    String profileId,
    FocusSession Function(FocusSession) change,
  ) {
    final next = change(of(profileId));
    save(profileId, next);
    return next;
  }

  static bool _same(Map<String, Object?> a, Map<String, Object?> b) =>
      a.toString() == b.toString();
}

/// Makes the focus sessions ([FocusRepository]) reachable from anywhere,
/// the task form included: it sits above the app's navigator (like
/// [RemindersScope]), so dialogs and panels see it.
class FocusSessionsScope extends InheritedWidget {
  const FocusSessionsScope({
    super.key,
    required this.focus,
    required super.child,
  });
  final FocusRepository focus;

  static FocusRepository? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FocusSessionsScope>()?.focus;

  @override
  bool updateShouldNotify(FocusSessionsScope old) => old.focus != focus;
}
