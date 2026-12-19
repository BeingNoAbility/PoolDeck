import 'package:markdown/markdown.dart' as md;
import 'package:pooldeck/domain/models/pooldeck_markdown_ast.dart';
import 'package:pooldeck/domain/models/pooldeck_markdown_table_syntax.dart';

export 'package:pooldeck/domain/models/pooldeck_markdown_ast.dart';

/// Pure-Dart adapter over `package:markdown` (CommonMark 0.31 + GFM) that
/// enforces strict URI safety, HTML inertness, and DoS/memory budgets.
class PoolDeckMarkdownParser {
  const PoolDeckMarkdownParser._();

  static const int kMaxRenderedChars = 64 * 1024;
  static const int kMaxBlocks = 400;
  static const int kMaxTableColumns = 24;
  static const int kMaxTableRows = 200;
  static const int kMaxTableCells = 1500;
  static const int kMaxQuoteDepth = 2;
  static const int kMaxListDepth = 2;
  static const int kMaxInlineDepth = 16;

  static final RegExp _unsafeUriChars = RegExp(r'[\x00-\x1F\x7F\s]');
  static final RegExp _inlineBrPattern = RegExp(
    r'[ \t]*<br[ \t]{0,8}/?>[ \t]*',
    caseSensitive: false,
  );
  static final RegExp _leadingHorizontalSpace = RegExp(r'^[ \t]+');
  static final RegExp _trailingHorizontalSpace = RegExp(r'[ \t]+$');

  static const Set<String> _blockTags = <String>{
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'p',
    'pre',
    'ul',
    'ol',
    'blockquote',
    'table',
    'hr',
    'section',
    'div',
  };

