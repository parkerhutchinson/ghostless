import 'dart:math' show min;

import '../comments/comments_scope.dart';

import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../profiles/profiles_scope.dart';
import '../projects/project.dart';
import '../projects/project_logo.dart';
import '../app_theme.dart';
import 'due_date.dart';
import 'form_buttons.dart' show formChipFontSize;
import 'label_colors.dart';
import 'label_line.dart';
import 'task.dart';
import 'task_repository.dart';
import 'task_sort.dart';
import '../widgets/left_menu_button.dart';
import '../widgets/truncated_text.dart';
import '../files/arriving_file.dart';

/// Line height for the text in tags and project labels: a fixed height with
/// the extra space split evenly above and below, so the label sits in the
/// middle of the chip (and lines up with its icons).
const chipLineHeight = 14 / 11.5;

/// A task on the board or in the list. Tapping opens it; the round button
/// checks it off (it stays in its column: tasks move only by dragging); the
/// ⋯ menu, shown on hover, removes it from this project or deletes it.
class TaskCard extends StatefulWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.repo,
    this.onOpen,
    this.onDuplicate,
    this.onDelete,
    this.onRemoveFromProject,
    this.multiHomes = const [],
    this.completed = false,
    this.onToggleCompleted,
    this.onToggleSubtask,
    this.onAssign,
    this.subtasksExpanded = false,
    this.onToggleSubtasks,
    this.lifted = false,
    this.showAssignee = true,
  });

  /// Shows the assignee's avatar. Off on a personal project, where every
  /// task is its owner's.
  final bool showAssignee;

  /// Its subtasks are shown. They start collapsed: a toggle after the
  /// title (like the list view's) shows them.
  final bool subtasksExpanded;
  final VoidCallback? onToggleSubtasks;

  final Task task;
  final TaskRepository repo;

  /// Assigns the task to a profile (null: nobody), from the avatar's menu.
  final ValueChanged<String?>? onAssign;

  /// Checks a subtask off (or unchecks it), by id.
  final ValueChanged<String>? onToggleSubtask;
  final VoidCallback? onOpen;
  final VoidCallback? onDelete;

  /// Copies the task (from its ⋯ menu).
  final VoidCallback? onDuplicate;

  /// Checked off on the board shown (it stays in its column).
  final bool completed;
  final VoidCallback? onToggleCompleted;

  /// Takes the task out of the project being shown. Only offered when it's
  /// also in another project.
  final VoidCallback? onRemoveFromProject;

  /// The projects the task was multi-homed to (not its origin). Not shown
  /// on the card; its menu says Delete removes it from all of them.
  final List<Project> multiHomes;

  /// Drawn raised, as while being dragged.
  final bool lifted;

  @override
  State<TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<TaskCard> {
  bool _hover = false;
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) {
    final TaskCard(:task, :repo, :onOpen, :onDelete, :lifted) = widget;
    final card = Material(
      color: context.colors.card,
      elevation: lifted ? 12 : 0,
      shadowColor: Colors.black,
      // Square: task cards have no rounded corners. (Open in the form,
      // it's outlined in the accent by OpenOutline around it.)
      shape: RoundedRectangleBorder(
        side: BorderSide(color: context.colors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        mouseCursor: SystemMouseCursors.click,
        // No ripple or press shade: a click outlines it (see selected).
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (task.images.isNotEmpty)
              ArrivingFile(
                file: repo.imageFile(task.images.first),
                builder: (context) => Image.file(
                  repo.imageFile(task.images.first),
                  height: 160,
                  fit: BoxFit.cover,
                  cacheWidth: 600,
                  // A line under the image, separating it from the text.
                  // (Not on the error case, which shows nothing.)
                  frameBuilder: (_, child, _, _) => DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: context.colors.cardBorder),
                      ),
                    ),
                    child: child,
                  ),
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: _Body(
                task: task,
                completed: widget.completed,
                onToggleCompleted: widget.onToggleCompleted,
                onToggleSubtask: widget.onToggleSubtask,
                onAssign: widget.onAssign,
                showAssignee: widget.showAssignee,
                subtasksExpanded: widget.subtasksExpanded,
                onToggleSubtasks: widget.onToggleSubtasks,
              ),
            ),
          ],
        ),
      ),
    );
    if (onDelete == null &&
        widget.onRemoveFromProject == null &&
        widget.onDuplicate == null) {
      return card;
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        children: [
          card,
          // Stays while its menu is open, even though the pointer has left
          // the card; otherwise the menu's choice would be dropped.
          if (_hover || _menuOpen)
            Positioned(
              top: 6,
              right: 6,
              child: _CardMenu(
                onDuplicate: widget.onDuplicate,
                onDelete: onDelete,
                onRemoveFromProject: widget.onRemoveFromProject,
                shared: widget.multiHomes.isNotEmpty,
                onOpenChanged: (open) => setState(() => _menuOpen = open),
              ),
            ),
        ],
      ),
    );
  }
}

