import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pooldeck/data/models/server_profile.dart';
import 'package:pooldeck/data/models/truenas_dtos.dart';
import 'package:pooldeck/data/repositories/session_repository.dart';
import 'package:pooldeck/data/services/os_bridge/secure_vault_service.dart';
import 'package:pooldeck/data/services/os_bridge/smb_mounter_service.dart';
import 'package:pooldeck/data/services/transport/endpoint_resolver.dart';
import 'package:pooldeck/data/services/transport/truenas_rpc_client.dart';
import 'package:pooldeck/domain/models/pooldeck_markdown_parser.dart';
import 'package:pooldeck/domain/use_cases/curated_apps_use_case.dart';
import 'package:pooldeck/l10n/generated/app_localizations.dart';
import 'package:pooldeck/l10n/generated/app_localizations_en.dart';
import 'package:pooldeck/ui/apps/installed_app_card.dart';
import 'package:pooldeck/ui/core/controllers/pooldeck_action_runner.dart';
import 'package:pooldeck/ui/core/theme/app_theme.dart';
import 'package:pooldeck/ui/core/widgets/pooldeck_markdown_view.dart';
import 'package:pooldeck/ui/ops/system_update_status_sheet.dart';
import 'package:pooldeck/ui/shared_view_models/app_preferences_view_model.dart';
import 'package:pooldeck/ui/shared_view_models/dashboard_view_model.dart';
import 'package:pooldeck/ui/storage/space_file_browser_sheet.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../fakes/strict_demo_server.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _RecordingOsBridge extends OsBridgeService {
  _RecordingOsBridge();

  final List<Uri> openedUris = <Uri>[];

  @override
  Future<bool> openNativeWebUi(Uri url) async {
    openedUris.add(url);
    return true;
  }
}

String _plainTextOfInlines(List<MdInline> inlines) {
  final buf = StringBuffer();
  for (final inline in inlines) {
    switch (inline) {
      case MdTextInline(:final text):
        buf.write(text);
      case MdCodeInline(:final code):
        buf.write(code);
      case MdStyledInline(:final children):
        buf.write(_plainTextOfInlines(children));
      case MdLinkInline(:final label):
        buf.write(_plainTextOfInlines(label));
    }
  }
  return buf.toString();
}

String _plainTextOfBlocks(List<MarkdownBlock> blocks) {
  final buf = StringBuffer();
  for (final block in blocks) {
    switch (block) {
      case MdHeadingBlock(:final inlines):
      case MdParagraphBlock(:final inlines):
        buf.writeln(_plainTextOfInlines(inlines));
      case MdCodeBlock(:final code):
        buf.writeln(code);
      case MdListBlock(:final items):
        for (final item in items) {
          buf.write(_plainTextOfBlocks(item.blocks));
        }
      case MdQuoteBlock(blocks: final inner):
        buf.write(_plainTextOfBlocks(inner));
      case MdTableBlock(:final headers, :final rows):
        for (final h in headers) {
          buf.write('${_plainTextOfInlines(h)} ');
        }
        for (final r in rows) {
          for (final c in r) {
            buf.write('${_plainTextOfInlines(c)} ');
          }
        }
      case MdDividerBlock():
        break;
    }
  }
  return buf.toString();
}

List<MdLinkInline> _collectLinks(List<MarkdownBlock> blocks) {
  final out = <MdLinkInline>[];
  void walkInlines(List<MdInline> inlines) {
    for (final inline in inlines) {
      switch (inline) {
        case MdLinkInline():
          out.add(inline);
          walkInlines(inline.label);
        case MdStyledInline(:final children):
          walkInlines(children);
        case MdTextInline():
        case MdCodeInline():
          break;
      }
    }
  }

  for (final block in blocks) {
    switch (block) {
      case MdHeadingBlock(:final inlines):
      case MdParagraphBlock(:final inlines):
        walkInlines(inlines);
      case MdListBlock(:final items):
        for (final item in items) {
          out.addAll(_collectLinks(item.blocks));
        }
      case MdQuoteBlock(blocks: final inner):
        out.addAll(_collectLinks(inner));
      case MdTableBlock(:final headers, :final rows):
        for (final h in headers) {
          walkInlines(h);
        }
        for (final r in rows) {
          for (final c in r) {
            walkInlines(c);
          }
        }
      case MdCodeBlock():
      case MdDividerBlock():
        break;
    }
  }
  return out;
}