  /// Validates that [uri] (and optional [rawHref]) is a safe, unambiguous
  /// `http://` or `https://` URI with a valid non-empty host, valid port,
  /// empty `userInfo`, no backslash/at-sign authority ambiguity, and zero ASCII
  /// control characters or whitespace.
  static bool isSafeHttpUri(Uri? uri, {String? rawHref}) {
    if (uri == null) return false;
    if (rawHref != null) {
      if (_unsafeUriChars.hasMatch(rawHref)) return false;
      final schemeSep = rawHref.indexOf('://');
      if (schemeSep != -1) {
        final afterScheme = rawHref.substring(schemeSep + 3);
        final endAuthority = afterScheme.indexOf(RegExp(r'[/?#]'));
        final rawAuthority = endAuthority == -1
            ? afterScheme
            : afterScheme.substring(0, endAuthority);
        if (rawAuthority.contains('@') || rawAuthority.contains(r'\')) {
          return false;
        }
      }
    }
    final serialized = uri.toString();
    if (_unsafeUriChars.hasMatch(serialized)) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    if (!uri.hasAuthority) return false;
    if (uri.userInfo.isNotEmpty || uri.authority.contains('@')) return false;
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return false;
    if (!_isSafeHost(uri.host)) return false;
    return true;
  }

  static bool _isSafeHost(String host) {
    if (host.isEmpty || host == '.' || host == '..') return false;
    for (var i = 0; i < host.length; i++) {
      final cu = host.codeUnitAt(i);
      final isAlphaNum = (cu >= 0x30 && cu <= 0x39) ||
          (cu >= 0x41 && cu <= 0x5A) ||
          (cu >= 0x61 && cu <= 0x7A);
      if (isAlphaNum || cu == 0x2E || cu == 0x2D || cu == 0x3A || cu == 0x5F) {
        continue;
      }
      if (cu == 0x25) {
        // Only permit UTF-8 high bytes (%80..%FF) for IDN hosts; reject ASCII
        // percent escapes (%00..%7F like %40, %5C, %2F) and malformed escapes.
        if (i + 2 >= host.length) return false;
        final hi = _hexVal(host.codeUnitAt(i + 1));
        final lo = _hexVal(host.codeUnitAt(i + 2));
        if (hi < 8 || lo < 0) return false;
        i += 2;
        continue;
      }
      return false;
    }
    return true;
  }

  static int _hexVal(int cu) {
    if (cu >= 0x30 && cu <= 0x39) return cu - 0x30;
    if (cu >= 0x41 && cu <= 0x46) return cu - 0x41 + 10;
    if (cu >= 0x61 && cu <= 0x66) return cu - 0x61 + 10;
    return -1;
  }

  /// Parses [input] with a fresh `md.Document` instance into a bounded,
  /// sanitized [MarkdownDocument].
  static MarkdownDocument parse(String input) {
    final originalCharCount = input.length;
    if (input.trim().isEmpty) {
      return MarkdownDocument(
        blocks: const <MarkdownBlock>[],
        isTruncated: false,
        originalCharCount: originalCharCount,
      );
    }

    final normalized = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    var truncated = false;
    var safeInput = normalized;
    if (safeInput.length > kMaxRenderedChars) {
      truncated = true;
      safeInput = _sliceSafely(safeInput, kMaxRenderedChars);
    }

    final tableSyntax = PoolDeckBoundedTableSyntax(
      maxColumns: kMaxTableColumns,
      maxRows: kMaxTableRows,
      maxCells: kMaxTableCells,
    );
    final extensionSet = md.ExtensionSet(
      <md.BlockSyntax>[
        for (final syntax in md.ExtensionSet.gitHubFlavored.blockSyntaxes)
          if (syntax is md.TableSyntax) tableSyntax else syntax,
      ],
      md.ExtensionSet.gitHubFlavored.inlineSyntaxes,
    );
    final document = md.Document(
      extensionSet: extensionSet,
      encodeHtml: false,
    );
    final rawNodes = document.parse(safeInput);
    final mapper = _AstMapper(
      isTruncated: truncated || tableSyntax.wasTruncated,
    );
    final blocks = mapper.mapBlocks(rawNodes, quoteDepth: 0, listDepth: 0);

    return MarkdownDocument(
      blocks: List<MarkdownBlock>.unmodifiable(blocks),
      isTruncated: mapper.isTruncated,
      originalCharCount: originalCharCount,
    );
  }

  /// Slices [text] at or before [maxChars], preferring a nearby newline and
  /// never splitting a UTF-16 surrogate pair (`0xD800..0xDBFF`).
  static String _sliceSafely(String text, int maxChars) {
    var cut = maxChars;
    final lastNl = text.lastIndexOf('\n', cut);
    if (lastNl > 0 && cut - lastNl <= 1024) {
      cut = lastNl;
    }
    if (cut > 0 && cut < text.length) {
      final prevUnit = text.codeUnitAt(cut - 1);
      if (prevUnit >= 0xD800 && prevUnit <= 0xDBFF) {
        cut -= 1;
      }
    }
    return text.substring(0, cut);
  }

  /// Linear-time `<!-- ... -->` comment stripper immune to backtracking ReDoS.
  static String _stripHtmlComments(String text) {
    if (!text.contains('<!--')) return text;
    final buffer = StringBuffer();
    var cursor = 0;
    while (cursor < text.length) {
      final start = text.indexOf('<!--', cursor);
      if (start == -1) {
        buffer.write(text.substring(cursor));
        break;
      }
      final end = text.indexOf('-->', start + 4);
      if (end == -1) {
        buffer.write(text.substring(cursor));
        break;
      }
      buffer.write(text.substring(cursor, start));
      cursor = end + 3;
    }
    return buffer.toString();
  }

  /// Unescapes the 4 HTML attribute entities added by `markdown`'s `ImageSyntax`.
  static String _unescapeImageAlt(String rawAlt) => rawAlt
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');

  static String _normalizeInlineText(String raw) {
    final noComments = _stripHtmlComments(raw);
    if (noComments.isEmpty) return '';
    // Normalize soft prose newlines first, then turn explicit <br> into '\n'.
    final softNormalized = noComments.replaceAll('\n', ' ');
    return softNormalized.replaceAll(_inlineBrPattern, '\n');
  }
}

class _AstMapper {
  _AstMapper({required this.isTruncated});

  bool isTruncated;
  int _blockCount = 0;
  int _totalTableCells = 0;

  bool _tryConsumeBlock() {
    if (_blockCount >= PoolDeckMarkdownParser.kMaxBlocks) {
      isTruncated = true;
      return false;
    }
    _blockCount++;
    return true;
  }

  List<MarkdownBlock> mapBlocks(
    List<md.Node> nodes, {
    required int quoteDepth,
    required int listDepth,
  }) {
    final out = <MarkdownBlock>[];
    for (final node in nodes) {
      if (_blockCount >= PoolDeckMarkdownParser.kMaxBlocks) {
        isTruncated = true;
        break;
      }
      if (node is md.Text) {
        final block = _mapTopLevelText(node.text);
        if (block != null) out.add(block);
      } else if (node is md.Element) {
        out.addAll(
          _mapBlockElement(node, quoteDepth: quoteDepth, listDepth: listDepth),
        );
      }
    }
    return out;
  }

