import 'package:flutter/widgets.dart';

/// [text] with every digit in a cell as wide as the widest digit, so a
/// number that counts or ticks (the dashboard's, the Focus timer) keeps
/// its width. Brenden (the app's bold and large text) has no tabular
/// figures, so `FontFeature.tabularFigures()` does nothing for it; Inter's
/// numbers (lighter text) don't need this. Other characters keep their own
/// width.
class StableDigits extends StatelessWidget {
  const StableDigits(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  /// The widest digit's advance per resolved style and text scale.
  static final _cells = <(TextStyle, TextScaler), double>{};

  static double _cell(TextStyle style, TextScaler scaler) =>
      _cells[(style, scaler)] ??= () {
        var widest = 0.0;
        for (var d = 0; d < 10; d++) {
          final painter = TextPainter(
            text: TextSpan(text: '$d', style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
          )..layout();
          if (painter.width > widest) widest = painter.width;
          painter.dispose();
        }
        return widest;
      }();

  static bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final cell = _cell(resolved, scaler);
    // Runs of non-digits stay one Text, so their kerning is kept.
    final children = <Widget>[];
    final run = StringBuffer();
    void flush() {
      if (run.isEmpty) return;
      children.add(Text(run.toString(), style: resolved));
      run.clear();
    }

    for (final unit in text.codeUnits) {
      if (_isDigit(unit)) {
        flush();
        children.add(
          SizedBox(
            width: cell,
            child: Text(
              String.fromCharCode(unit),
              style: resolved,
              textAlign: TextAlign.center,
            ),
          ),
        );
      } else {
        run.writeCharCode(unit);
      }
    }
    flush();
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: children,
    );
  }
}
