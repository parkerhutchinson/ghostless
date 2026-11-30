import 'package:codename/tasks/task.dart';
import 'package:codename/tasks/task_sort.dart';
import 'package:flutter_test/flutter_test.dart';

Task _t(
  String id, {
  String title = '',
  String? assignee,
  DateTime? due,
  int? time,
  List<String> tags = const [],
}) => Task(
  id: id,
  title: title,
  originId: 'p',
  projectIds: const ['p'],
  createdAt: DateTime(2026),
  assigneeId: assignee,
  dueDate: due,
  dueTime: time,
  tags: tags,
);

List<String> _ids(List<Task> tasks, TaskSort? sort) => [
  for (final t in sortTasks(
    tasks,
    sort,
    assigneeName: (id) => {'a': 'Zoe', 'b': 'adam'}[id],
    projectNames: (t) => t.id == 'x' ? ['Beta'] : [],
  ))
    t.id,
];

void main() {
  test('clicking a header: off, ascending, descending, off', () {
    const c = TaskSortColumn.title;
    final asc = nextSort(null, c);
    expect(asc, (column: c, ascending: true));
    final desc = nextSort(asc, c);
    expect(desc, (column: c, ascending: false));
    expect(nextSort(desc, c), isNull);
    // Another column starts ascending.
    expect(nextSort(desc, TaskSortColumn.due), (
      column: TaskSortColumn.due,
      ascending: true,
    ));
  });

  test('off keeps the board order', () {
    final tasks = [_t('2', title: 'b'), _t('1', title: 'a')];
    expect(_ids(tasks, null), ['2', '1']);
  });

  test('titles sort either way, ignoring case; ties keep their order', () {
    final tasks = [
      _t('1', title: 'banana'),
      _t('2', title: 'Apple'),
      _t('3', title: 'apple'),
    ];
    expect(_ids(tasks, (column: TaskSortColumn.title, ascending: true)), [
      '2',
      '3',
      '1',
    ]);
    expect(_ids(tasks, (column: TaskSortColumn.title, ascending: false)), [
      '1',
      '2',
      '3',
    ]);
  });

  test('due: by day then time, no date last either way', () {
    final tasks = [
      _t('none'),
      _t('late', due: DateTime(2026, 5, 2)),
      _t('noon', due: DateTime(2026, 5, 1), time: 12 * 60),
      _t('day', due: DateTime(2026, 5, 1)),
    ];
    expect(_ids(tasks, (column: TaskSortColumn.due, ascending: true)), [
      'day',
      'noon',
      'late',
      'none',
    ]);
    expect(_ids(tasks, (column: TaskSortColumn.due, ascending: false)), [
      'late',
      'noon',
      'day',
      'none',
    ]);
  });

  test('assignee, labels and projects by name, empty last', () {
    final tasks = [
      _t('nobody'),
      _t('zoe', assignee: 'a'),
      _t('adam', assignee: 'b'),
    ];
    expect(_ids(tasks, (column: TaskSortColumn.assignee, ascending: true)), [
      'adam',
      'zoe',
      'nobody',
    ]);
    final labelled = [
      _t('none'),
      _t('ui', tags: ['UI']),
      _t('bug', tags: ['ui', 'bug']),
    ];
    expect(_ids(labelled, (column: TaskSortColumn.labels, ascending: false)), [
      'ui',
      'bug',
      'none',
    ]);
    expect(
      _ids(
        [_t('y'), _t('x')],
        (column: TaskSortColumn.projects, ascending: true),
      ),
      ['x', 'y'],
    );
  });
}
