import '../status/status_dialog.dart';
import '../status/status_update.dart';
import '../status/status_updates_scope.dart';
import '../widgets/watched.dart';

import 'dart:io';
import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../profiles/profile.dart';
import '../profiles/profile_avatar.dart';
import '../comments/comments_scope.dart';
import '../comments/task_comments.dart' show commentTime;
import '../profiles/profiles_scope.dart';
import '../reminders/reminders.dart';
import '../tasks/rich_text/rich_text_editor.dart';
import '../tasks/attachments.dart' show AttachmentGrid;
import '../tasks/task.dart';
import '../tasks/task_board.dart' show headerButtonFill;
import '../widgets/bottom_fade.dart';
import '../widgets/list_heading.dart';
import 'project.dart';
import 'project_logo.dart';
import 'project_stats.dart';
import '../widgets/stable_digits.dart';

/// Space around the dashboard: the list view's side padding.
const _pagePadding = 24.0;

/// Between one section and the next heading. Within a section, tiles
/// touch: they share their borders, like the list view's rows.
const _sectionGap = 16.0;

/// A column tile is never narrower than this; the grid fits as many to a
/// row as it can.
const _minColumnTile = 180.0;

/// An Assigned to you tile is never narrower than this.
const _minAssignedTile = 180.0;

/// The most ring tiles to a row, however wide the pane: three, in the
/// dashboard's half-width column.
const _maxPerRow = 3;

/// The dashboard's width at most, centered in the pane (1250 with the
/// side padding).
const _maxWidth = 1250.0 - _pagePadding * 2;

/// How the big numbers count up (and the total's bar fills): over the
/// first part of the dashboard's opening animation.
const dashboardCountUp = Interval(0, 0.6, curve: Curves.easeOutCubic);

/// From this width, the overview and the circle charts sit side by side
/// (half each); narrower, the charts go under the overview.
const _sideBySideFrom = 760.0;

/// A project's dashboard: what it's about (its description), how many
/// tasks it has, who they're assigned to, and per column, how many are
/// done.
class ProjectDashboard extends StatefulWidget {
  const ProjectDashboard({
    super.key,
    required this.project,
    required this.tasks,
    this.onEdit,
    this.entrance,
    this.projects = const [],
    this.onOpenTask,
    this.onOpenStatus,
    this.onOpenProject,
    this.resourceFile,
    this.onAddResources,
    this.onRemoveResource,
  });

  /// Where one of [Project.resources] is on disk; without it there's no
  /// Resources section.
  final File Function(String name)? resourceFile;

  /// Asks for files to add to the project's resources; null when they
  /// can't be changed.
  final VoidCallback? onAddResources;

  /// Removes one of the project's resources (and its file).
  final ValueChanged<Attachment>? onRemoveResource;

  /// Opens a project (one of Assigned to you's, clicked on a personal
  /// dashboard).
  final ValueChanged<String>? onOpenProject;

  /// Opens the project's status updates, to post a new one.
  final VoidCallback? onOpenStatus;

  /// Opens a task on a board (a reminder's, clicked on a personal
  /// dashboard).
  final void Function(Task task, String projectId)? onOpenTask;

  /// Every project: on a personal dashboard, the shared ones its owner
  /// has tasks in are listed with their numbers there.
  final List<Project> projects;

  /// The page's fade-in: once it has finished, the rings fill in. Without
  /// one, they fill in as soon as the dashboard shows.
  final Animation<double>? entrance;

  final Project project;

  /// Every task (the ones on other boards are skipped).
  final List<Task> tasks;

  /// Opens the project's dialog, where the description is written; null
  /// when the project can't be edited.
  final VoidCallback? onEdit;

  @override
  State<ProjectDashboard> createState() => _ProjectDashboardState();
}

