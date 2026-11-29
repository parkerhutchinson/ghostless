import 'package:codename/tasks/rich_text/rich_text_editor.dart';
import 'package:codename/tasks/rich_text/rich_text_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:codename/tasks/rich_text/code_highlight.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const b = MarkType.bold, i = MarkType.italic, l = MarkType.link;

  group('Markdown', () {
    test('plain text reads back as is', () {
      final m = RichTextModel.fromMarkdown('Call Ada\nthen ship it.');
      expect(m.text, 'Call Ada\nthen ship it.');
      expect(m.marks, isEmpty);
      expect(m.toMarkdown(), 'Call Ada\nthen ship it.');
    });

    test('bold, italic and links', () {
      final m = RichTextModel.fromMarkdown(
        'A **bold** and *italic* [link](https://x.com/a)',
      );
      expect(m.text, 'A bold and italic link');
      expect(m.marks, [
        const Mark(b, 2, 6),
        const Mark(i, 11, 17),
        const Mark(l, 18, 22, 'https://x.com/a'),
      ]);
    });

    test('lists read as prefixed lines', () {
      final m = RichTextModel.fromMarkdown('- one\n- two\n1. first\n2. second');
      expect(m.text, '• one\n• two\n1. first\n2. second');
      expect(m.toMarkdown(), '- one\n- two\n1. first\n2. second');
    });

    test('round-trips overlapping styles and styles inside links', () {
      final m = RichTextModel('bold both italic link', [
        const Mark(b, 0, 9),
        const Mark(i, 5, 16),
        const Mark(l, 17, 21, 'https://a.b/c d)'),
        const Mark(b, 17, 21),
      ]);
      final md = m.toMarkdown();
      final back = RichTextModel.fromMarkdown(md);
      expect(back.text, m.text, reason: md);
      expect(back.marks, m.marks, reason: md);
    });

    test('characters that mean formatting are escaped', () {
      final m = RichTextModel('2 * 3 = [6] \\ ok\n- not a list\n1. nor this');
      final back = RichTextModel.fromMarkdown(m.toMarkdown());
      expect(back.text, m.text);
      expect(back.marks, isEmpty);
    });

    test('a marker with no partner is a literal', () {
      final m = RichTextModel.fromMarkdown('5 * 3 and **half');
      expect(m.text, '5 * 3 and **half');
      expect(m.marks, isEmpty);
    });

    test('styles across lines are closed and reopened per line', () {
      final m = RichTextModel('one\ntwo', [const Mark(b, 0, 7)]);
      expect(m.toMarkdown(), '**one**\n**two**');
    });
  });

  group('editing', () {
    test('typing inside a mark grows it; at its edges, only with the '
        'style being typed', () {
      final m = RichTextModel('ab', [const Mark(b, 0, 2)]);
      m.replace(1, 1, 'x', style: {b});
      expect(m.marks, [const Mark(b, 0, 3)]);
      m.replace(3, 3, 'y', style: {b});
      expect(m.marks, [const Mark(b, 0, 4)]);
      m.replace(4, 4, 'z', style: {});
      expect(m.text, 'axbyz');
      expect(m.marks, [const Mark(b, 0, 4)]);
    });

    test('links don’t grow at their edges', () {
      final m = RichTextModel('go', [const Mark(l, 0, 2, 'u')]);
      m.replace(2, 2, '!', style: {});
      m.replace(0, 0, '>', style: {});
      expect(m.marks, [const Mark(l, 1, 3, 'u')]);
    });

    test('deleting shrinks and drops marks; the selection moves along', () {
      final m = RichTextModel('hello world', [
        const Mark(b, 0, 5),
        const Mark(i, 6, 11),
      ])..tracked = [11];
      m.replace(3, 8, '');
      expect(m.text, 'helrld');
      expect(m.marks, [const Mark(b, 0, 3), const Mark(i, 3, 6)]);
      expect(m.tracked, [6]);
    });

    test('toggling a style on and off', () {
      final m = RichTextModel('abcdef', [const Mark(b, 0, 3)]);
      m.toggleMark(b, 1, 5);
      expect(m.marks, [const Mark(b, 0, 5)]);
      m.toggleMark(b, 1, 3);
      expect(m.marks, [const Mark(b, 0, 1), const Mark(b, 3, 5)]);
      expect(m.covers(b, 3, 5), isTrue);
      expect(m.covers(b, 0, 2), isFalse);
    });

    test('typing continues the style before the cursor', () {
      final m = RichTextModel('ab cd', [const Mark(i, 0, 2)]);
      expect(m.stylesAt(2), {i});
      expect(m.stylesAt(3), isEmpty);
      expect(m.stylesAt(0), {i}, reason: 'the first character’s');
    });

    test('links are set, replaced and removed', () {
      final m = RichTextModel('see docs here');
      m.setLink(4, 8, 'https://a');
      expect(m.linkAt(6)?.url, 'https://a');
      m.setLink(4, 8, 'https://b');
      expect(m.marks, [const Mark(l, 4, 8, 'https://b')]);
      m.setLink(4, 8, null);
      expect(m.marks, isEmpty);
    });
  });

  group('lists', () {
    test('toggling makes each selected line an item, and back', () {
      final m = RichTextModel('one\ntwo\nthree')..tracked = [0, 7];
      m.toggleList(0, 7, ListKind.bullet);
      expect(m.text, '• one\n• two\nthree');
      expect(m.tracked, [2, 11], reason: 'the selection moves with it');
      m.toggleList(2, 11, ListKind.numbered);
      expect(m.text, '1. one\n2. two\nthree');
      m.toggleList(0, 0, ListKind.numbered);
      expect(m.text, 'one\n1. two\nthree', reason: 'just the caret’s line');
    });

    test('Return adds the next item; on an empty item it ends the list', () {
      final m = RichTextModel('1. one');
      m.replace(6, 6, '\n');
      m.afterNewline(6);
      expect(m.text, '1. one\n2. ');
      m.replace(10, 10, '\n');
      m.afterNewline(10);
      expect(m.text, '1. one\n');
    });

    test('Backspace just after a prefix takes the whole prefix off', () {
      final m = RichTextModel('x\n• item');
      expect(m.prefixBefore(4), (2, 4));
      expect(m.prefixBefore(5), isNull);
      expect(m.prefixBefore(1), isNull);
    });

    test('numbered runs are renumbered', () {
      final m = RichTextModel('3. a\n7. b\n\n5. c\nmore\n9. d');
      m.renumber();
      expect(
        m.text,
        '1. a\n2. b\n\n1. c\nmore\n2. d',
        reason: 'a blank line restarts; an item’s second line doesn’t',
      );
    });
  });

  group('paragraphs and line breaks', () {
    test('Return leaves a blank line between paragraphs', () {
      final m = RichTextModel('one')..tracked = [3];
      m.paragraph(3, 3);
      expect(m.text, 'one\n\n');
      expect(m.tracked, [5]);
      m.paragraph(5, 5);
      expect(m.text, 'one\n\n\n', reason: 'already a gap: one more line');
    });

    test('Return splits a paragraph; over a selection, replaces it', () {
      final m = RichTextModel('abcd')..tracked = [1];
      m.paragraph(1, 3);
      expect(m.text, 'a\n\nd');
      expect(m.tracked, [3]);
    });

    test('Shift-Return is one line break; in a list, the same item', () {
      final plain = RichTextModel('ab')..lineBreak(1, 1);
      expect(plain.text, 'a\nb');
      final item = RichTextModel('1. ab\n2. c')..lineBreak(4, 4);
      expect(item.text, '1. a\nb\n2. c', reason: 'numbering goes on');
    });

    test('Return in a list adds an item; on an empty one, ends the list '
        'with a gap', () {
      final m = RichTextModel('• one')..tracked = [5];
      m.paragraph(5, 5);
      expect(m.text, '• one\n• ');
      m.paragraph(m.tracked.first, m.tracked.first);
      expect(m.text, '• one\n\n');
      expect(m.tracked, [7]);
    });

    test('Return at the start of an item’s text keeps it an item', () {
      final m = RichTextModel('1. one')..tracked = [3];
      m.paragraph(3, 3);
      expect(m.text, '1. \n2. one');
    });

    test('paragraphs round-trip as Markdown blank lines', () {
      final m = RichTextModel.fromMarkdown('First\n\nSecond\nline');
      expect(m.text, 'First\n\nSecond\nline');
      expect(m.toMarkdown(), 'First\n\nSecond\nline');
    });
  });

  group('strikethrough', () {
    test('round-trips with other styles; a lone ~ stays literal', () {
      final m = RichTextModel.fromMarkdown('~~gone~~ and ***~~all~~***');
      expect(m.text, 'gone and all');
      expect(m.marks, [
        const Mark(MarkType.strike, 0, 4),
        const Mark(b, 9, 12),
        const Mark(i, 9, 12),
        const Mark(MarkType.strike, 9, 12),
      ]);
      expect(RichTextModel.fromMarkdown(m.toMarkdown()).marks, m.marks);
      final plain = RichTextModel('about ~5 or ~~x');
      expect(RichTextModel.fromMarkdown(plain.toMarkdown()).text, plain.text);
    });

    test('typing continues it', () {
      final m = RichTextModel('x', [const Mark(MarkType.strike, 0, 1)]);
      expect(m.stylesAt(1), {MarkType.strike});
    });
  });

  group('RichTextController', () {
    // Types [s] at the cursor, as the text field would.
    void type(RichTextController c, String s) {
      final at = c.selection.start;
      c.value = TextEditingValue(
        text: c.text.replaceRange(at, c.selection.end, s),
        selection: TextSelection.collapsed(offset: at + s.length),
      );
    }

    group('undo', () {
      var now = DateTime(2026);
      RichTextController make(String md) {
        final c = RichTextController.fromMarkdown(md, clock: () => now);
        return c..selection = TextSelection.collapsed(offset: c.text.length);
      }

      test('takes formatting back too, and redo puts it back', () {
        final c = make('Hello')
          ..selection = const TextSelection(baseOffset: 0, extentOffset: 5);
        c.toggle(b);
        c.setHeading(1);
        expect(c.toMarkdown(), '# **Hello**');
        c.undo();
        expect(c.toMarkdown(), '**Hello**');
        c.undo();
        expect(c.toMarkdown(), 'Hello');
        expect(
          c.selection,
          const TextSelection(baseOffset: 0, extentOffset: 5),
        );
        expect(c.canUndo, isFalse);
        c.redo();
        c.redo();
        expect(c.toMarkdown(), '# **Hello**');
      });

      test('a typing run is one step; a pause starts another', () {
        final c = make('');
        type(c, 'a');
        now = now.add(const Duration(milliseconds: 300));
        type(c, 'b');
        now = now.add(const Duration(seconds: 2));
        type(c, 'c');
        c.undo();
        expect(c.text, 'ab');
        c.undo();
        expect(c.text, '');
      });

      test('deleting bold text and undoing brings the bold back', () {
        final c = make('**bold** text');
        c.value = const TextEditingValue(
          text: ' text',
          selection: TextSelection.collapsed(offset: 0),
        );
        c.undo();
        expect(c.toMarkdown(), '**bold** text');
      });

      test('a new change clears redo', () {
        final c = make('x');
        type(c, 'y');
        c.undo();
        expect(c.canRedo, isTrue);
        c.toggleList(ListKind.bullet);
        expect(c.canRedo, isFalse);
      });
    });

    test('bold on with nothing selected applies to what’s typed', () {
      final c = RichTextController.fromMarkdown('Hi ')
        ..selection = const TextSelection.collapsed(offset: 3);
      c.toggle(b);
      expect(c.isActive(b), isTrue);
      type(c, 'there');
      c.toggle(b);
      type(c, '!');
      expect(c.toMarkdown(), 'Hi **there**!');
    });

    test('Return continues a list; Backspace after a prefix removes it', () {
      final c = RichTextController.fromMarkdown('- one')
        ..selection = const TextSelection.collapsed(offset: 5);
      type(c, '\n');
      expect(c.text, '• one\n• ');
      expect(c.selection.baseOffset, 8);
      c.value = TextEditingValue(
        text: '• one\n•',
        selection: const TextSelection.collapsed(offset: 7),
      );
      expect(c.text, '• one\n');
      expect(c.selection.baseOffset, 6);
    });

    test('a link wraps the selection, or is typed in at the cursor', () {
      final c = RichTextController.fromMarkdown('read the docs')
        ..selection = const TextSelection(baseOffset: 9, extentOffset: 13);
      c.setLink('https://d');
      expect(c.toMarkdown(), 'read the [docs](https://d)');
      c.selection = const TextSelection.collapsed(offset: 11);
      expect(c.currentLink?.url, 'https://d');
      c.setLink(null);
      expect(c.toMarkdown(), 'read the docs');
      c.selection = const TextSelection.collapsed(offset: 0);
      c.setLink('https://x');
      expect(c.toMarkdown(), '[https://x](https://x)read the docs');
    });

    test('a click opens a link only on its characters, not beside it', () {
      final c = RichTextController.fromMarkdown('a [link](https://x) b');
      TextSelection at(int o, [TextAffinity a = TextAffinity.downstream]) =>
          TextSelection.collapsed(offset: o, affinity: a);
      c.selection = at(4);
      expect(c.clickedLink?.url, 'https://x');
      // Just before it (the space's right half) and just after it.
      c.selection = at(2, TextAffinity.upstream);
      expect(c.clickedLink, isNull);
      c.selection = at(6);
      expect(c.clickedLink, isNull);
      // Its first character's left half, its last one's right half.
      c.selection = at(2);
      expect(c.clickedLink, isNotNull);
      c.selection = at(6, TextAffinity.upstream);
      expect(c.clickedLink, isNotNull);
      // A selection is for editing it.
      c.selection = const TextSelection(baseOffset: 2, extentOffset: 6);
      expect(c.clickedLink, isNull);
    });

    test('addresses without a scheme get https', () {
      expect(normalizeUrl(' example.com '), 'https://example.com');
      expect(normalizeUrl('mailto:a@b.c'), 'mailto:a@b.c');
    });
  });

  group('headings', () {
    test('read and write as # to ###', () {
      final m = RichTextModel.fromMarkdown('# Big\n## Mid\n### Small\nplain');
      expect(m.text, 'Big\nMid\nSmall\nplain');
      expect(m.headings, [1, 2, 3, 0]);
      expect(m.toMarkdown(), '# Big\n## Mid\n### Small\nplain');
    });

    test('nothing past ###; a plain line starting with # is escaped', () {
      expect(RichTextModel.fromMarkdown('#### four').headings, [0]);
      final m = RichTextModel('# not a heading\n## nor this');
      final back = RichTextModel.fromMarkdown(m.toMarkdown());
      expect(back.text, m.text);
      expect(back.headings, [0, 0]);
      // A heading's own text can start with "#".
      final h = RichTextModel('# hash', const [], [2]);
      final hb = RichTextModel.fromMarkdown(h.toMarkdown());
      expect(hb.text, '# hash');
      expect(hb.headings, [2]);
    });

    test('set over the selected lines; a list item stops being one', () {
      final m = RichTextModel('• one\n• two\nthree');
      m.setHeading(2, 8, 2);
      expect(m.text, 'one\ntwo\nthree');
      expect(m.headings, [2, 2, 0]);
      expect(m.headingAt(0), 2);
      m.setHeading(4, 4, 0);
      expect(m.headings, [2, 0, 0]);
    });

    test('making a list takes the heading off', () {
      final m = RichTextModel('Title\nbody', const [], [1, 0]);
      m.toggleList(0, 0, ListKind.bullet);
      expect(m.text, '• Title\nbody');
      expect(m.headings, [0, 0]);
    });

    test('Return at the end of a heading starts plain text', () {
      final m = RichTextModel('Title', const [], [1]);
      m.paragraph(5, 5);
      expect(m.text, 'Title\n\n');
      expect(m.headings, [1, 0, 0]);
    });

    test('Return at the start of a heading moves it down with its text', () {
      final m = RichTextModel('Title', const [], [1]);
      m.replace(0, 0, '\n');
      expect(m.headings, [0, 1]);
    });

    test('joining lines keeps the first one\'s level', () {
      final m = RichTextModel('Title\nbody', const [], [1, 0]);
      m.replace(5, 6, '');
      expect(m.text, 'Titlebody');
      expect(m.headings, [1]);
      // Whole lines taken out: the next one keeps its own.
      final n = RichTextModel('gone\nTitle', const [], [0, 2]);
      n.replace(0, 5, '');
      expect(n.headings, [2]);
    });

    test('a pasted line break splits off plain lines', () {
      final m = RichTextModel('Title', const [], [3]);
      m.replace(2, 2, 'a\nb\nc');
      expect(m.text, 'Tia\nb\nctle');
      expect(m.headings, [3, 0, 0]);
    });
  });

  group('code blocks', () {
    // Each code line starts with the prefix its number is drawn in.
    const p = codePrefix;

    /// [lines] as a code block of [language], prefixed as the editor has
    /// them.
    RichTextModel code(List<String> lines, [int level = codeLine]) =>
        RichTextModel(lines.map((l) => '$p$l').join('\n'), const [], [
          for (final _ in lines) level,
        ]);

    test('read and write as fenced lines, taken as they are', () {
      const md =
          'before\n\n```\nfinal a = **b**;\n\n- not a list\n```\n\nafter';
      final m = RichTextModel.fromMarkdown(md);
      expect(
        m.text,
        'before\n\n${p}final a = **b**;\n$p\n$p- not a list\n\nafter',
      );
      expect(m.headings, [0, 0, codeLine, codeLine, codeLine, 0, 0]);
      expect(m.marks, isEmpty);
      expect(m.toMarkdown(), md);
    });

    test('an unknown language is dropped; an empty block keeps one line', () {
      final m = RichTextModel.fromMarkdown('```cobol\nx\n```');
      expect(m.text, '${p}x');
      expect(m.toMarkdown(), '```\nx\n```');
      final e = RichTextModel.fromMarkdown('```\n```');
      expect(e.text, p);
      expect(e.headings, [codeLine]);
      expect(e.toMarkdown(), '```\n\n```');
    });

    test('an unclosed fence runs to the end', () {
      final m = RichTextModel.fromMarkdown('a\n```\nb\nc');
      expect(m.text, 'a\n${p}b\n${p}c');
      expect(m.headings, [0, codeLine, codeLine]);
    });

    test('a fence inside code is longer than any backticks in it', () {
      final m = code(['```']);
      expect(m.toMarkdown(), '````\n```\n````');
      expect(RichTextModel.fromMarkdown(m.toMarkdown()).text, '$p```');
      // A plain line of backticks is escaped.
      final plain = RichTextModel('```');
      final back = RichTextModel.fromMarkdown(plain.toMarkdown());
      expect(back.text, '```');
      expect(back.headings, [0]);
    });

    test('toggling puts the prefix on, takes list prefixes and marks off', () {
      final m = RichTextModel('• one\ntwo', const [Mark(MarkType.bold, 6, 9)]);
      m.toggleCode(0, 8);
      expect(m.text, '${p}one\n${p}two');
      expect(m.headings, [codeLine, codeLine]);
      expect(m.marks, isEmpty);
      expect(m.isCode(5), isTrue);
      m.toggleCode(0, 0);
      expect(m.text, 'one\n${p}two');
      expect(m.headings, [0, codeLine]);
    });

    test('Return makes the next line of code; on an empty last line, out', () {
      final m = code(['a']);
      m.tracked = [2];
      m.paragraph(2, 2);
      expect(m.text, '${p}a\n$p');
      expect(m.headings, [codeLine, codeLine]);
      // The cursor goes past the new line's prefix.
      expect(m.tracked, [4]);
      m.paragraph(4, 4);
      expect(m.text, '${p}a\n');
      expect(m.headings, [codeLine, 0]);
    });

    test('Backspace at a line\'s start joins it up, or leaves the block', () {
      final m = code(['a', 'b']);
      expect(m.codeBackspace(4), isTrue);
      expect(m.text, '${p}ab');
      expect(m.codeBackspace(1), isTrue);
      expect(m.text, 'ab');
      expect(m.headings, [0]);
      expect(m.codeBackspace(1), isFalse);
    });

    test('a pasted line break stays in the code, prefixed', () {
      final m = code(['ab']);
      m.replace(2, 2, 'x\ny');
      m.renumber();
      expect(m.text, '${p}ax\n${p}yb');
      expect(m.headings, [codeLine, codeLine]);
    });

    test('list and numbering rules leave code alone', () {
      final m = RichTextModel('1. a\n${p}1. b\n1. c', const [], [
        0,
        codeLine,
        0,
      ]);
      m.renumber();
      expect(m.text, '1. a\n${p}1. b\n1. c');
      m.replace(10, 10, '\n');
      m.afterNewline(10);
      m.renumber();
      expect(m.text, '1. a\n${p}1. b\n$p\n1. c');
      expect(m.prefixBefore(9), isNull);
    });

    test('a block\'s language is read, written and set for all of it', () {
      final ts = codeLanguages.indexWhere((l) => l.id == 'typescript');
      final m = RichTextModel.fromMarkdown('```ts\na\nb\n```');
      expect(m.codeLanguageAt(3), ts);
      expect(m.toMarkdown(), '```typescript\na\nb\n```');
      final cs = codeLanguages.indexWhere((l) => l.name == 'C#');
      m.setCodeLanguage(0, cs);
      expect([m.codeLanguageAt(0), m.codeLanguageAt(3)], [cs, cs]);
      expect(m.toMarkdown(), '```csharp\na\nb\n```');
      m.setCodeLanguage(0, null);
      expect(m.toMarkdown(), '```\na\nb\n```');
    });

    test('new lines keep the block\'s language; blocks don\'t merge', () {
      final m = RichTextModel.fromMarkdown('```python\na\n```\n```go\nb\n```');
      expect(m.text, '${p}a\n${p}b');
      m.paragraph(2, 2);
      expect(m.toMarkdown(), '```python\na\n\n```\n```go\nb\n```');
    });

    test('a comment keeps code as plain text', () {
      final m = RichTextModel.fromMarkdown('```\nx\n```')..clearCode();
      expect(m.text, 'x');
      expect(m.headings, [0]);
    });

    test('Tab indents at the cursor, or each selected line; Shift-Tab out', () {
      final m = code(['a', 'b']);
      m.tracked = [2];
      m.indentCode(2, 2, outdent: false);
      expect(m.text, '${p}a  \n${p}b');
      expect(m.tracked, [4]);
      m.indentCode(1, 7, outdent: false);
      expect(m.text, '$p  a  \n$p  b');
      m.indentCode(1, 1, outdent: true);
      expect(m.text, '${p}a  \n$p  b');
      // Never past the code's start.
      m.indentCode(1, 1, outdent: true);
      expect(m.text, '${p}a  \n$p  b');
      // Not in plain text.
      final plain = RichTextModel('a');
      plain.indentCode(0, 0, outdent: false);
      expect(plain.text, 'a');
    });

    test('highlighting colors keywords, strings and comments', () {
      final ts = codeLanguages.indexWhere((l) => l.id == 'typescript');
      const src = 'const a: string = "hi"; // note';
      final tokens = highlightCode(src, ts);
      CodeKind? at(String part) {
        final i = src.indexOf(part);
        return tokens.where((t) => t.start <= i && i < t.end).firstOrNull?.kind;
      }

      expect(at('const'), CodeKind.keyword);
      expect(at('"hi"'), CodeKind.string);
      expect(at('// note'), CodeKind.comment);
      expect(at(' = '), isNull);
      final dart = codeLanguages.indexWhere((l) => l.name == 'Dart');
      final dartTokens = highlightCode('final x = 1;', dart);
      expect(dartTokens.first, (start: 0, end: 5, kind: CodeKind.keyword));
    });
  });
}