/// Widths of the list view's table columns. Title, Due, Tags and Projects
/// share the width by flex, so they all grow and shrink with the window;
/// the menu is fixed.
abstract final class TaskTable {
  /// The checkbox's width ([DoneButton]'s full size) and the space between
  /// it and the title.
  static const checkbox = taskCheckboxSize + 4;
  static const titleGap = 6.0;

  static const menu = 34.0;
  static const titleFlex = 8,
      dueFlex = 3,
      tagsFlex = 3,
      projectsFlex = 3,
      assigneeFlex = 3,
      columnFlex = 3;

  /// A column's share of the row. Beside a Column column (the Focus
  /// view's list) the shares are counted in halves, and Projects gives
  /// half of one (about 20px at that view's width) to the title.
  static int flex(int base, {required bool showColumn}) =>
      showColumn ? 2 * base : base;

  /// The title's share (see [flex]): three shares more beside a
  /// Column.
  static int titleFlexFor({required bool showColumn}) =>
      showColumn ? 2 * titleFlex + 6 : titleFlex;

  /// Projects' share (see [flex]): half a share less beside a Column.
  static int projectsFlexFor({required bool showColumn}) =>
      showColumn ? 2 * projectsFlex - 1 : projectsFlex;
  static const gap = 12.0;

  /// Space between a column line and the content on each side of it: the
  /// same as the table's left edge to "Title", so every column's label and
  /// content start the same distance in.
  static const cellPadding = 12.0;
  static const height = 44.0;

  /// The cells of a header or row with a 1px column line between them,
  /// [cellPadding] clear on each side. The last cell (the ⋯ menu) has no
  /// line before it, just a [gap].
  static List<Widget> withLines(BuildContext context, List<Widget> cells) {
    final line = SizedBox(
      width: 2 * cellPadding,
      child: Center(
        child: SizedBox(
          width: 1,
          height: double.infinity,
          child: ColoredBox(color: context.colors.cardBorder),
        ),
      ),
    );
    return [
      for (final (i, cell) in cells.indexed) ...[
        if (i > 0) i == cells.length - 1 ? const SizedBox(width: gap) : line,
        cell,
      ],
    ];
  }

  /// The column names, in a bordered box, fixed above the list. "Title"
  /// starts at the far left: the checkbox is part of the title column.
  /// Without the Assignee column ([showAssignee] off) on a personal
  /// project, like its rows.
  /// With a Column column ([showColumn]) where rows come from different
  /// boards (the Focus view's list).
  ///
  /// With [onSort], the labels (but Column) sort the rows: click one for
  /// ascending, again for descending, again for off. The column sorting
  /// shows a caret at its right, pointing the way it sorts; off shows
  /// nothing. Each sorting label shades its whole cell on hover.
  static Widget header(
    BuildContext context, {
    bool showAssignee = true,
    bool showColumn = false,
    TaskSort? sort,
    ValueChanged<TaskSortColumn>? onSort,
  }) => _TableHeader(
    showAssignee: showAssignee,
    showColumn: showColumn,
    sort: sort,
    onSort: onSort,
  );
}

/// [TaskTable.header]: remembers which sorting label the pointer is over.
class _TableHeader extends StatefulWidget {
  const _TableHeader({
    required this.showAssignee,
    required this.showColumn,
    required this.sort,
    required this.onSort,
  });
  final bool showAssignee;
  final bool showColumn;
  final TaskSort? sort;
  final ValueChanged<TaskSortColumn>? onSort;

  @override
  State<_TableHeader> createState() => _TableHeaderState();
}

class _TableHeaderState extends State<_TableHeader> {
  TaskSortColumn? _hovered;

  /// A hover shade stops this far past a cell's sides: just short of the
  /// column lines (and the header's border), which sit
  /// [TaskTable.cellPadding] out.
  static const _reach = TaskTable.cellPadding - 1;

  @override
  Widget build(BuildContext context) {
    final _TableHeader(:showAssignee, :showColumn, :sort, :onSort) = widget;
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: context.colors.text,
    );
    Widget label(
      String text, [
      TaskSortColumn? column,
      bool caret = true,
      double shadeRight = _reach,
    ]) {
      final plain = Text(text, style: style);
      if (column == null || onSort == null) return plain;
      return _SortLabel(
        label: plain,
        ascending: caret && sort?.column == column ? sort!.ascending : null,
        onPressed: () => onSort(column),
        hovered: _hovered == column,
        onHover: (on) => setState(
          () => _hovered = on ? column : (_hovered == column ? null : _hovered),
        ),
        shadeLeft: _reach,
        shadeRight: shadeRight,
      );
    }

