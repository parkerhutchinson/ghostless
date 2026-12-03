import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../layout.dart';

/// Below this window width the project sidebar hides off the left edge
/// and slides out over the content instead of taking its own column.
const sidebarCollapseWidth = 900.0;

/// Whether the window is narrow enough that the sidebar is hidden
/// ([sidebarCollapseWidth]).
bool sidebarCollapsed(BuildContext context) =>
    MediaQuery.sizeOf(context).width < sidebarCollapseWidth;

/// Where a view pane starts: right of the sidebar, or the window's left
/// edge while the sidebar is hidden. Dialogs and snack bars centred in
/// the pane use this.
double paneLeft(BuildContext context) =>
    sidebarCollapsed(context) ? 0 : sidebarWidth;

/// Whether the hidden sidebar is out (from the button at the bottom
/// left); it goes back when that's clicked again, a click lands outside
/// it, or something in it is picked. Shared by the workspace (which draws
/// it) and the button. Only matters while [sidebarCollapsed].
final sidebarOpen = ValueNotifier(false);

/// The button at the bottom left of the window that slides the hidden
/// sidebar out (or back). Only shown while the sidebar is hidden. Square
/// and bordered like the page header's search button.
class SidebarRevealButton extends StatelessWidget {
  const SidebarRevealButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: sidebarOpen,
    builder: (context, open, _) => IconButton(
      iconSize: 18,
      padding: EdgeInsets.zero,
      style:
          IconButton.styleFrom(
            fixedSize: const Size.square(32),
            minimumSize: const Size.square(32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(color: context.colors.cardBorder),
            shape: formShape,
          ).copyWith(
            // The hover shade while hovered (or pressed).
            backgroundColor: WidgetStateProperty.resolveWith(
              (s) =>
                  s.contains(WidgetState.hovered) ||
                      s.contains(WidgetState.pressed)
                  ? context.colors.hover
                  : context.colors.surface,
            ),
          ),
      onPressed: () => sidebarOpen.value = !open,
      icon: Icon(
        open ? Symbols.left_panel_close : Symbols.left_panel_open,
        color: context.colors.text,
      ),
    ),
  );
}

/// Lays out the [sidebar] and the view [pane]: side by side in a wide
/// window; in a narrow one ([sidebarCollapsed]) the pane takes the whole
/// width and the sidebar hides off the left edge, sliding out over the
/// pane from the [SidebarRevealButton] at the bottom left.
class SidebarDrawer extends StatefulWidget {
  const SidebarDrawer({super.key, required this.sidebar, required this.pane});

  final Widget sidebar;
  final Widget pane;

  /// The reveal button's distance from the window's left and bottom
  /// edges (the New task button's from the right and bottom).
  static const buttonMargin = 24.0;

  @override
  State<SidebarDrawer> createState() => _SidebarDrawerState();
}

class _SidebarDrawerState extends State<SidebarDrawer> {
  // The sidebar keeps its state (scroll, hovers) across layouts.
  final _sidebarKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    sidebarOpen.addListener(_changed);
  }

  @override
  void dispose() {
    sidebarOpen.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final collapsed = sidebarCollapsed(context);
    // Wide again: nothing left out.
    if (!collapsed && sidebarOpen.value) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => sidebarOpen.value = false,
      );
    }
    final open = collapsed && sidebarOpen.value;
    final out = !collapsed || open;
    return Stack(
      children: [
        Positioned(
          left: collapsed ? 0 : sidebarWidth,
          top: 0,
          right: 0,
          bottom: 0,
          child: widget.pane,
        ),
        // Out: a click on the pane puts it back.
        if (open)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => sidebarOpen.value = false,
            ),
          ),
        if (collapsed)
          const Positioned(
            left: SidebarDrawer.buttonMargin,
            bottom: SidebarDrawer.buttonMargin,
            child: SidebarRevealButton(),
          ),
        AnimatedPositioned(
          // Sliding only while it's a drawer; a resize across the
          // threshold just puts it in place.
          duration: collapsed
              ? const Duration(milliseconds: 200)
              : Duration.zero,
          curve: Curves.easeOutCubic,
          left: out ? 0 : -sidebarWidth - 16,
          top: 0,
          bottom: 0,
          width: sidebarWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // Over the content: a shadow along its edge.
              boxShadow: collapsed
                  ? const [BoxShadow(color: Colors.black38, blurRadius: 12)]
                  : null,
            ),
            child: KeyedSubtree(key: _sidebarKey, child: widget.sidebar),
          ),
        ),
      ],
    );
  }
}

/// Puts the hidden sidebar back after something in it was picked.
void hideSidebarDrawer() => sidebarOpen.value = false;

/// The pages' side margin.
const _viewMargin = 24.0;

/// While the sidebar is hidden ([sidebarCollapsed]), every dialog is as
/// wide as the view's content (the window less the pages' 24px side
/// margins), whatever width it asks for. Sits above the navigator
/// so dialog routes get it.
class NarrowDialogTheme extends StatelessWidget {
  const NarrowDialogTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!sidebarCollapsed(context)) return child;
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    return Theme(
      data: theme.copyWith(
        dialogTheme: theme.dialogTheme.copyWith(
          // The views' side margin (24, as the board, list and
          // dashboard have), so a dialog lines up with the page's content.
          insetPadding: const EdgeInsets.symmetric(
            horizontal: _viewMargin,
            vertical: 24,
          ),
          constraints: BoxConstraints.tightFor(width: width - 2 * _viewMargin),
        ),
      ),
      child: child,
    );
  }
}
