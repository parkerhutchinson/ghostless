import 'dart:async';

import '../widgets/slide_switcher.dart';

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
import '../widgets/sidebar_drawer.dart';
import '../widgets/stable_digits.dart';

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

  /// Around the timer's content (the form's); the bar runs edge to edge.
  static const _padding = 20.0;

  /// How far the buttons at the top right (and Done) sit from the edge.
  static const _controlsInset = 12.0;

  /// Between the time and the bar (about where spacing them out put it).
  static const _barGap = 8.0;

  /// The task line's height (Done's).
  static const _taskHeight = 36.0;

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
                // The form's padding at the top: the timer is the form's
                // height. The bar runs edge to edge, like the fill; the
                // rest is inset at the sides.
                padding: const EdgeInsets.only(top: _padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _inset(_time(context, s, now, finished)),
                    const SizedBox(height: _barGap),
                    // The dashboard's bar (its total's), across the card.
                    DashboardBar(
                      fraction: s.progress(now),
                      // A little lighter than the background (darker on
                      // a light one), not the dashboard's dark track.
                      track: colors.hover,
                    ),
                    // The task line, centred between the bar and the
                    // bottom; Done as far from the right edge as the
                    // buttons at the top right.
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: _padding,
                          right: _controlsInset,
                        ),
                        child: _task(context, work, done),
                      ),
                    ),
                  ],
                ),
              ),
              // Top right, always shown.
              Positioned(
                top: _controlsInset,
                right: _controlsInset,
                child: _controls(context, finished, running),
              ),
            ],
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
            // What's switched on in the form: shown, not buttons.
            if (s.notify)
              Icon(
                Symbols.notifications,
                size: 13,
                color: colors.mutedText,
                semanticLabel: 'Notify me is on',
              ),
            if (s.repeat)
              Icon(
                Symbols.repeat,
                size: 13,
                color: colors.mutedText,
                semanticLabel: 'Repeat is on',
              ),
          ],
        ),
        StableDigits(
          formatCountdown(s.remaining(now)),
          style: TextStyle(
            // Smaller while the sidebar is hidden (a narrow window).
            fontSize: sidebarCollapsed(context) ? 56 : 68,
            height: 1.1,
            fontWeight: FontWeight.w700,
            letterSpacing: -1,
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
    final key = ValueKey(current?.id);
    // Done brings up the next one: the old line slides up and out while
    // the new one slides up from below, both at once (no fade).
    // Done itself stays put.
    final line = ClipRect(
      child: SlideSwitcher(
        slideKey: key,
        // Where it is in the list (all done: after the last), so
        // unchecking one (an earlier one comes back) runs it in reverse.
        order: current == null
            ? work.picked.length
            : work.picked.indexWhere((t) => t.id == current.id),
        child: _taskLine(context, work, key),
      ),
    );
    return Row(
      spacing: 10,
      children: [
        Expanded(child: line),
        // How many are done, beside the button: it stays put (only the
        // number changes) while the line slides. Both stay once all are
        // done, the button switched off; with no tasks, neither shows.
        // Not in a narrow window (under 700px): room for the title.
        if (work.picked.isNotEmpty && !_narrow(context))
          Text(
            '$done of ${work.picked.length} done',
            style: TextStyle(fontSize: 12, color: colors.mutedText),
          ),
        // While the sidebar is hidden (a narrow window), just the check,
        // 32 square like the page's corner buttons.
        if (work.picked.isNotEmpty && sidebarCollapsed(context))
          OutlinedButton(
            onPressed: current == null
                ? null
                : () => widget.tasks.toggleCompleted(
                    current.id,
                    projectId: current.originId,
                  ),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.text,
              side: BorderSide(color: colors.cardBorder),
              fixedSize: const Size.square(32),
              minimumSize: const Size.square(32),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Icon(Symbols.check, size: 16),
          )
        else if (work.picked.isNotEmpty)
          OutlinedButton.icon(
            onPressed: current == null
                ? null
                : () => widget.tasks.toggleCompleted(
                    current.id,
                    projectId: current.originId,
                  ),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.text,
              side: BorderSide(color: colors.cardBorder),
            ),
            icon: const Icon(Symbols.check, size: 16),
            label: const Text('Complete'),
          ),
      ],
    );
  }

  /// A narrow window (under 700px): the task line drops its project and
  /// the done count.
  static bool _narrow(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 700;

  /// One task's line under the bar (see [_task]).
  Widget _taskLine(
    BuildContext context,
    ({List<Task> picked, Task? current, Task? next}) work,
    Key key,
  ) {
    final colors = context.colors;
    final current = work.current;
    final total = work.picked.length;
    final muted = TextStyle(fontSize: 12, color: colors.mutedText);
    return SizedBox(
      key: key,
      height: _taskHeight,
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            child: current == null
                ? Text(
                    total == 0
                        ? 'No tasks picked: just focus.'
                        : 'All $total done. Nice work.',
                    style: TextStyle(fontSize: 14, color: colors.text),
                  )
                // A long title (then project) is cut short with "…".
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
                      // Not in a narrow window: room for the title.
                      if (!_narrow(context))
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
                    ],
                  ),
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
    // 32 square while the sidebar is hidden (a narrow window), like the
    // Complete check.
    final square = sidebarCollapsed(context)
        ? IconButton.styleFrom(
            fixedSize: const Size.square(32),
            minimumSize: const Size.square(32),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          )
        : null;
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
          // Play on the accent; Pause a plain button, like Edit beside it.
          style: running
              ? IconButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: colors.text,
                  side: BorderSide(color: colors.cardBorder),
                ).merge(square)
              : IconButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                ).merge(square),
          icon: Icon(running ? Symbols.pause : Symbols.play_arrow, size: 20),
        ),
        IconButton.outlined(
          tooltip: 'Edit session',
          onPressed: _edit,
          style: IconButton.styleFrom(
            foregroundColor: colors.text,
            side: BorderSide(color: colors.cardBorder),
          ).merge(square),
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