  MdParagraphBlock? _mapTopLevelText(String raw) {
    final stripped = PoolDeckMarkdownParser._stripHtmlComments(raw).trim();
    if (stripped.isEmpty) return null;
    final cleaned = stripped.replaceAll(
      PoolDeckMarkdownParser._inlineBrPattern,
      '\n',
    );
    if (cleaned.trim().isEmpty) return null;
    if (!_tryConsumeBlock()) return null;
    return MdParagraphBlock(inlines: <MdInline>[MdTextInline(cleaned)]);
  }

  List<MarkdownBlock> _mapBlockElement(
    md.Element element, {
    required int quoteDepth,
    required int listDepth,
  }) {
    final tag = element.tag;
    switch (tag) {
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        final inlines = _mapInlines(element.children ?? const <md.Node>[]);
        if (inlines.isEmpty || !_tryConsumeBlock()) return const [];
        return <MarkdownBlock>[
          MdHeadingBlock(level: int.parse(tag.substring(1)), inlines: inlines),
        ];
      case 'p':
        final inlines = _mapInlines(element.children ?? const <md.Node>[]);
        if (inlines.isEmpty || !_tryConsumeBlock()) return const [];
        return <MarkdownBlock>[MdParagraphBlock(inlines: inlines)];
      case 'pre':
        if (!_tryConsumeBlock()) return const [];
        return <MarkdownBlock>[_mapCodeBlock(element)];
      case 'hr':
        if (!_tryConsumeBlock()) return const [];
        return const <MarkdownBlock>[MdDividerBlock()];
      case 'blockquote':
        return _mapBlockquote(
          element,
          quoteDepth: quoteDepth,
          listDepth: listDepth,
        );
      case 'ul':
      case 'ol':
        return _mapList(element, quoteDepth: quoteDepth, listDepth: listDepth);
      case 'table':
        final table = _mapTable(element);
        if (table == null || !_tryConsumeBlock()) return const [];
        return <MarkdownBlock>[table];
      default:
        return _unwrapUnknownBlock(
          element,
          quoteDepth: quoteDepth,
          listDepth: listDepth,
        );
    }
  }

  MdCodeBlock _mapCodeBlock(md.Element pre) {
    md.Element? codeEl;
    for (final child in pre.children ?? const <md.Node>[]) {
      if (child is md.Element && child.tag == 'code') {
        codeEl = child;
        break;
      }
    }
    final rawCode = codeEl?.textContent ?? pre.textContent;
    final code = rawCode.endsWith('\n')
        ? rawCode.substring(0, rawCode.length - 1)
        : rawCode;
    final classAttr = codeEl?.attributes['class']?.trim() ?? '';
    String? language;
    if (classAttr.startsWith('language-')) {
      final candidate = classAttr.substring('language-'.length).trim();
      if (candidate.isNotEmpty) language = candidate;
    }
    return MdCodeBlock(code: code, language: language);
  }

  List<MarkdownBlock> _mapBlockquote(
    md.Element element, {
    required int quoteDepth,
    required int listDepth,
  }) {
    final children = element.children ?? const <md.Node>[];
    if (quoteDepth >= PoolDeckMarkdownParser.kMaxQuoteDepth) {
      return mapBlocks(children, quoteDepth: quoteDepth, listDepth: listDepth);
    }
    if (!_tryConsumeBlock()) return const [];
    final inner = mapBlocks(
      children,
      quoteDepth: quoteDepth + 1,
      listDepth: listDepth,
    );
    if (inner.isEmpty) return const [];
    return <MarkdownBlock>[MdQuoteBlock(blocks: inner)];
  }

