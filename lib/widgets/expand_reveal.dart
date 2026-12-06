import 'package:material_ui/material_ui.dart';

/// Shows [child] while [open], opening and closing smoothly: its bottom
/// edge slides, revealing it from the top, as it fades in (and out as it
/// closes). Already open when first
/// built: shown at once. A board card's and a list row's subtasks.
class ExpandReveal extends StatelessWidget {
  const ExpandReveal({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;

  static const duration = Duration(milliseconds: 400);

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: open ? 1 : 0),
    duration: duration,
    curve: Curves.easeOutCubic,
    // Closed: nothing built.
    builder: (context, shown, child) => shown == 0
        ? const SizedBox(width: double.infinity)
        : ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: shown,
              child: Opacity(opacity: shown, child: child),
            ),
          ),
    child: child,
  );
}
