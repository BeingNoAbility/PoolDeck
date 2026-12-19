import 'package:markdown/markdown.dart' as md;

/// Bounded GFM [md.TableSyntax] replacement that enforces column, row, and
/// document-wide cell budgets *during* block parsing.
///
/// Unlike `package:markdown`'s built-in `TableSyntax` (which pads up to
/// `0x40000` synthetic `<td>` elements per table and retreats on overflow so
/// trailing pipe rows spill out as raw paragraphs), this syntax:
/// - Allocates at most [maxColumns] cells per row and [maxCells] cells across
///   all tables in a document.
/// - Cleanly consumes any remaining body lines of a truncated table so skipped
///   rows never leak out as raw pipe-delimited paragraphs.
class PoolDeckBoundedTableSyntax extends md.TableSyntax {
  PoolDeckBoundedTableSyntax({
    required this.maxColumns,
    required this.maxRows,
    required this.maxCells,
  });

  final int maxColumns;
  final int maxRows;
  final int maxCells;

  bool wasTruncated = false;
  int _totalCells = 0;

  static const int _space = 0x20;
  static const int _tab = 0x09;
  static const int _colon = 0x3A;
  static const int _backslash = 0x5C;
  static const int _pipe = 0x7C;

  @override
  md.Node? parse(md.BlockParser parser) {
    final nextLine = parser.next;
    if (nextLine == null) return null;

    final alignResult = _parseAlignmentsBounded(nextLine.content, maxColumns);
    final totalColumns = alignResult.totalColumns;
    if (totalColumns == 0) return null;

    final keptAlignments = alignResult.kept;
    final keptCols = keptAlignments.length;
    final headerResult = _parseRowCellsBounded(
      parser.current.content,
      maxKeep: keptCols,
    );
    if (headerResult.totalCells != totalColumns) {
      return null;
    }

    // Consume header row and alignment divider row.
    parser.advance();
    parser.advance();

    if (totalColumns > maxColumns) {
      wasTruncated = true;
    }

    if (_totalCells + keptCols > maxCells) {
      wasTruncated = true;
      _consumeRemainingRows(parser);
      return md.Element.empty('table');
    }

    final head = md.Element('thead', <md.Node>[
      md.Element('tr', _buildRowCells(headerResult.kept, keptAlignments, 'th')),
    ]);
    _totalCells += keptCols;

    final rows = <md.Node>[];
    while (!parser.isDone && !md.BlockSyntax.isAtBlockEnd(parser)) {
      if (rows.length >= maxRows || _totalCells + keptCols > maxCells) {
        wasTruncated = true;
        _consumeRemainingRows(parser);
        break;
      }
      final rowResult = _parseRowCellsBounded(
        parser.current.content,
        maxKeep: keptCols,
      );
      parser.advance();
      if (rowResult.totalCells > maxColumns) {
        wasTruncated = true;
      }
      rows.add(
        md.Element('tr', _buildRowCells(rowResult.kept, keptAlignments, 'td')),
      );
      _totalCells += keptCols;
    }

    if (rows.isEmpty) {
      return md.Element('table', <md.Node>[head]);
    }
    return md.Element('table', <md.Node>[head, md.Element('tbody', rows)]);
  }

  void _consumeRemainingRows(md.BlockParser parser) {
    while (!parser.isDone && !md.BlockSyntax.isAtBlockEnd(parser)) {
      parser.advance();
    }
  }

  static List<md.Node> _buildRowCells(
    List<String> values,
    List<String?> alignments,
    String cellTag,
  ) {
    final cells = <md.Node>[];
    for (var i = 0; i < alignments.length; i++) {
      final cell = i < values.length
          ? md.Element(cellTag, <md.Node>[md.UnparsedContent(values[i])])
          : md.Element(cellTag, <md.Node>[]);
      final align = alignments[i];
      if (align != null) {
        cell.attributes['align'] = align;
      }
      cells.add(cell);
    }
    return cells;
  }

  static ({List<String?> kept, int totalColumns}) _parseAlignmentsBounded(
    String line,
    int maxKeep,
  ) {
    final kept = <String?>[];
    var totalColumns = 0;
    var started = false;
    var hitDash = false;
    String? alignment;

    for (var i = 0; i < line.length; i++) {
      final char = line.codeUnitAt(i);
      if (char == _space || char == _tab || (!started && char == _pipe)) {
        continue;
      }
      started = true;

      if (char == _colon) {
        if (hitDash) {
          alignment = alignment == 'left' ? 'center' : 'right';
        } else {
          alignment = 'left';
        }
      }

      if (char == _pipe) {
        if (kept.length < maxKeep) kept.add(alignment);
        totalColumns++;
        hitDash = false;
        alignment = null;
      } else {
        hitDash = true;
      }
    }

    if (hitDash) {
      if (kept.length < maxKeep) kept.add(alignment);
      totalColumns++;
    }

    return (kept: kept, totalColumns: totalColumns);
  }

  static ({List<String> kept, int totalCells}) _parseRowCellsBounded(
    String line, {
    required int maxKeep,
  }) {
    final kept = <String>[];
    var totalCells = 0;
    var index = _walkPastOpeningPipe(line);
    final cellBuffer = StringBuffer();

    while (true) {
      if (index >= line.length) {
        if (kept.length < maxKeep) {
          kept.add(cellBuffer.toString().trimRight());
        }
        cellBuffer.clear();
        totalCells++;
        break;
      }
      final ch = line.codeUnitAt(index);
      if (ch == _backslash) {
        if (index == line.length - 1) {
          if (kept.length < maxKeep) cellBuffer.writeCharCode(ch);
          if (kept.length < maxKeep) {
            kept.add(cellBuffer.toString().trimRight());
          }
          cellBuffer.clear();
          totalCells++;
          break;
        }
        final escaped = line.codeUnitAt(index + 1);
        if (kept.length < maxKeep) {
          if (escaped == _pipe) {
            cellBuffer.writeCharCode(escaped);
          } else {
            cellBuffer
              ..writeCharCode(ch)
              ..writeCharCode(escaped);
          }
        }
        index += 2;
      } else if (ch == _pipe) {
        if (kept.length < maxKeep) {
          kept.add(cellBuffer.toString().trimRight());
        }
        cellBuffer.clear();
        totalCells++;
        index++;
        index = _walkPastWhitespace(line, index);
        if (index >= line.length) {
          break;
        }
      } else {
        if (kept.length < maxKeep) cellBuffer.writeCharCode(ch);
        index++;
      }
    }

    return (kept: kept, totalCells: totalCells);
  }

  static int _walkPastWhitespace(String line, int index) {
    while (index < line.length) {
      final ch = line.codeUnitAt(index);
      if (ch != _space && ch != _tab) break;
      index++;
    }
    return index;
  }

  static int _walkPastOpeningPipe(String line) {
    var index = 0;
    while (index < line.length) {
      final ch = line.codeUnitAt(index);
      if (ch == _pipe) {
        index++;
        index = _walkPastWhitespace(line, index);
      }
      if (ch != _space && ch != _tab) break;
      index++;
    }
    return index;
  }
}
