import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_theme.dart';
import 'code_highlight.dart';
import 'rich_text_model.dart';
import '../../widgets/selected_text.dart';

/// A text field's controller that also holds bold, italic, links and
/// lists (see [RichTextModel]), draws them, and keeps them in place as the
/// text is edited. Read it out with [toMarkdown].
class RichTextController extends TextEditingController {
  RichTextController.fromMarkdown(
    String markdown, {
    DateTime Function() clock = DateTime.now,
  }) : this._(RichTextModel.fromMarkdown(markdown), clock);

  RichTextController._(this._model, this._clock) : super(text: _model.text);

  final RichTextModel _model;

  // ---------------------------------------------------------------------
  // Undo: the text, its formatting and the selection, as they were
  // before each change. The text field's own undo only knows the text,
  // so it would leave bold, links and headings in the wrong places.

  final DateTime Function() _clock;
  final _undo = <_Snapshot>[];
  final _redo = <_Snapshot>[];

  /// When text was last typed: typing within [_typingRun] of it is the
  /// same step to undo.
  DateTime? _lastTyped;
  static const _typingRun = Duration(seconds: 1);
  static const _maxUndo = 200;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  _Snapshot get _snapshot => (
    text: _model.text,
    marks: List.of(_model.marks),
    headings: List.of(_model.headings),
    selection: selection,
  );

  /// Before a change: keeps how it was, to undo to. Typing carries on
  /// the step it's in (until it pauses).
  void _remember({bool typing = false}) {
    final now = _clock();
    final last = _lastTyped;
    _lastTyped = typing ? now : null;
    if (typing && last != null && now.difference(last) < _typingRun) return;
    _undo.add(_snapshot);
    if (_undo.length > _maxUndo) _undo.removeAt(0);
    _redo.clear();
  }

  /// ⌘Z: back to before the last change.
  void undo() => _step(_undo, _redo);

  /// ⌘⇧Z: the change undone again.
  void redo() => _step(_redo, _undo);

  void _step(List<_Snapshot> from, List<_Snapshot> to) {
    if (from.isEmpty) return;
    to.add(_snapshot);
    final s = from.removeLast();
    _lastTyped = null;
    _typing = null;
    _model
      ..text = s.text
      ..marks = s.marks
      ..headings = List.of(s.headings);
    final end = s.text.length;
    super.value = TextEditingValue(
      text: s.text,
      selection: s.selection.isValid && s.selection.end <= end
          ? s.selection
          : TextSelection.collapsed(offset: end),
    );
  }

  /// The bold/italic the next typed text gets; null to take it from the
  /// text before the cursor. Set by B and I with nothing selected.
  Set<MarkType>? _typing;

  String toMarkdown() => _model.toMarkdown();

  Set<MarkType> get _typingStyles {
    final s = selection;
    if (!s.isValid) return const {};
    return _typing ??= s.isCollapsed
        ? _model.stylesAt(s.start)
        : _model.stylesAt(s.start + 1);
  }

  @override
  set value(TextEditingValue next) {
    final old = super.value;
    if (next.text == old.text) {
      if (next.selection != old.selection) _typing = null;
      super.value = next.copyWith(selection: _pastCodePrefix(next, old));
      return;
    }
    // What changed: the text between the common start and end.
    final a = old.text, b = next.text;
    var start = 0;
    while (start < a.length &&
        start < b.length &&
        a.codeUnitAt(start) == b.codeUnitAt(start)) {
      start++;
    }
    var end = 0;
    while (end < a.length - start &&
        end < b.length - start &&
        a.codeUnitAt(a.length - 1 - end) == b.codeUnitAt(b.length - 1 - end)) {
      end++;
    }
    final removedEnd = a.length - end;
    final inserted = b.substring(start, b.length - end);
    _remember(typing: true);

    // Backspace just after a list prefix takes the prefix off.
    final prefix =
        inserted.isEmpty &&
            removedEnd == start + 1 &&
            old.selection.isCollapsed &&
            old.selection.start == removedEnd
        ? _model.prefixBefore(removedEnd)
        : null;
    final backspace =
        inserted.isEmpty &&
        removedEnd == start + 1 &&
        old.selection.isCollapsed &&
        old.selection.start == removedEnd;
    if (prefix != null) {
      _model
        ..tracked = [removedEnd, removedEnd]
        ..replace(prefix.$1, prefix.$2, '')
        ..renumber();
    } else if (backspace &&
        (_model..tracked = [removedEnd, removedEnd]).codeBackspace(
          removedEnd,
        )) {
      // Out of the code block, or joined to the line above.
    } else {
      // Code is taken as it is: what's typed in it is never bold.
      final style = _model.isCode(start) ? const <MarkType>{} : _typingStyles;
      _model.replace(start, removedEnd, inserted, style: style);
      _model.tracked = [next.selection.baseOffset, next.selection.extentOffset];
      if (inserted == '\n') _model.afterNewline(start);
      _model.renumber();
    }
    final changed = _model.text != b;
    final [base, extent] = _model.tracked;
    super.value = TextEditingValue(
      text: _model.text,
      selection: changed
          ? TextSelection(baseOffset: base, extentOffset: extent)
          : next.selection,
      composing: changed ? TextRange.empty : next.composing,
    );
  }

  /// [next]'s selection, but a cursor never left before a code line's
  /// prefix (in its line number's room): it goes on past it, or, moving
  /// left from just after it, to the end of the line above.
  TextSelection _pastCodePrefix(TextEditingValue next, TextEditingValue old) {
    final s = next.selection;
    final at = s.baseOffset;
    if (!s.isValid || !s.isCollapsed || at >= next.text.length) return s;
    final atLineStart = at == 0 || next.text.codeUnitAt(at - 1) == 0x0A;
    if (!atLineStart || !next.text.startsWith(codePrefix, at)) return s;
    final left =
        old.selection.isCollapsed && old.selection.baseOffset == at + 1;
    return TextSelection.collapsed(offset: left && at > 0 ? at - 1 : at + 1);
  }

  /// Bold or italic is on: over all the selection, or for what's typed
  /// next.
  bool isActive(MarkType type) {
    final s = selection;
    if (!s.isValid) return false;
    return s.isCollapsed
        ? _typingStyles.contains(type)
        : _model.covers(type, s.start, s.end);
  }

  /// B or I: over the selection, or for what's typed next.
  void toggle(MarkType type) {
    final s = selection;
    if (!s.isValid) return;
    if (s.isCollapsed) {
      final styles = {..._typingStyles};
      styles.contains(type) ? styles.remove(type) : styles.add(type);
      _typing = styles;
    } else {
      _remember();
      _model.toggleMark(type, s.start, s.end);
    }
    notifyListeners();
  }

  /// Return: a new paragraph, or the next list item.
  void insertParagraph() => _breakLine(_model.paragraph);

  /// Shift-Return: a plain line break.
  void insertLineBreak() => _breakLine(_model.lineBreak);