    // A DecoratedBox (not a Container), so the 1px border doesn't push the
    // labels out of line with the rows' columns. On the background color,
    // so it reads over a background image.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(color: context.colors.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TaskTable.cellPadding),
        child: SizedBox(
          height: 32,
          child: Row(
            children: TaskTable.withLines(context, [
              Expanded(
                flex: TaskTable.titleFlexFor(showColumn: showColumn),
                child: label('Title', TaskSortColumn.title),
              ),
              if (showColumn)
                Expanded(
                  flex: TaskTable.flex(
                    TaskTable.columnFlex,
                    showColumn: showColumn,
                  ),
                  child: label('Column'),
                ),
              if (showAssignee)
                Expanded(
                  flex: TaskTable.flex(
                    TaskTable.assigneeFlex,
                    showColumn: showColumn,
                  ),
                  child: label('Assignee', TaskSortColumn.assignee),
                ),
              Expanded(
                flex: TaskTable.flex(TaskTable.dueFlex, showColumn: showColumn),
                child: label('Due', TaskSortColumn.due),
              ),
              Expanded(
                flex: TaskTable.flex(
                  TaskTable.tagsFlex,
                  showColumn: showColumn,
                ),
                child: label('Labels', TaskSortColumn.labels),
              ),
              Expanded(
                flex: TaskTable.projectsFlexFor(showColumn: showColumn),
                // Its caret goes at the table's right edge (in the menu's
                // space after it), and its shade runs to there, so the
                // column reads as running to the edge, like the rows'.
                child: label(
                  'Projects',
                  TaskSortColumn.projects,
                  false,
                  TaskTable.gap + TaskTable.menu + _reach,
                ),
              ),
              SizedBox(
                width: TaskTable.menu,
                child: onSort == null
                    ? null
                    : _SortLabel(
                        label: const SizedBox.shrink(),
                        ascending: sort?.column == TaskSortColumn.projects
                            ? sort!.ascending
                            : null,
                        onPressed: () => onSort(TaskSortColumn.projects),
                        // Part of Projects': hovering it shades Projects.
                        hovered: false,
                        onHover: (on) => setState(
                          () => _hovered = on
                              ? TaskSortColumn.projects
                              : (_hovered == TaskSortColumn.projects
                                    ? null
                                    : _hovered),
                        ),
                      ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A header label that sorts the rows ([TaskTable.header]): the whole
/// cell is clickable, and while it sorts ([ascending] not null) a caret
/// at the right points up (ascending) or down (descending). While
/// [hovered], a shade fills the cell, reaching [shadeLeft] and
/// [shadeRight] past its sides (to the column lines).
class _SortLabel extends StatelessWidget {
  const _SortLabel({
    required this.label,
    required this.ascending,
    required this.onPressed,
    required this.hovered,
    required this.onHover,
    this.shadeLeft = 0,
    this.shadeRight = 0,
  });
  final Widget label;
  final bool? ascending;
  final VoidCallback onPressed;
  final bool hovered;
  final ValueChanged<bool> onHover;
  final double shadeLeft;
  final double shadeRight;

  @override
  Widget build(BuildContext context) {
    final ascending = this.ascending;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            if (hovered)
              Positioned(
                left: -shadeLeft,
                right: -shadeRight,
                // Inside the header's 1px border, which it would cover.
                top: 1,
                bottom: 1,
                child: ColoredBox(color: context.colors.hover),
              ),
            Row(
              children: [
                Expanded(child: label),
                if (ascending != null)
                  Icon(
                    ascending
                        ? Symbols.keyboard_arrow_up
                        : Symbols.keyboard_arrow_down,
                    size: 16,
                    color: context.colors.text,
                    semanticLabel: ascending ? 'Ascending' : 'Descending',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A task as one line of the list view's table: done checkbox, title, due
/// date, tags and other projects in columns ([TaskTable]), and the ⋯ menu
/// on hover. Click it to open the task. Same callbacks as [TaskCard].
class TaskRow extends StatefulWidget {
  const TaskRow({
    super.key,
    required this.task,
    this.onOpen,
    this.onDuplicate,
    this.onDelete,
    this.onRemoveFromProject,
    this.multiHomes = const [],
    this.completed = false,
    this.onToggleCompleted,
    this.expanded = false,
    this.onToggleExpanded,
    this.onAssign,
    this.showAssignee = true,
    this.removeLabel = 'Remove from this project',
    this.columns,
    this.onMoveToColumn,
  });

  /// The board's columns, for a Column cell showing which one it's in
  /// (null: no Column cell; see [TaskTable.header]'s `showColumn`).
  final List<TaskColumn>? columns;

  /// Moves it to another column (picked in the Column cell).
  final ValueChanged<String>? onMoveToColumn;

  /// The ⋯ menu's name for [onRemoveFromProject] ("Remove from Focus" on
  /// the Focus view's list).
  final String removeLabel;

  /// Assigns the task to a profile (null: nobody), from the Assignee cell.
  final ValueChanged<String?>? onAssign;

  /// Has an Assignee cell. Off on a personal project, where every task is
  /// its owner's.
  final bool showAssignee;

  final Task task;
  final VoidCallback? onOpen;
  final VoidCallback? onDuplicate;
  final VoidCallback? onDelete;
  final VoidCallback? onRemoveFromProject;
  final List<Project> multiHomes;
  final bool completed;
  final VoidCallback? onToggleCompleted;

  /// Its subtasks are shown under it (the list view draws them).
  final bool expanded;

  /// Shows or hides the subtasks: a toggle after the title, when it has
  /// any.
  final VoidCallback? onToggleExpanded;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> {
  bool _hover = false;
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) {
    final TaskRow(:task, :completed) = widget;
    final hasMenu =
        widget.onDelete != null ||
        widget.onRemoveFromProject != null ||
        widget.onDuplicate != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: _hover || _menuOpen
            ? context.colors.rowHover
            : Colors.transparent,
        // Square: the highlight fills the row edge to edge, between the
        // table's lines.
        child: InkWell(
          onTap: widget.onOpen,
          mouseCursor: SystemMouseCursors.click,
          // No ripple or press shade: a click outlines it (drawn by the
          // list).
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TaskTable.cellPadding,
            ),
            // At least [TaskTable.height] (labels and projects stay on one
            // line). IntrinsicHeight lets the column lines run the row's
            // full height.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: TaskTable.height),
              child: IntrinsicHeight(
                child: Row(
                  children: TaskTable.withLines(context, [
                    // The checkbox is inside the title column, so the
                    // header's "Title" sits above it.
                    Expanded(
                      flex: TaskTable.titleFlexFor(
                        showColumn: widget.columns != null,
                      ),
                      child: Row(
                        spacing: TaskTable.titleGap,
                        children: [
                          SizedBox(
                            width: TaskTable.checkbox,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: DoneButton(
                                size: taskCheckboxSize,
                                done: completed,
                                onPressed: widget.onToggleCompleted,
                              ),
                            ),
                          ),
                          Flexible(
                            // The system font's line box has more room above the
                            // capitals than below, so centered text sits 0.6px
                            // low; nudged up to line up with the checkbox and chips.
                            child: Transform.translate(
                              offset: const Offset(0, -0.6),
                              // The full title in a tooltip when cut short.
                              child: TruncatedText(
                                task.title,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w400,
                                  color: completed
                                      ? context.colors.mutedText
                                      : null,
                                  decoration: completed
                                      ? TextDecoration.lineThrough
                                      : null,
                                  decorationColor: context.colors.text,
                                ),
                              ),
                            ),
                          ),
                          if (task.subtasks.isNotEmpty)
                            _SubtaskToggle(
                              subtasks: task.subtasks,
                              expanded: widget.expanded,
                              onPressed: widget.onToggleExpanded,
                            ),
                          // How many comments, after the subtasks' toggle
                          // (the same badge as on the cards).
                          if (CommentsScope.countOf(context, task.id)
                              case final comments when comments > 0)
                            _CountBadge(
                              icon: Symbols.chat_bubble,
                              count: comments,
                              noun: 'comment',
                            ),
                        ],
                      ),
                    ),
                    if (widget.columns case final columns?)
                      Expanded(
                        flex: TaskTable.flex(
                          TaskTable.columnFlex,
                          showColumn: widget.columns != null,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _ColumnLabel(
                            columns: columns,
                            status: task.status,
                            onChanged: widget.onMoveToColumn,
                          ),
                        ),
                      ),
                    if (widget.showAssignee)
                      Expanded(
                        flex: TaskTable.flex(
                          TaskTable.assigneeFlex,
                          showColumn: widget.columns != null,
                        ),
                        child: _AssigneeLabel(
                          assigneeId: task.assigneeId,
                          onChanged: widget.onAssign,
                        ),
                      ),
                    // A date too long for the column ends in "…".
                    Expanded(
                      flex: TaskTable.flex(
                        TaskTable.dueFlex,
                        showColumn: widget.columns != null,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: task.dueDate == null
                            ? null
                            : _DueLabel(task: task, completed: completed),
                      ),
                    ),
                    Expanded(
                      flex: TaskTable.flex(
                        TaskTable.tagsFlex,
                        showColumn: widget.columns != null,
                      ),
                      // One line: as many as fit, then "+N"; hovering
                      // shows them all.
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: LabelLine(
                            tags: task.tags,
                            projectId: task.originId,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: TaskTable.projectsFlexFor(
                        showColumn: widget.columns != null,
                      ),
                      // Like the labels: one line, as many as fit, then
                      // "+N"; hovering shows them all. Only one, too long:
                      // its name ends in "…".
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ChipLine(
                            chips: [
                              for (final p in widget.multiHomes)
                                _MultiHomeLabel(project: p),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: TaskTable.menu,
                      child: hasMenu && (_hover || _menuOpen)
                          ? _CardMenu(
                              onDuplicate: widget.onDuplicate,
                              onDelete: widget.onDelete,
                              onRemoveFromProject: widget.onRemoveFromProject,
                              removeLabel: widget.removeLabel,
                              shared: widget.multiHomes.isNotEmpty,
                              onOpenChanged: (open) =>
                                  setState(() => _menuOpen = open),
                            )
                          : null,
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// ⋯ menu button (like a project's in the sidebar), shown on hover,
/// holding the card's actions: Duplicate; Delete in the task's origin
/// project, Remove from this project where it's multi-homed.
class _CardMenu extends StatelessWidget {
  const _CardMenu({
    required this.onDuplicate,
    required this.onDelete,
    required this.onRemoveFromProject,
    required this.shared,
    required this.onOpenChanged,
    this.removeLabel = 'Remove from this project',
  });
  final String removeLabel;
  final VoidCallback? onDuplicate;
  final VoidCallback? onDelete;
  final VoidCallback? onRemoveFromProject;

  /// The task is in other projects too, so Delete removes it from all.
  final bool shared;
  final ValueChanged<bool> onOpenChanged;

  @override
  Widget build(BuildContext context) {
    // Same as the ⋯ on a project in the sidebar. Its gray tile also keeps a
    // long title from showing through.
    return LeftMenuButton<VoidCallback>(
      tooltip: 'Task options',
      iconSize: 17,
      padding: EdgeInsets.zero,
      style: context.colors.menuButtonStyle,
      icon: Icon(Symbols.more_horiz),
      onOpened: () => onOpenChanged(true),
      onCanceled: () => onOpenChanged(false),
      onSelected: (action) {
        onOpenChanged(false);
        action();
      },
      constraints: const BoxConstraints(minWidth: 200),
      itemBuilder: (_) => [
        if (onDuplicate case final duplicate?)
          PopupMenuItem(
            value: duplicate,
            height: 36,
            child: const Row(
              spacing: 10,
              children: [
                Icon(Symbols.content_copy, size: 18),
                Text('Duplicate'),
              ],
            ),
          ),
        if (onRemoveFromProject case final remove?)
          PopupMenuItem(
            value: remove,
            height: 36,
            child: Row(
              spacing: 10,
              children: [
                const Icon(Symbols.remove_circle, size: 18),
                Text(removeLabel),
              ],
            ),
          ),
        if (onDelete case final delete?)
          PopupMenuItem(
            value: delete,
            height: 36,
            child: Row(
              spacing: 10,
              children: [
                const SizedBox(width: 18), // No icon; in line with the rest.
                Text(
                  shared ? 'Delete from all projects' : 'Delete',
                  style: TextStyle(color: Colors.red.shade300),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.task,
    this.completed = false,
    this.onToggleCompleted,
    this.onToggleSubtask,
    this.onAssign,
    this.showAssignee = true,
    this.subtasksExpanded = false,
    this.onToggleSubtasks,
  });
  final Task task;
  final bool showAssignee;
  final bool subtasksExpanded;
  final VoidCallback? onToggleSubtasks;
  final bool completed;
  final VoidCallback? onToggleCompleted;
  final ValueChanged<String>? onToggleSubtask;
  final ValueChanged<String?>? onAssign;

  @override
  Widget build(BuildContext context) {
    final comments = CommentsScope.countOf(context, task.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        // The checkbox is inline with the title, like the first word of a
        // paragraph, so long titles wrap underneath it.
        Text.rich(
          TextSpan(
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: DoneButton(
                    size: taskCheckboxSize,
                    done: completed,
                    onPressed: onToggleCompleted,
                  ),
                ),
              ),
              TextSpan(
                text: task.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  height: 1.4,
                  color: completed ? context.colors.mutedText : null,
                  decoration: completed ? TextDecoration.lineThrough : null,
                  // The line stands out; the text stays muted.
                  decorationColor: context.colors.text,
                ),
              ),
              // Shows or hides the subtasks, at the end of the title.
              if (task.subtasks.isNotEmpty)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: _SubtaskToggle(
                      subtasks: task.subtasks,
                      expanded: subtasksExpanded,
                      onPressed: onToggleSubtasks,
                    ),
                  ),
                ),
            ],
          ),
        ),
        // No description: it's only shown in the task form.
        // The subtasks as a tree, in their order (rearranged in the form
        // or the list view).
        if (task.subtasks.isNotEmpty && subtasksExpanded)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, sub)
                  in task.subtasks.take(cardSubtaskLimit).indexed)
                SubtaskLine(
                  subtask: sub,
                  last: i == min(task.subtasks.length, cardSubtaskLimit) - 1,
                  onToggle: onToggleSubtask == null
                      ? null
                      : () => onToggleSubtask!(sub.id),
                ),
              // Past the limit, just how many more: the form shows them
              // all.
              if (task.subtasks.length > cardSubtaskLimit)
                Padding(
                  padding: const EdgeInsets.only(left: 26, top: 2, bottom: 3),
                  child: Text(
                    '+${task.subtasks.length - cardSubtaskLimit} more',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: context.colors.mutedText,
                    ),
                  ),
                ),
            ],
          ),
        // The tags, then the assignee and due date at the bottom. (The
        // other projects are only listed in the list view and the form.)
        if (task.tags.isNotEmpty)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final tag in task.tags)
                LabelChip(tag, projectId: task.originId),
            ],
          ),
        // Last, under everything else: the assignee at the left (a
        // button that opens a menu of every profile), the due date at the
        // right.
        if (task.dueDate != null ||
            task.attachments.isNotEmpty ||
            comments > 0 ||
            (showAssignee && (task.assigneeId != null || onAssign != null)))
          Row(
            children: [
              if (showAssignee)
                AssigneeButton(
                  assigneeId: task.assigneeId,
                  onChanged: onAssign,
                ),
              // All the room after the avatar, so a long date only ends
              // in "…" when it truly doesn't fit.
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 10,
                  children: [
                    // How many files are attached and how many comments,
                    // before the date.
                    if (task.attachments.isNotEmpty)
                      _CountBadge(
                        icon: Symbols.attach_file,
                        // Tall and thin: a touch bigger to look as big.
                        iconSize: 12,
                        count: task.attachments.length,
                        noun: 'attachment',
                      ),
                    if (comments > 0)
                      _CountBadge(
                        icon: Symbols.chat_bubble,
                        count: comments,
                        noun: 'comment',
                      ),
                    if (task.dueDate != null)
                      Flexible(
                        child: _DueLabel(
                          task: task,
                          completed: completed,
                          outlined: false,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// When the task is due: "Nov 20" or "Nov 20, 2:30 PM" (never the year or
/// weekday). Once a day or more past due (and not checked off)
/// it says how late instead: "Due yesterday", "3 days overdue".
class _DueLabel extends StatelessWidget {
  const _DueLabel({
    required this.task,
    required this.completed,
    this.outlined = true,
  });

  /// Drawn as a chip with a border (the list view); without one it's plain
  /// text, flush with the card's edge (cards).
  final bool outlined;

  /// A checked-off task is never shown as overdue.
  final bool completed;
  final Task task;

  @override
  Widget build(BuildContext context) {
    final date = task.dueDate!;
    final now = DateTime.now();
    final l = MaterialLocalizations.of(context);
    // "Nov 20": no weekday, and no year, whichever year it is.
    final day = l.formatShortMonthDay(date);
    final time = task.dueTime;
    final dateText = time == null ? day : '$day, ${formatTime(time)}';
    // Past due (and not checked off): says how late instead of the date,
    // which shows on hover. Not colored red.
    final late = !completed && task.isOverdue(now)
        ? overdueLabel(date, now)
        : null;
    final color = context.colors.text;
    final label = Container(
      padding: outlined
          ? const EdgeInsets.fromLTRB(6, 3, 7, 3)
          // Nearly none: on a card without an avatar, the date is the last
          // thing on it, and padding here would leave more space under it
          // than above the checkbox.
          : const EdgeInsets.symmetric(vertical: 1),
      decoration: outlined
          ? BoxDecoration(
              borderRadius: formRadius,
              // A little stronger than the table's lines, so the chip
              // stands out.
              border: Border.all(color: context.colors.formBorder),
            )
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Icon(Symbols.calendar_today, size: 11, color: color),
          // Never wider than its column: ellipsized rather than overflowing.
          Flexible(
            // The full text in a tooltip when cut short.
            child: TruncatedText(
              late ?? dateText,
              style: TextStyle(
                fontSize: 11.5,
                color: color,
                height: chipLineHeight,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
          ),
        ],
      ),
    );
    if (late == null) return label;
    return Tooltip(message: 'Due $dateText', child: label);
  }
}

/// A paperclip and how many files a task has attached, styled like the
/// due date beside it.
/// A small count with its icon, before the due date: attachments,
/// comments.
class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.icon,
    required this.count,
    required this.noun,
    this.iconSize = 11,
  });
  final IconData icon;

  /// The due date's calendar size by default, so they look alike.
  final double iconSize;
  final int count;

  /// What's counted, for the tooltip: "3 comments".
  final String noun;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.text;
    return Tooltip(
      message: '$count $noun${count == 1 ? '' : 's'}',
      child: Padding(
        // As little as the due date's, beside it.
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(icon, size: iconSize, color: color),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 11.5,
                color: color,
                height: chipLineHeight,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the task's other projects: a colored dot and its name.
class _MultiHomeLabel extends StatelessWidget {
  const _MultiHomeLabel({required this.project});
  final Project project;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 7, 3),
      decoration: BoxDecoration(
        borderRadius: formRadius,
        // A little stronger than the table's lines, so the chip stands out.
        border: Border.all(color: context.colors.formBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          ProjectIcon(project: project, size: 12),
          // A long name is cut short instead of overflowing the card.
          Flexible(
            child: Text(
              project.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: context.colors.text,
                height: chipLineHeight,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Size of a task's done checkbox.
const taskCheckboxSize = 16.0;

/// Checkbox, a rounded square ([formRadius]): an outline when open, filled
/// white with the check in the card's color when checked off.
class DoneButton extends StatelessWidget {
  const DoneButton({
    super.key,
    required this.done,
    this.onPressed,
    this.size = 13,
  });
  final bool done;
  final VoidCallback? onPressed;

  /// Width and height: [taskCheckboxSize] for a task's own checkbox;
  /// subtasks use the smaller default.
  final double size;

  @override
  Widget build(BuildContext context) {
    // White, or near-black on a light background.
    final fill = context.colors.text;
    return Tooltip(
      message: done ? 'Mark as not complete' : 'Mark as complete',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: formRadius,
                color: done ? fill : context.colors.card,
                border: Border.all(
                  color: done ? fill : context.colors.mutedText,
                  width: 1.5,
                ),
              ),
              child: done
                  ? Icon(
                      Symbols.check,
                      size: size * 2 / 3,
                      color: context.colors.card,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// A small colored label, in its color in [projectId] (the task's origin;
/// see [LabelColors]), or [color] when given (one being picked).
class LabelChip extends StatelessWidget {
  const LabelChip(
    this.tag, {
    super.key,
    required this.projectId,
    this.onDeleted,
    this.color,
    this.large = false,
    this.fontSize,
  });
  final String tag;

  /// The text size, when it's not the usual for its size (the task form's
  /// label list uses the form's, on the small chip).
  final double? fontSize;

  /// The task form's size ([largeHeight], a little shorter than its
  /// fields), with the project chips' text and ✕ sizes. Otherwise small,
  /// for cards and lists.
  final bool large;

  static const largeHeight = 28.0;

  /// The project whose colors it's in: its task's origin.
  final String? projectId;
  final VoidCallback? onDeleted;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? LabelColors.of(context, tag, projectId);
    final side = large ? 10.0 : 7.0;
    return Container(
      height: large ? largeHeight : null,
      padding: large
          ? EdgeInsets.fromLTRB(side, 0, onDeleted == null ? side : 6, 0)
          : EdgeInsets.fromLTRB(side, 3, onDeleted == null ? side : 3, 3),
      decoration: BoxDecoration(
        color: labelFill(color),
        borderRadius: formRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              tag,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize ?? (large ? formChipFontSize : 11.5),
                height: chipLineHeight,
                leadingDistribution: TextLeadingDistribution.even,
                fontWeight: FontWeight.w400,
                color: labelText(color),
              ),
            ),
          ),
          if (onDeleted != null)
            InkWell(
              onTap: onDeleted,
              borderRadius: formRadius,
              child: Padding(
                padding: EdgeInsets.only(left: large ? 6 : 2),
                child: Icon(
                  Symbols.close,
                  size: large ? 14 : 13,
                  color: labelText(color),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// After a list row's title: a chevron and how many subtasks are done
/// ("1/3"). Click to show or hide them under the row.
class _SubtaskToggle extends StatefulWidget {
  const _SubtaskToggle({
    required this.subtasks,
    required this.expanded,
    this.onPressed,
  });
  final List<Subtask> subtasks;
  final bool expanded;
  final VoidCallback? onPressed;

  @override
  State<_SubtaskToggle> createState() => _SubtaskToggleState();
}

class _SubtaskToggleState extends State<_SubtaskToggle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final subtasks = widget.subtasks;
    final done = subtasks.where((s) => s.done).length;
    final hovered = _hovered && widget.onPressed != null;
    return Tooltip(
      message: widget.expanded ? 'Hide subtasks' : 'Show subtasks',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: widget.onPressed == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          // Its own hover, stronger than the card's (which is shaded too
          // while the pointer's over it), with an outline.
          child: Container(
            padding: const EdgeInsets.fromLTRB(2, 2, 6, 2),
            decoration: BoxDecoration(
              color: hovered ? context.colors.hoverStrong : null,
              borderRadius: formRadius,
              border: Border.all(
                color: hovered ? context.colors.cardBorder : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                Icon(
                  widget.expanded ? Symbols.expand_more : Symbols.chevron_right,
                  size: 16,
                ),
                // Up 1px, to sit centered with the chevron.
                Transform.translate(
                  offset: const Offset(0, -1),
                  child: Text(
                    '$done/${subtasks.length}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.colors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The most subtasks a board card lists; the rest are a count.
const cardSubtaskLimit = 15;

/// One subtask in a tree: a line down from the task (the trunk, under the
/// task's checkbox) with a branch out to the subtask's checkbox, then its
/// title. The last subtask's trunk stops at its branch, closing the tree.
class SubtaskLine extends StatelessWidget {
  const SubtaskLine({
    super.key,
    required this.subtask,
    required this.last,
    this.onToggle,
    this.trunkX = 9.5,
    this.branchEnd = 26,
    this.verticalPadding = 3,
    this.fontSize = 12.5,
  });

  final Subtask subtask;

  /// The last subtask: the trunk ends here.
  final bool last;
  final VoidCallback? onToggle;

  /// Where the trunk runs, from the left edge: under the task's checkbox.
  final double trunkX;

  /// Where the branch ends and the subtask's checkbox starts.
  final double branchEnd;

  /// Space above and below the checkbox.
  final double verticalPadding;
  final double fontSize;

  /// [DoneButton]'s full height (circle plus its padding).
  static const _checkHeight = 19.0;

  @override
  Widget build(BuildContext context) {
    final done = subtask.done;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: branchEnd,
            child: CustomPaint(
              painter: _BranchPainter(
                trunkX: trunkX,
                branchY: verticalPadding + _checkHeight / 2,
                last: last,
                color: context.colors.formBorder,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: verticalPadding),
            child: Align(
              alignment: Alignment.topCenter,
              child: DoneButton(done: done, onPressed: onToggle),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              // The first line's middle level with the checkbox's.
              padding: EdgeInsets.only(
                top: verticalPadding + (_checkHeight - fontSize * 1.35) / 2,
                bottom: verticalPadding,
              ),
              child: Text(
                subtask.title,
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1.35,
                  color: done ? context.colors.mutedText : context.colors.text,
                  decoration: done ? TextDecoration.lineThrough : null,
                  decorationColor: context.colors.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BranchPainter extends CustomPainter {
  const _BranchPainter({
    required this.trunkX,
    required this.branchY,
    required this.last,
    required this.color,
  });
  final double trunkX;
  final double branchY;
  final bool last;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    // 1px lines on whole pixels, so they stay crisp.
    final x = trunkX.floorToDouble();
    final y = branchY.floorToDouble();
    canvas.drawRect(
      Rect.fromLTRB(x, 0, x + 1, last ? y + 1 : size.height),
      paint,
    );
    canvas.drawRect(Rect.fromLTRB(x, y, size.width - 3, y + 1), paint);
  }

  @override
  bool shouldRepaint(_BranchPainter old) =>
      old.trunkX != trunkX ||
      old.branchY != branchY ||
      old.last != last ||
      old.color != color;
}

/// The list view's Assignee cell: the avatar button (see
/// [AssigneeButton]) and their name ("…" when the name is too long).
/// The Column cell: the column the task is in, with a menu of the
/// board's columns to move it to another (when [onChanged] is set).
class _ColumnLabel extends StatelessWidget {
  const _ColumnLabel({
    required this.columns,
    required this.status,
    this.onChanged,
  });
  final List<TaskColumn> columns;
  final String status;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    if (columns.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    // A status this board doesn't have shows in its first column.
    final current =
        columns.where((c) => c.id == status).firstOrNull ?? columns.first;
    final onChanged = this.onChanged;
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Flexible(
          child: TruncatedText(
            current.title,
            style: TextStyle(fontSize: 12, color: colors.text),
          ),
        ),
        if (onChanged != null)
          Icon(Symbols.expand_more, size: 16, color: colors.text),
      ],
    );
    if (onChanged == null) return label;
    return MenuAnchor(
      menuChildren: [
        for (final c in columns)
          MenuItemButton(
            onPressed: c.id == current.id ? null : () => onChanged(c.id),
            trailingIcon: c.id == current.id
                ? Icon(Symbols.check, size: 16, color: colors.text)
                : null,
            child: Text(c.title, style: const TextStyle(fontSize: 13)),
          ),
      ],
      builder: (context, menu, _) => TextButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        style: TextButton.styleFrom(
          foregroundColor: colors.text,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(0, 26),
          fixedSize: const Size.fromHeight(26),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: label,
      ),
    );
  }
}

class _AssigneeLabel extends StatelessWidget {
  const _AssigneeLabel({required this.assigneeId, this.onChanged});
  final String? assigneeId;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final profile = ProfilesScope.maybeOf(context)?.find(assigneeId);
    return Row(
      spacing: 6,
      children: [
        AssigneeButton(assigneeId: assigneeId, onChanged: onChanged),
        if (profile != null)
          Flexible(
            child: TruncatedText(
              profile.displayName,
              style: TextStyle(fontSize: 12, color: context.colors.text),
            ),
          ),
      ],
    );
  }
}