  List<MarkdownBlock> _mapList(
    md.Element element, {
    required int quoteDepth,
    required int listDepth,
  }) {
    final children = element.children ?? const <md.Node>[];
    final ordered = element.tag == 'ol';
    final startIndex =
        ordered ? (int.tryParse(element.attributes['start'] ?? '') ?? 1) : 1;

    if (listDepth >= PoolDeckMarkdownParser.kMaxListDepth) {
      final flattened = <MarkdownBlock>[];
      for (final child in children) {
        if (_blockCount >= PoolDeckMarkdownParser.kMaxBlocks) {
          isTruncated = true;
          break;
        }
        if (child is md.Element && child.tag == 'li') {
          final item = _mapListItem(
            child,
            quoteDepth: quoteDepth,
            listDepth: listDepth,
          );
          flattened.addAll(item.blocks);
        } else if (child is md.Element) {
          flattened.addAll(
            _mapBlockElement(
              child,
              quoteDepth: quoteDepth,
              listDepth: listDepth,
            ),
          );
        }
      }
      return flattened;
    }

    if (!_tryConsumeBlock()) return const [];
    final items = <MdListItem>[];
    for (final child in children) {
      if (_blockCount >= PoolDeckMarkdownParser.kMaxBlocks) {
        isTruncated = true;
        break;
      }
      if (child is md.Element && child.tag == 'li') {
        final item = _mapListItem(
          child,
          quoteDepth: quoteDepth,
          listDepth: listDepth + 1,
        );
        if (item.blocks.isNotEmpty) {
          items.add(item);
        } else if (item.checked != null) {
          if (!_tryConsumeBlock()) break;
          items.add(item);
        }
      }
    }
    if (items.isEmpty) return const [];
    return <MarkdownBlock>[
      MdListBlock(items: items, ordered: ordered, startIndex: startIndex),
    ];
  }

  MdListItem _mapListItem(
    md.Element li, {
    required int quoteDepth,
    required int listDepth,
  }) {
    final rawChildren = List<md.Node>.of(li.children ?? const <md.Node>[]);
    bool? checked;

    if (rawChildren.isNotEmpty && _isCheckbox(rawChildren.first)) {
      checked = _isCheckboxChecked(rawChildren.first as md.Element);
      rawChildren.removeAt(0);
    } else if (rawChildren.isNotEmpty &&
        rawChildren.first is md.Element &&
        (rawChildren.first as md.Element).tag == 'p') {
      final firstP = rawChildren.first as md.Element;
      final pChildren = firstP.children ?? const <md.Node>[];
      if (pChildren.isNotEmpty && _isCheckbox(pChildren.first)) {
        checked = _isCheckboxChecked(pChildren.first as md.Element);
        final rest = List<md.Node>.of(pChildren.sublist(1));
        if (rest.isNotEmpty && rest.first is md.Text) {
          final trimmed = (rest.first as md.Text).text.replaceFirst(
            PoolDeckMarkdownParser._leadingHorizontalSpace,
            '',
          );
          if (trimmed.isEmpty) {
            rest.removeAt(0);
          } else {
            rest[0] = md.Text(trimmed);
          }
        }
        rawChildren[0] = md.Element('p', rest);
      }
    }

    final blocks = <MarkdownBlock>[];
    final pendingInlines = <md.Node>[];

    void flushPendingInlines() {
      if (pendingInlines.isEmpty) return;
      final mapped = _trimBoundaryWhitespace(_mapInlines(pendingInlines));
      pendingInlines.clear();
      if (mapped.isNotEmpty && _tryConsumeBlock()) {
        blocks.add(MdParagraphBlock(inlines: mapped));
      }
    }

    for (final child in rawChildren) {
      if (child is md.Element &&
          PoolDeckMarkdownParser._blockTags.contains(child.tag)) {
        flushPendingInlines();
        if (_blockCount >= PoolDeckMarkdownParser.kMaxBlocks) {
          isTruncated = true;
          break;
        }
        blocks.addAll(
          _mapBlockElement(child, quoteDepth: quoteDepth, listDepth: listDepth),
        );
      } else {
        pendingInlines.add(child);
      }
    }
    flushPendingInlines();

    return MdListItem(blocks: blocks, checked: checked);
  }

