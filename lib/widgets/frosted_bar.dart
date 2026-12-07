import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../layout.dart';
import '../settings/background.dart';
import 'blur.dart';
import 'sidebar_drawer.dart';

/// Height of a page header's row (title, view toggle, buttons), so every
/// page's [FrostedBar] is the same height.
const pageHeaderHeight = 40.0;

/// A page header's title size: half in a narrow window (under 700px),
/// and 2 bigger whenever the sidebar is hidden.
double pageTitleSize(BuildContext context) =>
    (MediaQuery.sizeOf(context).width < 700 ? 13 : 26) +
    (sidebarCollapsed(context) ? 2 : 0);

/// Space above and below a page header's row, inside its glass: 20 less
/// than the title bar strip plus 2, so the header sits snug.
const _headerInset = titleBarHeight - 18;

/// Space above a page header's row: 20 more while the sidebar is hidden
/// (under [sidebarCollapseWidth]), so the row clears the traffic lights,
/// which then sit over the header.
double _topInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < sidebarCollapseWidth
    ? _headerInset + 20
    : _headerInset;

/// Space below a page header's row, down to its bottom edge: half as
/// much in a narrow window (under 700px, where the title is half size).
double _bottomInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 700 ? _headerInset / 2 : _headerInset;

/// How far down from the top of the window a page header's bottom edge
/// (its line) is.
double pageHeaderBottom(BuildContext context) =>
    _topInset(context) + pageHeaderHeight + _bottomInset(context);

/// A page's header bar: frosted glass (the background blurred under a
/// wash of the background color) across the pane's full width, from the
/// top of the window, so the title reads over any background image.
/// [child] sits below the title bar strip (which drags the window),
/// centered in the rest. No hard edge: the glass fades out below it, over
/// the gap above the page. With no background image there's nothing to
/// frost: it's the header on the background color, with a line along its
/// bottom.
class FrostedBar extends StatelessWidget {
  const FrostedBar({super.key, required this.child, this.gap});
  final Widget child;

  /// The gap below the header's row, above the page (halved in a narrow
  /// window, and over a background image). A project's board, list and
  /// dashboard sit closer; the other views leave it null for [_gap].
  final double? gap;

  static const _gap = 32.0;

  @override
  Widget build(BuildContext context) {
    final bottomInset = _bottomInset(context);
    // How far up the glass fades out: all of it, from the top of the
    // window down through the gap, so it's soft.
    // Half the gap in a narrow window (under 700px).
    // Halved over a background image.
    final full =
        (this.gap ?? _gap) / (BackgroundImageScope.of(context) == null ? 1 : 2);
    final gap = MediaQuery.sizeOf(context).width < 700 ? full / 2 : full;
    final fade = pageHeaderBottom(context) + gap;
    final row = SizedBox(
      height: pageHeaderHeight,
      child: Align(alignment: Alignment.centerLeft, child: child),
    );
    // As much space below the row as above, so it sits centered (just
    // below the title bar strip, which drags the window).
    if (BackgroundImageScope.of(context) == null) {
      // Nothing to frost: the line along the bottom, then the gap.
      return Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: _Glass(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              _topInset(context),
              24,
              bottomInset,
            ),
            child: row,
          ),
        ),
      );
    }
    // Frosted: the glass runs through the gap, fading out.
    return _Glass(
      fade: fade,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          _topInset(context),
          24,
          bottomInset + gap,
        ),
        child: row,
      ),
    );
  }
}

/// A board column's or list section's heading on the same glass as
/// [FrostedBar] (frosted only over a background image, a line along its
/// bottom either way), square-cornered.
class FrostedHeader extends StatelessWidget {
  const FrostedHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.line = true,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// The line along the bottom; off where a border is right below anyway
  /// (a list section's box).
  final bool line;

  @override
  Widget build(BuildContext context) => _Glass(
    line: line,
    child: Padding(padding: padding, child: child),
  );
}

