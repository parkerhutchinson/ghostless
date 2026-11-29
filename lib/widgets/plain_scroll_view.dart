import 'package:material_ui/material_ui.dart';

/// A [SingleChildScrollView] that doesn't jitter: one child, scrolling,
/// with [padding] around it. A SingleChildScrollView snaps back from the
/// Mac's stretch past the end whenever it's laid out again (a hover
/// changing under the pointer is enough), so the scrollbar jumps; a
/// [CustomScrollView] with the child in a [SliverToBoxAdapter] keeps
/// stretching smoothly. Use this for any pane that scrolls on the Mac.
class PlainScrollView extends StatelessWidget {
  const PlainScrollView({
    super.key,
    required this.child,
    this.controller,
    this.padding,
  });

  final Widget child;
  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    controller: controller,
    slivers: [
      SliverPadding(
        padding: padding ?? EdgeInsets.zero,
        sliver: SliverToBoxAdapter(child: child),
      ),
    ],
  );
}
