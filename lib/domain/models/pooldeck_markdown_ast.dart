/// Column text alignment for parsed GFM tables (pure Dart, UI-agnostic).
enum MdTableAlignment {
  left,
  center,
  right,
}

/// Security-sanitized, bounded Markdown document AST ready for Flutter rendering.
class MarkdownDocument {
  const MarkdownDocument({
    required this.blocks,
    required this.isTruncated,
    required this.originalCharCount,
  });

  final List<MarkdownBlock> blocks;
  final bool isTruncated;
  final int originalCharCount;
}

/// Base sealed class for block-level Markdown AST nodes.
sealed class MarkdownBlock {
  const MarkdownBlock();
}

final class MdHeadingBlock extends MarkdownBlock {
  const MdHeadingBlock({
    required this.level,
    required this.inlines,
  });

  /// Heading level in the range `1..6`.
  final int level;
  final List<MdInline> inlines;
}

final class MdParagraphBlock extends MarkdownBlock {
  const MdParagraphBlock({required this.inlines});

  final List<MdInline> inlines;
}

final class MdCodeBlock extends MarkdownBlock {
  const MdCodeBlock({
    required this.code,
    this.language,
  });

  final String code;
  final String? language;
}

final class MdListItem {
  const MdListItem({
    required this.blocks,
    this.checked,
  });

  final List<MarkdownBlock> blocks;

  /// Non-null for GFM task list items (`true` = checked, `false` = unchecked).
  final bool? checked;
}

final class MdListBlock extends MarkdownBlock {
  const MdListBlock({
    required this.items,
    required this.ordered,
    this.startIndex = 1,
  });

  final List<MdListItem> items;
  final bool ordered;
  final int startIndex;
}

final class MdQuoteBlock extends MarkdownBlock {
  const MdQuoteBlock({required this.blocks});

  final List<MarkdownBlock> blocks;
}

final class MdTableBlock extends MarkdownBlock {
  const MdTableBlock({
    required this.headers,
    required this.alignments,
    required this.rows,
  });

  final List<List<MdInline>> headers;
  final List<MdTableAlignment> alignments;
  final List<List<List<MdInline>>> rows;
}

final class MdDividerBlock extends MarkdownBlock {
  const MdDividerBlock();
}

/// Base sealed class for inline Markdown AST nodes.
sealed class MdInline {
  const MdInline();
}

final class MdTextInline extends MdInline {
  const MdTextInline(this.text);

  final String text;
}

final class MdCodeInline extends MdInline {
  const MdCodeInline(this.code);

  final String code;
}

final class MdStyledInline extends MdInline {
  const MdStyledInline({
    required this.children,
    this.bold = false,
    this.italic = false,
    this.strikethrough = false,
  });

  final List<MdInline> children;
  final bool bold;
  final bool italic;
  final bool strikethrough;
}

final class MdLinkInline extends MdInline {
  const MdLinkInline({
    required this.label,
    required this.uri,
  });

  final List<MdInline> label;
  final Uri uri;
}