  MdTableBlock? _mapTable(md.Element tableEl) {
    final headRows = <md.Element>[];
    final bodyRows = <md.Element>[];
    for (final child in tableEl.children ?? const <md.Node>[]) {
      if (child is! md.Element) continue;
      if (child.tag == 'thead') {
        headRows.addAll(_childElements(child, 'tr'));
      } else if (child.tag == 'tbody') {
        bodyRows.addAll(_childElements(child, 'tr'));
      } else if (child.tag == 'tr') {
        bodyRows.add(child);
      }
    }
    if (headRows.isEmpty && bodyRows.isNotEmpty) {
      headRows.add(bodyRows.removeAt(0));
    }
    if (headRows.isEmpty) return null;

    final rawHeaderCells = _extractRowCells(headRows.first);
    if (rawHeaderCells.isEmpty) return null;

    var colCount = rawHeaderCells.length;
    if (colCount > PoolDeckMarkdownParser.kMaxTableColumns) {
      colCount = PoolDeckMarkdownParser.kMaxTableColumns;
      isTruncated = true;
    }
    if (_totalTableCells + colCount > PoolDeckMarkdownParser.kMaxTableCells) {
      isTruncated = true;
      return null;
    }

    final headers = <List<MdInline>>[];
    final alignments = <MdTableAlignment>[];
    for (var c = 0; c < colCount; c++) {
      final cell = rawHeaderCells[c];
      headers.add(_mapInlines(cell.children ?? const <md.Node>[]));
      alignments.add(_parseAlignment(cell.attributes['align']));
    }

    _totalTableCells += colCount;
    final rows = <List<List<MdInline>>>[];
    for (final tr in bodyRows) {
      if (rows.length >= PoolDeckMarkdownParser.kMaxTableRows ||
          _totalTableCells + colCount > PoolDeckMarkdownParser.kMaxTableCells) {
        isTruncated = true;
        break;
      }
      final rawCells = _extractRowCells(tr);
      if (rawCells.length > PoolDeckMarkdownParser.kMaxTableColumns) {
        isTruncated = true;
      }
      final rowCells = <List<MdInline>>[];
      for (var c = 0; c < colCount; c++) {
        if (c < rawCells.length) {
          rowCells.add(_mapInlines(rawCells[c].children ?? const <md.Node>[]));
        } else {
          rowCells.add(const <MdInline>[]);
        }
      }
      rows.add(rowCells);
      _totalTableCells += colCount;
    }

    return MdTableBlock(
      headers: headers,
      alignments: alignments,
      rows: rows,
    );
  }

  List<MarkdownBlock> _unwrapUnknownBlock(
    md.Element element, {
    required int quoteDepth,
    required int listDepth,
  }) {
    final children = element.children ?? const <md.Node>[];
    if (children.isEmpty) return const [];
    final hasBlockChild = children.any(
      (c) =>
          c is md.Element && PoolDeckMarkdownParser._blockTags.contains(c.tag),
    );
    if (hasBlockChild) {
      return mapBlocks(children, quoteDepth: quoteDepth, listDepth: listDepth);
    }
    final inlines = _mapInlines(children);
    if (inlines.isEmpty || !_tryConsumeBlock()) return const [];
    return <MarkdownBlock>[MdParagraphBlock(inlines: inlines)];
  }

  List<MdInline> _mapInlines(List<md.Node> nodes, {int depth = 0}) {
    if (nodes.isEmpty) return const <MdInline>[];
    if (depth >= PoolDeckMarkdownParser.kMaxInlineDepth) {
      final flattened = PoolDeckMarkdownParser._normalizeInlineText(
        nodes.map((n) => n.textContent).join(),
      );
      return flattened.isEmpty
          ? const <MdInline>[]
          : <MdInline>[MdTextInline(flattened)];
    }

    final out = <MdInline>[];
    for (final node in nodes) {
      if (node is md.Text) {
        final cleaned = PoolDeckMarkdownParser._normalizeInlineText(node.text);
        if (cleaned.isNotEmpty) {
          _appendText(out, cleaned);
        }
      } else if (node is md.Element) {
        _mapInlineElement(node, out, depth: depth);
      }
    }
    return out;
  }