  void _breakLine(void Function(int start, int end) edit) {
    final s = selection;
    if (!s.isValid) return;
    // Typing carries on with the same bold/italic/strikethrough.
    final styles = _typingStyles;
    _remember();
    _model.tracked = [s.start];
    edit(s.start, s.end);
    super.value = TextEditingValue(
      text: _model.text,
      selection: TextSelection.collapsed(offset: _model.tracked.first),
    );
    _typing = styles;
  }

  /// The lines touched by the selection are a [kind] list.
  bool isList(ListKind kind) {
    final s = selection;
    if (!s.isValid) return false;
    final lineStart = s.start == 0
        ? 0
        : text.lastIndexOf('\n', s.start - 1) + 1;
    return listPrefixOf(text.substring(lineStart))?.kind == kind;
  }

  void toggleList(ListKind kind) {
    final s = selection;
    if (!s.isValid) return;
    _remember();
    _model
      ..tracked = [s.baseOffset, s.extentOffset]
      ..toggleList(s.start, s.end, kind);
    final [base, extent] = _model.tracked;
    super.value = TextEditingValue(
      text: _model.text,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
  }

  /// The line the cursor (or the selection's start) is on is code.
  bool get isCode {
    final s = selection;
    return s.isValid && _model.isCode(s.start);
  }

  /// Makes the lines the selection touches a code block, or plain lines if
  /// they're code already.
  void toggleCode() {
    final s = selection;
    if (!s.isValid) return;
    _remember();
    _model
      ..tracked = [s.baseOffset, s.extentOffset]
      ..toggleCode(s.start, s.end);
    final [base, extent] = _model.tracked;
    super.value = TextEditingValue(
      text: _model.text,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
    // A new value only if a list prefix came off: redraw for the font.
    notifyListeners();
  }

  /// Tab in code: an indent at the cursor, or on every selected line;
  /// with [outdent] (Shift-Tab), one indent off each line touched.
  void indentCode({required bool outdent}) {
    final s = selection;
    if (!s.isValid) return;
    _remember();
    _model
      ..tracked = [s.baseOffset, s.extentOffset]
      ..indentCode(s.start, s.end, outdent: outdent);
    final [base, extent] = _model.tracked;
    super.value = TextEditingValue(
      text: _model.text,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
  }

  /// Marks the code block [offset] is in as [language] (an index into
  /// [codeLanguages]; null for none).
  void setCodeLanguage(int offset, int? language) {
    if (_model.codeLanguageAt(offset) == language) return;
    _remember();
    _model.setCodeLanguage(offset, language);
    notifyListeners();
  }

  /// Each code block: the start offsets of its first and last lines, and
  /// its language (an index into [codeLanguages], or null).
  List<CodeBlock> get codeBlocks {
    final blocks = <CodeBlock>[];
    final headings = _model.headings;
    var lineStart = 0;
    int? first;
    final text = this.text;
    for (var i = 0; i < headings.length; i++) {
      final level = headings[i];
      if (level < 0) first ??= lineStart;
      if (first != null &&
          (i + 1 == headings.length || headings[i + 1] != level)) {
        blocks.add((
          first: first,
          last: lineStart,
          language: languageOf(level),
        ));
        first = null;
      }
      final next = text.indexOf('\n', lineStart);
      if (next == -1) break;
      lineStart = next + 1;
    }
    return blocks;
  }

  /// The heading level of the line the cursor (or the selection's
  /// start) is on: 0 for plain text.
  int get headingLevel {
    final s = selection;
    return s.isValid ? _model.headingAt(s.start) : 0;
  }

  /// Makes the lines the selection touches headings of [level] (0: plain
  /// text).
  void setHeading(int level) {
    final s = selection;
    if (!s.isValid) return;
    _remember();
    _model
      ..tracked = [s.baseOffset, s.extentOffset]
      ..setHeading(s.start, s.end, level);
    final [base, extent] = _model.tracked;
    super.value = TextEditingValue(
      text: _model.text,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
    );
    // A new value only if a list prefix came off: redraw for the size.
    notifyListeners();
  }

  /// The link the cursor or selection is in.
  /// The link a click just landed on: the cursor (where it put it) on
  /// one of its characters, not just beside it. Its edges count only on
  /// its side: the first character's left half, the last one's right.
  Mark? get clickedLink {
    final s = selection;
    if (!s.isValid || !s.isCollapsed) return null;
    final at = s.baseOffset;
    final link = _model.linkAt(at);
    if (link == null) return null;
    final inside =
        (link.start < at && at < link.end) ||
        (at == link.start && s.affinity == TextAffinity.downstream) ||
        (at == link.end && s.affinity == TextAffinity.upstream);
    return inside ? link : null;
  }

  Mark? get currentLink {
    final s = selection;
    if (!s.isValid) return null;
    final link = _model.linkAt(s.start);
    return link != null && s.end <= link.end ? link : null;
  }

  /// Links the selection to [url] (or unlinks it, null). With nothing
  /// selected: changes the link the cursor is in, or adds [url] itself as
  /// a link.
  void setLink(String? url) {
    final s = selection;
    if (!s.isValid) return;
    // Unlinking with nothing selected and no link here: nothing to do.
    if (s.isCollapsed && url == null && currentLink == null) return;
    _remember();
    if (!s.isCollapsed) {
      _model.setLink(s.start, s.end, url);
      notifyListeners();
      return;
    }
    if (currentLink case final link?) {
      _model.setLink(link.start, link.end, url);
      notifyListeners();
      return;
    }
    if (url == null) return;
    _model
      ..tracked = [s.start]
      ..replace(s.start, s.start, url, style: _typingStyles)
      ..setLink(s.start, s.start + url.length, url);
    super.value = TextEditingValue(
      text: _model.text,
      selection: TextSelection.collapsed(offset: _model.tracked.first),
    );
  }

  /// Highlighted code, by block language and code: the blocks last drawn
  /// (so a redraw doesn't highlight them again).
  var _highlighted = <(int, String), List<CodeToken>>{};

  /// The colored stretches of every code block with a language, in
  /// [text]'s offsets, in order.
  List<CodeToken> _codeTokens(String text) {
    final tokens = <CodeToken>[];
    final kept = <(int, String), List<CodeToken>>{};
    for (final block in codeBlocks) {
      final language = block.language;
      if (language == null) continue;
      final end = text.indexOf('\n', block.last);
      final lines = text
          .substring(block.first, end == -1 ? text.length : end)
          .split('\n');
      // The code without its lines' prefixes.
      final code = lines
          .map((l) => l.startsWith(codePrefix) ? l.substring(1) : l)
          .join('\n');
      final key = (language, code);
      final found = kept[key] =
          _highlighted[key] ?? highlightCode(code, language);
      // Where each line starts, in the text (from the block) and in the
      // code.
      final inBlock = <int>[], inCode = <int>[];
      var b = 0, c = 0;
      for (final l in lines) {
        final prefixed = l.startsWith(codePrefix);
        inBlock.add(b + (prefixed ? 1 : 0));
        inCode.add(c);
        b += l.length + 1;
        c += l.length - (prefixed ? 1 : 0) + 1;
      }
      var line = 0;
      int inText(int at) {
        while (line + 1 < inCode.length && inCode[line + 1] <= at) {
          line++;
        }
        return block.first + inBlock[line] + at - inCode[line];
      }

      for (final t in found) {
        final start = inText(t.start);
        tokens.add((start: start, end: inText(t.end), kind: t.kind));
      }
    }
    _highlighted = kept;
    return tokens;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    final muted = context.colors.mutedText;
    final text = this.text;
    // Cut wherever a mark, a list prefix or a line starts or ends.
    final prefixes = <(int, int)>[];
    final lineStarts = <int>[];
    var lineStart = 0;
    for (final (i, line) in text.split('\n').indexed) {
      lineStarts.add(lineStart);
      final code = i < _model.headings.length && _model.headings[i] < 0;
      if (listPrefixOf(line) case final p? when !code) {
        prefixes.add((lineStart, lineStart + p.length));
      }
      lineStart += line.length + 1;
    }
    // The line each piece is on, in order: its heading level.
    var line = 0;
    int levelAt(int offset) {
      while (line + 1 < lineStarts.length && lineStarts[line + 1] <= offset) {
        line++;
      }
      return line < _model.headings.length ? _model.headings[line] : 0;
    }

    // The gap between paragraphs: an empty line, drawn half height (not
    // in code).
    final gaps = <int>{};
    for (var i = 0, l = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) != 0x0A) continue;
      if ((i == 0 || text.codeUnitAt(i - 1) == 0x0A) &&
          (l >= _model.headings.length || _model.headings[l] >= 0)) {
        gaps.add(i);
      }
      l++;
    }
    final tokens = _codeTokens(text);
    final palette = CodePalette.of(context);
    final cuts = {
      0,
      text.length,
      for (final m in _model.marks) ...[m.start, m.end],
      for (final (s, e) in prefixes) ...[s, e],
      for (final g in gaps) ...[g, g + 1],
      ...lineStarts,
      // A code line's prefix: its line number's room.
      for (final l in lineStarts)
        if (text.startsWith(codePrefix, l)) l + codePrefix.length,
      for (final t in tokens) ...[t.start, t.end],
    }.where((x) => x >= 0 && x <= text.length).toList()..sort();
    final fontSize = style?.fontSize ?? 14;
    // The token each code piece is in, in order (they're cut at tokens).
    var token = 0;
    Color codeColor(int at) {
      while (token < tokens.length && tokens[token].end <= at) {
        token++;
      }
      return token < tokens.length && tokens[token].start <= at
          ? palette[tokens[token].kind]
          : palette.foreground;
    }

    final spans = TextSpan(
      style: style,
      children: [
        for (var i = 0; i + 1 < cuts.length; i++)
          () {
            final (s, e) = (cuts[i], cuts[i + 1]);
            bool has(MarkType t) => _model.marks.any(
              (m) => m.type == t && m.start <= s && e <= m.end,
            );
            final isPrefix = prefixes.any((p) => p.$1 <= s && e <= p.$2);
            final link = has(MarkType.link);
            final struck = has(MarkType.strike);
            final level = levelAt(s);
            if (level < 0) {
              final gutter =
                  text.startsWith(codePrefix, s) &&
                  e == s + codePrefix.length &&
                  (s == 0 || text.codeUnitAt(s - 1) == 0x0A);
              return TextSpan(
                text: text.substring(s, e),
                style: TextStyle(
                  fontFamily: codeFontFamily,
                  fontSize: fontSize * codeScale,
                  height: codeLineHeight,
                  color: codeColor(s),
                  // The prefix stretched to the gutter's width.
                  letterSpacing: gutter
                      ? CodeGutter(fontSize).prefixSpacing
                      : null,
                ),
              );
            }
            return TextSpan(
              text: text.substring(s, e),
              style: TextStyle(
                fontSize: level > 0
                    ? fontSize * headingScale[level]
                    : gaps.contains(s)
                    ? fontSize / 2
                    : null,
                fontWeight: has(MarkType.bold)
                    ? FontWeight.w700
                    : level > 0
                    ? FontWeight.w600
                    : null,
                fontStyle: has(MarkType.italic) ? FontStyle.italic : null,
                // A link keeps the text's color; only its underline is
                // the accent.
                color: isPrefix ? muted : null,
                decoration: TextDecoration.combine([
                  if (link) TextDecoration.underline,
                  if (struck) TextDecoration.lineThrough,
                ]),
                decorationColor: link ? accent : null,
              ),
            );
          }(),
      ],
    );
    // The selected text black, on the white highlight.
    return withSelectedText(context, spans, selection);
  }
}

/// A code block of a [RichTextController]'s text: the start offsets of
/// its first and last lines, and its language (an index into
/// [codeLanguages], or null for none).
typedef CodeBlock = ({int first, int last, int? language});

/// The description as it was, for undo.
typedef _Snapshot = ({
  String text,
  List<Mark> marks,
  List<int> headings,
  TextSelection selection,
});

/// How much bigger than the text each heading level is (H1 the biggest).
const headingScale = [1.0, 1.6, 1.35, 1.15];

/// Code: monospaced, a touch smaller than the text (Menlo runs large).
const codeFontFamily = 'Menlo';
const codeScale = 0.92;
const codeLineHeight = 1.4;

/// The room left of a code block's lines, for their numbers, in a field
/// of text [fontSize]: two digits, then a gap before the code.
class CodeGutter {
  const CodeGutter(this.fontSize);
  final double fontSize;

