import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../app_theme.dart';
import '../profiles/profile_avatar.dart';
import '../profiles/profiles_scope.dart';
import '../projects/project.dart';
import '../projects/project_repository.dart';
import '../projects/project_logo.dart';
import '../projects/project_sidebar.dart' show sidebarBoxSize;
import '../tasks/due_date.dart';
import '../tasks/task.dart';
import '../tasks/task_editor.dart';
import '../tasks/task_repository.dart';
import '../widgets/bottom_fade.dart';
import '../widgets/fade_in_view.dart';
import '../widgets/frosted_bar.dart';
import '../widgets/list_heading.dart';
import 'activity.dart';
import 'activity_repository.dart';

/// The Activity view: what other people did to tasks assigned to
/// [profileId], newest first, grouped by day. Opening it marks everything
/// as read; what was unread keeps its dot until you leave.
class ActivityPage extends StatefulWidget {
  const ActivityPage({
    super.key,
    required this.activity,
    required this.tasks,
    required this.profileId,
    required this.projects,
    this.projectRepo,
    this.onOpenTask,
  });

  /// Shows [Task] on the board of the project given (switching to it) and
  /// opens it there. Without it, the task opens over this page.
  final void Function(Task task, String projectId)? onOpenTask;

  /// Where labels are kept, for the task form.
  final ProjectRepository? projectRepo;

  final ActivityRepository activity;
  final TaskRepository tasks;
  final String profileId;

  /// The projects this profile can see, for opening a task.
  final List<Project> projects;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  // Each watch() is a single-listener stream: the list and the
  // mark-as-read listener get one each.
  late Stream<List<Activity>> _stream;

  /// The streams' first values: read when they're made, not each build
  /// (each read decodes every record).
  late List<Activity> _activityAtStart;
  late final Stream<List<Task>> _tasks = widget.tasks.watch();
  late final List<Task> _tasksAtStart = widget.tasks.current();
  late StreamSubscription<List<Activity>> _markRead;

  /// The list's scroll, for its scrollbar (outside the fade).
  final _scroll = ScrollController();

  /// Unread when shown here: they keep their dot while the page is open.
  final _fresh = <String>{};

  /// Days being cleared: their group is closing (see [_Collapse]). Their
  /// items are written as dismissed once it has closed.
  final _closingDays = <String, List<String>>{};

  /// Items cleared and gone from the list, whose write may not have come
  /// back through the stream yet: hidden meanwhile.
  final _hidden = <String>{};

  @override
  void initState() {
    super.initState();
    _watch();
  }

  @override
  void didUpdateWidget(ActivityPage old) {
    super.didUpdateWidget(old);
    if (old.profileId != widget.profileId) {
      _markRead.cancel();
      _fresh.clear();
      _watch();
    }
  }

  /// Anything unread that arrives while the page is open has been seen:
  /// mark it read (after this frame, outside the stream's delivery).
  void _watch() {
    final id = widget.profileId;
    _stream = widget.activity.watch(id);
    _activityAtStart = widget.activity.current(id);
    _markRead = widget.activity.watch(id).listen((list) {
      final unread = list.where((a) => a.isUnread).map((a) => a.id);
      if (unread.isEmpty) return;
      setState(() => _fresh.addAll(unread));
      scheduleMicrotask(() => widget.activity.markAllRead(id));
    });
  }

