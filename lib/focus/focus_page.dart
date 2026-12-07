import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/undo_snack_bar.dart';
import '../app_theme.dart';
import '../projects/project.dart';
import '../projects/project_logo.dart';
import '../reminders/reminder_service.dart';
import '../tasks/due_date.dart' show formatMonthDay;
import '../tasks/task.dart';
import '../tasks/task_card.dart' show TaskRow, TaskTable;
import '../projects/project_repository.dart';
import '../tasks/task_editor.dart' show showTaskEditor;
import '../tasks/task_repository.dart';
import '../tasks/tasks_page.dart' show SubtaskList;
import '../widgets/bottom_fade.dart';
import '../widgets/fade_in_view.dart';
import '../widgets/frosted_bar.dart';
import '../widgets/sidebar_drawer.dart';
import '../widgets/list_heading.dart';
import '../widgets/pane_dialog.dart';
import '../widgets/selected_text.dart';
import 'focus_session.dart';
import 'focus_timer.dart';
import '../widgets/stable_digits.dart';

/// The page's side padding and widest content, like the dashboard's.
const _pagePadding = 24.0;

/// How far the list's scroll view reaches into the page's right margin:
/// the 8px scrollbar (2px in from its box's edge) sits centred in it.
const _scrollbarReach = 18.0;
const _maxWidth = 1000.0;

/// The Focus view: a form to set up a session (its length and the tasks,
/// assigned to them, to get through), and under it those tasks, checked
/// off as they go. Start slides the timer up over the window
/// ([showFocusTimer]). Kept on this Mac ([FocusRepository]).
class FocusPage extends StatefulWidget {
  const FocusPage({
    super.key,
    required this.focus,
    required this.tasks,
    required this.profileId,
    this.projects = const [],
    this.projectRepo,
  });

  final FocusRepository focus;
  final TaskRepository tasks;
  final String profileId;

  /// To name each task's project.
  final List<Project> projects;

  /// For the task form (its labels and columns).
  final ProjectRepository? projectRepo;

  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  late final _session = widget.focus.watch(widget.profileId);
  late final _sessionAtStart = widget.focus.of(widget.profileId);
  late final _tasks = widget.tasks.watch();
  late final _tasksAtStart = widget.tasks.current();

  FocusSession _update(FocusSession Function(FocusSession) change) =>
      widget.focus.update(widget.profileId, change);

  /// Keeps macOS's "time's up" notification in step with the timer.
  void _notify(FocusSession s) =>
      RemindersScope.maybeOf(context)?.setFocusEnd(s.notifyAt);

  /// Starts the timer: it slides up over the form.
  void _start() {
    final s = _update((s) => s.start(DateTime.now()));
    // Asked once; after that macOS answers from the person's choice.
    RemindersScope.maybeOf(context)?.requestPermission();
    _notify(s);
  }

  void _setMinutes(int m) => _notify(_update((s) => s.withMinutes(m)));

  /// Opens [task]'s form over this view (not on its board), on its
  /// origin board if this profile sees it, else another of its projects.
  Future<void> _openTask(Task task) async {
    final visible = {for (final p in widget.projects) p.id};
    final board = [
      task.originId,
      ...task.multiHomes,
    ].where(visible.contains).firstOrNull;
    if (board == null) return;
    await showTaskEditor(
      context,
      widget.tasks,
      task: task,
      projectId: board,
      projects: widget.projects,
      projectRepo: widget.projectRepo,
    );
  }