class _ProjectDashboardState extends State<ProjectDashboard>
    with SingleTickerProviderStateMixin {
  /// The opening animation, 0 to 1, after the page has faded in: the
  /// total counts up ([TotalTile]) and the rings fill in ([_ColumnTile]:
  /// each one starts a little after the one before).
  late final _rings = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );

  @override
  void initState() {
    super.initState();
    final entrance = widget.entrance;
    if (entrance == null || entrance.isCompleted) {
      _rings.forward();
    } else {
      entrance.addStatusListener(_onEntrance);
    }
  }

  void _onEntrance(AnimationStatus status) {
    if (!status.isCompleted) return;
    widget.entrance?.removeStatusListener(_onEntrance);
    if (mounted) _rings.forward();
  }

  @override
  void dispose() {
    widget.entrance?.removeStatusListener(_onEntrance);
    _rings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ProjectDashboard(:project, :tasks, :onEdit) = widget;
    final stats = projectStats(project, tasks);
    // A personal project can't be edited, and everything in it is its
    // owner's: no description, no people.
    final personal = project.isPersonal;
    // The bottom fades out, as on every page that scrolls to the
    // window's bottom.
    return BottomFadeScrollView(
      padding: EdgeInsets.fromLTRB(
        _pagePadding,
        // None at the top, like the list view: the first heading sits
        // right under the page header.
        0,
        _pagePadding,
        // Room for the last tiles to scroll clear of the fade.
        bottomFadeHeight,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final overview = [
                ..._overview(personal, stats),
                ..._charts(personal, stats),
              ];
              final charts = _summary(personal, stats);
              if (constraints.maxWidth < _sideBySideFrom) {
                // Narrow: one column, the totals under the rest.
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...overview,
                    const SizedBox(height: _sectionGap),
                    ...charts,
                  ],
                );
              }
              // The overview and the circle charts a little wider (57.75%),
              // then the totals.
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: _sectionGap,
                children: [
                  Expanded(
                    flex: 231,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: overview,
                    ),
                  ),
                  Expanded(
                    flex: 169,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: charts,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The overview, one tile under another: the description (with the
  /// project's mark) and the latest status; on a personal dashboard its
  /// owner's tasks on the shared boards instead.
  List<Widget> _overview(bool personal, ProjectStats stats) {
    final ProjectDashboard(:project, :tasks, :onEdit) = widget;
    return [
      if (!personal) ...[
        _SectionHeader(
          'Overview',
          actions: [
            if (!personal && onEdit != null)
              (
                icon: Symbols.edit,
                tooltip: 'Edit description',
                onPressed: onEdit,
              ),
          ],
        ),
        DashboardCells(
          perRow: 1,
          children: [
            _DescriptionView(
              key: ValueKey(project.description),
              project: project,
              onEdit: onEdit,
            ),
            _LatestStatus(
              key: ValueKey(project.id),
              projectId: project.id,
              onOpen: widget.onOpenStatus,
            ),
          ],
        ),
        // The files attached to the project.
        if (widget.resourceFile case final fileOf?) ...[
          const SizedBox(height: _sectionGap),
          _Resources(
            resources: project.resources,
            fileOf: fileOf,
            onAdd: widget.onAddResources,
            onRemove: widget.onRemoveResource,
          ),
        ],
      ],
      // A personal dashboard: its owner's tasks on the shared boards
      // too.
      if (project.ownerId case final owner?) ...[
        if (!personal) const SizedBox(height: _sectionGap),
        Builder(
          builder: (context) {
            final elsewhere = assignedElsewhere(
              widget.projects,
              tasks,
              owner,
              now: DateTime.now(),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionHeader(
                  'Assigned to you in other projects',
                  count: elsewhere.length,
                ),
                _AssignedGrid(
                  stats: elsewhere,
                  rings: _rings,
                  onOpen: widget.onOpenProject,
                ),
              ],
            );
          },
        ),
      ],
    ];
  }

  /// The circle charts: each column's tasks done.
  List<Widget> _charts(bool personal, ProjectStats stats) {
    return [
      // Under the overview, or a personal dashboard's tasks elsewhere.
      const SizedBox(height: _sectionGap),
      _SectionHeader('Completed by column', count: stats.columns.length),
      _ColumnGrid(stats: stats, rings: _rings),
    ];
  }

  /// The total and who's assigned; on a personal dashboard the total, its
  /// owner and their reminders.
  List<Widget> _summary(bool personal, ProjectStats stats) {
    return [
      const _SectionHeader('Summary'),
      DashboardCells(
        perRow: 1,
        children: [
          // A personal project: its owner first, instead of who's
          // assigned.
          if (personal) _ProfileTile(profileId: widget.project.ownerId),
          TotalTile(total: stats.total, done: stats.done, intro: _rings),
          if (!personal) _PeopleTile(stats: stats, intro: _rings),
        ],
      ),
      // A personal dashboard: its owner's reminders still to go off, on
      // any board.
      if (widget.project.ownerId case final owner?) ...[
        const SizedBox(height: _sectionGap),
        Builder(
          builder: (context) {
            final reminders = activeReminders(
              widget.tasks,
              profileId: owner,
              now: DateTime.now(),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionHeader('Reminders', count: reminders.length),
                DashboardCells(
                  perRow: 1,
                  children: [
                    if (reminders.isEmpty)
                      const _NoReminders()
                    else
                      for (final r in reminders)
                        _ReminderRow(
                          reminder: r,
                          project: widget.projects
                              .where((p) => p.id == r.task.originId)
                              .firstOrNull,
                          onOpen: widget.onOpenTask == null
                              ? null
                              : () =>
                                    widget.onOpenTask!(r.task, r.task.originId),
                        ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
      if (!personal) ...[
        const SizedBox(height: _sectionGap),
        _StatusTimeline(
          key: ValueKey(widget.project.id),
          projectId: widget.project.id,
          onOpen: widget.onOpenStatus,
        ),
      ],
    ];
  }
}

/// A section's heading, styled like a board column's (see
/// [ColumnHeader]): on frosted glass with a line under it, the title, an
/// optional count beside it and an optional button at the right.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.count, this.actions = const []});
  final String title;
  final int? count;
  final List<({IconData icon, String tooltip, VoidCallback onPressed})> actions;

  @override
  Widget build(BuildContext context) => ListHeading(
    // No line: the tiles' top border is right under it.
    title,
    count: count,
    actions: [
      for (final a in actions)
        IconButton(
          tooltip: a.tooltip,
          iconSize: 17,
          padding: EdgeInsets.zero,
          style: headerButtonFill(context).merge(
            IconButton.styleFrom(
              fixedSize: const Size(26, 26),
              minimumSize: const Size(26, 26),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          onPressed: a.onPressed,
          icon: Icon(a.icon),
        ),
    ],
  );
}

/// A box on the card shade, square like the list view's: a cell of a
/// [DashboardCells]. It draws only its right and bottom edges, and the group draws
/// the top and left, so neighbours share one line.
class DashboardTile extends StatelessWidget {
  const DashboardTile({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.fill,
  });
  final Widget child;
  final EdgeInsets padding;

  /// The card shade unless given.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: context.colors.cardBorder);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill ?? context.colors.card,
        border: Border(right: line, bottom: line),
      ),
      child: child,
    );
  }
}

/// Tiles packed edge to edge: rows of [perRow] cells, each as wide as the
/// rest and as tall as the tallest in its row; a short last row leaves the
/// rest of it empty. Draws the left border (and the first row's top
/// border) the cells don't.
class DashboardCells extends StatelessWidget {
  const DashboardCells({
    super.key,
    required this.perRow,
    required this.children,
    this.flex,
    this.topLine = true,
  });
  final int perRow;

  /// The first row draws the top edge; off when the cells carry on right
  /// under another group's (whose bottom edges are the line between).
  final bool topLine;
  final List<Widget> children;

  /// How wide each cell of a row is, relative to the others (by its place
  /// in the row); the same for all when null.
  final List<int>? flex;

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: context.colors.cardBorder);
    // The first row's cells draw the top edge, so it runs only as far as
    // they do.
    Widget cell(int i) => i < perRow && topLine
        ? DecoratedBox(
            // Over the tile's fill, not under it.
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(border: Border(top: line)),
            child: children[i],
          )
        : children[i];
    return Container(
      decoration: BoxDecoration(border: Border(left: line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var start = 0; start < children.length; start += perRow)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = start; i < start + perRow; i++)
                    Expanded(
                      flex: switch (flex) {
                        final f? when i - start < f.length => f[i - start],
                        _ => 1,
                      },
                      child: i >= children.length ? const SizedBox() : cell(i),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A progress bar, as on the dashboard's total: square, as thick as the
/// rings, the divider shade filled from the left in the accent up to
/// [fraction] (0 to 1).
class DashboardBar extends StatelessWidget {
  const DashboardBar({super.key, required this.fraction, this.track});
  final double fraction;

  /// The unfilled part's color: the divider shade unless given.
  final Color? track;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _RingPainter.stroke,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: track ?? context.colors.divider),
        FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: fraction.clamp(0.0, 1.0),
          child: ColoredBox(color: Theme.of(context).colorScheme.primary),
        ),
      ],
    ),
  );
}

/// The big number: every task on the board, with how many are done.
class TotalTile extends StatelessWidget {
  const TotalTile({
    super.key,
    required this.total,
    required this.done,
    required this.intro,
    this.label = 'Total tasks',
  });
  final int total, done;
  final String label;

  /// The dashboard's opening animation (0 to 1): the number counts up
  /// and the bar fills over the first part of it, alongside the first
  /// ring.
  final Animation<double> intro;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fraction = total == 0 ? 0.0 : done / total;
    // A change later on (a task done) slides the bar to its new length.
    return TweenAnimationBuilder<double>(
      tween: Tween(end: fraction),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      builder: (context, shownFraction, _) => AnimatedBuilder(
        animation: intro,
        builder: (context, _) {
          final p = dashboardCountUp.transform(intro.value);
          int counted(int n) => (n * p).round();
          final bar = shownFraction * p;
          return DashboardTile(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              // Beside the people tile (as tall as it), the bar sits at
              // the bottom.
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                BigNumber(label: label, value: counted(total)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    // Done out of all, as a bar as thick as the rings.
                    DashboardBar(fraction: bar),
                    const SizedBox(height: 8),
                    Text(
                      // The final numbers from the start: only the big
                      // number and the bar animate.
                      '$done done · ${total - done} open'
                      '${total == 0 ? '' : ' · ${(fraction * 100).round()}% complete'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.mutedText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A tile's headline: a small label over a big number.
class BigNumber extends StatelessWidget {
  const BigNumber({
    super.key,
    required this.label,
    required this.value,
    this.format,
  });
  final String label;
  final int value;

  /// How [value] is written (a size, say); as a plain number without.
  final String Function(int value)? format;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(fontSize: 12, color: context.colors.mutedText),
      ),
      StableDigits(
        format?.call(value) ?? '$value',
        style: TextStyle(
          fontSize: 64,
          height: 1.15,
          fontWeight: FontWeight.w700,
          // Tighter: at this size the digits sit too far apart.
          letterSpacing: -2.5,
          color: context.colors.text,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

class _PeopleTile extends StatelessWidget {
  const _PeopleTile({required this.stats, required this.intro});
  final ProjectStats stats;

  /// The dashboard's opening animation: the number counts up like the
  /// total's, and the avatars fade in one at a time.
  final Animation<double> intro;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scope = ProfilesScope.maybeOf(context);
    // Ids that match no profile show as unassigned, as on the cards.
    final people = [
      for (final a in stats.assignees)
        if (scope?.find(a.assigneeId) case final profile?) (profile, a),
    ];
    final unassigned =
        stats.unassigned +
        stats.assignees
            .where((a) => scope?.find(a.assigneeId) == null)
            .fold(0, (n, a) => n + a.total);
    final top = topCompleter([for (final (_, a) in people) a]);
    final topProfile = scope?.find(top?.assigneeId);
    final muted = TextStyle(fontSize: 12, color: colors.mutedText);
    return DashboardTile(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        // As on the total beside it: the summary sits at the bottom.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedBuilder(
                animation: intro,
                builder: (context, _) => BigNumber(
                  label: 'People assigned',
                  value:
                      (people.length * dashboardCountUp.transform(intro.value))
                          .round(),
                ),
              ),
              const SizedBox(height: 12),
              if (people.isEmpty)
                Text('No one is assigned to a task here yet.', style: muted)
              else
                AvatarStack(
                  people: [for (final (profile, _) in people) profile],
                  intro: intro,
                ),
            ],
          ),
          if (people.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  if ((top, topProfile) case (final top?, final profile?))
                    Row(
                      spacing: 8,
                      children: [
                        ProfileAvatar(
                          profile: profile,
                          image: scope!.imageOf(profile),
                          size: 20,
                        ),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: profile.displayName,
                                  style: TextStyle(
                                    color: colors.text,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      ' has completed the most: '
                                      '${top.done} task${top.done == 1 ? '' : 's'}',
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                        ),
                      ],
                    )
                  else
                    Text('No one has completed a task here yet.', style: muted),
                  if (unassigned > 0)
                    Text(
                      '$unassigned task${unassigned == 1 ? '' : 's'} unassigned',
                      style: muted,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// On a personal dashboard, beside the total: whose project it is, with
/// their photo, name, job and description.
class _ProfileTile extends StatelessWidget {
  const _ProfileTile({required this.profileId});
  final String? profileId;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scope = ProfilesScope.maybeOf(context);
    final profile = scope?.find(profileId);
    if (profile == null) return const DashboardTile(child: SizedBox.shrink());
    // The description's padding, inside each column.
    const inside = EdgeInsets.all(20);
    return DashboardTile(
      padding: EdgeInsets.zero,
      // Two columns, a line between: the avatar centered in its own, then
      // the name and the rest.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: inside,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: colors.cardBorder)),
            ),
            child: Center(
              child: ProfileAvatar(
                profile: profile,
                image: scope!.imageOf(profile),
                size: 128,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: inside,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    profile.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 22,
                      // Snug when a long name wraps to a second line.
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 28,
                    runSpacing: 8,
                    children: [
                      _ProfileField('Job title', profile.jobTitle),
                      _ProfileField('Department', profile.department),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _ProfileField('About', profile.description, maxLines: 3),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One of a profile's fields: a small label over its value, or "Not set".
class _ProfileField extends StatelessWidget {
  const _ProfileField(this.label, this.value, {this.maxLines = 1});
  final String label;
  final String value;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = value.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: colors.mutedText)),
        Text(
          text.isEmpty ? 'Not set' : text,
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            color: text.isEmpty ? colors.placeholder : colors.text,
          ),
        ),
      ],
    );
  }
}

/// The people's avatars in a row, each overlapping the one before, up to
/// [max]; past that, a "+N" for the rest. Names show on hover.
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.people, required this.intro});
  final List<Profile> people;

  /// The dashboard's opening animation: each avatar (then the "+N")
  /// fades in [_stagger] after the one before, left to right, taking
  /// [_fade] of it.
  final Animation<double> intro;
  static const _stagger = 0.06, _fade = 0.25;

  double _opacity(int slot, double t) => Interval(
    slot * _stagger,
    slot * _stagger + _fade,
    curve: Curves.easeOut,
  ).transform(t);

  static const max = 8;
  static const _size = 34.0;

  /// How much of each avatar the next one covers.
  static const _overlap = 10.0;

  /// The tile-colored ring around each, so overlapping ones stay apart.
  static const _ring = 2.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scope = ProfilesScope.maybeOf(context);
    final shown = people.take(max).toList();
    final more = people.length - shown.length;
    final slots = shown.length + (more > 0 ? 1 : 0);
    const step = _size - _overlap;
    Widget ringed(Widget child) => Container(
      width: _size,
      height: _size,
      padding: const EdgeInsets.all(_ring),
      decoration: BoxDecoration(color: colors.card, shape: BoxShape.circle),
      child: child,
    );
    return AnimatedBuilder(
      animation: intro,
      builder: (context, _) => SizedBox(
        width: _size + step * (slots - 1),
        height: _size,
        child: Stack(
          children: [
            for (final (i, profile) in shown.indexed)
              Positioned(
                left: step * i,
                child: Opacity(
                  opacity: _opacity(i, intro.value),
                  child: Tooltip(
                    message: profile.displayName,
                    child: ringed(
                      ProfileAvatar(
                        profile: profile,
                        image: scope?.imageOf(profile),
                        size: _size - _ring * 2,
                      ),
                    ),
                  ),
                ),
              ),
            if (more > 0)
              Positioned(
                left: step * shown.length,
                child: Opacity(
                  opacity: _opacity(shown.length, intro.value),
                  child: Tooltip(
                    message: [for (final p in people.skip(max)) p.displayName]
                        .join('\n'),
                    child: ringed(
                      Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors.divider,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '+$more',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A tile per column, as many to a row as fit.
class _ColumnGrid extends StatelessWidget {
  const _ColumnGrid({required this.stats, required this.rings});
  final ProjectStats stats;
  final Animation<double> rings;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => DashboardCells(
      perRow: (constraints.maxWidth / _minColumnTile).floor().clamp(
        1,
        _maxPerRow,
      ),
      children: [
        for (final (i, c) in stats.columns.indexed)
          _RingTile(
            title: _TileTitle(c.column.title),
            name: c.column.title,
            total: c.total,
            done: c.done,
            rings: rings,
            index: i,
          ),
      ],
    ),
  );
}

/// One column: its name, a ring of done against not done, and the counts.
/// A ring of done against open, under a title, with the counts below
/// (and an optional [footer]): a column's tasks, or someone's tasks in a
/// project.
class _RingTile extends StatelessWidget {
  const _RingTile({
    required this.title,
    required this.name,
    required this.total,
    required this.done,
    required this.rings,
    required this.index,
    this.footer,
    this.onTap,
  });

  /// Opens what it's about when clicked, with a hover like the reminder
  /// rows'; null for none.
  final VoidCallback? onTap;

  /// Shown at the top; [name] is what it's read out as.
  final Widget title;
  final String name;
  final int total;
  final int done;
  final Widget? footer;

  int get _open => total - done;
  double get _doneFraction => total == 0 ? 0 : done / total;

  /// The dashboard's rings filling in (0 to 1). This one's share starts
  /// [_stagger] after the one before it, left to right.
  final Animation<double> rings;
  final int index;

  /// How far into [rings] each ring starts after the last, and how much of
  /// it one ring takes to fill (later rings start no later than
  /// [_lastStart]).
  static const _stagger = 0.08, _lastStart = 0.4, _fill = 0.6;

  /// How far this ring has filled in, 0 to 1, at [t] of [rings].
  double _progress(double t) {
    final start = math.min(index * _stagger, _lastStart);
    return Interval(
      start,
      start + _fill,
      curve: Curves.easeOutCubic,
    ).transform(t);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = Theme.of(context).colorScheme.primary;
    final empty = total == 0;
    final tile = DashboardTile(
      padding: const EdgeInsets.all(12),
      // Transparent over the ink when clickable, so the hover shows.
      fill: onTap == null ? null : Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          title,
          Center(
            child: Semantics(
              label: '$done of $total done in $name',
              // A change later on (a task done) slides the ring to its
              // new value; on top of that, it fills in on opening.
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _doneFraction),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
                builder: (context, target, _) => AnimatedBuilder(
                  animation: rings,
                  builder: (context, _) {
                    final fraction = target * _progress(rings.value);
                    // Two to a row in the dashboard's right column.
                    return SizedBox.square(
                      dimension: 140,
                      child: CustomPaint(
                        painter: _RingPainter(
                          fraction: fraction,
                          done: accent,
                          open: colors.divider,
                        ),
                        child: Center(
                          child: StableDigits(
                            empty ? '–' : '${(fraction * 100).round()}%',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.6,
                              color: empty ? colors.mutedText : colors.text,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          // The legend and the footer (overdue) close together.
          Column(
            spacing: 2,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 10,
                children: [
                  _Legend(color: accent, label: 'Done', count: done),
                  _Legend(color: colors.divider, label: 'Open', count: _open),
                ],
              ),
              ?footer,
            ],
          ),
        ],
      ),
    );
    if (onTap == null) return tile;
    return Material(
      color: colors.card,
      child: InkWell(
        onTap: onTap,
        hoverColor: colors.rowHover,
        // The pointing hand, as on everything clickable.
        mouseCursor: SystemMouseCursors.click,
        splashFactory: NoSplash.splashFactory,
        child: tile,
      ),
    );
  }
}

/// A ring tile's title: one line, cut short if long.
class _TileTitle extends StatelessWidget {
  const _TileTitle(this.text, {this.leading});
  final String text;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      ?leading,
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.colors.text,
          ),
        ),
      ),
    ],
  );
}

/// On a personal dashboard: per shared project, the owner's tasks there.
class _AssignedGrid extends StatelessWidget {
  const _AssignedGrid({required this.stats, required this.rings, this.onOpen});
  final List<AssignedStats> stats;
  final Animation<double> rings;

  /// Opens a tile's project (by id) when it's clicked.
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 12, color: context.colors.mutedText);
    if (stats.isEmpty) {
      return DashboardCells(
        perRow: 1,
        children: [
          DashboardTile(
            child: Text(
              'You aren\'t assigned to any tasks in other projects.',
              style: muted,
            ),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => DashboardCells(
        // Three to a row in the left column (narrower tiles than the
        // columns' rings beside it).
        perRow: (constraints.maxWidth / _minAssignedTile).floor().clamp(1, 3),
        children: [
          for (final (i, a) in stats.indexed)
            _RingTile(
              onTap: onOpen == null ? null : () => onOpen!(a.project.id),
              title: _TileTitle(
                a.project.name,
                leading: ProjectIcon(project: a.project, size: 16),
              ),
              name: a.project.name,
              total: a.total,
              done: a.done,
              rings: rings,
              index: i,
              // Always a line, so the tiles in a row line up.
              footer: Center(
                child: Text(
                  a.overdue == 0 ? 'Nothing overdue' : '${a.overdue} overdue',
                  style: muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.label,
    required this.count,
  });
  final Color color;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      // A key, not a control: a small square in the ring's color.
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: formRadius),
      ),
      Text(
        '$label $count',
        style: TextStyle(fontSize: 12, color: context.colors.mutedText),
      ),
    ],
  );
}

/// A ring: [open] all the way round, [done] over it from the top,
/// clockwise, for [fraction] of the way.
class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.fraction,
    required this.done,
    required this.open,
  });
  final double fraction;
  final Color done;
  final Color open;

  /// The ring's thickness (and the total's bar's).
  static const stroke = 15.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = open);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * fraction.clamp(0, 1),
        false,
        paint..color = done,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.done != done || old.open != open;
}

/// A shared project's latest status update, in the dashboard's top
/// block beside the description: the update (clicking it opens the
/// updates), or a note and a button when there's none.
class _LatestStatus extends StatelessWidget {
  const _LatestStatus({super.key, required this.projectId, this.onOpen});
  final String projectId;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final scope = StatusUpdatesScope.maybeOf(context);
    if (scope == null) return const DashboardTile(child: SizedBox.shrink());
    return Watched<List<StatusUpdate>>(
      watch: () => scope.repo.watch(projectId),
      current: () => scope.repo.forProject(projectId),
      builder: (context, updates) {
        final latest = updates.firstOrNull;
        if (latest != null) {
          // Highlighted on hover, like the reminder rows; opens the
          // status updates.
          return Material(
            color: context.colors.card,
            child: InkWell(
              onTap: onOpen,
              hoverColor: context.colors.rowHover,
              mouseCursor: onOpen == null
                  ? MouseCursor.defer
                  : SystemMouseCursors.click,
              splashFactory: NoSplash.splashFactory,
              child: DashboardTile(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 20,
                ),
                // Transparent over the ink, so the hover shows.
                fill: Colors.transparent,
                child: Stack(
                  children: [
                    StatusUpdateView(
                      update: latest,
                      selectable: false,
                      // The rest is in the status updates, on click.
                      maxLines: 12,
                    ),
                    // Its comments, in the top-right corner, level with
                    // the status.
                    Positioned(
                      top: 1,
                      right: 0,
                      child: _CommentCount(
                        count: CommentsScope.countOf(context, latest.id),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        // The note and its button on one row, at the top.
        return DashboardTile(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Align(
            alignment: Alignment.topCenter,
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    'No status updates yet.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.colors.mutedText,
                    ),
                  ),
                ),
                if (onOpen case final open?)
                  TextButton(
                    // The same button, with a light border.
                    style: TextButton.styleFrom(
                      side: BorderSide(color: context.colors.formBorder),
                    ),
                    onPressed: open,
                    child: const Text('Post an update'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The project's logo, or without one its color as a square: small, no
/// tile of its own, at the right of the description.
class _Mark extends StatelessWidget {
  const _Mark({required this.project});
  final Project project;

  static const _size = 120.0;

  @override
  Widget build(BuildContext context) => switch (project.logo) {
    final logo? => LogoImage(logo: logo, size: _size),
    null => ProjectIcon.of(color: project.color, size: _size),
  };
}

/// The project's description, as written in the project dialog: drawn
/// with the editor's own formatting (headings, lists, bold…), read only.
/// Selectable, to copy from. Rebuilt (by key) when it changes.
class _DescriptionView extends StatefulWidget {
  const _DescriptionView({super.key, required this.project, this.onEdit});
  final Project project;
  final VoidCallback? onEdit;

  String get markdown => project.description;

  @override
  State<_DescriptionView> createState() => _DescriptionViewState();
}

class _DescriptionViewState extends State<_DescriptionView> {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (widget.markdown.trim().isEmpty) {
      // The note where the text would start (the same padding), and the
      // button under it.
      return DashboardTile(
        // The note where the text starts when there is one (20 down).
        padding: const EdgeInsets.fromLTRB(20, 20, 16, 16),
        // The button under the note, in its column: the tile is no
        // taller than the mark beside it.
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              // As tall as the mark, so the button sits at the bottom,
              // level with the mark's bottom edge.
              child: SizedBox(
                height: _Mark._size,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'No description yet.',
                      style: TextStyle(fontSize: 13, color: colors.mutedText),
                    ),
                    if (widget.onEdit case final onEdit?)
                      TextButton(
                        // The same button, with a light border.
                        style: TextButton.styleFrom(
                          side: BorderSide(color: colors.formBorder),
                        ),
                        onPressed: onEdit,
                        child: const Text('Add description'),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              // Level with the mark beside written text (20 down,
              // 16 in).
              padding: const EdgeInsets.only(right: 4),
              child: _Mark(project: widget.project),
            ),
          ],
        ),
      );
    }
    return DashboardTile(
      // The same all round.
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        // Room between the text and the logo.
        spacing: 40,
        children: [
          // Read only; its links open.
          Expanded(child: RichTextView(markdown: widget.markdown)),
          _Mark(project: widget.project),
        ],
      ),
    );
  }
}

/// One reminder on a personal dashboard: a bell, the task and its
/// project, then when it goes off and how long before it's due. Opens the
/// task when clicked.
class _ReminderRow extends StatelessWidget {
  const _ReminderRow({required this.reminder, this.project, this.onOpen});
  final ActiveReminder reminder;
  final Project? project;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (:task, :at) = reminder;
    final title = task.title.trim();
    final project = this.project;
    return Material(
      color: colors.card,
      child: InkWell(
        onTap: onOpen,
        hoverColor: colors.rowHover,
        // The pointing hand, as on everything clickable.
        mouseCursor: SystemMouseCursors.click,
        splashFactory: NoSplash.splashFactory,
        child: DashboardTile(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          // Transparent over the ink, so the hover shows.
          fill: Colors.transparent,
          child: Row(
            spacing: 12,
            children: [
              Icon(Symbols.notifications, size: 18, color: colors.text),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      title.isEmpty ? 'Untitled task' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, color: colors.text),
                    ),
                    if (project != null)
                      Row(
                        spacing: 6,
                        children: [
                          ProjectIcon.of(
                            color: project.color,
                            logo: project.logo,
                            size: 12,
                          ),
                          Flexible(
                            child: Text(
                              project.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.mutedText,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 2,
                children: [
                  Text(
                    commentTime(at, DateTime.now()),
                    style: TextStyle(fontSize: 13, color: colors.text),
                  ),
                  Text(
                    reminderLabel(task.reminder),
                    style: TextStyle(fontSize: 12, color: colors.mutedText),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Reminders section with none set.
class _NoReminders extends StatelessWidget {
  const _NoReminders();

  @override
  Widget build(BuildContext context) => DashboardTile(
    child: Text(
      'No reminders coming up. Set one on a task assigned to you, in the '
      'task form under Reminder.',
      style: TextStyle(fontSize: 12.5, color: context.colors.mutedText),
    ),
  );
}

/// Every status the project has had, newest first, on a line: a dot in
/// each status's color, the line between two dots shading from one to the
/// other, so the way it went shows at a glance. Clicking one opens the
/// status updates.
class _StatusTimeline extends StatelessWidget {
  const _StatusTimeline({super.key, required this.projectId, this.onOpen});
  final String projectId;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final scope = StatusUpdatesScope.maybeOf(context);
    if (scope == null) return const SizedBox.shrink();
    return Watched<List<StatusUpdate>>(
      watch: () => scope.repo.watch(projectId),
      current: () => scope.repo.forProject(projectId),
      builder: (context, updates) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader('Status history', count: updates.length),
          DashboardCells(
            perRow: 1,
            children: [
              if (updates.isEmpty)
                DashboardTile(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'No status updates yet.',
                    style: TextStyle(
                      fontSize: 13,
                      color: context.colors.mutedText,
                    ),
                  ),
                )
              else
                DashboardTile(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < updates.length; i++)
                        _TimelineEntry(
                          update: updates[i],
                          newer: i == 0 ? null : updates[i - 1].status,
                          older: i == updates.length - 1
                              ? null
                              : updates[i + 1].status,
                          onOpen: onOpen,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One status on the timeline: the rail (its dot, the line to the
/// newer and older ones), then who set it and when.
class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.update,
    this.newer,
    this.older,
    this.onOpen,
  });
  final StatusUpdate update;
  final ProjectStatus? newer, older;
  final VoidCallback? onOpen;

  static const _rail = 20.0;
  static const _vertical = 10.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onOpen,
      hoverColor: colors.rowHover,
      mouseCursor: onOpen == null ? null : SystemMouseCursors.click,
      splashFactory: NoSplash.splashFactory,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: _rail,
                child: CustomPaint(
                  painter: _RailPainter(
                    color: update.status.color,
                    newer: newer?.color,
                    older: older?.color,
                    // Level with the status label's middle.
                    dotY: _vertical + 9,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, _vertical, 16, _vertical),
                child: StatusUpdateView(
                  update: update,
                  showBody: false,
                  dot: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A timeline entry's rail: the line from the newer status down to this
/// one's dot and on to the older one, each half shading toward the
/// neighbour's color (meeting it halfway, at the rows' edge).
class _RailPainter extends CustomPainter {
  _RailPainter({
    required this.color,
    required this.dotY,
    this.newer,
    this.older,
  });
  final Color color;
  final Color? newer, older;
  final double dotY;

  static const _dot = 6.0, _stroke = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    void segment(double from, double to, Color a, Color b) {
      canvas.drawLine(
        Offset(x, from),
        Offset(x, to),
        Paint()
          ..strokeWidth = _stroke
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [a, b],
          ).createShader(Rect.fromLTRB(0, from, size.width, to)),
      );
    }

    if (newer case final n?) {
      segment(0, dotY, Color.lerp(n, color, 0.5)!, color);
    }
    if (older case final o?) {
      segment(dotY, size.height, color, Color.lerp(color, o, 0.5)!);
    }
    canvas.drawCircle(Offset(x, dotY), _dot, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.color != color ||
      old.newer != newer ||
      old.older != older ||
      old.dotY != dotY;
}

/// The project's resources, as a task's attachments are shown in its
/// form ([AttachmentGrid]): square tiles with an upload tile at the end;
/// the ✎ on the heading (✓ while editing) shows a ✕ on each to remove
/// it.
class _Resources extends StatefulWidget {
  const _Resources({
    required this.resources,
    required this.fileOf,
    this.onAdd,
    this.onRemove,
  });
  final List<Attachment> resources;
  final File Function(String name) fileOf;
  final VoidCallback? onAdd;
  final ValueChanged<Attachment>? onRemove;

  @override
  State<_Resources> createState() => _ResourcesState();
}

class _ResourcesState extends State<_Resources> {
  bool _editing = false;

  @override
  void didUpdateWidget(_Resources old) {
    super.didUpdateWidget(old);
    // Nothing left to edit.
    if (widget.resources.isEmpty) _editing = false;
  }

  @override
  Widget build(BuildContext context) {
    final remove = widget.onRemove;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          'Resources',
          count: widget.resources.length,
          actions: [
            if (remove != null && widget.resources.isNotEmpty)
              (
                icon: _editing ? Symbols.check : Symbols.edit,
                tooltip: _editing ? 'Done' : 'Edit resources',
                onPressed: () => setState(() => _editing = !_editing),
              ),
          ],
        ),
        // Boxed like the other tiles, but not in [DashboardCells]: the
        // grid can't be measured for its rows' even heights.
        DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: context.colors.cardBorder),
              top: BorderSide(color: context.colors.cardBorder),
            ),
          ),
          child: DashboardTile(
            child: widget.resources.isEmpty && widget.onAdd == null
                ? Text(
                    'No resources yet.',
                    style: TextStyle(
                      fontSize: 13,
                      color: context.colors.mutedText,
                    ),
                  )
                : AttachmentGrid(
                    attachments: widget.resources,
                    fileOf: (a) => widget.fileOf(a.file),
                    onAdd: widget.onAdd,
                    addTooltip: 'Add files',
                    editing: _editing,
                    onRemove: remove ?? (_) {},
                  ),
          ),
        ),
      ],
    );
  }
}

/// How many comments a status update has: the speech bubble and the
/// number, as on task cards.
class _CommentCount extends StatelessWidget {
  const _CommentCount({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.text;
    return Tooltip(
      message: '$count comment${count == 1 ? '' : 's'}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Icon(Symbols.chat_bubble, size: 14, color: color),
          Text('$count', style: TextStyle(fontSize: 12.5, color: color)),
        ],
      ),
    );
  }
}