  double get codeSize => fontSize * codeScale;

  /// A Menlo digit's (and space's) width.
  double get _digit => codeSize * 0.602;

  /// The space between the box's left edge and the numbers.
  static const inset = 6.0;

  /// Where the numbers end (right aligned).
  double get numbersEnd => inset + _digit * 2;

  /// Where the code starts.
  double get codeStart => numbersEnd + 12;

  /// The letter spacing that makes the one-character prefix reach
  /// [codeStart].
  double get prefixSpacing => codeStart - _digit;
}

/// A description field with a small toolbar: text size (paragraph or a
/// heading), bold, italic, strikethrough, link, bulleted and numbered
/// lists. Nothing else on purpose. ⌘B, ⌘I,
/// ⌘⇧X and ⌘K work too. Return starts a new paragraph (or list item);
/// Shift-Return breaks the line.
/// The formatting a [RichTextEditor] offers: its toolbar buttons, with
/// their shortcuts.
enum RichTextTool {
  heading,
  bold,
  italic,
  strike,
  link,
  bulletList,
  numberedList,
  codeBlock,
}

/// What an editor offers unless told otherwise: everything but code
/// blocks, which only the task form's description has.
const defaultRichTextTools = {
  RichTextTool.heading,
  RichTextTool.bold,
  RichTextTool.italic,
  RichTextTool.strike,
  RichTextTool.link,
  RichTextTool.bulletList,
  RichTextTool.numberedList,
};

class RichTextEditor extends StatefulWidget {
  const RichTextEditor({
    super.key,
    required this.controller,
    this.fontSize = 12,
    this.minLines = 6,
    this.hintText,
    this.tools = defaultRichTextTools,
    this.onSubmit,
    this.focusNode,
    this.bordered = true,
    this.padding,
    this.toolsWhileEditing = false,
    this.idleLift = 0,
  });

