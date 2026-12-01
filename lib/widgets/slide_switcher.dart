import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Swaps [child] when [slideKey] changes: the old one slides out while
/// the new one slides in behind it, both at once, each filling the area
/// (cut off at its edges by a clip around it). No fade unless [fade].
///
/// Vertical ([axis]), the old one goes up and the new one comes up from
/// below; horizontal, the old one goes left and the new one comes in
/// from the right. Going back (a lower [order]) runs in reverse.
///
/// Like `FadeInView`, it starts after the frame that brings the new
/// child and each frame moves it on by at most a 60fps frame's worth, so
/// slow first frames slow it down instead of skipping the old one's way
/// out.
///
/// Used by the Focus timer's task line (vertical) and the attachment
/// viewer's pictures (horizontal).
class SlideSwitcher extends StatefulWidget {
  const SlideSwitcher({
    super.key,
    required this.slideKey,
    required this.order,
    required this.child,
    this.axis = Axis.vertical,
    this.fade = false,
  });

  /// Also fades: the old one out as it leaves, the new one in as it
  /// comes (the attachment viewer; the Focus line doesn't).
  final bool fade;
  final Key slideKey;

  /// Where the child is in its sequence: a new child with a lower one
  /// than the old slides the reverse way.
  final int order;
  final Widget child;
  final Axis axis;

  @override
  State<SlideSwitcher> createState() => _SlideSwitcherState();
}

class _SlideSwitcherState extends State<SlideSwitcher>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 320);
  static const _maxStep = Duration(microseconds: 16667);

  late final Ticker _ticker = createTicker(_tick);
  Widget? _old;
  double _t = 1;

  /// Running in reverse: going back to an earlier one.
  bool _back = false;
  Duration? _last;

  @override
  void didUpdateWidget(SlideSwitcher old) {
    super.didUpdateWidget(old);
    if (old.slideKey == widget.slideKey) return;
    _old = old.child;
    _back = widget.order < old.order;
    _t = 0;
    _last = null;
    _ticker.stop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_ticker.isActive) _ticker.start();
    });
  }

  void _tick(Duration elapsed) {
    final last = _last;
    _last = elapsed;
    if (last == null) return; // The first tick: no time has passed yet.
    final step = elapsed - last;
    final capped = step > _maxStep ? _maxStep : step;
    setState(() {
      _t = (_t + capped.inMicroseconds / _duration.inMicroseconds).clamp(
        0.0,
        1.0,
      );
      if (_t >= 1) {
        _old = null;
        _ticker.stop();
      }
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  /// [child] at [opacity] when fading; always the same widget around it,
  /// so the child isn't rebuilt from scratch when the fade ends.
  Widget _faded(double opacity, Widget child) =>
      Opacity(opacity: widget.fade ? opacity : 1, child: child);

  @override
  Widget build(BuildContext context) {
    final old = _old;
    final p = Curves.easeOutCubic.transform(_t);
    final dir = _back ? -1.0 : 1.0;
    Offset along(double d) =>
        widget.axis == Axis.vertical ? Offset(0, d) : Offset(d, 0);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (old != null)
          FractionalTranslation(
            translation: along(-p * dir),
            child: _faded(
              1 - p,
              KeyedSubtree(key: const ValueKey('old'), child: old),
            ),
          ),
        FractionalTranslation(
          translation: along(old == null ? 0 : (1 - p) * dir),
          child: _faded(
            old == null ? 1 : p,
            KeyedSubtree(key: widget.slideKey, child: widget.child),
          ),
        ),
      ],
    );
  }
}
