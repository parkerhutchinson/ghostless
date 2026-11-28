import 'package:material_ui/material_ui.dart';

/// Turns off the ripple (ink splash) for everything under it, including
/// the menus it opens (a menu takes its theme from where it's opened).
/// Used around input boxes and drop-downs: they highlight on hover and
/// when picked, but never ripple.
class NoRipple extends StatelessWidget {
  const NoRipple({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
    child: child,
  );
}