  /// How much less space there is above it while the toolbar's hidden
  /// ([toolsWhileEditing]): it moves up by this (even past its own top
  /// margin, into the hidden toolbar's room), and back down as the
  /// toolbar fades in.
  final double idleLift;

  /// The toolbar and outline fade in only while it's being edited
  /// (focused) and fade out after (the task form's description).
  final bool toolsWhileEditing;

  /// Space around the text inside the outline; the field's usual when
  /// null.
  final EdgeInsets? padding;

  /// With its own outline (the form's fields). Off when it sits inside a
  /// box of its own (a comment, with its button): the toolbar and text
  /// are then padded to sit in that box.
  final bool bordered;

  final RichTextController controller;
  final double fontSize;
  final int minLines;
  final String? hintText;

  /// Which formatting it offers ([defaultRichTextTools] by default). A
  /// comment offers bold and links only; the task form's description
  /// everything, code blocks too.
  final Set<RichTextTool> tools;

  /// ⌘Return, e.g. to post a comment; null for none.
  final VoidCallback? onSubmit;

  /// The text field's focus, to focus it from outside; its own otherwise.
  final FocusNode? focusNode;

  @override
  State<RichTextEditor> createState() => _RichTextEditorState();
}

class _RichTextEditorState extends State<RichTextEditor> {
  late final _ownFocus = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _ownFocus;

  bool _has(RichTextTool t) => widget.tools.contains(t);

  /// While the heading menu or the link dialog is open: focus is away
  /// from the text, but it's still being edited.
  bool _holding = false;

  void _hold(bool on) {
    if (mounted && _holding != on) setState(() => _holding = on);
  }

  /// The toolbar and outline showing: always, or while it's edited.
  bool get _tools => !widget.toolsWhileEditing || _focus.hasFocus || _holding;

  /// Whether the toolbar and outline showed last build.
  bool? _shown;

  @override
  void dispose() {
    _ownFocus.dispose();
    super.dispose();
  }

  RichTextController get _c => widget.controller;

  Future<void> _editLink() async {
    final link = _c.currentLink;
    _hold(true);
    final result = await showDialog<_LinkResult>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _LinkDialog(url: link?.url),
    );
    if (!mounted) return;
    _hold(false);
    switch (result) {
      case _LinkSet(:final url):
        _c.setLink(url);
      case _LinkRemoved():
        _c.setLink(null);
      case null:
        break;
    }
    _focus.requestFocus();
  }

  /// How long the toolbar and outline take to fade (the outline's is the
  /// text field's own border animation, the same length).
  static const _fade = Duration(milliseconds: 167);

