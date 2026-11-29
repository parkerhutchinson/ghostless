import 'package:material_ui/material_ui.dart';

import '../tasks/task.dart' show Attachment, TaskColumn, defaultColumns;
import 'project_logo.dart';

/// Colors a project can have, by index.
const projectColors = [
  Color(0xFF5B8DEF),
  Color(0xFFE5795B),
  Color(0xFF4FB286),
  Color(0xFFB57EDC),
  Color(0xFFE3B341),
  Color(0xFF4FB3C9),
  Color(0xFFE06C9F),
  Color(0xFF8E9AAF),
  Color(0xFF000000),
  Color(0xFFFFFFFF),
  // Eight more hues, in between the ones above on the color wheel (at
  // about their brightness). Added after black and white, so saved
  // indexes keep their colors.
  Color(0xFFE25A5F), // red
  Color(0xFFE6944C), // amber
  Color(0xFF9DC247), // lime
  Color(0xFF5EB24D), // leaf green
  Color(0xFF4AB5A7), // aqua
  Color(0xFF5CA9E0), // sky
  Color(0xFF7C73DE), // indigo
  Color(0xFFD775CF), // magenta
];

/// The indexes of [projectColors] that are hues (not black or white): the
/// eight originals, then the eight added. (Label colors are stored as an
/// index into this.)
const projectHues = [0, 1, 2, 3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 15, 16, 17];

/// The hues around the color wheel, red to pink, then gray: the order
/// pickers show them in.
const projectHueWheel = [
  10,
  1,
  11,
  4,
  12,
  13,
  2,
  14,
  5,
  15,
  0,
  16,
  3,
  17,
  6,
  7,
];

/// Every color in the order the project dialog shows them, nine to a row:
/// the hues around the wheel, with black ending the first row and white
/// the second.
const projectColorOrder = [
  10, 1, 11, 4, 12, 13, 2, 14, 8, //
  5, 15, 0, 16, 3, 17, 6, 7, 9,
];

/// New projects, avatars and labels' default colors cycle through the
/// first this-many hues only (the original eight), so existing ones keep
/// their colors.
const projectHueCount = 8;

/// How a shared project is going, as its people last set it on its
/// dashboard. Stored by [name]; a project has none until one is picked.
enum ProjectStatus {
  onTrack('On track', Color(0xFF4FB286)),
  atRisk('At risk', Color(0xFFE6944C)),
  offTrack('Off track', Color(0xFFE25A5F)),
  onHold('On hold', Color(0xFF8E9AAF));

  const ProjectStatus(this.label, this.color);

  final String label;

  /// Its mark's color (from [projectColors]): green, amber, red, gray.
  final Color color;

  /// The status stored as [value] (its [name]); null for none or one this
  /// version doesn't know.
  static ProjectStatus? from(Object? value) =>
      values.where((s) => s.name == value).firstOrNull;
}

/// A group of tasks (collection `projects`). Tasks point to it by id.
final class Project {
  const Project({
    required this.id,
    required this.name,
    this.colorIndex = 0,
    this.order = 0,
    this.columns = defaultColumns,
    this.ownerId,
    this.logo,
    this.labels = const [],
    this.labelColors = const {},
    this.description = '',
    this.status,
    this.resources = const [],
    required this.createdAt,
  });

  /// Files attached to the project (any kind: documents, images,
  /// spreadsheets), in the order added; listed on its dashboard. Kept in
  /// [ProjectRepository.resourcesDir].
  final List<Attachment> resources;

  /// How it's going (shared projects only); null until one is picked.
  final ProjectStatus? status;

  /// What the project is about, in Markdown (the same subset as a task's
  /// description: see [RichTextModel]). Shown and edited on its dashboard.
  final String description;

  /// The color picked for a label when it was created: an index into the
  /// label palette, by label lowercased. Labels without one use a color
  /// worked out from their text.
  final Map<String, int> labelColors;

  /// Labels used on this project's tasks, kept so the task form can
  /// suggest them (see [ProjectRepository.addLabels]).
  final List<String> labels;

  /// A company logo, shown in place of the color dot; null for none.
  final ProjectLogo? logo;

  /// The profile whose personal project this is (see [Profile]), or null
  /// for a shared (company) project. A personal project shows only to its
  /// owner, at the top of the sidebar.
  final String? ownerId;

  bool get isPersonal => ownerId != null;

  final String id;
  final String name;

  /// Index into [projectColors].
  final int colorIndex;

  /// Position in the sidebar (ascending).
  final double order;

  /// The columns of this project's board, left to right. Never empty.
  final List<TaskColumn> columns;

  final DateTime createdAt;

