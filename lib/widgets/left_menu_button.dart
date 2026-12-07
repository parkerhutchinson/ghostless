import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// A ⋯ button whose menu always opens to the left: the menu's right edge
/// lines up with the button's, and it grows out from that corner.
///
/// [PopupMenuButton] instead picks a side from where the button is in the
/// window (left half: opens right; right half: opens left), so menus on
/// the board opened in different directions.
/// Opens the app's own menu (fading in, outlined, no shadow, as every
/// ⋯ menu) for the widget at [context]: its right edge and top at that
/// widget's. Returns the picked value, or null when it's dismissed.
Future<T?> showFadeMenu<T>(
  BuildContext context, {
  required List<PopupMenuEntry<T>> items,
  BoxConstraints? constraints,
  Duration? closeAfterLeaving,
}) {
  final box = context.findRenderObject()! as RenderBox;
  final navigator = Navigator.of(context);
  final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
  final rect = Rect.fromPoints(
    box.localToGlobal(Offset.zero, ancestor: overlay),
    box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
  );
  return navigator.push(
    _FadeMenuRoute<T>(
      anchor: rect,
      constraints: constraints,
      closeAfterLeaving: closeAfterLeaving,
      items: items,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
    ),
  );
}

class LeftMenuButton<T> extends StatelessWidget {
  const LeftMenuButton({
    super.key,
    required this.icon,
    required this.itemBuilder,
    required this.onSelected,
    this.style,
    this.iconSize,
    this.padding,
    this.tooltip,
    this.constraints,
    this.onOpened,
    this.onCanceled,
    this.buttonSize,
    this.fade = true,
    this.closeAfterLeaving,
  });

  /// With [fade]: the menu closes once the pointer has been off it this
  /// long (back on it in time, it stays open).
  final Duration? closeAfterLeaving;

  /// The menu only fades in and out, at its full size, outlined with no
  /// shadow (every ⋯ menu, like the sort menu), instead of Material's
  /// menu growing open.
  final bool fade;

  /// Makes the button a square this size (the icon centered); otherwise
  /// the theme's size.
  final double? buttonSize;

  final Widget icon;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;
  final ButtonStyle? style;
  final double? iconSize;
  final EdgeInsetsGeometry? padding;
  final String? tooltip;
  final BoxConstraints? constraints;
  final VoidCallback? onOpened;
  final VoidCallback? onCanceled;

  Future<void> _open(BuildContext context) async {
    final button = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final rect = Rect.fromPoints(
      button.localToGlobal(Offset.zero, ancestor: overlay),
      button.localToGlobal(
        button.size.bottomRight(Offset.zero),
        ancestor: overlay,
      ),
    );
    final size = overlay.size;
    onOpened?.call();
    final navigator = Navigator.of(context);
    final value = fade
        ? await navigator.push(
            _FadeMenuRoute<T>(
              anchor: rect,
              constraints: constraints,
              closeAfterLeaving: closeAfterLeaving,
              items: itemBuilder(context),
              // The button's themes, as showMenu passes them on.
              themes: InheritedTheme.capture(
                from: context,
                to: navigator.context,
              ),
            ),
          )
        : await showMenu<T>(
            context: context,
            constraints: constraints,
            // The menu layout right-aligns to `right` whenever `left` is the
            // bigger of the two, so `left` is set to the full width.
            position: RelativeRect.fromLTRB(
              size.width,
              rect.top,
              size.width - rect.right,
              size.height - rect.bottom,
            ),
            items: itemBuilder(context),
          );
    if (!context.mounted) return;
    if (value == null) {
      onCanceled?.call();
    } else {
      onSelected(value);
    }
  }

  @override
  Widget build(BuildContext context) => Builder(
    // Its own context, so the menu is placed against this button's box.
    builder: (context) => IconButton(
      tooltip: tooltip,
      iconSize: iconSize,
      padding: buttonSize == null ? padding : EdgeInsets.zero,
      constraints: buttonSize == null
          ? null
          : BoxConstraints.tightFor(width: buttonSize, height: buttonSize),
      style: buttonSize == null
          ? style
          : (style ?? const ButtonStyle()).copyWith(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
      icon: icon,
      onPressed: () => _open(context),
    ),
  );
}

/// A menu that fades in and out at its full size, outlined (no shadow), its right edge and top
/// at the button's (like [showMenu] from a [LeftMenuButton]), kept inside
/// the window.
class _FadeMenuRoute<T> extends PopupRoute<T> {
  _FadeMenuRoute({
    required this.anchor,
    required this.items,
    required this.themes,
    this.constraints,
    this.closeAfterLeaving,
  });

  final Duration? closeAfterLeaving;
  final Rect anchor;
  final List<PopupMenuEntry<T>> items;
  final CapturedThemes themes;
  final BoxConstraints? constraints;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Dismiss menu';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final menuTheme = PopupMenuTheme.of(context);
    // Drawn like Material's menu: its card, width steps and padding.
    // No shadow: outlined with the light form border instead.
    final menu = Material(
      type: MaterialType.card,
      shape: RoundedRectangleBorder(
        borderRadius: formRadius,
        side: BorderSide(color: context.colors.formBorder),
      ),
      color: menuTheme.color,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      // The first and last items' hover shades follow the rounded corners.
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints:
            constraints ?? const BoxConstraints(minWidth: 112, maxWidth: 280),
        child: IntrinsicWidth(
          stepWidth: 56,
          child: SingleChildScrollView(
            // None: a hovered item's shade meets the card's edges.
            padding: EdgeInsets.zero,
            child: ListBody(children: items),
          ),
        ),
      ),
    );
    return themes.wrap(
      CustomSingleChildLayout(
        delegate: _MenuLayout(anchor),
        child: switch (closeAfterLeaving) {
          null => menu,
          final delay => _CloseAfterLeaving(
            delay: delay,
            onClose: () {
              if (isCurrent) navigator?.pop();
            },
            child: menu,
          ),
        },
      ),
    );
  }
}

/// Calls [onClose] once the pointer has been off [child] for [delay].
class _CloseAfterLeaving extends StatefulWidget {
  const _CloseAfterLeaving({
    required this.delay,
    required this.onClose,
    required this.child,
  });
  final Duration delay;
  final VoidCallback onClose;
  final Widget child;

  @override
  State<_CloseAfterLeaving> createState() => _CloseAfterLeavingState();
}

class _CloseAfterLeavingState extends State<_CloseAfterLeaving> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _timer?.cancel(),
    onExit: (_) {
      _timer?.cancel();
      _timer = Timer(widget.delay, widget.onClose);
    },
    child: widget.child,
  );
}

class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout(this.anchor);
  final Rect anchor;

  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(constraints.biggest)
          .deflate(const EdgeInsets.all(_margin));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = (anchor.right - child.width).clamp(
      _margin,
      size.width - _margin - child.width,
    );
    final y = anchor.top.clamp(_margin, size.height - _margin - child.height);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_MenuLayout old) => old.anchor != anchor;
}