  Future<void> _addTasks(List<Task> all, FocusSession session) async {
    final picked = await showPaneDialog<List<String>>(
      context: context,
      builder: (context) => _AddTasksDialog(
        candidates: focusCandidates(
          all,
          profileId: widget.profileId,
          picked: session.taskIds,
        ),
        projects: widget.projects,
      ),
    );
    if (picked == null || picked.isEmpty) return;
    _update((s) => picked.fold(s, (s, id) => s.add(id)));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<FocusSession>(
    stream: _session,
    initialData: _sessionAtStart,
    builder: (context, sessionSnap) => StreamBuilder<List<Task>>(
      stream: _tasks,
      initialData: _tasksAtStart,
      builder: (context, taskSnap) {
        final session = sessionSnap.requireData;
        final all = taskSnap.requireData;
        final byId = {for (final t in all) t.id: t};
        // Deleted since they were picked: left out.
        final picked = [for (final id in session.taskIds) ?byId[id]];
        return Stack(
          children: [
            Positioned.fill(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FrostedBar(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Focus',
                            style: TextStyle(
                              fontSize: pageTitleSize(context),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: FadeInView(
                      // The timer (or its form) stays put at the top; only the
                      // list under it scrolls, up beneath it.
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _centered(
                            _SessionArea(
                              timer: FocusTimerPanel(
                                focus: widget.focus,
                                tasks: widget.tasks,
                                profileId: widget.profileId,
                                projects: widget.projects,
                              ),
                              session: session,
                              onStart: _start,
                              onMinutes: _setMinutes,
                              onNotify: (on) =>
                                  _notify(_update((s) => s.withNotify(on))),
                              onRepeat: (on) =>
                                  _update((s) => s.withRepeat(on)),
                            ),
                          ),
                          Expanded(
                            // Clipped at the timer's bottom edge, so the rows
                            // go under it, not over it.
                            // The scroll view reaches into the page's right
                            // margin and the list stops short by as much, so
                            // its scrollbar sits in the margin, not over the
                            // rows.
                            child: _centered(
                              reach: _scrollbarReach,
                              ClipRect(
                                child: BottomFadeScrollView(
                                  padding: const EdgeInsets.only(
                                    top: 24,
                                    right: _scrollbarReach,
                                    bottom: bottomFadeHeight,
                                  ),
                                  child: _taskList(
                                    context,
                                    session,
                                    picked,
                                    all,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Add tasks: a + at the bottom right, like a project's New
            // task button.
            Positioned(
              right: 24,
              bottom: 24,
              // With the sidebar hidden, the size of the sidebar button
              // at the bottom left (32), on the same line.
              child: SizedBox.square(
                dimension: sidebarCollapsed(context) ? 32 : 40,
                child: FloatingActionButton.small(
                  heroTag: null,
                  tooltip: 'Add tasks',
                  onPressed: () => _addTasks(all, session),
                  child: Icon(
                    Symbols.add,
                    size: sidebarCollapsed(context) ? 20 : 24,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  /// [child] at most [_maxWidth] wide, centered, with the page's side
  /// padding. [reach] widens it that far into the right padding (for a
  /// scroll view whose content stops short by as much).
  Widget _centered(Widget child, {double reach = 0}) => Padding(
    padding: EdgeInsets.only(left: _pagePadding, right: _pagePadding - reach),
    child: Align(
      // Centred as if it weren't widened: the reach hangs off the right.
      alignment: Alignment.topLeft,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth < _maxWidth + reach
              ? constraints.maxWidth
              : _maxWidth + reach;
          // The gap that centring the unwidened box would leave at left.
          final left = (constraints.maxWidth - reach - (width - reach)) / 2;
          return Padding(
            padding: EdgeInsets.only(left: left),
            child: SizedBox(width: width, child: child),
          );
        },
      ),
    ),
  );

  /// Takes every task off the list, with Undo (which puts them back in
  /// their order, ahead of any added since).
  void _clearAll(FocusSession session) {
    final ids = session.taskIds;
    _update((s) => s.clear());
    final n = ids.length;
    showUndoSnackBar(
      context,
      'Cleared $n ${n == 1 ? 'task' : 'tasks'} from Focus',
      onUndo: () => _update(
        (s) => ids.reversed.fold(s, (s, id) => s.add(id).move(id, 0)),
      ),
    );
  }

  Widget _taskList(
    BuildContext context,
    FocusSession session,
    List<Task> picked,
    List<Task> all,
  ) {
    final open = picked.where((t) => !t.isCompletedIn(t.originId)).length;
    final line = BorderSide(color: context.colors.cardBorder);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListHeading(
          'Tasks',
          count: open,
          squareCount: true,
          actions: [
            // Takes every task off the list (they stay on their boards).
            if (picked.isNotEmpty)
              TextButton(
                onPressed: () => _clearAll(session),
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
                    ).copyWith(
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      backgroundColor: WidgetStateProperty.resolveWith(
                        (states) =>
                            states.contains(WidgetState.hovered) ||
                                states.contains(WidgetState.pressed)
                            ? context.colors.card
                            : null,
                      ),
                    ),
                child: const Text('Clear all'),
              ),
          ],
          // The table's header starts with its own border.
          line: false,
        ),
        if (picked.isEmpty)
          _Empty(onAdd: () => _addTasks(all, session))
        else ...[
          // The list view's table: its header, then its rows. Narrow, it
          // widens and scrolls left and right, as the list view does.
          _SidewaysTable(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TaskTable.header(
                  context,
                  showAssignee: false,
                  showColumn: true,
                ),
                LayoutBuilder(
                  builder: (context, constraints) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, t) in picked.indexed)
                        _dragSlot(
                          context,
                          picked,
                          all,
                          i,
                          width: constraints.maxWidth,
                          // Boxed as a list view section's rows: the sides, a
                          // line between rows (the header's is above the first),
                          // the bottom under the last; on the card shade.
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              border: Border(
                                left: line,
                                right: line,
                                top: i == 0 ? BorderSide.none : line,
                                bottom: i == picked.length - 1
                                    ? line
                                    : BorderSide.none,
                              ),
                            ),
                            child: ColoredBox(
                              color: context.colors.card,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _row(t),
                                  // Opened by the row's subtasks toggle, as in
                                  // the list view.
                                  if (_expanded.contains(t.id) &&
                                      t.subtasks.isNotEmpty)
                                    SubtaskList(
                                      task: t,
                                      onToggle: (id) =>
                                          widget.tasks.toggleSubtask(t.id, id),
                                      onMove: (id, index) => widget.tasks
                                          .moveSubtask(t.id, id, index),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      // Below the last row: dropped here, a row goes to the end.
                      _endSlot(picked, all),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Tasks whose subtasks are shown under their row (their toggle).
  final _expanded = <String>{};

  /// A focus task as the list view's row.
  Widget _row(Task t) => TaskRow(
    task: t,
    expanded: _expanded.contains(t.id) && t.subtasks.isNotEmpty,
    onToggleExpanded: () => setState(
      () => _expanded.contains(t.id)
          ? _expanded.remove(t.id)
          : _expanded.add(t.id),
    ),
    completed: t.isCompletedIn(t.originId),
    onToggleCompleted: () =>
        widget.tasks.toggleCompleted(t.id, projectId: t.originId),
    // The task form, here, over the Focus view.
    onOpen: () => _openTask(t),
    // All yours: no Assignee column.
    showAssignee: false,
    // Every project it's in, its own first.
    multiHomes: [
      for (final p in widget.projects)
        if (p.id == t.originId) p,
      for (final p in widget.projects)
        if (p.id != t.originId && t.isIn(p.id)) p,
    ],
    onRemoveFromProject: () => _update((s) => s.remove(t.id)),
    removeLabel: 'Remove from Focus',
    // Which column it's in on its own board, and a menu to move it
    // (to the bottom of that column, as the task form does).
    columns:
        widget.projects.where((p) => p.id == t.originId).firstOrNull?.columns ??
        const [],
    onMoveToColumn: (status) =>
        widget.tasks.move(t.id, status, 1 << 30, projectId: t.originId),
  );

  /// Moves [dragged] to just before [before] (null: the end). Ids of
  /// deleted tasks are dropped first, so the places match the rows shown.
  void _moveTask(
    List<Task> picked,
    List<Task> all,
    Task dragged,
    Task? before,
  ) {
    final rest = [
      for (final t in picked)
        if (t.id != dragged.id) t.id,
    ];
    final index = before == null ? rest.length : rest.indexOf(before.id);
    if (index < 0) return;
    _update(
      (s) => s.keepOnly([for (final t in all) t.id]).move(dragged.id, index),
    );
  }

  /// Row [i], dragged as in the list view: picked up straight away (a click
  /// still opens it), its place shaded while it's away, and the accent line
  /// above the row it'll go before.
  Widget _dragSlot(
    BuildContext context,
    List<Task> picked,
    List<Task> all,
    int i, {
    required double width,
    required Widget child,
  }) {
    final task = picked[i];
    return DragTarget<Task>(
      key: ValueKey(task.id),
      // Only the focus list's own rows.
      onWillAcceptWithDetails: (d) => picked.any((t) => t.id == d.data.id),
      onAcceptWithDetails: (d) {
        if (d.data.id != task.id) _moveTask(picked, all, d.data, task);
      },
      builder: (context, candidates, _) => Stack(
        children: [
          Draggable<Task>(
            data: task,
            feedback: Material(
              color: Colors.transparent,
              child: Container(
                width: width,
                decoration: BoxDecoration(
                  color: context.colors.card,
                  border: Border.all(color: context.colors.formBorder),
                  boxShadow: const [
                    BoxShadow(color: Colors.black38, blurRadius: 12),
                  ],
                ),
                child: _row(task),
              ),
            ),
            childWhenDragging: Stack(
              children: [
                child,
                Positioned.fill(
                  child: ColoredBox(color: context.colors.emptySlot),
                ),
              ],
            ),
            child: child,
          ),
          if (candidates.any((t) => t?.id != task.id))
            const Positioned(top: 0, left: 0, right: 0, child: _DropLine()),
        ],
      ),
    );
  }

  /// Under the last row: a drop there moves the row to the end.
  Widget _endSlot(List<Task> picked, List<Task> all) => DragTarget<Task>(
    onWillAcceptWithDetails: (d) => picked.any((t) => t.id == d.data.id),
    onAcceptWithDetails: (d) => _moveTask(picked, all, d.data, null),
    builder: (context, candidates, _) => SizedBox(
      height: 24,
      child: Align(
        alignment: Alignment.topCenter,
        child: candidates.isEmpty ? null : const _DropLine(),
      ),
    ),
  );
}

/// The session's form, on the page: its length (presets, − / +, or
/// typed), then Start. Once started, [timer] slides
/// up over it, clipped to it and exactly its height, and End session
/// slides it back down.
/// The task table: narrower than [_minWidth], it widens to
/// [_scrollWidth] and scrolls left and right (with a scrollbar along its
/// bottom), like the list view's, instead of squeezing its columns.
class _SidewaysTable extends StatefulWidget {
  const _SidewaysTable({required this.child});
  final Widget child;

  static const _minWidth = 700.0;
  static const _scrollWidth = 800.0;

  @override
  State<_SidewaysTable> createState() => _SidewaysTableState();
}

class _SidewaysTableState extends State<_SidewaysTable> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= _SidewaysTable._minWidth) {
        return widget.child;
      }
      return Scrollbar(
        controller: _scroll,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            // No stretch past the ends: a SingleChildScrollView snaps
            // back from one whenever it's laid out again.
            physics: const ClampingScrollPhysics(),
            // Room under the rows for the scrollbar.
            padding: const EdgeInsets.only(bottom: 14),
            child: SizedBox(
              width: _SidewaysTable._scrollWidth,
              child: widget.child,
            ),
          ),
        ),
      );
    },
  );
}

class _SessionArea extends StatelessWidget {
  const _SessionArea({
    required this.timer,
    required this.session,
    required this.onStart,
    required this.onMinutes,
    required this.onNotify,
    required this.onRepeat,
  });

  final ValueChanged<bool> onNotify, onRepeat;

  /// The running timer ([FocusTimerPanel]).
  final Widget timer;
  final FocusSession session;

  final VoidCallback onStart;
  final ValueChanged<int> onMinutes;

  static const _slide = Duration(milliseconds: 480);

  @override
  Widget build(BuildContext context) {
    // Being edited: the form, though the timer's paused under it.
    final active = (session.running || session.paused) && !session.editing;
    // The form sets the height, always laid out (hidden under the timer);
    // the timer fills the same box, so the tasks below never move.
    return ClipRect(
      child: Stack(
        children: [
          AnimatedOpacity(
            opacity: active ? 0 : 1,
            duration: active ? _slide : const Duration(milliseconds: 320),
            child: IgnorePointer(
              ignoring: active,
              child: ExcludeFocus(
                excluding: active,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: context.colors.card,
                    border: Border.all(color: context.colors.cardBorder),
                  ),
                  child: _form(context, session),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: _slide,
              reverseDuration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              // Up from the bottom, and back down.
              transitionBuilder: (child, animation) => SlideTransition(
                position: Tween(
                  begin: const Offset(0, 1),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
              child: active
                  ? KeyedSubtree(key: const ValueKey('timer'), child: timer)
                  : const SizedBox.shrink(key: ValueKey('none')),
            ),
          ),
        ],
      ),
    );
  }

  /// Stopped (or being edited): the length, big, across the whole form;
  /// then the footer, Notify me and Repeat at the left, Start at the right.
  Widget _form(BuildContext context, FocusSession s) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        SizedBox(
          height: sidebarCollapsed(context) ? _narrowTileHeight : _tileHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (final m in FocusSession.presets)
                Expanded(
                  flex: 2,
                  child: _PresetButton(
                    minutes: m,
                    selected: s.minutes == m,
                    onPressed: () => onMinutes(m),
                  ),
                ),
              Expanded(
                child: _StepButton(
                  icon: Symbols.remove,
                  tooltip: '5 minutes less',
                  onPressed: s.minutes > FocusSession.minMinutes
                      ? () => onMinutes(FocusSession.stepDown(s.minutes))
                      : null,
                ),
              ),
              // Any length, typed in minutes.
              Expanded(
                flex: 3,
                child: _CustomMinutes(minutes: s.minutes, onChanged: onMinutes),
              ),
              Expanded(
                child: _StepButton(
                  icon: Symbols.add,
                  tooltip: '5 minutes more',
                  onPressed: s.minutes < FocusSession.maxMinutes
                      ? () => onMinutes(FocusSession.stepUp(s.minutes))
                      : null,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: colors.cardBorder),
        Row(
          spacing: 6,
          children: [
            _ToggleButton(
              icon: Symbols.notifications,
              label: 'Notify me',
              tooltip: "A macOS notification when time's up",
              on: s.notify,
              onPressed: () => onNotify(!s.notify),
            ),
            _ToggleButton(
              icon: Symbols.repeat,
              label: 'Repeat',
              tooltip: 'Start again by itself each time it ends',
              on: s.repeat,
              onPressed: () => onRepeat(!s.repeat),
            ),
            const Spacer(),
            // While the sidebar is hidden (a narrow window), just the
            // icon, 32 square like the timer's buttons.
            if (!sidebarCollapsed(context))
              FilledButton.icon(
                onPressed: onStart,
                icon: const Icon(Symbols.play_arrow, size: 18),
                label: Text('Start ${s.minutes} min'),
              )
            else
              Tooltip(
                message: 'Start ${s.minutes} min',
                waitDuration: const Duration(milliseconds: 600),
                child: FilledButton(
                  onPressed: onStart,
                  style: FilledButton.styleFrom(
                    fixedSize: const Size.square(32),
                    minimumSize: const Size.square(32),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Icon(Symbols.play_arrow, size: 20),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// How tall the length's tiles are: room for [_bigNumber].
const _tileHeight = 88.0;

/// The tiles while the sidebar is hidden (a narrow window): the smaller
/// number and "min" under it (about 45) with 10 above and below.
const _narrowTileHeight = 64.0;

/// The line height of the "min" under a length's number.
const _minLabelHeight = 16.0;

/// The length's numbers: nearly the timer's size, in its style (the
/// dashboard's big numbers).
const _bigNumber = TextStyle(
  fontSize: 52,
  height: 1.1,
  fontWeight: FontWeight.w700,
  letterSpacing: -2,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// While the sidebar is hidden (a narrow window): half the size, with
/// "min" under the number instead of after it.
const _smallNumber = TextStyle(
  fontSize: 26,
  height: 1.1,
  fontWeight: FontWeight.w700,
  letterSpacing: -1,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// A length to pick: its minutes, big, with "min" after; filled with the
/// accent when it's the one set.
class _PresetButton extends StatelessWidget {
  const _PresetButton({
    required this.minutes,
    required this.selected,
    required this.onPressed,
  });
  final int minutes;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.onPrimary : context.colors.text;
    final narrow = sidebarCollapsed(context);
    final number = StableDigits(
      '$minutes',
      style: (narrow ? _smallNumber : _bigNumber).copyWith(color: color),
    );
    final label = Text(
      'min',
      style: TextStyle(
        fontSize: 13,
        height: narrow ? _minLabelHeight / 13 : null,
        fontWeight: FontWeight.w500,
        color: color.withValues(alpha: 0.75),
      ),
    );
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        backgroundColor: selected ? scheme.primary : null,
        foregroundColor: color,
        side: selected ? null : BorderSide(color: context.colors.cardBorder),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        // Narrow, the number with "min" under it, centered; otherwise
        // "min" after it.
        child: narrow
            ? Column(mainAxisSize: MainAxisSize.min, children: [number, label])
            : Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 3,
                children: [number, label],
              ),
      ),
    );
  }
}

/// The length in minutes, typed (as big as the presets): any whole
/// number from [FocusSession.minMinutes] to [FocusSession.maxMinutes].
/// Set on Return or on leaving the field; anything else goes back to the
/// length set.
class _CustomMinutes extends StatefulWidget {
  const _CustomMinutes({required this.minutes, required this.onChanged});
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  State<_CustomMinutes> createState() => _CustomMinutesState();
}

class _CustomMinutesState extends State<_CustomMinutes> {
  late final _text = AppTextController(text: '${widget.minutes}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _apply();
    });
  }

  @override
  void didUpdateWidget(_CustomMinutes old) {
    super.didUpdateWidget(old);
    // Set elsewhere (a preset, − or +): shown here, unless being typed.
    if (old.minutes != widget.minutes && !_focus.hasFocus) {
      _text.text = '${widget.minutes}';
    }
  }

  void _apply() {
    final value = int.tryParse(_text.text.trim());
    if (value == null || value < 1) {
      _text.text = '${widget.minutes}';
      return;
    }
    final m = value.clamp(FocusSession.minMinutes, FocusSession.maxMinutes);
    _text.text = '$m';
    if (m != widget.minutes) widget.onChanged(m);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final border = OutlineInputBorder(
      borderRadius: formRadius,
      borderSide: BorderSide(color: colors.cardBorder),
    );
    final narrow = sidebarCollapsed(context);
    return Tooltip(
      message: 'Any length, in minutes (up to ${FocusSession.maxMinutes})',
      waitDuration: const Duration(milliseconds: 600),
      // Filling its tile, the height of the others (a fixed height in
      // the decoration doesn't hold with a font this big). "min" after
      // the number; narrow, under it ([_narrowField]).
      child: !narrow ? _field(colors, border) : _narrowField(colors),
    );
  }

  /// Narrow: laid out like a preset, the number with "min" right under it,
  /// centered in the bordered tile (accent border while typing). A click
  /// anywhere on the tile types in it.
  Widget _narrowField(AppColors colors) => ListenableBuilder(
    listenable: _focus,
    builder: (context, _) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _focus.requestFocus,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: formRadius,
          border: _focus.hasFocus
              ? Border.all(
                  color: Theme.of(context).colorScheme.primary,
                  width: 1.5,
                )
              : Border.all(color: colors.cardBorder),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _text,
                focusNode: _focus,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                onSubmitted: (_) => _apply(),
                style: _smallNumber.copyWith(color: colors.text),
                decoration: const InputDecoration.collapsed(hintText: null),
              ),
              Text(
                'min',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: _minLabelHeight / 13,
                  fontWeight: FontWeight.w500,
                  color: colors.mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _field(AppColors colors, OutlineInputBorder border) => TextField(
    controller: _text,
    focusNode: _focus,
    expands: true,
    maxLines: null,
    // Return sets it (not a new line: it fills the tile, so it's
    // multiline to Flutter).
    textInputAction: TextInputAction.done,
    textAlign: TextAlign.center,
    textAlignVertical: TextAlignVertical.center,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(3),
    ],
    onSubmitted: (_) => _apply(),
    style: _bigNumber.copyWith(color: colors.text),
    decoration: InputDecoration(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      isDense: true,
      enabledBorder: border,
      border: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 1.5,
        ),
      ),
      suffixText: 'min',
      suffixStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: colors.mutedText,
      ),
    ),
  );
}

/// An option to switch on or off: its icon and name, filled with the
/// accent while on (like a picked length).
class _ToggleButton extends StatelessWidget {
  const _ToggleButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.on,
    required this.onPressed,
  });
  final IconData icon;
  final String label, tooltip;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 600),
      // While the sidebar is hidden (a narrow window), just the icon, 32
      // square like the timer's buttons.
      child: !sidebarCollapsed(context)
          ? TextButton.icon(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                backgroundColor: on ? scheme.primary : null,
                foregroundColor: on ? scheme.onPrimary : context.colors.text,
                side: on ? null : BorderSide(color: context.colors.cardBorder),
              ),
              icon: Icon(icon, size: 16),
              label: Text(label),
            )
          : TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                fixedSize: const Size.square(32),
                minimumSize: const Size.square(32),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: on ? scheme.primary : null,
                foregroundColor: on ? scheme.onPrimary : context.colors.text,
                side: on ? null : BorderSide(color: context.colors.cardBorder),
              ),
              child: Icon(icon, size: 16),
            ),
    );
  }
}

/// − or + five minutes: a tile as tall as the lengths, the icon big.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        foregroundColor: context.colors.text,
        side: BorderSide(color: context.colors.cardBorder),
      ),
      // Half the size while the sidebar is hidden (a narrow window).
      child: Icon(icon, size: sidebarCollapsed(context) ? 16 : 32),
    ),
  );
}

/// Nothing picked yet: a note and Add tasks.
class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Container(
    // One line: the hint, then Add tasks at the right.
    padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
    decoration: BoxDecoration(
      color: context.colors.card,
      border: Border.all(color: context.colors.cardBorder),
    ),
    child: Row(
      spacing: 12,
      children: [
        Expanded(
          child: Text(
            'Pick the tasks assigned to you that you want to get through, '
            'set the timer, and go.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: context.colors.mutedText),
          ),
        ),
        TextButton(onPressed: onAdd, child: const Text('Add tasks')),
      ],
    ),
  );
}

/// Picks tasks to add, styled like search ([showSearchDialog]): the
/// same box, near the top of the pane, with the big field to type in and
/// the same two-line rows. Lists the tasks assigned to you that aren't
/// done or on the list already; typing narrows them (by title or
/// project). A click or Enter ticks one, ↑ ↓ move, and Add (at the
/// field's right, or ⌘Enter) adds the ticked ones. Returns their ids, in
/// the order listed.
class _AddTasksDialog extends StatefulWidget {
  const _AddTasksDialog({required this.candidates, required this.projects});
  final List<Task> candidates;
  final List<Project> projects;

  @override
  State<_AddTasksDialog> createState() => _AddTasksDialogState();
}

class _AddTasksDialogState extends State<_AddTasksDialog> {
  static const _width = 600.0;

  /// A row: its two lines (the title, 14; then project and due date, 20;
  /// 5 apart), with 13px above and below, like search's.
  static const _rowHeight = 14 + 5 + 20 + 2 * 13.0;
  static const _maxListHeight = _rowHeight * 7;
  static const _fadeHeight = 48.0;

  /// How far down the window the box sits (as search's).
  static const _topFraction = 0.34;
  static const _narrowTopFraction = 0.12;

  final _query = AppTextController();
  final _queryFocus = FocusNode();
  final _scroll = ScrollController();
  final _picked = <String>{};

  /// The highlighted row (↑ ↓, or the pointer).
  int _index = 0;

  double _listMax = _maxListHeight;

  @override
  void initState() {
    super.initState();
    _query.addListener(() {
      setState(() => _index = 0);
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _queryFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Project? _projectOf(Task t) =>
      widget.projects.where((p) => p.id == t.originId).firstOrNull;

  List<Task> get _shown {
    final q = _query.text.trim().toLowerCase();
    return [
      for (final t in widget.candidates)
        if (q.isEmpty ||
            t.title.toLowerCase().contains(q) ||
            (_projectOf(t)?.name.toLowerCase().contains(q) ?? false))
          t,
    ];
  }

  void _toggle(Task t) => setState(
    () => _picked.contains(t.id) ? _picked.remove(t.id) : _picked.add(t.id),
  );

  void _add() {
    if (_picked.isEmpty) return;
    Navigator.pop(context, [
      for (final t in widget.candidates)
        if (_picked.contains(t.id)) t.id,
    ]);
  }

  /// Moves the highlight by [by], keeping it in view.
  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _index = (_index + by).clamp(0, count - 1));
    if (!_scroll.hasClients) return;
    final top = _index * _rowHeight;
    final view = _scroll.position.viewportDimension;
    final fade = count * _rowHeight > _listMax ? _fadeHeight : 0.0;
    if (top < _scroll.offset) {
      _scroll.jumpTo(top);
    } else if (top + _rowHeight > _scroll.offset + view - fade) {
      _scroll.jumpTo(
        (top + _rowHeight - view + fade).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shown = _shown;
    final size = MediaQuery.sizeOf(context);
    final window = size.height;
    // Higher up in a narrow window (under 700px wide), like search.
    final top = window * (size.width < 700 ? _narrowTopFraction : _topFraction);
    final muted = TextStyle(fontSize: 13, color: colors.mutedText);
    final overflows = shown.length * _rowHeight > _listMax;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: top, left: 24, right: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: _width,
            maxHeight: (window - top - 24).clamp(0, double.infinity),
          ),
          child: Material(
            color: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: formRadius,
              side: BorderSide(color: colors.formBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                    _move(1, shown.length),
                const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                    _move(-1, shown.length),
                const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                    _add,
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _input(context, shown),
                  Divider(height: 1, color: colors.formBorder),
                  if (widget.candidates.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Nothing to add: every task assigned to you is done '
                        'or on the list already.',
                        style: muted,
                      ),
                    )
                  else if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text('No tasks match.', style: muted),
                    )
                  else
                    Flexible(
                      child: LayoutBuilder(
                        builder: (context, space) {
                          _listMax = space.maxHeight < _maxListHeight
                              ? space.maxHeight
                              : _maxListHeight;
                          final list = ListView.builder(
                            controller: _scroll,
                            shrinkWrap: true,
                            padding: EdgeInsets.only(
                              bottom: overflows ? _fadeHeight : 0,
                            ),
                            itemExtent: _rowHeight,
                            itemCount: shown.length,
                            itemBuilder: (context, i) => _PickRow(
                              task: shown[i],
                              project: _projectOf(shown[i]),
                              picked: _picked.contains(shown[i].id),
                              highlighted: i == _index,
                              onHover: () => setState(() => _index = i),
                              onTap: () => _toggle(shown[i]),
                            ),
                          );
                          return ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: _listMax),
                            child: overflows ? _bottomFade(list) : list,
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The rows fade out at the bottom when there are more than fit; the
  /// scrollbar outside the fade.
  Widget _bottomFade(Widget list) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
    child: Scrollbar(
      controller: _scroll,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.black, Colors.black, Colors.transparent],
          stops: [0, 1 - _fadeHeight / bounds.height, 1],
        ).createShader(bounds),
        child: list,
      ),
    ),
  );

  /// The big field, and Add at its right (the accent, as search's
  /// drop-down).
  Widget _input(BuildContext context, List<Task> shown) {
    final scheme = Theme.of(context).colorScheme;
    final count = _picked.length;
    return Padding(
      padding: const EdgeInsets.only(left: 24, right: 16),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            child: TextField(
              controller: _query,
              focusNode: _queryFocus,
              autofocus: true,
              style: TextStyle(fontSize: 15, color: context.colors.text),
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 24),
                hintText: 'Find your tasks to focus on',
                hintStyle: TextStyle(color: context.colors.placeholder),
              ),
              // Enter ticks the highlighted one (and keeps typing).
              onSubmitted: (_) {
                if (_index < shown.length) _toggle(shown[_index]);
                _queryFocus.requestFocus();
              },
            ),
          ),
          Tooltip(
            message: count == 0 ? 'Tick tasks to add them' : 'Add (⌘Enter)',
            child: Material(
              color: count == 0 ? context.colors.hover : scheme.primary,
              shape: formShape,
              child: InkWell(
                customBorder: formShape,
                onTap: count == 0 ? null : _add,
                mouseCursor: count == 0
                    ? SystemMouseCursors.basic
                    : SystemMouseCursors.click,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      Icon(
                        Symbols.add,
                        size: 15,
                        color: count == 0
                            ? context.colors.mutedText
                            : scheme.onPrimary,
                      ),
                      Text(
                        count == 0 ? 'Add' : 'Add $count',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: count == 0
                              ? context.colors.mutedText
                              : scheme.onPrimary,
                        ),
                      ),
                    ],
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

/// One task to pick, like a search result: its title, then its project
/// and due date; ticked at the right once picked.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.task,
    required this.picked,
    required this.highlighted,
    required this.onHover,
    required this.onTap,
    this.project,
  });
  final Task task;
  final Project? project;
  final bool picked, highlighted;
  final VoidCallback onHover, onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 12, color: colors.mutedText);
    final title = task.title.trim().isEmpty ? 'Untitled task' : task.title;
    final project = this.project;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          foregroundDecoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.cardBorder)),
          ),
          color: highlighted ? colors.hover : null,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 5,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1,
                        leadingDistribution: TextLeadingDistribution.even,
                        color: colors.text,
                      ),
                    ),
                    SizedBox(
                      height: 20,
                      child: Row(
                        spacing: 6,
                        children: [
                          if (project != null)
                            ProjectIcon.of(
                              color: project.color,
                              logo: project.logo,
                              size: 12,
                            ),
                          Flexible(
                            child: Text(
                              [
                                ?project?.name,
                                if (task.dueDate case final due?)
                                  'Due ${formatMonthDay(due)}',
                              ].join('  ·  '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Ticked: the accent square with a check; otherwise an
              // outline (the done checkbox's shape).
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  borderRadius: formRadius,
                  color: picked ? scheme.primary : Colors.transparent,
                  border: Border.all(
                    color: picked ? scheme.primary : colors.mutedText,
                    width: 1.5,
                  ),
                ),
                child: picked
                    ? Icon(Symbols.check, size: 14, color: scheme.onPrimary)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The focus timer's time left, beside Focus in the sidebar: while it
/// runs (and paused, dimmed); nothing when it's stopped or ran out.
/// Ticks by itself, so the sidebar doesn't rebuild.
class FocusSidebarTimer extends StatefulWidget {
  const FocusSidebarTimer({
    super.key,
    required this.focus,
    required this.profileId,
    this.onAccent = false,
  });
  final FocusRepository focus;
  final String profileId;

  /// On the selected row's accent fill.
  final bool onAccent;

  @override
  State<FocusSidebarTimer> createState() => _FocusSidebarTimerState();
}

class _FocusSidebarTimerState extends State<FocusSidebarTimer> {
  late FocusSession _session = widget.focus.of(widget.profileId);
  StreamSubscription<FocusSession>? _watch;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(FocusSidebarTimer old) {
    super.didUpdateWidget(old);
    if (old.profileId != widget.profileId) {
      _session = widget.focus.of(widget.profileId);
      _listen();
    }
  }

  void _listen() {
    _watch?.cancel();
    _watch = widget.focus.watch(widget.profileId).listen((s) {
      if (mounted) setState(() => _session = s);
      _sync();
    });
    _sync();
  }

  void _sync() {
    final running = _session.running && !_session.finished(DateTime.now());
    if (running && _tick == null) {
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        final now = DateTime.now();
        // Repeating: the next round, straight away, even when the Focus
        // view isn't open (the sidebar is always there).
        if (_session.repeat && _session.finished(now)) {
          _session = widget.focus.update(
            widget.profileId,
            (s) => s.rollOver(now),
          );
          RemindersScope.maybeOf(context)?.setFocusEnd(_session.notifyAt);
        }
        setState(() {});
        if (_session.finished(now)) {
          _tick?.cancel();
          _tick = null;
        }
      });
    } else if (!running) {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final s = _session;
    final running = s.running && !s.finished(now);
    if (!running && !s.paused) return const SizedBox.shrink();
    final base = widget.onAccent
        ? Theme.of(context).colorScheme.onPrimary
        : context.colors.text;
    return Padding(
      // Its right edge level with the numbers in the projects' counts
      // (their box's 4 margin and 6 padding).
      padding: const EdgeInsets.only(right: 10),
      child: StableDigits(
        formatCountdown(s.remaining(now)),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: running ? base : base.withValues(alpha: 0.6),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Where a dragged row will go: the accent line, like the list view's.
class _DropLine extends StatelessWidget {
  const _DropLine();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 2,
    width: double.infinity,
    child: ColoredBox(color: Theme.of(context).colorScheme.primary),
  );
}