  @override
  void dispose() {
    // Leaving mid-clear: still clear what was asked.
    final pending = [for (final ids in _closingDays.values) ...ids];
    if (pending.isNotEmpty) widget.activity.dismissMany(pending);
    _markRead.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open(Task task) async {
    // The board to open it on: its origin if this profile sees it, else
    // another of its projects that it does.
    final visible = {for (final p in widget.projects) p.id};
    final board = [
      task.originId,
      ...task.multiHomes,
    ].where(visible.contains).firstOrNull;
    if (board == null) return;
    if (widget.onOpenTask case final open?) return open(task, board);
    await showTaskEditor(
      context,
      widget.tasks,
      task: task,
      projectId: board,
      projects: widget.projects,
      projectRepo: widget.projectRepo,
    );
  }

  // Notifications, not work: dismissing one (or all) needs no undo.
  void _dismiss(Activity a) => widget.activity.dismiss(a.id);

  /// Swiped away (narrow window): it leaves the list in this frame, as a
  /// swiped row must, and is written as dismissed after it.
  void _swipedAway(Activity a) {
    setState(() => _hidden.add(a.id));
    WidgetsBinding.instance.addPostFrameCallback((_) => _dismiss(a));
  }

  /// Clears every day shown: they all close at once.
  void _clearAll(List<Activity> items) {
    final now = DateTime.now();
    final byDay = <String, List<Activity>>{};
    for (final a in items) {
      (byDay[_dayLabel(a.createdAt.toLocal(), now)] ??= []).add(a);
    }
    byDay.forEach(_clearDay);
  }

  /// Clears a day: it starts closing straight away (the click answers at
  /// once); its items are dismissed when it has closed ([_dayClosed]).
  void _clearDay(String day, List<Activity> items) {
    if (_closingDays.containsKey(day)) return;
    setState(() => _closingDays[day] = [for (final a in items) a.id]);
  }

  /// A cleared day has closed: it leaves the list now, and its items are
  /// written as dismissed after this frame, in one go.
  void _dayClosed(String day) {
    final ids = _closingDays.remove(day);
    if (ids == null) return;
    setState(() => _hidden.addAll(ids));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.activity.dismissMany(ids);
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Activity>>(
      stream: _stream,
      initialData: _activityAtStart,
      builder: (context, snap) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Frosted glass, like a project's header.
          FrostedBar(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Activity',
                    style: TextStyle(
                      fontSize: pageTitleSize(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (snap.requireData.any((a) => !_hidden.contains(a.id)))
                  OutlinedButton.icon(
                    onPressed: () => _clearAll(snap.requireData),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: context.colors.text,
                      // The background color, so it reads over an image.
                      backgroundColor: context.colors.surface,
                      side: BorderSide(color: context.colors.cardBorder),
                      // Smaller text in a narrow window (under 700px).
                      // (The theme's button text, so it animates between
                      // sizes cleanly.)
                      textStyle: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(
                            fontSize: MediaQuery.sizeOf(context).width < 700
                                ? 12
                                : null,
                          ),
                    ),
                    icon: const Icon(Symbols.clear_all, size: 18),
                    label: const Text('Clear all'),
                  ),
              ],
            ),
          ),
          Expanded(
            // Fades in on opening, like every view (see FadeInView).
            child: FadeInView(
              child: StreamBuilder<List<Task>>(
                stream: _tasks,
                initialData: _tasksAtStart,
                builder: (context, taskSnap) => _list(
                  context,
                  snap.requireData,
                  {for (final t in taskSnap.requireData) t.id: t},
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    List<Activity> all,
    Map<String, Task> tasks,
  ) {
    // Once the stream no longer has a hidden item (its dismissal has come
    // through), it needn't be remembered.
    _hidden.retainAll({for (final a in all) a.id});
    final items = [
      for (final a in all)
        if (!_hidden.contains(a.id)) a,
    ];
    if (items.isEmpty) return const _Empty();
    final now = DateTime.now();
    // Each day's items, newest day first, for its group.
    final byDay = <String, List<Activity>>{};
    for (final a in items) {
      (byDay[_dayLabel(a.createdAt.toLocal(), now)] ??= []).add(a);
    }
    final children = <Widget>[
      for (final (i, MapEntry(key: label, value: dayItems))
          in byDay.entries.indexed)
        // A day's heading and rows together, so Clear closes them as one.
        _Collapse(
          key: ValueKey(label),
          closing: _closingDays.containsKey(label),
          onClosed: () => _dayClosed(label),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DayHeading(
                label,
                count: dayItems.length,
                first: i == 0,
                onClear: () => _clearDay(label, dayItems),
              ),
              for (final (j, a) in dayItems.indexed)
                _ActivityRow(
                  activity: a,
                  task: tasks[a.taskId],
                  fresh: _fresh.contains(a.id),
                  projects: widget.projects,
                  onOpen: switch (tasks[a.taskId]) {
                    final task? => () => _open(task),
                    null => null,
                  },
                  onDismiss: () => _dismiss(a),
                  onSwipedAway: () => _swipedAway(a),
                  last: j == dayItems.length - 1,
                ),
            ],
          ),
        ),
    ];
    // Fades out at the window's bottom while there's more below, like the
    // board and list. The scrollbar outside the fade (the list's own off),
    // so it doesn't fade too.
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: Scrollbar(
        controller: _scroll,
        child: BottomFade(child: _listView(children)),
      ),
    );
  }

  Widget _listView(List<Widget> children) {
    return ListView(
      controller: _scroll,
      // Room at the end to scroll the last row clear of the fade.
      padding: const EdgeInsets.fromLTRB(24, 0, 24, bottomFadeHeight),
      children: [
        // Readable line length on a wide window.
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

/// Shows [child] until [closing]: then its height shrinks to nothing (and
/// it fades), and [onClosed] is called.
class _Collapse extends StatefulWidget {
  const _Collapse({
    super.key,
    required this.closing,
    required this.onClosed,
    required this.child,
  });
  final bool closing;
  final VoidCallback onClosed;
  final Widget child;

  @override
  State<_Collapse> createState() => _CollapseState();
}

class _CollapseState extends State<_Collapse>
    with SingleTickerProviderStateMixin {
  /// 1 open, 0 closed.
  late final _open = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 320),
  );
  late final _size = CurvedAnimation(
    parent: _open,
    curve: Curves.easeInOutCubic,
  );

  @override
  void initState() {
    super.initState();
    if (widget.closing) _close();
  }

  @override
  void didUpdateWidget(_Collapse old) {
    super.didUpdateWidget(old);
    if (widget.closing && !old.closing) _close();
  }

  Future<void> _close() async {
    await _open.animateTo(0).orCancel.catchError((_) {});
    if (mounted) widget.onClosed();
  }

  @override
  void dispose() {
    _size.dispose();
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _size,
    alignment: Alignment.topCenter,
    child: FadeTransition(opacity: _open, child: widget.child),
  );
}

/// "Today", "Yesterday", or the date ("Nov 17, 2026").
String _dayLabel(DateTime when, DateTime now) {
  final day = DateTime(when.year, when.month, when.day);
  final today = DateTime(now.year, now.month, now.day);
  final days = today.difference(day).inDays;
  return switch (days) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => formatDate(day),
  };
}

/// A day's heading, like a board column's: its name and how many, on the
/// same frosted bar with a line along the bottom.
class _DayHeading extends StatelessWidget {
  const _DayHeading(
    this.label, {
    required this.count,
    required this.first,
    required this.onClear,
  });
  final String label;
  final int count;
  final bool first;

  /// Dismisses the day's items.
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Padding(
    // Space above a day (not the first), none under its heading: the
    // rows sit right on it.
    padding: EdgeInsets.only(top: first ? 0 : 20),
    // The one list heading style (see ListHeading); no line of its own:
    // the first row's top line is right under it.
    child: ListHeading(
      label,
      count: count,
      squareCount: true,
      actions: [
        TextButton(
          onPressed: onClear,
          style:
              TextButton.styleFrom(
                foregroundColor: context.colors.text,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 26),
                fixedSize: const Size.fromHeight(26),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const RoundedRectangleBorder(),
                splashFactory: NoSplash.splashFactory,
              ).copyWith(
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) =>
                      states.contains(WidgetState.hovered) ||
                          states.contains(WidgetState.pressed)
                      ? context.colors.card
                      : null,
                ),
              ),
          child: const Text('Clear'),
        ),
      ],
    ),
  );
}

