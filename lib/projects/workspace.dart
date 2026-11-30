import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sync_engine/sync_engine.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../activity/activity.dart';
import '../activity/activity_page.dart';
import '../activity/activity_repository.dart';
import '../export/export_section.dart';
import '../mcp/mcp_service.dart';
import '../reminders/reminder_service.dart';
import '../files/file_sync.dart';
import '../account/account_service.dart';
import '../account/company_page.dart';
import '../search/search_dialog.dart';
import '../sync/sync_service.dart';
import '../tasks/task.dart';
import '../tasks/task_repository.dart';
import '../layout.dart';
import '../developer/developer_page.dart';
import '../settings/settings_dialog.dart';
import '../settings/settings_repository.dart';
import '../tasks/form_buttons.dart';
import '../tasks/tasks_page.dart';
import '../widgets/undo_snack_bar.dart';
import '../profiles/profile.dart';
import '../profiles/profile_dialog.dart';
import '../profiles/profile_repository.dart';
import 'project.dart';
import 'project_views.dart';
import 'project_dialog.dart';
import 'project_repository.dart';
import 'project_sidebar.dart';
import '../sync_status_indicator.dart';
import '../app_theme.dart';
import '../widgets/watched.dart';
import '../focus/focus_page.dart';
import '../focus/focus_session.dart';

/// Sidebar of projects next to the selected project's tasks.
class Workspace extends StatefulWidget {
  const Workspace({
    super.key,
    required this.store,
    required this.tasks,
    required this.projects,
    required this.settings,
    required this.profiles,
    required this.activity,
    this.sync,
    this.mcp,
    this.reminders,
    this.files,
    this.accounts,
  });

  /// Who's signed in (shown, and signed out, in the Profile modal).
  final AccountService? accounts;

  /// Files online (Settings › Data).
  final FileSync? files;

  /// Task reminders: clicking one opens its task.
  final ReminderService? reminders;

  /// The MCP server, turned on and off in Settings.
  final McpService? mcp;

  /// The database connection, set up in Settings.
  final SyncService? sync;

  /// What others did to the current profile's tasks: the Activity view.
  final ActivityRepository activity;

  /// Whoever is using the app: their avatar opens the Profile modal; they
  /// see the shared projects plus their own personal one.
  final ProfileRepository profiles;

  /// Also keeps the selected project between launches (not synced).
  final LocalStore store;
  final TaskRepository tasks;
  final ProjectRepository projects;

  /// Opened from the Settings button at the bottom of the sidebar.
  final SettingsRepository settings;

  /// Remembered in place of a project id while the Activity view shows.
  static const activityViewId = ':activity';

  /// Remembered in place of a project id while the Company view shows.
  static const companyViewId = ':company';

  /// Remembered in place of a project id while the Focus view shows.
  static const focusViewId = ':focus';

  /// Remembered in place of a project id while the Developer view shows
  /// (debug builds only).
  static const developerViewId = ':developer';

  /// Project created at startup for tasks that have none.
  static const orphanProjectName = 'General';

  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  static const _uiCollection = 'ui', _uiKey = 'workspace';

  late final Stream<List<Project>> _projects = widget.projects.watch();
  late final Stream<List<Task>> _tasks = widget.tasks.watch();
  late final Stream<Profile?> _profile = widget.profiles.watchCurrent();

  // The streams' first values, read once. Passed straight to
  // StreamBuilder.initialData in build, they were read again (every task
  // decoded) on each rebuild, though only the first build
  // uses them: opening or closing a task form stalled for 100ms+ in a big
  // project.
  late final List<Project> _projectsAtStart = widget.projects.current();
  late final List<Task> _tasksAtStart = widget.tasks.current();
  late final Profile? _profileAtStart = widget.profiles.current;

  /// Each project's view (board, list, dashboard), remembered here.
  late final _views = ProjectViews(widget.store);

  late String? _selectedId =
      widget.store.get(_uiCollection, _uiKey)?['projectId'] as String?;

  /// Each profile's focus timer and tasks, on this Mac.
  late final _focus = FocusRepository(widget.store);