  void _mapInlineElement(
    md.Element element,
    List<MdInline> out, {
    required int depth,
  }) {
    final children = element.children ?? const <md.Node>[];
    switch (element.tag) {
      case 'br':
        _appendText(out, '\n');
      case 'code':
        if (element.textContent.isNotEmpty) {
          out.add(MdCodeInline(element.textContent));
        }
      case 'strong':
      case 'b':
        final mapped = _mapInlines(children, depth: depth + 1);
        if (mapped.isNotEmpty) {
          out.add(MdStyledInline(children: mapped, bold: true));
        }
      case 'em':
      case 'i':
        final mapped = _mapInlines(children, depth: depth + 1);
        if (mapped.isNotEmpty) {
          out.add(MdStyledInline(children: mapped, italic: true));
        }
      case 'del':
      case 's':
        final mapped = _mapInlines(children, depth: depth + 1);
        if (mapped.isNotEmpty) {
          out.add(MdStyledInline(children: mapped, strikethrough: true));
        }
      case 'a':
        if (element.attributes['class'] == 'footnote-backref') {
          _trimTrailingInlineSpace(out);
          break;
        }
        final rawHref = element.attributes['href'];
        final uri = rawHref != null ? Uri.tryParse(rawHref) : null;
        final label = _mapInlines(children, depth: depth + 1);
        if (PoolDeckMarkdownParser.isSafeHttpUri(uri, rawHref: rawHref)) {
          final effectiveLabel = label.isNotEmpty
              ? label
              : <MdInline>[MdTextInline(uri!.toString())];
          out.add(MdLinkInline(label: effectiveLabel, uri: uri!));
        } else {
          for (final item in label) {
            if (item is MdTextInline) {
              _appendText(out, item.text);
            } else {
              out.add(item);
            }
          }
        }
      case 'img':
        final rawAlt = element.attributes['alt'] ?? '';
        final alt = PoolDeckMarkdownParser._unescapeImageAlt(rawAlt).trim();
        _appendText(out, alt.isNotEmpty ? alt : '[image]');
      case 'input':
        break;
      default:
        // Unwrap `sup` (GFM footnotes) and any unknown inline tags cleanly.
        for (final item in _mapInlines(children, depth: depth + 1)) {
          if (item is MdTextInline) {
            _appendText(out, item.text);
          } else {
            out.add(item);
          }
        }
    }
  }

  static void _appendText(List<MdInline> out, String text) {
    var next = text;
    if (out.isNotEmpty && out.last is MdTextInline) {
      var prevText = (out.last as MdTextInline).text;
      if (next.startsWith('\n')) {
        prevText = prevText.replaceFirst(
          PoolDeckMarkdownParser._trailingHorizontalSpace,
          '',
        );
      }
      if (prevText.endsWith('\n')) {
        next = next.replaceFirst(
          PoolDeckMarkdownParser._leadingHorizontalSpace,
          '',
        );
      }
      final combined = '$prevText$next';
      if (combined.isEmpty) {
        out.removeLast();
      } else {
        out[out.length - 1] = MdTextInline(combined);
      }
    } else if (next.isNotEmpty) {
      out.add(MdTextInline(next));
    }
  }

  static void _trimTrailingInlineSpace(List<MdInline> out) {
    if (out.isEmpty || out.last is! MdTextInline) return;
    final trimmed = (out.last as MdTextInline).text.replaceFirst(
      PoolDeckMarkdownParser._trailingHorizontalSpace,
      '',
    );
    if (trimmed.isEmpty) {
      out.removeLast();
    } else {
      out[out.length - 1] = MdTextInline(trimmed);
    }
  }

  static List<MdInline> _trimBoundaryWhitespace(List<MdInline> inlines) {
    if (inlines.isEmpty) return inlines;
    final list = List<MdInline>.of(inlines);
    while (list.isNotEmpty && list.first is MdTextInline) {
      final text = (list.first as MdTextInline).text.trimLeft();
      if (text.isEmpty) {
        list.removeAt(0);
      } else {
        list[0] = MdTextInline(text);
        break;
      }
    }
    while (list.isNotEmpty && list.last is MdTextInline) {
      final text = (list.last as MdTextInline).text.trimRight();
      if (text.isEmpty) {
        list.removeLast();
      } else {
        list[list.length - 1] = MdTextInline(text);
        break;
      }
    }
    return list;
  }

  static bool _isCheckbox(md.Node node) =>
      node is md.Element &&
      node.tag == 'input' &&
      node.attributes['type'] == 'checkbox';

  static bool _isCheckboxChecked(md.Element checkbox) =>
      checkbox.attributes.containsKey('checked') &&
      checkbox.attributes['checked'] != 'false';

  static List<md.Element> _childElements(md.Element parent, String tag) => [
        for (final child in parent.children ?? const <md.Node>[])
          if (child is md.Element && child.tag == tag) child,
      ];

  static List<md.Element> _extractRowCells(md.Element tr) => [
        for (final child in tr.children ?? const <md.Node>[])
          if (child is md.Element && (child.tag == 'th' || child.tag == 'td'))
            child,
      ];

  static MdTableAlignment _parseAlignment(String? raw) => switch (raw) {
        'center' => MdTableAlignment.center,
        'right' => MdTableAlignment.right,
        _ => MdTableAlignment.left,
      };
}