/// One activity: who did it, to which task, what changed, and when.
/// Opens the task (unless it's been deleted).
class _ActivityRow extends StatefulWidget {
  const _ActivityRow({
    required this.activity,
    required this.task,
    required this.fresh,
    required this.projects,
    required this.onOpen,
    required this.onDismiss,
    required this.onSwipedAway,
    required this.last,
  });

  final Activity activity;

  /// The last of its day: the box's bottom line under it.
  final bool last;

  /// The task now; null once it's deleted.
  final Task? task;

  /// Unread when the page opened: shows a dot.
  final bool fresh;
  final List<Project> projects;
  final VoidCallback? onOpen;

  /// The ✕: hides it.
  final VoidCallback onDismiss;

  /// Swiped off to the left (in a narrow window, where there's no ✕).
  final VoidCallback onSwipedAway;

  @override
  State<_ActivityRow> createState() => _ActivityRowState();
}

class _ActivityRowState extends State<_ActivityRow> {
  /// The pointer is on it: the ✕ shows.
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final _ActivityRow(
      :activity,
      :task,
      :fresh,
      :projects,
      :onOpen,
      :onDismiss,
    ) = widget;
    final scope = ProfilesScope.maybeOf(context);
    final actor = scope?.find(activity.actorId);
    final name = actor?.displayName ?? 'Someone';
    final title = task?.title ?? activity.taskTitle;
    const bold = TextStyle(fontWeight: FontWeight.w400);
    final taskSpan = TextSpan(
      text: title.isEmpty ? 'Untitled task' : title,
      style: bold.copyWith(
        decoration: task == null ? TextDecoration.lineThrough : null,
      ),
    );
    final due = activity.dueAt?.toLocal();
    // "at 5:00 PM", for a task due at a set time.
    final dueTime = due != null && task?.dueTime != null
        ? ' at ${formatTime(due.hour * 60 + due.minute)}'
        : '';
    final sentence = switch (activity.kind) {
      ActivityKind.dueToday => [
        taskSpan,
        TextSpan(text: ' is due today$dueTime'),
      ],
      ActivityKind.overdue => [taskSpan, const TextSpan(text: ' is overdue')],
      final kind => [
        TextSpan(text: name, style: bold),
        TextSpan(
          text: switch (kind) {
            ActivityKind.assigned => ' assigned you ',
            ActivityKind.unassigned => ' unassigned you from ',
            ActivityKind.deleted => ' deleted ',
            ActivityKind.commented => ' commented on ',
            _ => ' updated ',
          },
        ),
        taskSpan,
      ],
    };
    final project = projects.where((p) => p.id == task?.originId).firstOrNull;
    final details = [
      if (activity.kind == ActivityKind.updated)
        describeChanges(activity.changes),
      if (activity.kind == ActivityKind.commented &&
          (activity.excerpt ?? '').isNotEmpty)
        '“${activity.excerpt}”',
      if (activity.kind == ActivityKind.overdue && due != null)
        'Was due ${formatDate(due)}$dueTime',
      if (task == null && activity.kind != ActivityKind.deleted)
        'This task has been deleted',
    ];
    final text = context.colors.text;
    final muted = context.colors.mutedText;
    final when = activity.createdAt.toLocal();
    // A narrow window (700px or less): swiped away instead of a ✕, so
    // the time has its room.
    final swipe = MediaQuery.sizeOf(context).width <= 700;

