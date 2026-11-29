import 'dart:io';

import 'package:sync_engine/sync_engine.dart';

import '../data/ids.dart';
import 'project.dart';
import 'project_logo.dart';
import '../tasks/task.dart' show Attachment, TaskColumn;

/// Reads and writes projects in the local store. Saves locally right away;
/// syncing happens in the background.
class ProjectRepository {
  ProjectRepository(this._store, {Directory? appDirectory, this.onFileDeleted})
    : resourcesDir = appDirectory == null
          ? null
          : Directory('${appDirectory.path}/resources');

  static const collection = 'projects';
  final LocalStore _store;

  /// Where projects' resources ([Project.resources]) are copied; null
  /// without a folder (tests), when none can be added.
  final Directory? resourcesDir;

  /// A file of [resourcesDir] was deleted (by name): online storage
  /// deletes its copy too.
  final void Function(String name)? onFileDeleted;

  File resourceFile(String name) =>
      File('${resourcesDir?.path ?? Directory.systemTemp.path}/$name');

  /// Copies the files at [paths] into [resourcesDir] and adds them to
  /// [projectId]'s resources, after the others, named as picked. Files
  /// are kept as they are (no compression: they're documents).
  Future<void> addResources(String projectId, List<String> paths) async {
    final dir = resourcesDir;
    if (dir == null || paths.isEmpty || get(projectId) == null) return;
    await dir.create(recursive: true);
    final added = <Attachment>[];
    for (final path in paths) {
      final picked = path.split(Platform.pathSeparator).last;
      final dot = picked.lastIndexOf('.');
      final ext = dot <= 0 ? '' : picked.substring(dot + 1).toLowerCase();
      final file = ext.isEmpty ? newId() : '${newId()}.$ext';
      await File(path).copy(resourceFile(file).path);
      added.add(Attachment(file: file, name: picked));
    }
    // Read again: it may have changed while copying.
    final project = get(projectId);
    if (project == null) {
      added.map((a) => a.file).forEach(_deleteFile);
      return;
    }
    save(project.copyWith(resources: [...project.resources, ...added]));
  }

  /// Removes [resource] from [projectId] and deletes its file.
  void removeResource(String projectId, Attachment resource) {
    final project = get(projectId);
    if (project == null) return;
    save(
      project.copyWith(
        resources: [
          for (final r in project.resources)
            if (r.file != resource.file) r,
        ],
      ),
    );
    _deleteFile(resource.file);
  }

  /// Deletes resource files that no project refers to (left by a deleted
  /// project once its undo is gone, or by quitting before then).
  void deleteUnusedResources() {
    final dir = resourcesDir;
    if (dir == null || !dir.existsSync()) return;
    final used = {
      for (final p in current())
        for (final r in p.resources) r.file,
    };
    for (final file in dir.listSync().whereType<File>()) {
      final name = file.uri.pathSegments.last;
      if (!used.contains(name)) _deleteFile(name);
    }
  }

  void _deleteFile(String name) {
    final file = resourceFile(name);
    if (file.existsSync()) file.deleteSync();
    onFileDeleted?.call(name);
  }

  /// All projects in sidebar order. Updates live.
  Stream<List<Project>> watch() => _store.watch(collection).map(_sorted);

  List<Project> current() => _sorted(_store.all(collection));

  Project? get(String id) => switch (_store.get(collection, id)) {
    final json? => Project.fromJson(id, json),
    null => null,
  };

  /// Creates a project at the bottom of the sidebar. Without [colorIndex],
  /// picks the next color in turn. With [ownerId], it's that profile's
  /// personal project.
  Project create(
    String name, {
    int? colorIndex,
    String? ownerId,
    ProjectLogo? logo,
    String description = '',
  }) {
    final all = current();
    final project = Project(
      id: newId(),
      name: name,
      colorIndex: colorIndex ?? all.length % projectHueCount,
      order: all.isEmpty ? 0 : all.last.order + 1,
      ownerId: ownerId,
      logo: logo,
      description: description,
      createdAt: DateTime.now().toUtc(),
    );
    save(project);
    return project;
  }

