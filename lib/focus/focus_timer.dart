import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../projects/project.dart';
import '../reminders/reminder_service.dart';
import '../tasks/task.dart';
import '../tasks/task_repository.dart';
import '../projects/project_dashboard.dart' show DashboardBar;
import 'focus_session.dart';

/// The focus timer, on the Focus page in place of its form (sliding up
/// over it when started): the time left in big digits over the
/// dashboard's bar ([DashboardBar]), filling left to right as the time
/// goes, the task being worked on (Done
/// moves to the next), and Pause / Resume and Edit (back to the form) at
/// the top right, shown while the pointer is over it. A faint accent fills the
/// card from the left as the time goes. Exactly the form's height (the page sizes
/// it), so the tasks below don't move. Space pauses and resumes while it
/// has focus.
class FocusTimerPanel extends StatefulWidget {
  const FocusTimerPanel({
    super.key,
    required this.focus,
    required this.tasks,
    required this.profileId,
    this.projects = const [],
  });

  final FocusRepository focus;
  final TaskRepository tasks;
  final String profileId;
  final List<Project> projects;

  @override
  State<FocusTimerPanel> createState() => _FocusTimerPanelState();
}

class _FocusTimerPanelState extends State<FocusTimerPanel>
    with SingleTickerProviderStateMixin {
  late FocusSession _session = widget.focus.of(widget.profileId);
  late List<Task> _tasks = widget.tasks.current();
  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _tick;

  /// The pointer is over the timer: its buttons show.
  bool _hover = false;

  /// Around the timer's content (the form's); the bar runs edge to edge.
  static const _padding = 20.0;

  /// The glow's slow breath while it runs (one in and out every 4s).
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(
        widget.focus.watch(widget.profileId).listen((s) {
          if (!mounted) return;
          setState(() => _session = s);
          _sync();
        }),
      )
      ..add(
        widget.tasks.watch().listen((t) {
          if (mounted) setState(() => _tasks = t);
        }),
      );
    _sync();
  }

  /// Ticking and breathing only while it runs.
  void _sync() {
    final running = _session.running && !_session.finished(DateTime.now());
    if (running) {
      _tick ??= Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (!mounted) return;
        final now = DateTime.now();
        // Repeating: the next round, straight away.
        if (_session.repeat && _session.finished(now)) {
          _session = _update((s) => s.rollOver(now));
        }
        setState(() {});
        if (_session.finished(now)) _sync();
      });
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
    } else {
      _tick?.cancel();
      _tick = null;
      _breath.stop();
    }
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    _tick?.cancel();
    _breath.dispose();
    super.dispose();
  }

  FocusSession _update(FocusSession Function(FocusSession) change) {
    final s = widget.focus.update(widget.profileId, change);
    // macOS's "time's up" notification, in step.
    RemindersScope.maybeOf(context)?.setFocusEnd(s.notifyAt);
    return s;
  }

  void _toggle() {
    final now = DateTime.now();
    if (_session.running && !_session.finished(now)) {
      _update((s) => s.pause(now));
    } else {
      _update((s) => s.start(now));
    }
  }

  /// Pauses it, keeping the time, and brings the form back to change the
  /// session; Start there begins it afresh.
  void _edit() => _update((s) => s.edit(DateTime.now()));

  /// The picked tasks (deleted ones left out), and the first not done.
  ({List<Task> picked, Task? current, Task? next}) get _work {
    final byId = {for (final t in _tasks) t.id: t};
    final picked = [for (final id in _session.taskIds) ?byId[id]];
    final open = [
      for (final t in picked)
        if (!t.isCompletedIn(t.originId)) t,
    ];
    return (
      picked: picked,
      current: open.firstOrNull,
      next: open.length > 1 ? open[1] : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = Theme.of(context).colorScheme.primary;
    final now = DateTime.now();
    final s = _session;
    final finished = s.finished(now);
    final running = s.running && !finished;
    final work = _work;
    final done = work.picked.where((t) => t.isCompletedIn(t.originId)).length;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.space): _toggle},
      child: Focus(
        autofocus: true,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.card,
              border: Border.all(color: colors.cardBorder),
            ),
            child: Stack(
              children: [
                // A faint accent fill across the whole card, from the
                // left, its edge always where the bar's fill ends (both
                // span the card); the whole card once it's done.
                Positioned.fill(
                  child: CustomPaint(
                    painter: _FillPainter(
                      progress: s.progress(now),
                      inset: 0,
                      color: accent.withValues(alpha: finished ? 0.12 : 0.07),
                    ),
                  ),
                ),
                Padding(
                  // The form's padding: the timer is the form's height.
                  // Top and bottom only: the bar runs edge to edge, like
                  // the fill; the rest is inset at the sides.
                  padding: const EdgeInsets.symmetric(vertical: _padding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _inset(_time(context, s, now, finished)),
                      // The dashboard's bar (its total's), across the card.
                      DashboardBar(
                        fraction: s.progress(now),
                        // A little lighter than the background (darker on
                        // a light one), not the dashboard's dark track.
                        track: colors.hover,
                      ),
                      _inset(_task(context, work, done)),
                    ],
                  ),
                ),
                // Top right, shown while the pointer is over the timer.
                Positioned(
                  top: 12,
                  right: 12,
                  child: IgnorePointer(
                    ignoring: !_hover,
                    child: AnimatedOpacity(
                      opacity: _hover ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: _controls(context, finished, running),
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

  Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: _padding),
    child: child,
  );

  /// What it's doing (a live dot while it runs), then the time left in
  /// big digits.
  Widget _time(
    BuildContext context,
    FocusSession s,
    DateTime now,
    bool finished,
  ) {
    final colors = context.colors;
    final accent = Theme.of(context).colorScheme.primary;
    final running = s.running && !finished;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          spacing: 8,
          children: [
            AnimatedBuilder(
              animation: _breath,
              builder: (context, _) => Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: running
                      ? accent.withValues(alpha: 0.5 + 0.5 * _breath.value)
                      : finished
                      ? accent
                      : colors.mutedText,
                ),
              ),
            ),
            Text(
              finished
                  ? "TIME'S UP"
                  : running
                  ? 'FOCUSING'
                  : 'PAUSED',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.2,
                color: finished ? accent : colors.mutedText,
              ),
            ),
          ],
        ),
        Text(
          formatCountdown(s.remaining(now)),
          style: TextStyle(
            fontSize: 68,
            height: 1.1,
            fontWeight: FontWeight.w700,
            letterSpacing: -3,
            color: colors.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  /// What's being worked on, on one line: the first picked task not done,
  /// its project and how many are done, and Done (the next one comes up).
  Widget _task(
    BuildContext context,
    ({List<Task> picked, Task? current, Task? next}) work,
    int done,
  ) {
    final colors = context.colors;
    final current = work.current;
    final total = work.picked.length;
    final muted = TextStyle(fontSize: 12, color: colors.mutedText);
    return SizedBox(
      height: 36,
      child: Row(
        spacing: 10,
        children: [
          Text(
            current == null ? '' : 'NOW',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.8,
              color: colors.mutedText,
            ),
          ),
          Expanded(
            child: current == null
                ? Text(
                    total == 0
                        ? 'No tasks picked: just focus.'
                        : 'All $total done. Nice work.',
                    style: TextStyle(fontSize: 14, color: colors.text),
                  )
                // A long title (then project) is cut short with "…";
                // how many are done always shows.
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        flex: 3,
                        child: Text(
                          current.title.trim().isEmpty
                              ? 'Untitled task'
                              : current.title.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                      ),
                      if (widget.projects
                              .where((p) => p.id == current.originId)
                              .firstOrNull
                          case final p?)
                        Flexible(
                          child: Text(
                            '   ${p.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                        ),
                      Text('  ·  $done of $total done', style: muted),
                    ],
                  ),
          ),
          if (current != null)
            OutlinedButton.icon(
              onPressed: () => widget.tasks.toggleCompleted(
                current.id,
                projectId: current.originId,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.text,
                side: BorderSide(color: colors.cardBorder),
              ),
              icon: const Icon(Symbols.check, size: 16),
              label: const Text('Done'),
            ),
        ],
      ),
    );
  }

  /// Pause / Resume (play again once it's run out), and Edit, which
  /// pauses it and brings the form back to change the session. Icons
  /// only.
  Widget _controls(BuildContext context, bool finished, bool running) {
    final colors = context.colors;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        IconButton.filled(
          tooltip: running
              ? 'Pause'
              : finished
              ? 'Start again'
              : 'Resume',
          onPressed: _toggle,
          style: IconButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
          ),
          icon: Icon(running ? Symbols.pause : Symbols.play_arrow, size: 20),
        ),
        IconButton.outlined(
          tooltip: 'Edit session',
          onPressed: _edit,
          style: IconButton.styleFrom(
            foregroundColor: colors.text,
            side: BorderSide(color: colors.cardBorder),
          ),
          icon: const Icon(Symbols.edit, size: 18),
        ),
      ],
    );
  }
}

/// The card's faint fill: from the left edge to where the bar's fill ends
/// ([inset] in, plus [progress] of the width between the insets), so the
/// two edges move as one; the whole card at the end.
class _FillPainter extends CustomPainter {
  _FillPainter({
    required this.progress,
    required this.inset,
    required this.color,
  });
  final double progress, inset;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final edge = progress >= 1
        ? size.width
        : inset + (size.width - 2 * inset) * progress;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, edge, size.height),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_FillPainter old) =>
      old.progress != progress || old.inset != inset || old.color != color;
}