  // Rebuilt as focus comes and goes (the toolbar and outline follow it).
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _focus,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    // While its form closes (its route no longer on top), left as it
    // is: clicking out of the form blurs it too, and fading the toolbar
    // and moving the text then laid the whole form out again every
    // frame of the form sliding away, which stuttered.
    final shown = ModalRoute.isCurrentOf(context) == false ? _shown : null;
    final tools = _shown = shown ?? _tools;
    // Unfocused and hidden: the outline is still there, just clear, so
    // the text doesn't move and the field's border animation fades it.
    final border = context.colors.fieldBorder;
    final enabledBorder = !widget.bordered
        ? InputBorder.none
        : tools
        ? border
        : border.copyWith(
            borderSide: border.borderSide.copyWith(
              color: border.borderSide.color.withValues(alpha: 0),
            ),
          );
    return CallbackShortcuts(
      bindings: {
        if (_has(RichTextTool.bold))
          const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () =>
              _c.toggle(MarkType.bold),
        if (_has(RichTextTool.italic))
          const SingleActivator(LogicalKeyboardKey.keyI, meta: true): () =>
              _c.toggle(MarkType.italic),
        if (_has(RichTextTool.strike))
          const SingleActivator(
            LogicalKeyboardKey.keyX,
            meta: true,
            shift: true,
          ): () =>
              _c.toggle(MarkType.strike),
        if (_has(RichTextTool.link))
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _editLink,
        if (_has(RichTextTool.codeBlock))
          const SingleActivator(LogicalKeyboardKey.keyC, meta: true, alt: true):
              _c.toggleCode,
        if (widget.onSubmit case final submit?) ...{
          const SingleActivator(LogicalKeyboardKey.enter, meta: true): submit,
          const SingleActivator(LogicalKeyboardKey.numpadEnter, meta: true):
              submit,
        },
        // Ahead of the text field's own undo, which only knows the text.
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _c.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            _c.redo,
      },
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: tools ? 0 : -widget.idleLift),
        duration: _fade,
        curve: Curves.easeInOut,
        builder: (context, top, child) => _TopInset(top: top, child: child),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            // Counts as part of the field: clicking it doesn't unfocus it.
            TextFieldTapRegion(
              child: Padding(
                padding: widget.bordered
                    ? EdgeInsets.zero
                    : const EdgeInsets.fromLTRB(6, 6, 6, 0),
                // Faded out, it keeps its room, so the text doesn't jump.
                child: AnimatedOpacity(
                  opacity: tools ? 1 : 0,
                  duration: _fade,
                  child: IgnorePointer(
                    ignoring: !tools,
                    child: ListenableBuilder(
                      listenable: _c,
                      builder: (context, _) => _toolbar(context),
                    ),
                  ),
                ),
              ),
            ),
            Focus(
              // Return and Shift-Return, before the text field inserts a
              // plain "\n" (except while composing, e.g. a Japanese IME).
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _onKey,
              // The padding inside the outline shrinks away with it (the
              // text then lines up with the form's edge) and grows back as
              // it fades in.
              child: TweenAnimationBuilder<double>(
                // How much of the padding there is: all of it with the
                // outline, none without.
                tween: Tween(end: tools ? 1 : 0),
                duration: _fade,
                curve: Curves.easeInOut,
                builder: (context, shown, _) => CodeBlockBackdrop(
                  controller: _c,
                  onMenu: _hold,
                  onPicked: _focus.requestFocus,
                  child: TextField(
                    controller: _c,
                    focusNode: _focus,
                    // A click anywhere else leaves it (blurs). The default
                    // doesn't inside a scrolling form like the task form's, so
                    // its toolbar and outline would stay.
                    onTapOutside: (_) => _focus.unfocus(),
                    // A click (or ⌘-click) on a link opens it; selecting
                    // its text (dragging) edits it.
                    onTap: () {
                      if (_c.clickedLink?.url case final url?
                          when url.isNotEmpty) {
                        openLink(url);
                      }
                    },
                    // Never scrolls (or bounces) on its own: a swipe over it
                    // scrolls the form instead.
                    scrollPhysics: const NeverScrollableScrollPhysics(),
                    style: TextStyle(fontSize: widget.fontSize),
                    // Grows with its text rather than scrolling inside.
                    minLines: widget.minLines,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      hintStyle: TextStyle(
                        fontSize: widget.fontSize,
                        color: context.colors.placeholder,
                      ),
                      enabledBorder: enabledBorder,
                      focusedBorder: widget.bordered ? null : InputBorder.none,
                      border: enabledBorder,
                      contentPadding: _contentPadding(shown),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The space around the text inside the outline; with
  /// [RichTextEditor.toolsWhileEditing], [shown] of it (none while the
  /// outline's hidden). Null: the field's usual.
  EdgeInsets? _contentPadding(double shown) {
    if (!widget.bordered) return const EdgeInsets.fromLTRB(12, 2, 12, 6);
    final padding = widget.padding;
    if (!widget.toolsWhileEditing || padding == null) return padding;
    return EdgeInsets.lerp(EdgeInsets.zero, padding, shown);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keys = HardwareKeyboard.instance;
    // In code, Tab indents (Shift-Tab outdents) rather than moving on to
    // the next field.
    if (key == LogicalKeyboardKey.tab) {
      if (!_has(RichTextTool.codeBlock) ||
          !_c.isCode ||
          _c.value.composing.isValid ||
          keys.isMetaPressed ||
          keys.isControlPressed ||
          keys.isAltPressed) {
        return KeyEventResult.ignored;
      }
      _c.indentCode(outdent: keys.isShiftPressed);
      return KeyEventResult.handled;
    }
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (_c.value.composing.isValid ||
        keys.isMetaPressed ||
        keys.isControlPressed ||
        keys.isAltPressed) {
      return KeyEventResult.ignored;
    }
    keys.isShiftPressed ? _c.insertLineBreak() : _c.insertParagraph();
    return KeyEventResult.handled;
  }

  Widget _toolbar(BuildContext context) {
    final link = _c.currentLink;
    // The tools offered, in groups; a divider between groups.
    final groups = [
      [
        if (_has(RichTextTool.heading))
          _HeadingMenu(
            level: _c.headingLevel,
            onOpen: () => _hold(true),
            onClose: () => _hold(false),
            onPicked: (level) {
              _c.setHeading(level);
              _focus.requestFocus();
            },
          ),
      ],
      [
        if (_has(RichTextTool.bold))
          _ToolButton(
            icon: Symbols.format_bold,
            tooltip: 'Bold (⌘B)',
            active: _c.isActive(MarkType.bold),
            onPressed: () => _c.toggle(MarkType.bold),
          ),
        if (_has(RichTextTool.italic))
          _ToolButton(
            icon: Symbols.format_italic,
            tooltip: 'Italic (⌘I)',
            active: _c.isActive(MarkType.italic),
            onPressed: () => _c.toggle(MarkType.italic),
          ),
        if (_has(RichTextTool.strike))
          _ToolButton(
            icon: Symbols.format_strikethrough,
            tooltip: 'Strikethrough (⌘⇧X)',
            active: _c.isActive(MarkType.strike),
            onPressed: () => _c.toggle(MarkType.strike),
          ),
        if (_has(RichTextTool.link))
          _ToolButton(
            icon: Symbols.link,
            tooltip: 'Link (⌘K)',
            active: link != null,
            onPressed: _editLink,
          ),
      ],
      [
        if (_has(RichTextTool.bulletList))
          _ToolButton(
            icon: Symbols.format_list_bulleted,
            tooltip: 'Bulleted list',
            active: _c.isList(ListKind.bullet),
            onPressed: () => _c.toggleList(ListKind.bullet),
          ),
        if (_has(RichTextTool.numberedList))
          _ToolButton(
            glyph: const _NumberedListIcon(),
            tooltip: 'Numbered list',
            active: _c.isList(ListKind.numbered),
            onPressed: () => _c.toggleList(ListKind.numbered),
          ),
      ],
      [
        if (_has(RichTextTool.codeBlock))
          _ToolButton(
            icon: Symbols.code_blocks,
            tooltip: 'Code block (⌘⌥C)',
            active: _c.isCode,
            onPressed: _c.toggleCode,
          ),
      ],
    ].where((g) => g.isNotEmpty).toList();
    return Row(
      spacing: 2,
      children: [
        for (final (i, g) in groups.indexed) ...[
          if (i > 0) const _Divider(),
          ...g,
        ],
        // In a link: where it goes, and a button to open it.
        if (link != null) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              link.url ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 11.5, color: context.colors.mutedText),
            ),
          ),
          _ToolButton(
            icon: Symbols.open_in_new,
            tooltip: 'Open link',
            onPressed: () => openLink(link.url ?? ''),
          ),
        ],
      ],
    );
  }
}

/// Rich text (the editor's Markdown) shown read only, drawn exactly as
/// the editor draws it: a project's description, a comment. Selectable,
/// to copy from; clicking a link opens it.
class RichTextView extends StatefulWidget {
  const RichTextView({
    super.key,
    required this.markdown,
    this.fontSize = 13,
    this.selectable = true,
    this.maxLines,
  });
  final String markdown;
  final double fontSize;

  /// At most this many lines, the last cut off with an ellipsis; only
  /// when not [selectable] (a tile that opens the whole of it).
  final int? maxLines;

  /// False for text that can't be selected (nor its links clicked): the
  /// pointer goes through to what's under it, a tile that opens on click.
  final bool selectable;

  @override
  State<RichTextView> createState() => _RichTextViewState();
}

class _RichTextViewState extends State<RichTextView> {
  late RichTextController _c = RichTextController.fromMarkdown(widget.markdown);

  @override
  void didUpdateWidget(RichTextView old) {
    super.didUpdateWidget(old);
    if (widget.markdown != old.markdown) {
      final previous = _c;
      _c = RichTextController.fromMarkdown(widget.markdown);
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// A click: the cursor has moved to where it landed. On a link (and not
  /// selecting), open it.
  void _tapped() {
    if (_c.clickedLink?.url case final url? when url.isNotEmpty) openLink(url);
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: widget.fontSize,
      color: context.colors.text,
    );
    if (!widget.selectable && widget.maxLines != null) {
      // Drawn as plain text, which can stop after a line (a text field
      // can't), with the editor's own styling.
      return _ClampedText(
        text: _c.buildTextSpan(
          context: context,
          style: style,
          withComposing: false,
        ),
        more: TextSpan(
          text: '…',
          style: style.copyWith(
            color: context.colors.mutedText,
            fontWeight: FontWeight.w600,
          ),
        ),
        maxLines: widget.maxLines!,
        textScaler: MediaQuery.textScalerOf(context),
      );
    }
    return IgnorePointer(
      ignoring: !widget.selectable,
      child: CodeBlockBackdrop(
        controller: _c,
        child: TextField(
          controller: _c,
          readOnly: true,
          maxLines: null,
          // Never scrolls (or bounces) on its own: a swipe scrolls the page.
          scrollPhysics: const NeverScrollableScrollPhysics(),
          style: style,
          decoration: const InputDecoration.collapsed(hintText: null),
          onTap: _tapped,
        ),
      ),
    );
  }
}

/// [text] cut off after [maxLines], the last line ending in "…"; when
/// there's more, a line of [more] (another "…") under it, so it's plain
/// the rest isn't shown. Measured without a [LayoutBuilder], so it sits
/// in rows that size to their content ([IntrinsicHeight]).
class _ClampedText extends LeafRenderObjectWidget {
  const _ClampedText({
    required this.text,
    required this.more,
    required this.maxLines,
    required this.textScaler,
  });
  final InlineSpan text;
  final TextSpan more;
  final int maxLines;
  final TextScaler textScaler;

