import 'package:material_ui/material_ui.dart';

/// One line of [text], cut off with an ellipsis when it doesn't fit; then,
/// and only then, hovering it shows the whole text in a tooltip.
class EllipsisText extends StatelessWidget {
  const EllipsisText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Laid out as the Text is, to see whether it's cut off.
        final painter = TextPainter(
          text: TextSpan(text: text, style: resolved),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final cut = painter.didExceedMaxLines;
        painter.dispose();
        if (!cut) return label;
        return Tooltip(
          message: text,
          waitDuration: const Duration(milliseconds: 500),
          child: label,
        );
      },
    );
  }
}