  /// The column a task with [status] shows in: that column, or the first
  /// one if this board doesn't have it (deleted, or never placed here).
  String columnFor(String status) =>
      columns.any((c) => c.id == status) ? status : columns.first.id;

  Color get color => projectColors[colorIndex % projectColors.length];

  Project copyWith({
    String? name,
    int? colorIndex,
    double? order,
    List<TaskColumn>? columns,
    Object? logo = _keep,
    List<String>? labels,
    Map<String, int>? labelColors,
    String? description,
    Object? status = _keep,
    List<Attachment>? resources,
  }) => Project(
    id: id,
    name: name ?? this.name,
    colorIndex: colorIndex ?? this.colorIndex,
    order: order ?? this.order,
    columns: columns ?? this.columns,
    ownerId: ownerId,
    logo: identical(logo, _keep) ? this.logo : logo as ProjectLogo?,
    labels: labels ?? this.labels,
    labelColors: labelColors ?? this.labelColors,
    description: description ?? this.description,
    status: identical(status, _keep) ? this.status : status as ProjectStatus?,
    resources: resources ?? this.resources,
    createdAt: createdAt,
  );

  static const _keep = Object();

  Map<String, Object?> toJson() => {
    'name': name,
    'colorIndex': colorIndex,
    'order': order,
    'columns': [
      for (final c in columns) {'id': c.id, 'name': c.title},
    ],
    'ownerId': ownerId,
    'logo': logo?.toJson(),
    'labels': labels,
    'labelColors': labelColors,
    'description': description,
    'status': status?.name,
    'resources': [for (final r in resources) r.toJson()],
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory Project.fromJson(String id, Map<String, Object?> json) => Project(
    id: id,
    name: json['name'] as String? ?? 'Untitled',
    colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
    order: (json['order'] as num?)?.toDouble() ?? 0,
    columns: _columnsFrom(json),
    ownerId: json['ownerId'] as String?,
    logo: ProjectLogo.fromJson(json['logo']),
    labels: [...?(json['labels'] as List?)?.whereType<String>()],
    labelColors: {
      if (json['labelColors'] case final Map colors)
        for (final MapEntry(:key, :value) in colors.entries)
          if (key is String && value is num) key: value.toInt(),
    },
    description: json['description'] as String? ?? '',
    status: ProjectStatus.from(json['status']),
    resources: [
      for (final r in json['resources'] as List? ?? const [])
        ?Attachment.fromJson(r),
    ],
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );
}

/// Reads a project's columns. Projects saved before columns could be
/// added and removed have the default ones, with any names they gave them
/// (`columnNames`). Malformed entries are skipped; an empty list falls back
/// to the defaults, since a board always has a column.
List<TaskColumn> _columnsFrom(Map<String, Object?> json) {
  if (json['columns'] case final List stored) {
    final seen = <String>{};
    final columns = [
      for (final c in stored)
        if (c case {'id': final String id, 'name': final String name})
          if (id.isNotEmpty && name.trim().isNotEmpty && seen.add(id))
            TaskColumn(id, name),
    ];
    if (columns.isNotEmpty) return columns;
  }
  final names = json['columnNames'];
  return [
    for (final c in defaultColumns)
      if (names is Map &&
          names[c.id] is String &&
          (names[c.id] as String).trim().isNotEmpty)
        TaskColumn(c.id, names[c.id] as String)
      else
        c,
  ];
}

/// The [projects] whose name matches what's typed in an "Add project" box,
/// ignoring case and surrounding spaces: names starting with [query] first,
/// then ones containing it, each group in the given (sidebar) order. An
/// empty query matches every project.
List<Project> projectSuggestions(Iterable<Project> projects, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return [...projects];
  final starts = <Project>[], contains = <Project>[];
  for (final p in projects) {
    final name = p.name.toLowerCase();
    if (name.startsWith(q)) {
      starts.add(p);
    } else if (name.contains(q)) {
      contains.add(p);
    }
  }
  return [...starts, ...contains];
}

/// [favorites] (project ids, in the order starred) as projects, from
/// [projects]: only the shared ones that still exist (a deleted project,
/// or a personal one, is skipped).
List<Project> favoriteProjects(
  Iterable<Project> projects,
  List<String> favorites,
) {
  final byId = {
    for (final p in projects)
      if (!p.isPersonal) p.id: p,
  };
  return [for (final id in favorites.toSet()) ?byId[id]];
}

/// The projects [profileId] sees: every shared project, plus their own
/// personal one (other profiles' personal projects are hidden).
List<Project> visibleProjects(Iterable<Project> projects, String? profileId) =>
    [
      for (final p in projects)
        if (p.ownerId == null || p.ownerId == profileId) p,
    ];