Widget _wrapMarkdownApp({
  required Widget child,
  ThemeData? theme,
  Locale locale = const Locale('en'),
  List<SingleChildWidget> providers = const [],
}) {
  final app = MaterialApp(
    locale: locale,
    theme: theme ?? PoolDeckTheme.light(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (ctx, w) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(disableAnimations: true),
      child: w ?? const SizedBox.shrink(),
    ),
    home: Scaffold(body: child),
  );
  if (providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

Future<void> _tapLinkSubstring(
  WidgetTester tester,
  Finder textFinder,
  String substring,
) async {
  await tester.ensureVisible(textFinder);
  await tester.pumpAndSettle();
  final richTextFinder = find.descendant(
    of: textFinder,
    matching: find.byType(RichText),
  );
  final renderParagraph = tester.renderObject<RenderParagraph>(
    richTextFinder.evaluate().isNotEmpty ? richTextFinder.first : textFinder,
  );
  final plain = renderParagraph.text.toPlainText();
  final start = plain.indexOf(substring);
  expect(
    start,
    greaterThanOrEqualTo(0),
    reason: 'Expected "$substring" inside "$plain"',
  );
  final boxes = renderParagraph.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + substring.length),
  );
  expect(boxes, isNotEmpty);
  final globalCenter = renderParagraph.localToGlobal(boxes.first.toRect().center);
  await tester.tapAt(globalCenter);
  await tester.pumpAndSettle();
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  int maxTicks = 60,
}) async {
  for (var i = 0; i < maxTicks; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (predicate()) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _LoopbackHttpOverrides();
  });

  group('PoolDeckMarkdownParser — CommonMark + GFM AST Adapter', () {
    test('handles empty, whitespace, headings H1-H6, #1234 non-heading, and CRLF', () {
      final emptyDoc = PoolDeckMarkdownParser.parse('   \r\n\t  ');
      expect(emptyDoc.blocks, isEmpty);
      expect(emptyDoc.isTruncated, isFalse);

      const sample = '# H1\r\n## H2\r\n### H3\r\n#### H4\r\n##### H5\r\n###### H6\r\n\r\n#1234 is an issue number';
      final doc = PoolDeckMarkdownParser.parse(sample);
      expect(doc.isTruncated, isFalse);
      expect(doc.blocks.length, 7);
      for (var i = 0; i < 6; i++) {
        final heading = doc.blocks[i] as MdHeadingBlock;
        expect(heading.level, i + 1);
        expect(_plainTextOfInlines(heading.inlines), 'H${i + 1}');
      }
      final para = doc.blocks[6] as MdParagraphBlock;
      expect(_plainTextOfInlines(para.inlines), '#1234 is an issue number');
    });

    test('preserves CommonMark flanking underscores/globs, entities, and strips trailing newline from code blocks', () {
      const md = '''
Preserve pool_dataset_query, ui_httpsport, and *.log literally.

Entities: A & B, a < b, &amp;, and inline `&amp;`.

Formatting: **bold**, *italic*, ~~strike~~.

```yaml
services:
  app:
    image: nginx:1.27
```

    indented_code_line
''';
      final doc = PoolDeckMarkdownParser.parse(md);
      expect(doc.isTruncated, isFalse);

      final p0 = doc.blocks[0] as MdParagraphBlock;
      expect(
        _plainTextOfInlines(p0.inlines),
        'Preserve pool_dataset_query, ui_httpsport, and *.log literally.',
      );
      expect(p0.inlines.whereType<MdStyledInline>(), isEmpty);

      final p1 = doc.blocks[1] as MdParagraphBlock;
      expect(
        _plainTextOfInlines(p1.inlines),
        'Entities: A & B, a < b, &, and inline &amp;.',
      );
      final codeSpan = p1.inlines.whereType<MdCodeInline>().single;
      expect(codeSpan.code, '&amp;');

      final p2 = doc.blocks[2] as MdParagraphBlock;
      final styled = p2.inlines.whereType<MdStyledInline>().toList();
      expect(styled.any((s) => s.bold), isTrue);
      expect(styled.any((s) => s.italic), isTrue);
      expect(styled.any((s) => s.strikethrough), isTrue);

      final fenced = doc.blocks[3] as MdCodeBlock;
      expect(fenced.language, 'yaml');
      expect(fenced.code.endsWith('\n'), isFalse);
      expect(fenced.code, contains('image: nginx:1.27'));

      final indented = doc.blocks[4] as MdCodeBlock;
      expect(indented.language, isNull);
      expect(indented.code, 'indented_code_line');
    });

    test('parses nested link formatting, Jira brackets, bold-wrapped links, reference links, and autolinks', () {
      const md = '''
[[NAS-134567] **Fix**](https://www.truenas.com/docs/nas-134567) and [Run `zfs`](https://www.truenas.com/docs/zfs)

**[Bold Link](https://www.truenas.com/download/)** and [Ref Docs][docs-ref]

Autolinks: <https://www.truenas.com/blog/> and https://www.truenas.com/community/

[docs-ref]: https://www.truenas.com/docs/
''';
      final doc = PoolDeckMarkdownParser.parse(md);
      final links = _collectLinks(doc.blocks);
      expect(
        links.map((l) => l.uri.toString()).toList(),
        [
          'https://www.truenas.com/docs/nas-134567',
          'https://www.truenas.com/docs/zfs',
          'https://www.truenas.com/download/',
          'https://www.truenas.com/docs/',
          'https://www.truenas.com/blog/',
          'https://www.truenas.com/community/',
        ],
      );
      // Jira bracket + nested bold inside first link
      expect(_plainTextOfInlines(links[0].label), '[NAS-134567] Fix');
      expect(links[0].label.whereType<MdStyledInline>().single.bold, isTrue);
      // Inline code inside second link
      expect(links[1].label.whereType<MdCodeInline>().single.code, 'zfs');
      // Bold wrapper around third link
      final p1 = doc.blocks[1] as MdParagraphBlock;
      final boldWrapper = p1.inlines.first as MdStyledInline;
      expect(boldWrapper.bold, isTrue);
      expect(boldWrapper.children.single, isA<MdLinkInline>());
    });

    test('parses GFM tables (full, header-only, alignments), tight/loose task lists, deep nesting, quotes, line breaks & footnotes', () {
      const md = '''
| Name | Status | Size |
| :--- | :---: | ---: |
| `tank` | Healthy | 12 TB |
| `vault` | Degraded |

| OnlyA | OnlyB |
| --- | --- |

- [x] Tight done
- [ ] Tight pending
  - Level 2 item
    - Level 3 flattened text
      - Level 4 flattened text

3. [x] Loose checked

   Second paragraph in loose item

4. [ ] Loose unchecked

> Quote L1
> > Quote L2
> > > Quote L3 preserved

Soft line
wrap here.

Hard break  
next line<br>third line

Footnote reference[^note].

[^note]: Footnote body text
''';
      final doc = PoolDeckMarkdownParser.parse(md);
      expect(doc.isTruncated, isFalse);

      // Table 1: full with alignments & normalized irregular row
      final fullTable = doc.blocks[0] as MdTableBlock;
      expect(fullTable.headers.length, 3);
      expect(
        fullTable.alignments,
        [MdTableAlignment.left, MdTableAlignment.center, MdTableAlignment.right],
      );
      expect(fullTable.rows.length, 2);
      expect(fullTable.rows[1].length, 3); // normalized to header column count

      // Table 2: header-only (no tbody)
      final headerOnlyTable = doc.blocks[1] as MdTableBlock;
      expect(headerOnlyTable.headers.length, 2);
      expect(headerOnlyTable.rows, isEmpty);

      // Tight task list + nested flattening without dropping Level 3 / Level 4 text
      final tightList = doc.blocks[2] as MdListBlock;
      expect(tightList.ordered, isFalse);
      expect(tightList.items[0].checked, isTrue);
      expect(tightList.items[1].checked, isFalse);
      final tightText = _plainTextOfBlocks([tightList]);
      expect(tightText, contains('Level 2 item'));
      expect(tightText, contains('Level 3 flattened text'));
      expect(tightText, contains('Level 4 flattened text'));

      // Loose ordered task list with custom startIndex=3
      final looseList = doc.blocks[3] as MdListBlock;
      expect(looseList.ordered, isTrue);
      expect(looseList.startIndex, 3);
      expect(looseList.items[0].checked, isTrue);
      expect(looseList.items[0].blocks.length, 2);
      expect(looseList.items[1].checked, isFalse);

      // Nested blockquotes flattened at depth 2 without dropping Quote L3
      final quote = doc.blocks[4] as MdQuoteBlock;
      final quoteText = _plainTextOfBlocks([quote]);
      expect(quoteText, contains('Quote L1'));
      expect(quoteText, contains('Quote L2'));
      expect(quoteText, contains('Quote L3 preserved'));

      // Soft prose break vs hard break & inline <br>
      final softPara = doc.blocks[5] as MdParagraphBlock;
      expect(_plainTextOfInlines(softPara.inlines), 'Soft line wrap here.');
      final hardPara = doc.blocks[6] as MdParagraphBlock;
      expect(
        _plainTextOfInlines(hardPara.inlines),
        'Hard break\nnext line\nthird line',
      );

      // Footnotes unwrapped cleanly without clickable fragment links or dead ↩ backref
      final allText = _plainTextOfBlocks(doc.blocks);
      expect(allText, contains('Footnote reference'));
      expect(allText, contains('Footnote body text'));
      expect(allText, isNot(contains('\u21a9')));
      expect(_collectLinks(doc.blocks), isEmpty);
    });

    test('normalizes spaces around inline <br>, CommonMark hard-break continuations, and GFM escaped table pipes', () {
      final doc1 = PoolDeckMarkdownParser.parse('Line 1<br>\nLine 2<br/>\nLine 3');
      expect(
        _plainTextOfInlines((doc1.blocks.single as MdParagraphBlock).inlines),
        'Line 1\nLine 2\nLine 3',
      );

      final doc2 = PoolDeckMarkdownParser.parse('Line 1 <br> Line 2');
      expect(
        _plainTextOfInlines((doc2.blocks.single as MdParagraphBlock).inlines),
        'Line 1\nLine 2',
      );

      final doc3 = PoolDeckMarkdownParser.parse('Line 1  \n  Line 2');
      expect(
        _plainTextOfInlines((doc3.blocks.single as MdParagraphBlock).inlines),
        'Line 1\nLine 2',
      );

      final doc4 = PoolDeckMarkdownParser.parse('Line 1<br>\n**Bold**');
      expect(
        _plainTextOfInlines((doc4.blocks.single as MdParagraphBlock).inlines),
        'Line 1\nBold',
      );

      // GFM escaped pipe inside table cell
      final tableDoc = PoolDeckMarkdownParser.parse(
        '| Expr | Notes |\n| --- | --- |\n| `a\\|b` | ok |\n',
      );
      final tbl = tableDoc.blocks.single as MdTableBlock;
      expect(_plainTextOfInlines(tbl.rows.single[0]), 'a|b');
      expect(_plainTextOfInlines(tbl.rows.single[1]), 'ok');

      // Loose task item with extra spaces after checkbox trims leading space cleanly
      final looseTask = PoolDeckMarkdownParser.parse('- [x]   Padded task\n\n  Second para');
      final list = looseTask.blocks.single as MdListBlock;
      expect(list.items.single.checked, isTrue);
      expect(
        _plainTextOfInlines((list.items.single.blocks.first as MdParagraphBlock).inlines),
        'Padded task',
      );
    });

    test('surrogate-safe 64 KB truncation never splits UTF-16 surrogate pairs', () {
      // Fill 65535 ASCII bytes then a 2-unit emoji 🚀 at index 65535..65536
      final prefix = 'a' * (PoolDeckMarkdownParser.kMaxRenderedChars - 1);
      final input = '$prefix🚀trailing_content';
      final doc = PoolDeckMarkdownParser.parse(input);
      expect(doc.isTruncated, isTrue);
      expect(doc.originalCharCount, input.length);
      final rendered = _plainTextOfBlocks(doc.blocks).trim();
      expect(rendered.length, PoolDeckMarkdownParser.kMaxRenderedChars - 1);
      // Verify valid UTF-16 (no unpaired high/low surrogates)
      for (final unit in rendered.codeUnits) {
        expect(unit >= 0xD800 && unit <= 0xDFFF, isFalse);
      }
      expect(() => utf8.encode(rendered), returnsNormally);
    });
  });

  group('PoolDeckMarkdownParser — Security & DoS Hardening', () {
    test('isSafeHttpUri rejects unsafe schemes, userInfo, empty hosts, and control/whitespace chars', () {
      expect(
        PoolDeckMarkdownParser.isSafeHttpUri(
          Uri.parse('https://www.truenas.com/docs/'),
          rawHref: 'https://www.truenas.com/docs/',
        ),
        isTrue,
      );
      expect(
        PoolDeckMarkdownParser.isSafeHttpUri(
          Uri.parse('http://192.168.1.10:8080/status'),
          rawHref: 'http://192.168.1.10:8080/status',
        ),
        isTrue,
      );
      expect(
        PoolDeckMarkdownParser.isSafeHttpUri(
          Uri.parse('HTTPS://www.truenas.com/docs/?v=25.10#zfs'),
          rawHref: 'HTTPS://www.truenas.com/docs/?v=25.10#zfs',
        ),
        isTrue,
      );
      expect(
        PoolDeckMarkdownParser.isSafeHttpUri(
          Uri.parse('http://[::1]:8080/health'),
          rawHref: 'http://[::1]:8080/health',
        ),
        isTrue,
      );
      expect(
        PoolDeckMarkdownParser.isSafeHttpUri(
          Uri.parse('https://例子.测试/docs'),
          rawHref: 'https://例子.测试/docs',
        ),
        isTrue,
      );

      const rejected = <String>[
        'javascript:alert(1)',
        'JAVASCRIPT:alert(1)',
        'file:///etc/passwd',
        'smb://nas.local/share',
        'data:text/html,<script>alert(1)</script>',
        'mailto:admin@example.com',
        '#anchor-only',
        'https://truenas.com@evil.com/phish',
        'https://user:pass@truenas.com/phish',
        'https://@evil.com/phish',
        r'https://truenas.com\evil.com/',
        r'https://evil.com\@truenas.com/',
        'https://truenas.com%40evil.com/',
        'https://truenas.com%5Cevil.com/',
        'https://truenas.com%2fevil.com/',
        'https://truenas.com&#64;evil.com/',
        'https://example.com:0/',
        'https://./',
        'https://../',
        'https://example.com%/',
        'https:///',
        'https://example.com/path\nnewline',
        'https://example.com/path with spaces',
        'https://example.com/nul\x00byte',
      ];
      for (final raw in rejected) {
        expect(
          PoolDeckMarkdownParser.isSafeHttpUri(Uri.tryParse(raw), rawHref: raw),
          isFalse,
          reason: 'Expected unsafe URI to be rejected: $raw',
        );
      }
    });

    test('flattens unsafe links, unescapes img alt text safely, strips comments, and keeps <script> inert', () {
      const hostile = '''
<!-- hidden top comment -->
<script>alert('xss')</script>

Unsafe links: [JS](javascript:alert(1)) [File](file:///etc/passwd) [SMB](smb://nas/share) [Data](data:text/html,hi) [Mail](mailto:a@b.com) [Frag](#top) [Phish](https://truenas.com@evil.com)

Images: ![A "quoted" <tag> 'x'](https://evil.com/pixel.png) and ![](https://evil.com/empty.png)

Inline <!-- hidden inline --> text.
''';
      final doc = PoolDeckMarkdownParser.parse(hostile);
      expect(_collectLinks(doc.blocks), isEmpty);

      final text = _plainTextOfBlocks(doc.blocks);
      expect(text, isNot(contains('hidden top comment')));
      expect(text, isNot(contains('hidden inline')));
      expect(text, contains("<script>alert('xss')</script>"));
      expect(text, contains('JS'));
      expect(text, contains('Phish'));
      expect(text, contains('''A "quoted" <tag> 'x' '''));
      expect(text, contains('[image]'));
    });

    test('bounds 5 KB table bomb (1000 cols x 260 rows), multi-table bomb, unclosed comments/delimiters, and block flood fast', () {
      // 1. 5 KB table bomb: 1000 columns x 260 short rows
      final header = '|${List.filled(1000, 'c').join('|')}|';
      final divider = '|${List.filled(1000, '-').join('|')}|';
      final body = List.filled(260, '|x|').join('\n');
      final tableBomb = '$header\n$divider\n$body';
      expect(tableBomb.length, lessThan(6 * 1024));

      final sw1 = Stopwatch()..start();
      final bombDoc = PoolDeckMarkdownParser.parse(tableBomb);
      sw1.stop();

      expect(bombDoc.isTruncated, isTrue);
      final table = bombDoc.blocks.whereType<MdTableBlock>().single;
      expect(table.headers.length, lessThanOrEqualTo(PoolDeckMarkdownParser.kMaxTableColumns));
      expect(table.rows.length, lessThanOrEqualTo(PoolDeckMarkdownParser.kMaxTableRows));
      expect(
        (table.rows.length + 1) * table.headers.length,
        lessThanOrEqualTo(PoolDeckMarkdownParser.kMaxTableCells),
      );
      expect(sw1.elapsedMilliseconds, lessThan(2000));

      // 2. Document-wide table cell budget across multiple tables
      final singleTable = '|${List.filled(20, 'h').join('|')}|\n'
          '|${List.filled(20, '-').join('|')}|\n'
          '${List.filled(30, '|${List.filled(20, 'v').join('|')}|').join('\n')}';
      final multiTables = List.filled(5, singleTable).join('\n\n');
      final multiDoc = PoolDeckMarkdownParser.parse(multiTables);
      expect(multiDoc.isTruncated, isTrue);
      var totalCells = 0;
      for (final t in multiDoc.blocks.whereType<MdTableBlock>()) {
        totalCells += (t.rows.length + 1) * t.headers.length;
      }
      expect(totalCells, lessThanOrEqualTo(PoolDeckMarkdownParser.kMaxTableCells));

      // 3. 64 KB unclosed delimiters + 64 KB unclosed HTML comments (O(N) check)
      final delimiterBomb = '[*_' * 22000;
      final sw2 = Stopwatch()..start();
      final delimDoc = PoolDeckMarkdownParser.parse(delimiterBomb);
      sw2.stop();
      expect(delimDoc.isTruncated, isTrue);
      expect(sw2.elapsedMilliseconds, lessThan(2000));

      final commentBomb = '<!--' * 16000;
      final sw3 = Stopwatch()..start();
      final commentDoc = PoolDeckMarkdownParser.parse(commentBomb);
      sw3.stop();
      expect(commentDoc.blocks, isNotEmpty);
      expect(sw3.elapsedMilliseconds, lessThan(1000));

      // 4. Block flood > kMaxBlocks (400)
      final blockFlood = List.generate(450, (i) => 'Para $i').join('\n\n');
      final floodDoc = PoolDeckMarkdownParser.parse(blockFlood);
      expect(floodDoc.isTruncated, isTrue);
      expect(floodDoc.blocks.length, lessThanOrEqualTo(PoolDeckMarkdownParser.kMaxBlocks));

      // 5. Empty task-list checkbox flood must NOT bypass kMaxBlocks (400)
      final emptyCheckboxFlood = '- [ ] \n' * 8000;
      final checkboxDoc = PoolDeckMarkdownParser.parse(emptyCheckboxFlood);
      final checkboxItems = checkboxDoc.blocks
          .whereType<MdListBlock>()
          .fold<int>(0, (sum, b) => sum + b.items.length);
      expect(checkboxDoc.isTruncated, isTrue);
      expect(checkboxItems, lessThanOrEqualTo(PoolDeckMarkdownParser.kMaxBlocks));

      // 6. 12x 5 KB table bombs (~60 KB) & 1000x300 spillover prevention via bounded table syntax
      final twelveBombs = List.filled(12, tableBomb).join('\n\n');
      final sw4 = Stopwatch()..start();
      final twelveDoc = PoolDeckMarkdownParser.parse(twelveBombs);
      sw4.stop();
      expect(twelveDoc.isTruncated, isTrue);
      expect(twelveDoc.blocks.whereType<MdParagraphBlock>(), isEmpty);
      var twelveCells = 0;
      for (final t in twelveDoc.blocks.whereType<MdTableBlock>()) {
        twelveCells += (t.rows.length + 1) * t.headers.length;
      }
      expect(twelveCells, lessThanOrEqualTo(PoolDeckMarkdownParser.kMaxTableCells));
      expect(sw4.elapsedMilliseconds, lessThan(300));

      final spillBody = List.filled(300, '|x|').join('\n');
      final spillDoc = PoolDeckMarkdownParser.parse('$header\n$divider\n$spillBody');
      expect(spillDoc.isTruncated, isTrue);
      expect(spillDoc.blocks.whereType<MdTableBlock>().length, 1);
      expect(spillDoc.blocks.whereType<MdParagraphBlock>(), isEmpty);

      // 7. Deep quote & emphasis nesting bombs stay fast without StackOverflowError
      final sw5 = Stopwatch()..start();
      final deepQuotes = PoolDeckMarkdownParser.parse('${'> ' * 5000}boom');
      final deepStars = PoolDeckMarkdownParser.parse('${'*' * 5000}x${'*' * 5000}');
      sw5.stop();
      expect(deepQuotes.blocks, isNotEmpty);
      expect(deepStars.blocks, isNotEmpty);
      expect(sw5.elapsedMilliseconds, lessThan(500));
    });
  });

  group('PoolDeckMarkdownView — Widget Rendering, Links & Lifecycle', () {
    testWidgets('renders rich GFM in Light & Dark themes, non-zero table width, zero Image widgets, and clickable nested links under SelectionArea', (tester) async {
      const sample = '''
# Release Notes

Paragraph with [[NAS-134567] **Fix**](https://www.truenas.com/docs/nas-134567) and [Run `zfs`](https://www.truenas.com/docs/zfs).

![Track Pixel](https://evil.com/pixel.png)

> Quoted note with `inline_code`.

- [x] Verified ZFS
- [ ] Pending check

| Component | Status | Notes |
| :--- | :---: | ---: |
| ZFS | OK | Fast ARC |
| Docker | OK | Compose v2 |

---

```bash
zpool status -v
```
''';

      for (final theme in [PoolDeckTheme.light(), PoolDeckTheme.dark()]) {
        final opened = <Uri>[];
        await tester.pumpWidget(
          _wrapMarkdownApp(
            theme: theme,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: PoolDeckMarkdownView(
                data: sample,
                selectable: true,
                onOpenUrl: (uri) async {
                  opened.add(uri);
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(SelectionArea), findsOneWidget);
        expect(find.byType(Image), findsNothing);

        // M3 regression gate: GFM Table inside horizontal scroll has non-zero width!
        final tableFinder = find.byType(Table);
        expect(tableFinder, findsOneWidget);
        expect(tester.getSize(tableFinder).width, greaterThan(100));

        // M2 regression gate: EVERY leaf TextSpan inside nested link has TapGestureRecognizer!
        final linkRichTexts = tester.widgetList<Text>(find.byType(Text)).where(
          (w) => (w.textSpan?.toPlainText() ?? '').contains('NAS-134567'),
        );
        expect(linkRichTexts, isNotEmpty);
        final leafSpans = <TextSpan>[];
        void collectLeaves(InlineSpan span) {
          if (span is TextSpan) {
            if (span.text != null && span.text!.isNotEmpty) {
              leafSpans.add(span);
            }
            for (final child in span.children ?? const <InlineSpan>[]) {
              collectLeaves(child);
            }
          }
        }
        collectLeaves(linkRichTexts.first.textSpan!);

        final jiraLeaf = leafSpans.firstWhere((s) => s.text!.contains('NAS-134567'));
        final boldFixLeaf = leafSpans.firstWhere((s) => s.text == 'Fix');
        final codeZfsLeaf = leafSpans.firstWhere((s) => s.text == 'zfs');
        expect(jiraLeaf.recognizer, isA<TapGestureRecognizer>());
        expect(boldFixLeaf.recognizer, isA<TapGestureRecognizer>());
        expect(codeZfsLeaf.recognizer, isA<TapGestureRecognizer>());

        // Trigger the actual TapGestureRecognizer on nested bold & inline-code link leaves
        (boldFixLeaf.recognizer! as TapGestureRecognizer).onTap!();
        await tester.pumpAndSettle();
        (codeZfsLeaf.recognizer! as TapGestureRecognizer).onTap!();
        await tester.pumpAndSettle();

        expect(
          opened.map((u) => u.toString()).toList(),
          [
            'https://www.truenas.com/docs/nas-134567',
            'https://www.truenas.com/docs/zfs',
          ],
        );
      }

      // Real pointer-gesture tap hit-testing through SelectionArea on nested bold & code links
      final pointerOpened = <Uri>[];
      await tester.pumpWidget(
        _wrapMarkdownApp(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: PoolDeckMarkdownView(
              selectable: true,
              data: '[[NAS-134567] **Fix**](https://www.truenas.com/docs/nas-134567)\n\n'
                  '[`zfs`](https://www.truenas.com/docs/zfs)',
              onOpenUrl: (uri) async {
                pointerOpened.add(uri);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap both the bracket prefix AND the nested bold "Fix" via real pointer taps,
      // plus the inline code link "zfs", all inside SelectionArea.
      final firstLinkRect = tester.getRect(find.textContaining('NAS-134567'));
      await tester.tapAt(
        Offset(firstLinkRect.left + 8, firstLinkRect.center.dy),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(
        Offset(firstLinkRect.left + 120, firstLinkRect.center.dy),
      );
      await tester.pumpAndSettle();

      final secondLinkRect = tester.getRect(find.textContaining('zfs'));
      await tester.tapAt(
        Offset(secondLinkRect.left + 12, secondLinkRect.center.dy),
      );
      await tester.pumpAndSettle();

      expect(
        pointerOpened.map((u) => u.toString()).toList(),
        [
          'https://www.truenas.com/docs/nas-134567',
          'https://www.truenas.com/docs/nas-134567',
          'https://www.truenas.com/docs/zfs',
        ],
      );
    });

    testWidgets('handles single-failure clipboard fallback, double-failure manual fallback outside SelectionArea, truncation banner outside SelectionArea, and didUpdateWidget reset', (tester) async {
      String? copiedText;
      var failClipboard = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          if (failClipboard) {
            throw PlatformException(code: 'CLIPBOARD_ERROR');
          }
          copiedText = (call.arguments as Map)['text'] as String?;
          return null;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final dataNotifier = ValueNotifier<String>(
        'Open [First Link](https://www.truenas.com/docs/first)',
      );
      addTearDown(dataNotifier.dispose);
      final opened = <Uri>[];
      var openSucceeds = false;

      await tester.pumpWidget(
        _wrapMarkdownApp(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: ValueListenableBuilder<String>(
              valueListenable: dataNotifier,
              builder: (_, data, _) => PoolDeckMarkdownView(
                data: data,
                selectable: true,
                onOpenUrl: (uri) async {
                  opened.add(uri);
                  return openSucceeds;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      TapGestureRecognizer findFirstLinkRecognizer() {
        for (final t in tester.widgetList<Text>(find.byType(Text))) {
          TapGestureRecognizer? found;
          void walk(InlineSpan s) {
            if (found != null) return;
            if (s is TextSpan) {
              if (s.recognizer is TapGestureRecognizer) {
                found = s.recognizer! as TapGestureRecognizer;
                return;
              }
              for (final c in s.children ?? const <InlineSpan>[]) {
                walk(c);
              }
            }
          }
          if (t.textSpan != null) walk(t.textSpan!);
          if (found != null) return found!;
        }
        throw StateError('No TapGestureRecognizer found');
      }

      // 1. Single failure -> copies to clipboard & shows copied fallback banner
      findFirstLinkRecognizer().onTap!();
      await tester.pumpAndSettle();
      expect(copiedText, 'https://www.truenas.com/docs/first');
      expect(find.byKey(const Key('markdown_link_feedback_banner')), findsOneWidget);
      expect(find.textContaining('link copied to clipboard'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byKey(const Key('markdown_link_feedback_banner')),
          matching: find.byType(SelectionArea),
        ),
        findsNothing,
      );

      // 2. Double failure -> renders SelectableText manual fallback OUTSIDE SelectionArea
      failClipboard = true;
      findFirstLinkRecognizer().onTap!();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown_manual_fallback_text')), findsOneWidget);
      expect(
        find.text('https://www.truenas.com/docs/first'),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byKey(const Key('markdown_manual_fallback_text')),
          matching: find.byType(SelectionArea),
        ),
        findsNothing,
      );

      // 3. didUpdateWidget with new data clears stale feedback banner & rebinds link recognizer
      openSucceeds = true;
      dataNotifier.value =
          '${'x' * (PoolDeckMarkdownParser.kMaxRenderedChars + 100)}\n\n[Updated](https://www.truenas.com/docs/second)';
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown_link_feedback_banner')), findsNothing);
      expect(find.byKey(const Key('markdown_truncated_notice')), findsOneWidget);
      expect(
        find.text(
          'Content exceeds safe preview limits (up to 64 KB) — showing the first section only.',
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byKey(const Key('markdown_truncated_notice')),
          matching: find.byType(SelectionArea),
        ),
        findsNothing,
      );

      // Update to short doc with new link and verify recognizer points to second URL
      dataNotifier.value = 'Go to [Second Link](https://www.truenas.com/docs/second)';
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown_truncated_notice')), findsNothing);
      findFirstLinkRecognizer().onTap!();
      await tester.pumpAndSettle();
      expect(opened.last.toString(), 'https://www.truenas.com/docs/second');

      // 4. Async race guard (_actionSeq) & exception catch: slow failing call
      //    superseded by a fast succeeding call must NOT overwrite with stale error banner
      failClipboard = false;
      copiedText = null;
      final slowFirst = Completer<bool>();
      var callIdx = 0;
      await tester.pumpWidget(
        _wrapMarkdownApp(
          child: PoolDeckMarkdownView(
            data: '[Race Link](https://www.truenas.com/docs/race)',
            onOpenUrl: (uri) {
              callIdx++;
              if (callIdx == 1) return slowFirst.future;
              if (callIdx == 2) return Future<bool>.value(true);
              return Future<bool>.error(StateError('launcher failed'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final raceRec = findFirstLinkRecognizer();
      raceRec.onTap!(); // Call 1: slow pending
      raceRec.onTap!(); // Call 2: succeeds immediately
      await tester.pumpAndSettle();
      slowFirst.complete(false); // Call 1 resolves late with failure -> ignored!
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('markdown_link_feedback_banner')), findsNothing);
      expect(copiedText, isNull);

      // Call 3 throws -> caught safely and falls back to clipboard copy
      raceRec.onTap!();
      await tester.pumpAndSettle();
      expect(copiedText, 'https://www.truenas.com/docs/race');
      expect(find.byKey(const Key('markdown_link_feedback_banner')), findsOneWidget);

      // 5. Standalone without onOpenUrl or Provider does not throw & falls back to clipboard
      copiedText = null;
      await tester.pumpWidget(
        _wrapMarkdownApp(
          child: const PoolDeckMarkdownView(
            data: '[Standalone](https://www.truenas.com/docs/standalone)',
          ),
        ),
      );
      await tester.pumpAndSettle();
      findFirstLinkRecognizer().onTap!();
      await tester.pumpAndSettle();
      expect(copiedText, 'https://www.truenas.com/docs/standalone');
      expect(find.byKey(const Key('markdown_link_feedback_banner')), findsOneWidget);
    });

    testWidgets('keeps multi-digit ordered list markers single-line at 1.5x textScaler and handles AlertDialog rich GFM tables/code without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: PoolDeckTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (ctx, w) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.5),
            ),
            child: w ?? const SizedBox.shrink(),
          ),
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: PoolDeckMarkdownView(
                data: '100. First item\n101. Second item',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final markerRect = tester.getRect(find.text('100.'));
      final itemRect = tester.getRect(find.textContaining('First item'));
      expect(markerRect.height, lessThanOrEqualTo(itemRect.height * 1.2));

      // AlertDialog directly wrapping PoolDeckMarkdownView with wide table + code block + blockquote
      const richDialogMd = '''
### Upgrade Notes

> Snapshot `tank/apps` before upgrading.

| Service | Old Image | New Image | Port | Breaking |
| :--- | :---: | :---: | ---: | :---: |
| `immich-server` | `v1.131.0` | `v1.132.0` | `2283` | No |
| `immich-ml` | `v1.131.0` | `v1.132.0` | `3003` | No |

```yaml
services:
  immich-server:
    image: ghcr.io/immich-app/immich-server:v1.132.0-long-tag-requiring-horizontal-scroll
```
''';
      await tester.pumpWidget(
        _wrapMarkdownApp(
          child: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showDialog<void>(
                context: ctx,
                builder: (_) => const AlertDialog(
                  title: Text('Rich MD'),
                  content: SingleChildScrollView(
                    child: PoolDeckMarkdownView(
                      data: richDialogMd,
                      compact: true,
                    ),
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(Table)).width, greaterThan(100));
    });

    testWidgets('renders updated EN/ZH truncation notice for <64 KB block & table budgets at 360x640 with 1.4x textScaler (including AlertDialog) without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Both payloads are strictly < 64 KB yet trip AST block / table budgets
      final blockTruncatedMd = List.generate(450, (i) => 'Item $i').join('\n\n');
      final tableTruncatedMd = '| ColA | ColB |\n| --- | --- |\n'
          '${List.generate(210, (i) => '| r$i | ok |').join('\n')}';
      expect(blockTruncatedMd.length, lessThan(PoolDeckMarkdownParser.kMaxRenderedChars));
      expect(tableTruncatedMd.length, lessThan(PoolDeckMarkdownParser.kMaxRenderedChars));

      const cases = [
        (
          locale: Locale('en'),
          expectedCopy:
              'Content exceeds safe preview limits (up to 64 KB) — showing the first section only.',
        ),
        (
          locale: Locale('zh'),
          expectedCopy: '内容超过安全预览上限（最多 64 KB），当前仅渲染前段内容。',
        ),
      ];

      for (final c in cases) {
        for (final mdPayload in [blockTruncatedMd, tableTruncatedMd]) {
          await tester.pumpWidget(
            MaterialApp(
              locale: c.locale,
              theme: PoolDeckTheme.light(),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (ctx, w) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  disableAnimations: true,
                  textScaler: const TextScaler.linear(1.4),
                ),
                child: w ?? const SizedBox.shrink(),
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: PoolDeckMarkdownView(data: mdPayload),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('markdown_truncated_notice')), findsOneWidget);
          expect(find.text(c.expectedCopy), findsOneWidget);
          expect(
            find.ancestor(
              of: find.byKey(const Key('markdown_truncated_notice')),
              matching: find.byType(SelectionArea),
            ),
            findsNothing,
          );
        }
      }

      // Also verify AlertDialog (IntrinsicWidth) with ZH truncated notice at 360x640 + 1.4x scale
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          theme: PoolDeckTheme.light(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (ctx, w) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.4),
            ),
            child: w ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: ctx,
                  builder: (_) => AlertDialog(
                    title: const Text('Truncated MD'),
                    content: SingleChildScrollView(
                      child: PoolDeckMarkdownView(
                        data: blockTruncatedMd,
                        compact: true,
                      ),
                    ),
                  ),
                ),
                child: const Text('OpenTruncated'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OpenTruncated'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('markdown_truncated_notice')), findsOneWidget);
      expect(
        find.text('内容超过安全预览上限（最多 64 KB），当前仅渲染前段内容。'),
        findsOneWidget,
      );
    });
  });

  group('High-ROI Surfaces Integration (360x640, Zero Overflow)', () {
    testWidgets('Surface 1: SystemUpdateStatusSheet renders Markdown release notes on 360x640 with clickable link via vm.openExternalUrl', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await tester.runAsync(demo.start);
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final osBridge = _RecordingOsBridge();
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        osBridge: osBridge,
        enableDemoPeriodicTimers: false,
      );
      addTearDown(() async {
        dashVm.dispose();
        await tester.runAsync(() async {
          await repo.disconnect();
          await rpc.dispose();
          await demo.stop();
        });
      });

      final profile = NasServerProfile(
        id: 'md-surface-1',
        name: 'Demo NAS',
        lanHost: '127.0.0.1',
        lanPort: demo.port,
        useTls: false,
        isDemo: true,
      );
      await tester.runAsync(() async {
        await repo.connect(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
        );
        await dashVm.refresh(forceUpdateCheck: true);
        await dashVm.checkOfficialUpdate(forceRefresh: true);
      });

      await tester.pumpWidget(
        _wrapMarkdownApp(
          locale: const Locale('zh'),
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
          ],
          child: const SystemUpdateStatusSheet(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('system_update_release_notes_box')), findsOneWidget);
      expect(find.byKey(const Key('system_update_release_notes_md')), findsOneWidget);
      expect(find.textContaining('TrueNAS 25.10.8 Highlights'), findsOneWidget);
      expect(find.byType(Table), findsOneWidget);
      expect(tester.getSize(find.byType(Table)).width, greaterThan(80));

      // Verify real pointer tap on link inside SystemUpdateStatusSheet invokes vm.openExternalUrl
      await _tapLinkSubstring(
        tester,
        find.textContaining('TrueNAS Documentation'),
        'TrueNAS Documentation',
      );
      expect(
        osBridge.openedUris.map((u) => u.toString()),
        contains('https://www.truenas.com/docs/'),
      );

      // Verify standalone PoolDeckMarkdownView(onOpenUrl: null) falls back to Provider<DashboardViewModel>
      osBridge.openedUris.clear();
      await tester.pumpWidget(
        _wrapMarkdownApp(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
          ],
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: PoolDeckMarkdownView(
              data: '[ProviderFallback](https://www.truenas.com/docs/provider-fallback)',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tapLinkSubstring(
        tester,
        find.textContaining('ProviderFallback'),
        'ProviderFallback',
      );
      expect(
        osBridge.openedUris.map((u) => u.toString()),
        contains('https://www.truenas.com/docs/provider-fallback'),
      );
    });

    testWidgets('Surface 2: InstalledAppCard upgrade Dry-Run dialog renders Markdown changelog card on 360x640 (Simple & Pro Mode) without warning duplication', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Unit check: buildUpgradePlanWithSummary preserves targetNotice even when changelog is empty
      final l10nEn = AppLocalizationsEn();
      const testApp = InstalledAppDto(
        id: 'immich',
        name: 'immich',
        state: 'RUNNING',
        version: '1.132.0',
        upgradeAvailable: true,
        customApp: false,
      );
      final basePlan = const CuratedAppsUseCase().buildUpgradeAppPlan(testApp);
      final planNoChangelog = InstalledAppCard.buildUpgradePlanWithSummary(
        basePlan: basePlan,
        summary: const AppUpgradeSummaryDto(
          latestVersion: '1.9.0',
          latestHumanVersion: '1.9.0',
          upgradeVersion: '1.9.0',
          upgradeHumanVersion: '1.9.0',
          changelog: '',
        ),
        l10n: l10nEn,
        includeChangelogInWarnings: false,
      );
      expect(
        planNoChangelog.warningMessages.any(
          (m) => (m.literalText ?? '').contains('1.9.0'),
        ),
        isTrue,
      );

      final demo = createStrictDemoServer(
        versionString: 'TrueNAS-27.0.0',
        appsPoolConfigured: true,
      ).server;
      await tester.runAsync(demo.start);
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final osBridge = _RecordingOsBridge();
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        osBridge: osBridge,
        enableDemoPeriodicTimers: false,
      );
      final prefsVm = AppPreferencesViewModel(
        vaultService: vault,
        initialWorkspaceMode: WorkspaceMode.pro,
      );
      final actionRunner = PoolDeckActionRunner();
      addTearDown(() async {
        dashVm.dispose();
        prefsVm.dispose();
        await tester.runAsync(() async {
          await repo.disconnect();
          await rpc.dispose();
          await demo.stop();
        });
      });

      final profile = NasServerProfile(
        id: 'md-surface-2',
        name: 'Demo NAS 27',
        lanHost: '127.0.0.1',
        lanPort: demo.port,
        useTls: false,
        isDemo: true,
      );
      await tester.runAsync(() async {
        await repo.connect(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: false,
        );
        await dashVm.refresh();
      });

      final immich = dashVm.snapshot!.installedApps.firstWhere((a) => a.name == 'immich');
      for (final mode in const [WorkspaceMode.simple, WorkspaceMode.pro]) {
        prefsVm.setWorkspaceMode(mode);
        await tester.pumpWidget(
          _wrapMarkdownApp(
            locale: const Locale('zh'),
            providers: [
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
              ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
              Provider<PoolDeckActionRunner>.value(value: actionRunner),
            ],
            child: SingleChildScrollView(
              child: InstalledAppCard(app: immich, expanded: true),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('app_upgrade_immich')));
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('app_upgrade_changelog_card')).evaluate().isNotEmpty,
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('app_upgrade_changelog_card')), findsOneWidget);
        expect(find.byKey(const Key('app_upgrade_changelog_md')), findsOneWidget);
        expect(find.text('升级变更日志'), findsOneWidget);
        expect(find.textContaining('v1.9.0 Upgrade Highlights'), findsOneWidget);

        // Simple Mode keeps raw RPC steps collapsed; Pro Mode expands them by default
        final dialogFinder = find.byType(AlertDialog);
        if (mode == WorkspaceMode.simple) {
          expect(
            find.descendant(
              of: dialogFinder,
              matching: find.byIcon(Icons.code_rounded),
            ),
            findsOneWidget,
          );
          expect(find.text('app.upgrade'), findsNothing);
        } else {
          expect(
            find.descendant(
              of: dialogFinder,
              matching: find.byIcon(Icons.expand_less_rounded),
            ),
            findsOneWidget,
          );
          expect(find.text('app.upgrade'), findsOneWidget);
        }

        // Verify raw changelog is NOT stuffed into yellow warning banner, while target version IS
        final warningBanner = find.byKey(const Key('dry_run_warning_banner'));
        expect(warningBanner, findsOneWidget);
        expect(
          find.descendant(
            of: warningBanner,
            matching: find.textContaining('1.9.0'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: warningBanner,
            matching: find.textContaining('### v1.9.0'),
          ),
          findsNothing,
        );

        // Verify real pointer tap on changelog link routes through vm.openExternalUrl -> OsBridgeService
        osBridge.openedUris.clear();
        await _tapLinkSubstring(
          tester,
          find.textContaining('TrueNAS Apps Docs'),
          'TrueNAS Apps Docs',
        );
        expect(
          osBridge.openedUris.map((u) => u.toString()),
          contains('https://www.truenas.com/docs/'),
        );

        // Close Dry-Run cleanly
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Surface 3: SpaceFileBrowserSheet .md preview defaults to Rendered with toggle to Raw Source on 360x640 (ZH & EN), while .txt stays plain monospace', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      expect(SpaceFileBrowserSheetState.isPreviewableText('README.md'), isTrue);
      expect(SpaceFileBrowserSheetState.isPreviewableText('guide.markdown'), isTrue);
      expect(SpaceFileBrowserSheetState.isPreviewableText('NOTES.MARKDOWN'), isTrue);

      final demo = createStrictDemoServer(versionString: 'TrueNAS-25.10.7').server;
      await tester.runAsync(demo.start);
      // Seed an additional .markdown file to verify both .md and .markdown extensions
      demo.state.demoFiles['/mnt/tank/photos/guide.markdown'] =
          Uint8List.fromList(utf8.encode('# Photo Guide\n\n- **Tip**: Verify backups.\n'));
      final rpc = TrueNasRpcClient();
      final vault = InMemorySecureVaultService();
      final repo = SessionRepository(
        rpcClient: rpc,
        vaultService: vault,
        endpointResolver: EndpointResolver(),
      );
      final osBridge = _RecordingOsBridge();
      final dashVm = DashboardViewModel(
        sessionRepository: repo,
        osBridge: osBridge,
        enableDemoPeriodicTimers: false,
      );
      final prefsVm = AppPreferencesViewModel(vaultService: vault);
      addTearDown(() async {
        dashVm.dispose();
        prefsVm.dispose();
        await tester.runAsync(() async {
          await repo.disconnect();
          await rpc.dispose();
          await demo.stop();
        });
      });

      final profile = NasServerProfile(
        id: 'md-surface-3',
        name: 'Demo NAS',
        lanHost: '127.0.0.1',
        lanPort: demo.port,
        useTls: false,
        isDemo: true,
      );
      await tester.runAsync(() async {
        await repo.connect(
          profile: profile,
          apiKey: '1-demo-pooldeck-key',
          readOnlyMode: true,
        );
        await dashVm.refresh();
      });

      final photosSpace =
          dashVm.snapshot!.datasets.firstWhere((d) => d.dataset.id == 'tank/photos');

      for (final entry in const [
        (locale: Locale('zh'), renderedLabel: '渲染预览', sourceLabel: '源码', closeLabel: '关闭'),
        (locale: Locale('en'), renderedLabel: 'Rendered', sourceLabel: 'Raw Source', closeLabel: 'Close'),
      ]) {
        await tester.pumpWidget(
          _wrapMarkdownApp(
            locale: entry.locale,
            providers: [
              ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
              ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
            ],
            child: SpaceFileBrowserSheet(space: photosSpace),
          ),
        );
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('file_browser_entry_README.md')).evaluate().isNotEmpty,
        );

        final sheetScrollable = find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ).first;

        // 1. Open README.md -> defaults to rendered Markdown view + toggle visible, zero overflow
        final readmeRow = find.byKey(const Key('file_browser_entry_README.md'));
        await tester.scrollUntilVisible(
          readmeRow,
          120,
          scrollable: sheetScrollable,
        );
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
        await tester.pumpAndSettle();
        await tester.tap(readmeRow);
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('file_preview_text_dialog')).evaluate().isNotEmpty,
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('file_preview_md_mode_toggle')), findsOneWidget);
        expect(find.byKey(const Key('file_preview_markdown_view')), findsOneWidget);
        expect(find.text(entry.renderedLabel), findsOneWidget);
        expect(find.text(entry.sourceLabel), findsOneWidget);
        expect(find.textContaining('Family Photos Archive'), findsOneWidget);
        expect(find.byType(Table), findsOneWidget);

        // Toggle to Raw Source
        await tester.tap(find.text(entry.sourceLabel));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('file_preview_markdown_view')), findsNothing);
        expect(find.byKey(const Key('file_preview_raw_source_text')), findsOneWidget);
        expect(find.textContaining('# Family Photos Archive'), findsOneWidget);

        // Toggle back to Rendered and verify real pointer tap on link calls vm.openExternalUrl
        osBridge.openedUris.clear();
        await tester.tap(find.text(entry.renderedLabel));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('file_preview_markdown_view')), findsOneWidget);

        await _tapLinkSubstring(
          tester,
          find.textContaining('TrueNAS Storage Docs'),
          'TrueNAS Storage Docs',
        );
        expect(
          osBridge.openedUris.map((u) => u.toString()),
          contains('https://www.truenas.com/docs/'),
        );

        await tester.tap(find.text(entry.closeLabel).last);
        await tester.pumpAndSettle();

        // 2. Open guide.markdown -> also defaults to rendered Markdown with toggle!
        final mdExtRow = find.byKey(const Key('file_browser_entry_guide.markdown'));
        await tester.scrollUntilVisible(
          mdExtRow,
          120,
          scrollable: sheetScrollable,
        );
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
        await tester.pumpAndSettle();
        await tester.tap(mdExtRow);
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('file_preview_text_dialog')).evaluate().isNotEmpty,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('file_preview_md_mode_toggle')), findsOneWidget);
        expect(find.byKey(const Key('file_preview_markdown_view')), findsOneWidget);
        expect(find.textContaining('Photo Guide'), findsOneWidget);
        await tester.tap(find.text(entry.closeLabel).last);
        await tester.pumpAndSettle();

        // 3. Open notes.txt -> plain monospace SelectableText with NO Markdown toggle!
        final notesRow = find.byKey(const Key('file_browser_entry_notes.txt'));
        await tester.scrollUntilVisible(
          notesRow,
          120,
          scrollable: sheetScrollable,
        );
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
        await tester.pumpAndSettle();
        await tester.tap(notesRow);
        await _pumpUntil(
          tester,
          () => find.byKey(const Key('file_preview_text_dialog')).evaluate().isNotEmpty,
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('file_preview_md_mode_toggle')), findsNothing);
        expect(find.byKey(const Key('file_preview_markdown_view')), findsNothing);
        expect(find.byKey(const Key('file_preview_raw_source_text')), findsOneWidget);
        expect(find.textContaining('PoolDeck Demo Notes'), findsOneWidget);

        await tester.tap(find.text(entry.closeLabel).last);
        await tester.pumpAndSettle();
      }

      // 4. Landscape 640x360 at 1.4x textScaler must render _TextFilePreviewDialog with zero overflow
      tester.view.physicalSize = const Size(640, 360);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DashboardViewModel>.value(value: dashVm),
            ChangeNotifierProvider<AppPreferencesViewModel>.value(value: prefsVm),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            theme: PoolDeckTheme.light(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (ctx, w) => MediaQuery(
              data: MediaQuery.of(ctx).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.4),
              ),
              child: w ?? const SizedBox.shrink(),
            ),
            home: Scaffold(body: SpaceFileBrowserSheet(space: photosSpace)),
          ),
        ),
      );
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('file_browser_entry_README.md')).evaluate().isNotEmpty,
      );
      final landscapeScrollable = find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      ).first;
      final landscapeReadme = find.byKey(const Key('file_browser_entry_README.md'));
      await tester.scrollUntilVisible(landscapeReadme, 80, scrollable: landscapeScrollable);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -140));
      await tester.pumpAndSettle();
      await tester.tap(landscapeReadme);
      await _pumpUntil(
        tester,
        () => find.byKey(const Key('file_preview_text_dialog')).evaluate().isNotEmpty,
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('file_preview_markdown_view')), findsOneWidget);
      await tester.tap(find.text('Close').last);
      await tester.pumpAndSettle();
    });
  });
}