  @override
  _RenderClampedText createRenderObject(BuildContext context) =>
      _RenderClampedText(text, more, maxLines, textScaler);

  @override
  void updateRenderObject(BuildContext context, _RenderClampedText r) => r
    ..text = text
    ..more = more
    ..maxLines = maxLines
    ..textScaler = textScaler;
}

class _RenderClampedText extends RenderBox {
  _RenderClampedText(
    InlineSpan text,
    TextSpan more,
    int maxLines,
    TextScaler textScaler,
  ) : _text = TextPainter(
        text: text,
        maxLines: maxLines,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      ),
      _more = TextPainter(
        text: more,
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      );

  final TextPainter _text, _more;

  set text(InlineSpan value) {
    if (_text.text == value) return;
    _text.text = value;
    markNeedsLayout();
  }

  set more(TextSpan value) {
    if (_more.text == value) return;
    _more.text = value;
    markNeedsLayout();
  }

  set maxLines(int value) {
    if (_text.maxLines == value) return;
    _text.maxLines = value;
    markNeedsLayout();
  }

  set textScaler(TextScaler value) {
    if (_text.textScaler == value) return;
    _text.textScaler = value;
    _more.textScaler = value;
    markNeedsLayout();
  }

  /// Laid out at [width]: its height, with the "…" line when cut off.
  double _layout(double width) {
    _text.layout(maxWidth: width);
    if (!_text.didExceedMaxLines) return _text.height;
    _more.layout(maxWidth: width);
    return _text.height + _more.height;
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    _text.layout();
    return _text.minIntrinsicWidth;
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    _text.layout();
    return _text.maxIntrinsicWidth;
  }

  @override
  double computeMinIntrinsicHeight(double width) => _layout(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _layout(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    Size(constraints.maxWidth, _layout(constraints.maxWidth)),
  );

  @override
  void performLayout() {
    size = constraints.constrain(
      Size(constraints.maxWidth, _layout(constraints.maxWidth)),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // Measuring at another width (intrinsics) may have come since.
    _layout(size.width);
    _text.paint(context.canvas, offset);
    if (_text.didExceedMaxLines) {
      _more.paint(context.canvas, offset + Offset(0, _text.height));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _more.dispose();
    super.dispose();
  }
}

/// Opens [url] in the browser (or whatever handles it).
Future<void> openLink(String url) async {
  final uri = Uri.tryParse(url);
  if (uri != null) await launchUrl(uri);
}

/// An address as typed, made openable: "example.com" → "https://example.com".
String normalizeUrl(String input) {
  final url = input.trim();
  if (url.isEmpty) return url;
  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(url);
  return hasScheme ? url : 'https://$url';
}

/// A line between the toolbar's groups, in the input fields' border
/// color.
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    color: context.colors.formBorder,
  );
}

/// The text size picker: Paragraph, or Heading 1 to 3, each shown at its
/// size in the menu.
class _HeadingMenu extends StatelessWidget {
  const _HeadingMenu({
    required this.level,
    required this.onPicked,
    required this.onOpen,
    required this.onClose,
  });
  final int level;
  final ValueChanged<int> onPicked;
  final VoidCallback onOpen, onClose;

  static String nameOf(int level) =>
      level == 0 ? 'Paragraph' : 'Heading $level';

