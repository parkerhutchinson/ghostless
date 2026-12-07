import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../tasks/form_buttons.dart' show deleteButtonStyle;

/// A delete confirmation ("Delete "Done"?"): [title] and [content], then
/// Cancel at the left and Confirm at the right, each half the row and the
/// same height, on a lighter band across the dialog's foot (like the
/// sign-in card's). One width at every window size. Pops true on Confirm,
/// false on Cancel.
class ConfirmDeleteDialog extends StatelessWidget {
  const ConfirmDeleteDialog({
    super.key,
    required this.title,
    required this.content,
    this.backgroundColor,
  });

  final String title;
  final String content;
  final Color? backgroundColor;

  /// The width at every window size (narrower only if the window can't
  /// fit it with the views' 24 margins).
  static const width = 360.0;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: backgroundColor,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    constraints: BoxConstraints.tightFor(
      width: math.min(width, MediaQuery.sizeOf(context).width - 48),
    ),
    // In Brenden, the headings' typeface.
    title: Text(
      title,
      style: const TextStyle(fontFamily: displayFontFamily),
    ),
    content: Text(content),
    clipBehavior: Clip.antiAlias,
    actionsPadding: EdgeInsets.zero,
    actions: [
      ColoredBox(
        color: context.colors.card,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(36),
                    side: BorderSide(color: context.colors.formBorder),
                  ),
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
              ),
              Expanded(
                child: FilledButton(
                  style: deleteButtonStyle().merge(
                    FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(36),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Confirm'),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
