import 'task.dart';

/// A list view column that can sort its sections' rows (click its
/// header: ascending, descending, off).
enum TaskSortColumn { title, assignee, due, labels, projects }

/// Which column sorts the rows, and which way. None (off) keeps the
/// board's order.
typedef TaskSort = ({TaskSortColumn column, bool ascending});

/// The next sort after clicking [column]'s header: off → ascending →
/// descending → off; another column starts at ascending.
TaskSort? nextSort(TaskSort? current, TaskSortColumn column) {
  if (current == null || current.column != column) {
    return (column: column, ascending: true);
  }
  return current.ascending ? (column: column, ascending: false) : null;
}

/// [tasks] in [sort]'s order, or as they are when it's null. Stable:
/// equal ones keep their board order. Rows with nothing in the column
/// (no due date, no assignee, no labels, no other projects) go last
/// either way.
///
/// [assigneeName] gives an assignee's shown name (null: unassigned) and
/// [projectNames] the names in a task's Projects column.
List<Task> sortTasks(
  List<Task> tasks,
  TaskSort? sort, {
  required String? Function(String? assigneeId) assigneeName,
  required List<String> Function(Task task) projectNames,
}) {
  if (sort == null) return tasks;
  String? text(Task t) => switch (sort.column) {
    TaskSortColumn.title => t.title.trim().toLowerCase(),
    TaskSortColumn.assignee => assigneeName(t.assigneeId)?.toLowerCase(),
    TaskSortColumn.labels =>
      t.tags.isEmpty
          ? null
          : (t.tags.map((l) => l.toLowerCase()).toList()..sort()).join(' '),
    TaskSortColumn.projects => switch (projectNames(t)) {
      final names when names.isEmpty => null,
      final names => (names.map((n) => n.toLowerCase()).toList()..sort()).join(
        ' ',
      ),
    },
    TaskSortColumn.due => null,
  };
  // Due: the day, then the time (a day with no time counts as its start).
  int? due(Task t) => switch (t.dueDate) {
    null => null,
    final d =>
      DateTime(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 60000 +
          (t.dueTime ?? 0),
  };
  int compare(Task a, Task b) {
    if (sort.column == TaskSortColumn.due) {
      final (x, y) = (due(a), due(b));
      if (x == null || y == null) return _emptyLast(x == null, y == null);
      return sort.ascending ? x.compareTo(y) : y.compareTo(x);
    }
    final (x, y) = (text(a), text(b));
    if (x == null || y == null || x.isEmpty || y.isEmpty) {
      return _emptyLast(x == null || x.isEmpty, y == null || y.isEmpty);
    }
    return sort.ascending ? x.compareTo(y) : y.compareTo(x);
  }

  // Stable: ties keep their index.
  final indexed = [for (final (i, t) in tasks.indexed) (i, t)];
  indexed.sort((a, b) {
    final c = compare(a.$2, b.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final (_, t) in indexed) t];
}

int _emptyLast(bool aEmpty, bool bEmpty) =>
    aEmpty == bEmpty ? 0 : (aEmpty ? 1 : -1);