  @override
  void initState() {
    super.initState();
    // A focus timer left running: its "time's up" notification again
    // (starting the reminders clears what's pending).
    if (widget.profiles.current?.id case final id?) {
      // Repeating rounds that went by while it was closed: caught up.
      final s = _focus.update(id, (s) => s.rollOver(DateTime.now()));
      widget.reminders?.setFocusEnd(s.notifyAt);
    }
    HardwareKeyboard.instance.addHandler(_onKey);
    _menu.setMethodCallHandler(_onMenu);
    widget.accounts?.account.addListener(_accountChanged);
    final a = widget.accounts?.account.value;
    _companyShown = (
      manages: a?.managesCompany ?? false,
      org: a?.businessOrgName,
    );
    _adoptOrphans();
    // Image files of tasks deleted just before the app last quit.
    widget.tasks.deleteUnusedImages();
    if (widget.reminders case final reminders?) {
      _reminderClicks = reminders.opened.listen(_openReminder);
      // The app was opened by clicking one.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (reminders.takeLaunchTask() case final id?) _openReminder(id);
      });
    }
  }

  StreamSubscription<String>? _reminderClicks;

  /// A reminder was clicked: its task, opened on its board (where it was
  /// created).
  void _openReminder(String taskId) {
    if (!mounted) return;
    final task = widget.tasks.get(taskId);
    if (task == null) return;
    _openTask(task, task.originId);
  }

  /// Every task has an origin project. Tasks whose origin is gone (saved
  /// before projects existed, or whose origin was deleted on another
  /// device) get "General" as their origin.
  void _adoptOrphans() {
    final projectIds = {for (final p in widget.projects.current()) p.id};
    final orphans = widget.tasks.orphans(projectIds);
    if (orphans.isEmpty) return;
    final home = widget.projects.create(Workspace.orphanProjectName);
    for (final t in orphans) {
      widget.tasks.adopt(t.id, home.id);
    }
  }

  /// Activity or Company, not a project.
  static bool _isView(String? id) => id?.startsWith(':') ?? false;

  /// Whether the Company button shows; rebuilt only when that (or the
  /// company's name) changes, not on every session refresh.
  ({bool manages, String? org})? _companyShown;

  void _accountChanged() {
    final a = widget.accounts?.account.value;
    final now = (manages: a?.managesCompany ?? false, org: a?.businessOrgName);
    if (now != _companyShown) setState(() => _companyShown = now);
  }

  @override
  void dispose() {
    widget.accounts?.account.removeListener(_accountChanged);
    _reminderClicks?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _menu.setMethodCallHandler(null);
    super.dispose();
  }

  /// ⌘K anywhere opens search; not while a dialog or menu is open over the
  /// page (search itself included).
  bool _onKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyK ||
        !keyboard.isMetaPressed ||
        keyboard.isShiftPressed ||
        keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return false;
    }
    _search();
    return true;
  }

  /// The macOS menu bar's choices the app handles: the app menu's
  /// Settings… (⌘,), File › New Task (⌘N), New Personal Task (⌥⌘N) and
  /// New Project (⇧⌘N), wired
  /// up in macos/Runner/AppDelegate.swift.
  static const _menu = MethodChannel('codename/menu');

  Future<void> _onMenu(MethodCall call) async {
    switch (call.method) {
      case 'openSettings':
        _openSettings();
      // New things only with nothing open over the page, like the
      // shortcuts (a task's form, a dialog).
      case 'newTask' when _pageIsFront:
        _newTask();
      case 'newPersonalTask' when _pageIsFront:
        _newPersonalTask();
      case 'newProject' when _pageIsFront:
        _create();
    }
  }

  bool get _pageIsFront => ModalRoute.of(context)?.isCurrent ?? true;

  /// A new task for the project showing ([TasksPage.newTaskRequest]); from
  /// Activity, on the project it falls back to.
  int? _newTaskRequest;
  int _newTaskSerial = 0;

  void _newTask() {
    // No project to put it in.
    final profile = widget.profiles.current?.id;
    if (visibleProjects(widget.projects.current(), profile).isEmpty) return;
    _newTaskRequest = ++_newTaskSerial;
    _select(_isView(_selectedId) ? null : _selectedId);
  }

  /// A new task in this profile's personal project, switching to it.
  void _newPersonalTask() {
    final profile = widget.profiles.current?.id;
    final personal = visibleProjects(
      widget.projects.current(),
      profile,
    ).where((p) => p.isPersonal).firstOrNull;
    if (personal == null) return;
    _newTaskRequest = ++_newTaskSerial;
    _select(personal.id);
  }

  /// Whether Settings is open, so the menu doesn't open a second one.
  bool _settingsOpen = false;

  /// Settings, from the sidebar's button or the app menu.
  Future<void> _openSettings() async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    try {
      await showSettingsDialog(
        context,
        widget.settings,
        sync: widget.sync,
        export: ExportSources(
          projects: widget.projects,
          tasks: widget.tasks,
          profiles: widget.profiles,
        ),
        mcp: widget.mcp,
        files: widget.files,
      );
    } finally {
      _settingsOpen = false;
    }
  }

  /// Search: a found task opens on its board.
  void _search() => showSearchDialog(
    context,
    tasks: widget.tasks,
    projects: visibleProjects(
      widget.projects.current(),
      widget.profiles.current?.id,
    ),
    onOpen: _openTask,
    paneLeft: sidebarWidth,
  );

  /// A task to open once its project's board shows (from Activity or
  /// search); a new serial each time, so asking again reopens it.
  ({String taskId, int serial})? _openRequest;
  var _openSerial = 0;

  /// Goes to [projectId]'s board and opens [task] there.
  /// On the board, whatever view the project was left in: the task is
  /// opened among the others, not over a dashboard or a list.
  void _openTask(Task task, String projectId) {
    _views.set(projectId, TaskView.board);
    _openRequest = (taskId: task.id, serial: ++_openSerial);
    _select(projectId);
  }

  void _select(String? id, {bool fromFavorites = false}) {
    setState(() {
      _selectedId = id;
      _selectedInFavorites = fromFavorites;
    });
    widget.store.put(_uiCollection, _uiKey, {'projectId': id});
  }

  /// The selected project was clicked under Favorites: its row there is
  /// highlighted, not its row under Projects. Any other way of opening it
  /// highlights it under Projects.
  bool _selectedInFavorites = false;

  Future<void> _create() async {
    final result = await showProjectDialog(
      context,
      defaultColorIndex: widget.projects.current().length % projectHueCount,
    );
    if (result == null) return;
    final project = widget.projects.create(
      result.name,
      colorIndex: result.colorIndex,
      logo: result.logo,
      description: result.description,
    );
    _select(project.id);
  }

  /// The project's dialog: saves its name and color, or deletes it. Not
  /// for a personal project, which has nothing to edit.
  Future<void> _edit(Project project, {bool inPane = false}) async {
    if (project.isPersonal) return;
    final result = await showProjectDialog(
      context,
      project: project,
      canDelete: true,
      inPane: inPane,
    );
    if (result == null) return;
    if (result.delete) return _delete(project);
    widget.projects.save(
      project.copyWith(
        name: result.name,
        colorIndex: result.colorIndex,
        logo: result.logo,
        description: result.description,
      ),
    );
  }

  /// Deletes the project. Tasks created in it are deleted too, wherever
  /// they're multi-homed (after confirming); tasks multi-homed to it just
  /// leave it. Undo restores everything; image files are kept until Undo is
  /// gone.
  Future<void> _delete(Project project) async {
    final repo = widget.tasks;
    final inProject = repo.inProject(project.id);
    final count = inProject.where((t) => t.originId == project.id).length;
    final shared = inProject.length - count;
    if (count > 0 && !await _confirmDelete(project, count, shared)) return;
    if (!mounted) return;

    final (:deleted, :detached) = repo.removeProject(project.id);
    widget.projects.delete(project.id);
    if (_selectedId == project.id) _select(null);
    showUndoSnackBar(
      context,
      count == 0
          ? '"${project.name}" deleted'
          : '"${project.name}" and $count task${count == 1 ? '' : 's'} deleted',
      onUndo: () {
        widget.projects.save(project);
        [...deleted, ...detached].forEach(repo.save);
        _select(project.id);
      },
    ).closed.then((reason) {
      if (reason == SnackBarClosedReason.action) return;
      for (final t in deleted.where((t) => repo.get(t.id) == null)) {
        t.images.forEach(repo.deleteImage);
      }
      // Its resources' files, unless it came back.
      if (widget.projects.get(project.id) == null) {
        widget.projects.deleteUnusedResources();
      }
    });
  }

  Future<bool> _confirmDelete(Project project, int count, int shared) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: context.colors.surface,
          title: Text('Delete "${project.name}"?'),
          content: Text(
            [
              '${count == 1 ? 'Its 1 task' : 'Its $count tasks'} will be '
                  'deleted too.',
              if (shared > 0)
                '$shared task${shared == 1 ? '' : 's'} multi-homed here from '
                    'other projects will stay in ${shared == 1 ? 'its' : 'their'} '
                    'own project${shared == 1 ? '' : 's'}.',
            ].join(' '),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: deleteButtonStyle(),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete project'),
            ),
          ],
        ),
      ) ??
      false;

  /// Adds the dropped task to [projectId] as well. No undo offered: it can
  /// be removed from there with the card's menu.
  void _addTask(Task task, String projectId) =>
      widget.tasks.addToProject(task.id, projectId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Profile?>(
      stream: _profile,
      initialData: _profileAtStart,
      builder: (context, profileSnap) => StreamBuilder<List<Project>>(
        stream: _projects,
        initialData: _projectsAtStart,
        builder: (context, projectSnap) =>
            _build(context, profileSnap.data, projectSnap.requireData),
      ),
    );
  }

  Widget _build(BuildContext context, Profile? profile, List<Project> all) {
    // Shared projects plus this profile's personal one (others'
    // personal projects are hidden).
    final projects = visibleProjects(all, profile?.id);
    final personal = projects.where((p) => p.isPersonal).firstOrNull;
    final shared = projects.where((p) => !p.isPersonal).toList();
    // The remembered project, or the first one if it's gone (deleted
    // here or on another device), not visible to this profile, or
    // nothing was selected yet.
    final showActivity =
        _selectedId == Workspace.activityViewId && profile != null;
    final accounts = widget.accounts;
    final managesCompany = _companyShown?.manages ?? false;
    final showCompany =
        _selectedId == Workspace.companyViewId &&
        managesCompany &&
        accounts != null;
    final showDeveloper =
        kDebugMode && _selectedId == Workspace.developerViewId;
    final showFocus = _selectedId == Workspace.focusViewId && profile != null;
    final selected =
        projects.where((p) => p.id == _selectedId).firstOrNull ??
        shared.firstOrNull ??
        personal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: sidebarWidth,
          child: StreamBuilder<List<Task>>(
            stream: _tasks,
            initialData: _tasksAtStart,
            builder: (context, taskSnap) => Watched<List<Activity>>(
              // Keyed by profile: a switch watches the new one's activity.
              key: ValueKey(profile?.id),
              watch: () => profile == null
                  ? const Stream.empty()
                  : widget.activity.watch(profile.id),
              current: () => profile == null
                  ? const []
                  : widget.activity.current(profile.id),
              builder: (context, activity) => ProjectSidebar(
                activitySelected: showActivity,
                unreadActivity: activity.where((a) => a.isUnread).length,
                onOpenActivity: () => _select(Workspace.activityViewId),
                focusSelected: showFocus,
                onOpenFocus: () => _select(Workspace.focusViewId),
                focusTimer: profile == null
                    ? null
                    : (onAccent) => FocusSidebarTimer(
                        focus: _focus,
                        profileId: profile.id,
                        onAccent: onAccent,
                      ),
                companySelected: showCompany,
                onOpenCompany: managesCompany && accounts != null
                    ? () => _select(Workspace.companyViewId)
                    : null,
                developerSelected: showDeveloper,
                onOpenDeveloper: kDebugMode
                    ? () => _select(Workspace.developerViewId)
                    : null,
                projects: shared,
                personal: personal,
                profile:
                    profile ?? Profile(id: '', createdAt: DateTime.utc(2026)),
                profileImage: profile?.imageFile == null
                    ? null
                    : widget.profiles.imageFile(profile!.imageFile!),
                onOpenProfile: () => showProfileDialog(
                  context,
                  widget.profiles,
                  accounts: widget.accounts,
                ),
                tasks: taskSnap.requireData,
                selectedId: selected?.id,
                onSelect: _select,
                onSelectFavorite: (id) => _select(id, fromFavorites: true),
                selectedInFavorites: _selectedInFavorites,
                onCreate: _create,
                onEdit: _edit,
                onDropTask: _addTask,
                syncStatus: switch (widget.sync) {
                  final sync? => SyncStatusIndicator(sync: sync),
                  null => null,
                },
                onOpenSettings: _openSettings,
                favorites: favoriteProjects(
                  shared,
                  profile?.favoriteProjects ?? const [],
                ),
                onToggleFavorite: (p) => widget.profiles.setFavorite(
                  p.id,
                  !(profile?.isFavorite(p.id) ?? false),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          // From the top of the window: each page's header (FrostedBar)
          // clears the title bar strip itself.
          child: showDeveloper
              ? DeveloperPage(sync: widget.sync)
              : showFocus
              ? FocusPage(
                  // A new one per profile: it watches theirs.
                  key: ValueKey(profile.id),
                  focus: _focus,
                  tasks: widget.tasks,
                  profileId: profile.id,
                  projects: projects,
                  projectRepo: widget.projects,
                )
              : showCompany
              ? CompanyPage(
                  accounts: accounts,
                  tasks: widget.tasks,
                  projects: projects,
                  settings: widget.settings,
                  resourceFile: widget.projects.resourceFile,
                )
              : showActivity
              ? ActivityPage(
                  activity: widget.activity,
                  tasks: widget.tasks,
                  profileId: profile.id,
                  projects: projects,
                  projectRepo: widget.projects,
                  onOpenTask: _openTask,
                )
              : selected == null
              ? Padding(
                  padding: const EdgeInsets.only(top: titleBarHeight),
                  child: _NoProjects(onCreate: _create),
                )
              : TasksPage(
                  repo: widget.tasks,
                  title: selected.name,
                  projectId: selected.id,
                  projects: projects,
                  projectRepo: widget.projects,
                  openRequest: _openRequest,
                  onOpenTask: _openTask,
                  // From the personal dashboard's projects: on its board,
                  // whatever view it was last left in.
                  onOpenProject: (id) {
                    _views.set(id, TaskView.board);
                    _select(id);
                  },
                  onTaskOpened: () => _openRequest = null,
                  newTaskRequest: _newTaskRequest,
                  onNewTaskOpened: () => _newTaskRequest = null,
                  onSearch: _search,
                  view: _views.of(selected.id),
                  onViewChanged: (view) => _views.set(selected.id, view),
                  onEditProject: selected.isPersonal
                      ? null
                      // From the dashboard: centered in the pane.
                      : () => _edit(selected, inPane: true),
                  // The star in the header; not on a personal project.
                  favorite: profile?.isFavorite(selected.id) ?? false,
                  onToggleFavorite: selected.isPersonal
                      ? null
                      : () => widget.profiles.setFavorite(
                          selected.id,
                          !(profile?.isFavorite(selected.id) ?? false),
                        ),
                ),
        ),
      ],
    );
  }
}

class _NoProjects extends StatelessWidget {
  const _NoProjects({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          Icon(Symbols.folder, size: 40),
          const Text(
            'Tasks live in projects',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w400),
          ),
          Text(
            'Create a project to start adding tasks.',
            style: TextStyle(color: context.colors.mutedText),
          ),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Symbols.add, size: 18),
            label: const Text('Create your first project'),
          ),
        ],
      ),
    );
  }
}