  @override
  Widget build(BuildContext context) {
    final text = context.colors.text;
    return MenuAnchor(
      onOpen: onOpen,
      onClose: onClose,
      menuChildren: [
        for (var l = 0; l <= maxHeading; l++)
          // Part of the field too: picking doesn't unfocus it.
          TextFieldTapRegion(
            child: MenuItemButton(
              onPressed: () => onPicked(l),
              trailingIcon: l == level
                  ? Icon(Symbols.check, size: 16, color: text)
                  : const SizedBox(width: 16),
              child: Text(
                nameOf(l),
                style: TextStyle(
                  fontSize: 13 * headingScale[l],
                  fontWeight: l > 0 ? FontWeight.w600 : null,
                  color: text,
                ),
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => SizedBox(
        height: 26,
        child: TextButton(
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          style: TextButton.styleFrom(
            foregroundColor: text,
            shape: formShape,
            padding: const EdgeInsets.only(left: 8, right: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              // As wide as the widest name, so the toolbar doesn't shift.
              Stack(
                children: [
                  for (var l = 0; l <= maxHeading; l++)
                    Visibility(
                      visible: l == level,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: Text(
                        nameOf(l),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                ],
              ),
              const Icon(Symbols.expand_more, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    this.icon,
    this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  }) : assert((icon == null) != (glyph == null));
  final IconData? icon;

  /// A drawn icon, in place of [icon].
  final Widget? glyph;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 26,
    child: IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      iconSize: 18,
      // On: a filled square, like a hovered button.
      style: active
          ? IconButton.styleFrom(backgroundColor: context.colors.hoverStrong)
          : null,
      icon: glyph ?? Icon(icon),
    ),
  );
}

/// The numbered list button's icon: the bulleted list's three lines
/// with a "1" where the dots are. Symbols' own numbered list squeezes
/// "1 2 3" into a sliver too thin to read at toolbar size.
class _NumberedListIcon extends StatelessWidget {
  const _NumberedListIcon();

  /// On the icons' 24-unit grid: the dots end here, the lines start after.
  static const _linesFrom = 6.5;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = theme.size ?? 24;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          // Just the lines of the bulleted list icon, so they match it.
          Positioned.fill(
            child: ClipRect(
              clipper: _FromLeft(size * _linesFrom / 24),
              child: Icon(Symbols.format_list_bulleted, size: size),
            ),
          ),
          Positioned(
            left: 0,
            // Up 1px: centered, it looks low.
            top: -1,
            bottom: 1,
            width: size * _linesFrom / 24,
            child: Center(
              child: Text(
                '1',
                style: TextStyle(
                  fontSize: size * 0.8,
                  height: 1,
                  // Light, so its stroke matches the lines'.
                  fontWeight: FontWeight.w300,
                  color: theme.color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clips off everything left of [left].
class _FromLeft extends CustomClipper<Rect> {
  const _FromLeft(this.left);
  final double left;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(left, 0, size.width, size.height);

  @override
  bool shouldReclip(_FromLeft old) => old.left != left;
}

sealed class _LinkResult {
  const _LinkResult();
}

final class _LinkSet extends _LinkResult {
  const _LinkSet(this.url);
  final String url;
}

final class _LinkRemoved extends _LinkResult {
  const _LinkRemoved();
}

/// Asks for a link's address; Remove when editing one.
class _LinkDialog extends StatefulWidget {
  const _LinkDialog({this.url});
  final String? url;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _input = AppTextController(text: widget.url);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _save() {
    final url = normalizeUrl(_input.text);
    Navigator.pop(context, url.isEmpty ? null : _LinkSet(url));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.colors.surface,
      shape: formShape,
      title: Text(widget.url == null ? 'Add link' : 'Edit link'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _input,
          autofocus: true,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: 'https://',
            hintStyle: TextStyle(color: context.colors.placeholder),
            enabledBorder: context.colors.fieldBorder,
            border: context.colors.fieldBorder,
          ),
          onSubmitted: (_) => _save(),
        ),
      ),
      actions: [
        if (widget.url != null)
          TextButton(
            onPressed: () => Navigator.pop(context, const _LinkRemoved()),
            child: const Text('Remove'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ListenableBuilder(
          listenable: _input,
          builder: (context, _) => FilledButton(
            onPressed: _input.text.trim().isEmpty ? null : _save,
            child: const Text('Save'),
          ),
        ),
      ],
    );
  }
}

/// Its child with [top] more room above it; a negative [top] moves the
/// child up over what's above (its top edge then overhangs), the space it
/// takes shrinking by as much. Unlike [Padding], which can't go below 0.
class _TopInset extends SingleChildRenderObjectWidget {
  const _TopInset({required this.top, super.child});
  final double top;

  @override
  _RenderTopInset createRenderObject(BuildContext context) =>
      _RenderTopInset(top);

  @override
  void updateRenderObject(BuildContext context, _RenderTopInset r) =>
      r.top = top;
}

class _RenderTopInset extends RenderShiftedBox {
  _RenderTopInset(this._top) : super(null);

  double _top;
  set top(double v) {
    if (v == _top) return;
    _top = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.loosen(), parentUsesSize: true);
    (child.parentData! as BoxParentData).offset = Offset(0, _top);
    size = constraints.constrain(
      Size(child.size.width, math.max(0, child.size.height + _top)),
    );
  }
}

/// Draws a box behind each code block of [controller]'s text, in the text
/// field under it ([child]): the field's full width (a little past it on
/// each side), from the block's first line to its last. In its top right
/// corner, the block's language: a menu to pick it from, or with
/// [onPicked] null (read only) just its name.
class CodeBlockBackdrop extends StatefulWidget {
  const CodeBlockBackdrop({
    super.key,
    required this.controller,
    required this.child,
    this.onPicked,
    this.onMenu,
  });
  final RichTextController controller;
  final Widget child;

  /// After a language is picked (to focus the text again); null when read
  /// only.
  final VoidCallback? onPicked;

  /// The language menu opening (true) and closing (false).
  final ValueChanged<bool>? onMenu;

  @override
  State<CodeBlockBackdrop> createState() => _CodeBlockBackdropState();
}

class _CodeBlockBackdropState extends State<CodeBlockBackdrop> {
  /// Each block and its box, as last painted.
  final _boxes = ValueNotifier<List<(CodeBlock, Rect)>>(const []);

  @override
  void dispose() {
    _boxes.dispose();
    super.dispose();
  }

  void _laidOut(List<(CodeBlock, Rect)> boxes) {
    if (mounted) _boxes.value = boxes;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _boxes,
    child: _CodeBoxes(
      controller: widget.controller,
      onLaidOut: _laidOut,
      child: widget.child,
    ),
    builder: (context, boxes, field) => Stack(
      clipBehavior: Clip.none,
      children: [
        field!,
        for (final (block, box) in boxes)
          if (widget.onPicked != null || block.language != null)
            Positioned(
              top: box.top + 3,
              left: box.left,
              width: box.width,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: _LanguageMenu(
                    language: block.language,
                    onOpen: () => widget.onMenu?.call(true),
                    onClose: () => widget.onMenu?.call(false),
                    onPicked: widget.onPicked == null
                        ? null
                        : (language) {
                            widget.controller.setCodeLanguage(
                              block.first,
                              language,
                            );
                            widget.onPicked!();
                          },
                  ),
                ),
              ),
            ),
      ],
    ),
  );
}

/// A code block's language, top right in its box: Plain text or one of
/// [codeLanguages], picked from a menu (just the name when read only).
class _LanguageMenu extends StatelessWidget {
  const _LanguageMenu({
    required this.language,
    required this.onPicked,
    required this.onOpen,
    required this.onClose,
  });
  final int? language;
  final ValueChanged<int?>? onPicked;
  final VoidCallback onOpen, onClose;

  static String nameOf(int? language) =>
      language == null ? 'Plain text' : codeLanguages[language].name;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const label = TextStyle(fontSize: 11, fontWeight: FontWeight.w400);
    final pick = onPicked;
    if (pick == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Text(
          nameOf(language),
          style: label.copyWith(color: colors.mutedText),
        ),
      );
    }
    return TextFieldTapRegion(
      child: MenuAnchor(
        onOpen: onOpen,
        onClose: onClose,
        menuChildren: [
          for (final l in <int?>[
            null,
            ...codeLanguages.indexed.map((e) => e.$1),
          ])
            // Part of the field too: picking doesn't unfocus it.
            TextFieldTapRegion(
              child: MenuItemButton(
                onPressed: () => pick(l),
                // Compact: ten languages and Plain text in a short list.
                style: MenuItemButton.styleFrom(
                  minimumSize: const Size(0, 26),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                trailingIcon: l == language
                    ? Icon(Symbols.check, size: 14, color: colors.text)
                    : const SizedBox(width: 14),
                child: Text(
                  nameOf(l),
                  style: TextStyle(fontSize: 12, color: colors.text),
                ),
              ),
            ),
        ],
        builder: (context, menu, _) => SizedBox(
          height: 22,
          child: TextButton(
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            style: TextButton.styleFrom(
              foregroundColor: colors.mutedText,
              shape: formShape,
              padding: const EdgeInsets.only(left: 6, right: 2),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              splashFactory: NoSplash.splashFactory,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 1,
              children: [
                Text(nameOf(language), style: label),
                const Icon(Symbols.expand_more, size: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the code blocks' boxes behind the text field under it, worked
/// out as it paints from where the field laid the lines out, and reports
/// them ([onLaidOut]) when they move.
class _CodeBoxes extends SingleChildRenderObjectWidget {
  const _CodeBoxes({
    required this.controller,
    required this.onLaidOut,
    required super.child,
  });
  final RichTextController controller;
  final ValueChanged<List<(CodeBlock, Rect)>> onLaidOut;

  @override
  _RenderCodeBoxes createRenderObject(BuildContext context) => _RenderCodeBoxes(
    controller,
    _boxColor(context),
    _numberColor(context),
    onLaidOut,
  )..lineColor = _lineColor(context);

  /// The card shade; a darker one on a light background, so the block
  /// stands off the text around it.
  static Color _boxColor(BuildContext context) {
    final colors = context.colors;
    return colors.isLight ? colors.column : colors.card;
  }

  /// The line between the numbers and the code: the card border, or on a
  /// light background (where the box is darker) the box's shade a quarter
  /// of the way to the text's, so it still shows.
  static Color _lineColor(BuildContext context) {
    final colors = context.colors;
    return colors.isLight
        ? Color.lerp(colors.column, colors.text, 0.25)!
        : colors.cardBorder;
  }

  static Color _numberColor(BuildContext context) => context.colors.mutedText;

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCodeBoxes renderObject,
  ) => renderObject
    ..controller = controller
    ..color = _boxColor(context)
    ..numberColor = _numberColor(context)
    ..lineColor = _lineColor(context)
    ..onLaidOut = onLaidOut
    // Rebuilt as the field's padding animates: the text moves.
    ..markNeedsPaint();
}

class _RenderCodeBoxes extends RenderProxyBox {
  _RenderCodeBoxes(
    this._controller,
    this._color,
    this._numberColor,
    this.onLaidOut,
  ) {
    _controller.addListener(markNeedsPaint);
  }

  ValueChanged<List<(CodeBlock, Rect)>> onLaidOut;

  RichTextController _controller;
  set controller(RichTextController c) {
    if (identical(c, _controller)) return;
    _controller.removeListener(markNeedsPaint);
    _controller = c..addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Color _color;
  set color(Color c) {
    if (c == _color) return;
    _color = c;
    markNeedsPaint();
  }

  /// The line between the numbers and the code.
  Color _lineColor = Colors.transparent;
  set lineColor(Color c) {
    if (c == _lineColor) return;
    _lineColor = c;
    markNeedsPaint();
  }

  Color _numberColor;
  set numberColor(Color c) {
    if (c == _numberColor) return;
    _numberColor = c;
    _clearNumbers();
    markNeedsPaint();
  }

  /// Laid out line numbers, by number (for [_numbersSize]).
  final _numbers = <int, TextPainter>{};
  double? _numbersSize;

  void _clearNumbers() {
    for (final p in _numbers.values) {
      p.dispose();
    }
    _numbers.clear();
  }

  TextPainter _number(int n, double size) {
    if (size != _numbersSize) {
      _clearNumbers();
      _numbersSize = size;
    }
    return _numbers[n] ??= TextPainter(
      text: TextSpan(
        text: '$n',
        style: TextStyle(
          fontFamily: codeFontFamily,
          fontSize: size,
          color: _numberColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// How far the box reaches above the first line and below the last
  /// (its sides line up with the text).
  static const _above = 6.0;

  RenderEditable? _editable;

  /// What was last reported.
  List<(CodeBlock, Rect)> _reported = const [];

  RenderEditable? _findEditable() {
    if (_editable case final e? when e.attached) return e;
    RenderEditable? found;
    void visit(RenderObject o) {
      if (found != null) return;
      if (o is RenderEditable) {
        found = o;
      } else {
        o.visitChildren(visit);
      }
    }

    if (child case final c?) visit(c);
    return _editable = found;
  }

  @override
  void detach() {
    _editable = null;
    super.detach();
  }

  @override
  void dispose() {
    _controller.removeListener(markNeedsPaint);
    _clearNumbers();
    super.dispose();
  }

  List<(CodeBlock, Rect)> _boxes() {
    final blocks = _controller.codeBlocks;
    final editable = blocks.isEmpty ? null : _findEditable();
    if (editable == null || !editable.hasSize) return const [];
    final length = _controller.text.length;
    final toHere = editable.getTransformTo(this);
    double middle(int at) => editable
        .getLocalRectForCaret(TextPosition(offset: math.min(at, length)))
        .center
        .dy;
    // The code's own line height, around the middle of the first and last
    // lines.
    final half =
        (editable.text?.style?.fontSize ?? 12) *
            codeScale *
            codeLineHeight /
            2 +
        _above;
    return [
      for (final block in blocks)
        (
          block,
          MatrixUtils.transformRect(
            toHere,
            Rect.fromLTRB(
              0,
              middle(block.first) - half,
              editable.size.width,
              middle(block.last) + half,
            ),
          ),
        ),
    ];
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final boxes = _boxes();
    final paint = Paint()..color = _color;
    for (final (_, box) in boxes) {
      // Square, and as wide as the text: it lines up with it.
      context.canvas.drawRect(box.shift(offset), paint);
    }
    if (boxes.isNotEmpty) {
      _paintGutterLines(context.canvas, offset, boxes);
      _paintNumbers(context.canvas, offset);
    }
    if (!_same(boxes, _reported)) {
      _reported = boxes;
      // Not while painting: the buttons over the boxes move next frame.
      SchedulerBinding.instance.addPostFrameCallback((_) => onLaidOut(boxes));
      SchedulerBinding.instance.ensureVisualUpdate();
    }
    super.paint(context, offset);
  }

  /// A line down each block, the box's full height, between its numbers
  /// and its code (halfway across the gap).
  void _paintGutterLines(
    Canvas canvas,
    Offset offset,
    List<(CodeBlock, Rect)> boxes,
  ) {
    final editable = _findEditable();
    if (editable == null) return;
    final gutter = CodeGutter(editable.text?.style?.fontSize ?? 12);
    final x = MatrixUtils.transformPoint(
      editable.getTransformTo(this),
      Offset((gutter.numbersEnd + gutter.codeStart) / 2, 0),
    ).dx;
    final line = Paint()
      ..color = _lineColor
      ..strokeWidth = 1;
    for (final (_, box) in boxes) {
      // On the pixel grid, so it's crisp.
      final at = x.roundToDouble() + 0.5;
      canvas.drawLine(
        Offset(at, box.top) + offset,
        Offset(at, box.bottom) + offset,
        line,
      );
    }
  }

  /// Each code line's number, 1 up in each block, right aligned in its
  /// gutter.
  void _paintNumbers(Canvas canvas, Offset offset) {
    final editable = _findEditable();
    if (editable == null) return;
    final text = _controller.text;
    final gutter = CodeGutter(editable.text?.style?.fontSize ?? 12);
    final toHere = editable.getTransformTo(this);
    for (final block in _controller.codeBlocks) {
      var n = 0;
      for (var line = block.first; ;) {
        n++;
        final number = _number(n, gutter.codeSize);
        final at = math.min(line + codePrefix.length, text.length);
        final middle = editable
            .getLocalRectForCaret(TextPosition(offset: at))
            .center
            .dy;
        final where = MatrixUtils.transformPoint(
          toHere,
          Offset(gutter.numbersEnd - number.width, middle - number.height / 2),
        );
        number.paint(canvas, where + offset);
        if (line >= block.last) break;
        line = text.indexOf('\n', line) + 1;
        if (line == 0) break;
      }
    }
  }

  static bool _same(List<(CodeBlock, Rect)> a, List<(CodeBlock, Rect)> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].$1 != b[i].$1 || a[i].$2 != b[i].$2) return false;
    }
    return true;
  }
}