  void save(Project project) =>
      _store.put(collection, project.id, project.toJson());

  /// Renames [columnId] on [projectId]'s board. A blank name is ignored.
  void renameColumn(String projectId, String columnId, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    _editColumns(projectId, (columns) {
      final i = columns.indexWhere((c) => c.id == columnId);
      if (i != -1) columns[i] = TaskColumn(columnId, trimmed);
    });
  }

  /// Adds a column named [name] at the right end of [projectId]'s board.
  /// Returns it, or null if there's no such project.
  TaskColumn? addColumn(String projectId, String name) {
    final column = TaskColumn(
      newId(),
      name.trim().isEmpty ? 'New column' : name.trim(),
    );
    return _editColumns(projectId, (columns) => columns.add(column))
        ? column
        : null;
  }

  /// Removes [columnId] from [projectId]'s board; its tasks then show in
  /// the first column (move them first with
  /// [TaskRepository.moveColumnTasks] to choose where). A board keeps at
  /// least one column: returns false if this is the last one (or missing).
  bool removeColumn(String projectId, String columnId) {
    final project = get(projectId);
    if (project == null || project.columns.length < 2) return false;
    if (!project.columns.any((c) => c.id == columnId)) return false;
    return _editColumns(
      projectId,
      (columns) => columns.removeWhere((c) => c.id == columnId),
    );
  }

  /// Moves [columnId] to position [index] (counted without it) on
  /// [projectId]'s board.
  void moveColumn(String projectId, String columnId, int index) {
    _editColumns(projectId, (columns) {
      final i = columns.indexWhere((c) => c.id == columnId);
      if (i == -1) return;
      final column = columns.removeAt(i);
      columns.insert(index.clamp(0, columns.length), column);
    });
  }

  /// Applies [change] to a copy of [projectId]'s columns and saves it.
  bool _editColumns(String projectId, void Function(List<TaskColumn>) change) {
    final project = get(projectId);
    if (project == null) return false;
    final columns = [...project.columns];
    change(columns);
    if (columns.isEmpty) return false;
    save(project.copyWith(columns: columns));
    return true;
  }

  /// Deletes the project record only; move its tasks first
  /// (see [TaskRepository.releaseProject]).
  void delete(String id) => _store.delete(collection, id);

  static List<Project> _sorted(Map<String, Map<String, Object?>> records) =>
      [
        for (final MapEntry(:key, :value) in records.entries)
          Project.fromJson(key, value),
      ]..sort(
        (a, b) => a.order != b.order
            ? a.order.compareTo(b.order)
            : a.createdAt.compareTo(b.createdAt),
      );

  /// Keeps [labels] on [projectId] for the task form to suggest, adding
  /// only ones it doesn't have yet (ignoring case). [colors] (palette
  /// index by label, lowercased) are the colors picked for new ones; a
  /// label's first color sticks.
  void addLabels(
    String projectId,
    Iterable<String> labels, {
    Map<String, int> colors = const {},
  }) {
    final project = get(projectId);
    if (project == null) return;
    final known = {for (final l in project.labels) l.toLowerCase()};
    final added = [
      for (final l in labels.map((l) => l.trim()))
        if (l.isNotEmpty && known.add(l.toLowerCase())) l,
    ];
    final newColors = {
      for (final l in labels.map((l) => l.trim().toLowerCase()))
        if (colors[l] case final c?)
          if (!project.labelColors.containsKey(l)) l: c,
    };
    if (added.isEmpty && newColors.isEmpty) return;
    save(
      project.copyWith(
        labels: [...project.labels, ...added],
        labelColors: {...project.labelColors, ...newColors},
      ),
    );
  }
}