/// Frosted glass over a background image: the background blurred under a
/// wash of the background color. Either way, a line along the bottom in
/// a tint of the background color (the usual border line), or with
/// [fade], no line: the glass fades out at the bottom instead.
///
/// The blur is the background image itself, blurred once (see
/// [blurredImage]) and drawn lined up with the window's. Not a
/// BackdropFilter: it doesn't blur on this renderer (Impeller, MetalSDF),
/// nor inside a list's fade (a ShaderMask).
class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.line = true, this.fade});
  final Widget child;
  final bool line;

  /// Instead of the line: the glass fades out over this much at the
  /// bottom.
  final double? fade;

  @override
  Widget build(BuildContext context) {
    final image = BackgroundImageScope.of(context);
    final frosted = image != null;
    final fade = this.fade;
    if (fade != null) {
      if (!frosted) return child;
      // The blur and tint behind [child], fading to nothing at the bottom.
      return ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  // Even all the way down (linear): an eased curve
                  // bunches the change into the middle, so the fade
                  // looks shorter than it is.
                  colors: const [
                    Colors.black,
                    Colors.black,
                    Colors.transparent,
                  ],
                  stops: [0, (1 - fade / bounds.height).clamp(0.0, 1.0), 1],
                ).createShader(bounds),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _BlurredBackground(image),
                    ColoredBox(
                      color: context.colors.surface.withValues(alpha: 0.5),
                    ),
                  ],
                ),
              ),
            ),
            child,
          ],
        ),
      );
    }
    final box = DecoratedBox(
      decoration: BoxDecoration(
        // Tinted with the background color picked in Settings.
        color: frosted ? context.colors.surface.withValues(alpha: 0.5) : null,
        border: line
            ? Border(
                // A tint of the background color, frosted or not.
                bottom: BorderSide(color: context.colors.cardBorder),
              )
            : null,
      ),
      child: child,
    );
    if (!frosted) return box;
    final glass = Stack(
      children: [
        Positioned.fill(child: _BlurredBackground(image)),
        box,
      ],
    );
    return ClipRect(child: glass);
  }
}

/// [image] blurred, covering the window exactly as the background does,
/// shown through this box. Repaints as anything scrolls it.
class _BlurredBackground extends StatefulWidget {
  const _BlurredBackground(this.image);
  final ImageProvider image;

  @override
  State<_BlurredBackground> createState() => _BlurredBackgroundState();
}

class _BlurredBackgroundState extends State<_BlurredBackground> {
  final _positions = <ScrollPosition>[];
  late Future<ui.Image?> _blurred = blurredImage(widget.image);

  void _repaint() => context.findRenderObject()?.markNeedsPaint();

  @override
  void didUpdateWidget(_BlurredBackground old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _blurred = blurredImage(widget.image);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Every scrollable it's in: scrolling moves it over the window
    // without repainting it, so it repaints itself.
    for (final p in _positions) {
      p.removeListener(_repaint);
    }
    _positions.clear();
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null) {
      _positions.add(scrollable.position..addListener(_repaint));
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
  }

  @override
  void dispose() {
    for (final p in _positions) {
      p.removeListener(_repaint);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _WindowAligned(
    window: MediaQuery.sizeOf(context),
    child: FutureBuilder<ui.Image?>(
      future: _blurred,
      // Until it's blurred (a moment, once per image): just the tint.
      builder: (context, snap) => RawImage(
        image: snap.data,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
      ),
    ),
  );
}

/// Lays [child] out at the [window]'s size and paints it where the window's
/// top-left is, so it lines up with what's behind.
class _WindowAligned extends SingleChildRenderObjectWidget {
  const _WindowAligned({required this.window, super.child});
  final Size window;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWindowAligned(window);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderWindowAligned renderObject,
  ) => renderObject.window = window;
}

class _RenderWindowAligned extends RenderProxyBox {
  _RenderWindowAligned(this._window);

  Size _window;
  set window(Size value) {
    if (value == _window) return;
    _window = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child?.layout(BoxConstraints.tight(_window));
    size = constraints.biggest;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    context.paintChild(child, offset - localToGlobal(Offset.zero));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      false;
}