    // Like the list view's rows: square, on the card shade, a day's rows
    // boxed together (the sides, a line above each, the bottom under the
    // last); the hover fills the row edge to edge.
    final line = BorderSide(color: context.colors.cardBorder);
    final row = DecoratedBox(
      // On top, so the hover fill doesn't cover it.
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(
          left: line,
          right: line,
          top: line,
          bottom: widget.last ? line : BorderSide.none,
        ),
      ),
      child: Material(
        color: _hover ? context.colors.rowHover : context.colors.card,
        child: InkWell(
          onTap: onOpen,
          onHover: (h) => setState(() => _hover = h),
          // No ripple or press shade, like the list's rows.
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
          mouseCursor: onOpen == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            // As tall as its text, so the time can sit centered in it.
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  // Reminders: a calendar or clock where a person's avatar goes.
                  Align(
                    alignment: Alignment.topCenter,
                    child: activity.kind.isReminder
                        ? SizedBox.square(
                            dimension: 22,
                            child: Icon(
                              activity.kind == ActivityKind.overdue
                                  ? Symbols.schedule
                                  : Symbols.event,
                              size: 18,
                            ),
                          )
                        : actor != null
                        ? ProfileAvatar(
                            profile: actor,
                            image: scope?.imageOf(actor),
                            size: 22,
                          )
                        : Icon(Symbols.account_circle, size: 22, color: muted),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: TextStyle(fontSize: 13.5, color: text),
                            children: sentence,
                          ),
                        ),
                        for (final d in details)
                          if (d.isNotEmpty)
                            Text(
                              d,
                              // A comment's preview: two lines at most.
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: muted),
                            ),
                        if (project != null)
                          Row(
                            spacing: 6,
                            children: [
                              ProjectIcon(project: project, size: 12),
                              Flexible(
                                child: Text(
                                  project.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: muted),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      // The time, centered, in a light border like the
                      // sidebar's task counts.
                      Container(
                        height: sidebarBoxSize,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: context.colors.cardBorder),
                        ),
                        child: Text(
                          formatTime(when.hour * 60 + when.minute),
                          style: TextStyle(
                            fontSize: 12,
                            color: muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      // Unread: a dot in the accent color.
                      SizedBox(
                        width: 8,
                        child: fresh
                            ? Icon(
                                Icons.circle,
                                size: 8,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                      ),
                      // Dismiss (above the row's tap: it doesn't open it),
                      // only while hovered; its room kept so nothing
                      // shifts. A little in from the row's right edge.
                      // None when rows are swiped away.
                      if (!swipe)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Visibility(
                            visible: _hover,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            // Like a project's edit button in the sidebar: a
                            // box the time's size, filled.
                            child: IconButton(
                              onPressed: onDismiss,
                              iconSize: 14,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: sidebarBoxSize,
                                height: sidebarBoxSize,
                              ),
                              style: context.colors.menuButtonStyle.copyWith(
                                minimumSize: const WidgetStatePropertyAll(
                                  Size.square(sidebarBoxSize),
                                ),
                                fixedSize: const WidgetStatePropertyAll(
                                  Size.square(sidebarBoxSize),
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                // Square, like the rest of the page.
                                shape: const WidgetStatePropertyAll(
                                  RoundedRectangleBorder(),
                                ),
                              ),
                              icon: const Icon(Symbols.close),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!swipe) return row;
    // Swiped left, it's dismissed: the accent shows behind it as it goes,
    // with a ✕ at the right.
    final accent = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey(activity.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => widget.onSwipedAway(),
      background: ColoredBox(
        color: accent.primary,
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Icon(Symbols.close, size: 18, color: accent.onPrimary),
          ),
        ),
      ),
      child: row,
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      margin: const EdgeInsets.all(24),
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      // On the card shade, like the dashboard's tiles.
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: formRadius,
        border: Border.all(color: context.colors.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Icon(
            Symbols.notifications,
            size: 36,
            color: context.colors.mutedText,
          ),
          const Text(
            'No activity yet',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
          ),
          Text(
            'When someone assigns you a task or changes one that’s '
            'assigned to you, or one of your tasks is due, it shows up '
            'here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.mutedText),
          ),
        ],
      ),
    ),
  );
}
