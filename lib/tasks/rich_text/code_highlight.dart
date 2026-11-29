/// Syntax highlighting for code blocks ([codeLanguages]): Dracula on a
/// dark background, its light theme Alucard on a light one.
library;

import 'package:highlight/highlight_core.dart' show Highlight, Node;
import 'package:highlight/languages/cpp.dart';
import 'package:highlight/languages/cs.dart';
import 'package:highlight/languages/dart.dart';
import 'package:highlight/languages/go.dart';
import 'package:highlight/languages/java.dart';
import 'package:highlight/languages/php.dart';
import 'package:highlight/languages/python.dart';
import 'package:highlight/languages/rust.dart';
import 'package:highlight/languages/swift.dart';
import 'package:highlight/languages/typescript.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import 'rich_text_model.dart';

/// What a stretch of code is, for its color.
enum CodeKind {
  keyword,
  string,
  number,
  comment,
  title,
  type,
  variable,
  deletion,
  plain,
}

/// A syntax color theme: a color per [CodeKind].
class CodePalette {
  const CodePalette({
    required this.foreground,
    required this.comment,
    required this.cyan,
    required this.green,
    required this.orange,
    required this.pink,
    required this.purple,
    required this.red,
    required this.yellow,
  });

  final Color foreground, comment, cyan, green, orange, pink, purple, red;
  final Color yellow;

  /// Dracula (draculatheme.com), for a dark background.
  static const dracula = CodePalette(
    foreground: Color(0xFFF8F8F2),
    comment: Color(0xFF6272A4),
    cyan: Color(0xFF8BE9FD),
    green: Color(0xFF50FA7B),
    orange: Color(0xFFFFB86C),
    pink: Color(0xFFFF79C6),
    purple: Color(0xFFBD93F9),
    red: Color(0xFFFF5555),
    yellow: Color(0xFFF1FA8C),
  );

  /// Alucard, Dracula's light theme: the same roles, dark enough to read
  /// on a light background.
  static const alucard = CodePalette(
    foreground: Color(0xFF1F1F1F),
    comment: Color(0xFF6C664B),
    cyan: Color(0xFF036A96),
    green: Color(0xFF14710A),
    orange: Color(0xFFA34D14),
    pink: Color(0xFFA3144D),
    purple: Color(0xFF644AC9),
    red: Color(0xFFCB3A2A),
    yellow: Color(0xFF846E15),
  );

  /// The theme for the app's background: Alucard on a light one.
  static CodePalette of(BuildContext context) =>
      context.colors.isLight ? alucard : dracula;

  Color operator [](CodeKind kind) => switch (kind) {
    CodeKind.keyword => pink,
    CodeKind.string => yellow,
    CodeKind.number => purple,
    CodeKind.comment => comment,
    CodeKind.title => green,
    CodeKind.type => cyan,
    CodeKind.variable => orange,
    CodeKind.deletion => red,
    CodeKind.plain => foreground,
  };
}

/// Only the languages offered, not every one the package knows.
final _highlighter = Highlight()
  ..registerLanguages({
    'dart': dart,
    'typescript': typescript,
    'python': python,
    'java': java,
    'cs': cs,
    'cpp': cpp,
    'go': go,
    'rust': rust,
    'php': php,
    'swift': swift,
  });

/// The highlighter's name for a [codeLanguages] id.
String _name(String id) => id == 'csharp' ? 'cs' : id;

/// A stretch of code and what it is: `[start, end)` of what was
/// highlighted.
typedef CodeToken = ({int start, int end, CodeKind kind});

/// [code]'s stretches in [language] (an index into [codeLanguages]) that
/// get a color, in order; the rest is [CodeKind.plain]. None if it can't
/// be read.
List<CodeToken> highlightCode(String code, int language) {
  final List<Node> nodes;
  try {
    nodes =
        _highlighter
            .parse(code, language: _name(codeLanguages[language].id))
            .nodes ??
        const [];
  } on Object {
    return const [];
  }
  final tokens = <CodeToken>[];
  var at = 0;
  void walk(Node node, CodeKind? kind) {
    final own = _kindOf(node.className) ?? kind;
    if (node.value case final value?) {
      if (own != null && value.isNotEmpty) {
        tokens.add((start: at, end: at + value.length, kind: own));
      }
      at += value.length;
    }
    for (final child in node.children ?? const <Node>[]) {
      walk(child, own);
    }
  }

  for (final node in nodes) {
    walk(node, null);
  }
  return tokens;
}

/// What a highlight.js class is (colored as Dracula's highlight.js theme
/// colors it).
CodeKind? _kindOf(String? className) => switch (className?.split(' ').first) {
  null => null,
  'keyword' ||
  'selector-tag' ||
  'meta-keyword' ||
  'operator' => CodeKind.keyword,
  'meta' || 'doctag' => CodeKind.keyword,
  'string' || 'regexp' || 'char' => CodeKind.string,
  'number' || 'literal' || 'symbol' || 'bullet' => CodeKind.number,
  'comment' || 'quote' => CodeKind.comment,
  'title' || 'section' || 'function' || 'addition' => CodeKind.title,
  'built_in' || 'type' || 'class' || 'name' => CodeKind.type,
  'params' || 'attr' || 'attribute' || 'variable' => CodeKind.variable,
  'template-variable' || 'selector-id' || 'selector-class' => CodeKind.variable,
  'deletion' => CodeKind.deletion,
  'subst' => CodeKind.plain,
  _ => null,
};
