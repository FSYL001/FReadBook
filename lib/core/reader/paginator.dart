import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/chapter.dart';
import '../../models/reading_settings.dart';
import 'reader_typography.dart';

/// 分页后的一页内容单元：一段文字切片、一张图片或一条分隔线。
class PageUnit {
  final int blockIndex;

  /// 所属章节在整本书中的索引（支持跨章连续分页）。
  final int chapterIndex;

  /// 在所属文字块纯文本内的起止字符偏移。
  final int startChar;
  final int endChar;

  final bool isBlockStart;
  final bool isBlockEnd;
  final bool isImage;
  final bool isDivider;
  final String? imageName;
  final double imageDisplayWidth;
  final double imageDisplayHeight;
  final double spacingAfter;

  const PageUnit({
    required this.blockIndex,
    this.chapterIndex = 0,
    required this.startChar,
    required this.endChar,
    required this.isBlockStart,
    required this.isBlockEnd,
    this.isImage = false,
    this.isDivider = false,
    this.imageName,
    this.imageDisplayWidth = 0,
    this.imageDisplayHeight = 0,
    required this.spacingAfter,
  });
}

/// 分页中的一页。
class PagedPage {
  final List<PageUnit> units;

  /// 本页起始位置对应的章节索引与章节内纯文本偏移。
  final int startChapterIndex;
  final int startCharOffset;

  const PagedPage({
    required this.units,
    required this.startCharOffset,
    this.startChapterIndex = 0,
  });
}

/// 分页算法：按句子/短句把段落切成小单元，用 TextPainter 测量高度后装入页面。
///
/// 之所以按小单元分页而不是按行硬切：每个单元至少包含完整的一行或多行，
/// 翻页不会把一行字从中间裁断；句号/问号/叹号处切句，阅读节奏也比较自然。
class ReaderPaginator {
  ReaderPaginator._();

  /// 单个文字单元的最大字符数（超过则在逗号/空格或安全位置强制切开）。
  static const int maxChunkChars = 90;

  /// 软切分位置（逗号、分号、空格等）的最小累计字符数。
  static const int softBreakChars = 55;

  static List<PagedPage> paginate({
    required Chapter chapter,
    required ReaderSettings settings,
    required double contentWidth,
    required double pageHeight,
    required Map<String, ({int width, int height})> imageSizes,
  }) {
    return paginateChapters(
      chapters: [chapter],
      settings: settings,
      contentWidth: contentWidth,
      pageHeight: pageHeight,
      imageSizes: imageSizes,
    );
  }

  /// 跨章节连续分页：上一章末尾的剩余空间会继续排入下一章内容，
  /// 因此同一页可以同时包含相邻两章。
  static List<PagedPage> paginateChapters({
    required List<Chapter> chapters,
    int startChapterIndex = 0,
    required ReaderSettings settings,
    required double contentWidth,
    required double pageHeight,
    required Map<String, ({int width, int height})> imageSizes,
  }) {
    if (contentWidth <= 0 || pageHeight <= 0) {
      return [
        PagedPage(
          units: const [],
          startCharOffset: 0,
          startChapterIndex: startChapterIndex,
        ),
      ];
    }
    final pages = <PagedPage>[];
    final currentUnits = <PageUnit>[];
    var cursorY = 0.0;

    int pageStartOffset = 0;
    int pageStartChapter = startChapterIndex;
    bool hasPageStart = false;

    void setPageStart(PageUnit unit) {
      final local = (unit.chapterIndex - startChapterIndex)
          .clamp(0, chapters.length - 1);
      pageStartChapter = unit.chapterIndex;
      pageStartOffset = _unitStartOffset(chapters[local], unit);
      hasPageStart = true;
    }

    void flushPage() {
      if (currentUnits.isEmpty) return;
      pages.add(PagedPage(
        units: List<PageUnit>.unmodifiable(currentUnits),
        startCharOffset: pageStartOffset,
        startChapterIndex: pageStartChapter,
      ));
      currentUnits.clear();
      cursorY = 0;
      hasPageStart = false;
    }

    void addUnit(PageUnit unit, double height) {
      if (!hasPageStart) {
        setPageStart(unit);
      }
      if (currentUnits.isNotEmpty && cursorY + height > pageHeight + 0.01) {
        flushPage();
        setPageStart(unit);
      }
      currentUnits.add(unit);
      cursorY += height + unit.spacingAfter;
    }

    for (var localChapter = 0; localChapter < chapters.length; localChapter++) {
      final chapter = chapters[localChapter];
      final chapterIndex = startChapterIndex + localChapter;
      for (var bi = 0; bi < chapter.blocks.length; bi++) {
      final block = chapter.blocks[bi];
      if (block.kind == BlockKind.image) {
        String? imageName;
        for (final r in block.runs) {
          if (r.isImage && r.image != null) {
            imageName = r.image;
            break;
          }
        }
        if (imageName == null) continue;
        final inline = block.runs.firstWhere(
          (r) => r.isImage && r.image == imageName,
          orElse: () => InlineRun.image(imageName),
        );
        var iw = inline.imageWidth ?? imageSizes[imageName]?.width ?? 3;
        var ih = inline.imageHeight ?? imageSizes[imageName]?.height ?? 4;
        if (iw <= 0) iw = 3;
        if (ih <= 0) ih = 4;
        final inset = ReaderTypography.horizontalInset(block, settings);
        final availW = math.max(40.0, contentWidth - inset * 2);
        final maxH = pageHeight * 0.82;
        var displayW = availW;
        var displayH = displayW * ih / iw;
        if (displayH > maxH) {
          displayH = maxH;
          displayW = displayH * iw / ih;
        }
        final unit = PageUnit(
          blockIndex: bi,
          chapterIndex: chapterIndex,
          startChar: 0,
          endChar: 0,
          isBlockStart: true,
          isBlockEnd: true,
          isImage: true,
          imageName: imageName,
          imageDisplayWidth: displayW,
          imageDisplayHeight: displayH,
          spacingAfter: ReaderTypography.spacingAfter(block, settings),
        );
        addUnit(unit, displayH);
        continue;
      }
      if (block.kind == BlockKind.divider) {
        final unit = PageUnit(
          blockIndex: bi,
          chapterIndex: chapterIndex,
          startChar: 0,
          endChar: 0,
          isBlockStart: true,
          isBlockEnd: true,
          isDivider: true,
          spacingAfter: ReaderTypography.spacingAfter(block, settings),
        );
        addUnit(unit, 17);
        continue;
      }

      final text = block.text;
      if (text.isEmpty) continue;
      final chunks = _splitIntoChunks(text);
      if (chunks.isEmpty) continue;
      final inset = ReaderTypography.horizontalInset(block, settings);
      final cssExtra = ReaderTypography.blockHorizontalExtra(block, settings);
      final availW = math.max(40.0, contentWidth - inset * 2 - cssExtra);
      final cssVertical = ReaderTypography.blockVerticalExtra(block, settings);
      for (var ci = 0; ci < chunks.length; ci++) {
        final chunk = chunks[ci];
        final isBlockStart = ci == 0;
        final isBlockEnd = ci == chunks.length - 1;
        final span = ReaderTypography.buildSpanForSlice(
          block,
          chunk.start,
          chunk.end,
          settings,
          textColor: const Color(0xFF000000),
          secondaryColor: const Color(0xFF000000),
          isBlockStart: isBlockStart,
          blockBackground: block.backgroundColor,
        );
        final tp = TextPainter(
          text: span,
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
          textAlign: ReaderTypography.textAlignFor(block) ?? TextAlign.start,
        )..layout(maxWidth: availW);
        var height = tp.height + cssVertical;
        tp.dispose();
        if (!height.isFinite || height <= 0) {
          height = settings.fontSize * settings.lineHeight;
        }
        final unit = PageUnit(
          blockIndex: bi,
          chapterIndex: chapterIndex,
          startChar: chunk.start,
          endChar: chunk.end,
          isBlockStart: isBlockStart,
          isBlockEnd: isBlockEnd,
          spacingAfter: isBlockEnd ? ReaderTypography.spacingAfter(block, settings) : 0,
        );
        addUnit(unit, height);
      }
      }
    }

    flushPage();
    if (pages.isEmpty) {
      pages.add(PagedPage(
        units: const [],
        startCharOffset: 0,
        startChapterIndex: startChapterIndex,
      ));
    }
    return pages;
  }

  static int _unitStartOffset(Chapter chapter, PageUnit unit) {
    if (unit.isImage || unit.isDivider) {
      return chapter.offsetForBlock(unit.blockIndex);
    }
    final blockStart = unit.blockIndex < chapter.blockTextOffsets.length
        ? chapter.blockTextOffsets[unit.blockIndex]
        : -1;
    if (blockStart < 0) return chapter.offsetForBlock(unit.blockIndex);
    return blockStart + unit.startChar;
  }

  /// 找到包含指定章节内字符偏移的页码。
  static int pageIndexForOffset(List<PagedPage> pages, int charOffset) {
    return pageIndexForPosition(pages, 0, charOffset);
  }

  /// 找到包含指定（章节索引 + 章内字符偏移）的页码。
  static int pageIndexForPosition(
    List<PagedPage> pages,
    int chapterIndex,
    int charOffset,
  ) {
    if (pages.isEmpty) return 0;
    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      final afterChapter = page.startChapterIndex > chapterIndex;
      final sameChapterAfter =
          page.startChapterIndex == chapterIndex && page.startCharOffset > charOffset;
      if (afterChapter || sameChapterAfter) {
        return i > 0 ? i - 1 : 0;
      }
    }
    return pages.length - 1;
  }

  /// 把一段文字切成适合分页的小单元。
  static List<({int start, int end})> _splitIntoChunks(String text) {
    final chunks = <({int start, int end})>[];
    var chunkStart = 0;
    var i = 0;
    var lastSoftBreak = -1;
    final len = text.length;

    void pushChunk(int rawEnd) {
      var end = rawEnd;
      // 去掉块首尾空白，不把空白片段作为独立单元
      while (chunkStart < end && _isWhitespace(text.codeUnitAt(chunkStart))) {
        chunkStart++;
      }
      while (end > chunkStart && _isWhitespace(text.codeUnitAt(end - 1))) {
        end--;
      }
      if (end > chunkStart) {
        chunks.add((start: chunkStart, end: end));
      }
      chunkStart = rawEnd;
      lastSoftBreak = -1;
    }

    while (i < len) {
      final cu = text.codeUnitAt(i);
      if (cu == 0x0A) {
        // 换行：切分后丢弃换行符（各单元独立成行）
        if (i > chunkStart) {
          pushChunk(i);
        } else {
          chunkStart = i + 1;
        }
        i++;
        continue;
      }
      if (_isSentenceEnd(cu)) {
        var end = i + 1;
        // 吸收省略号/感叹号连写和收尾引号
        while (end < len) {
          final c = text.codeUnitAt(end);
          if (_isSentenceEnd(c) || _isClosingQuote(c)) {
            end++;
          } else {
            break;
          }
        }
        pushChunk(end);
        i = end;
        continue;
      }
      if (cu == 0x2C || cu == 0x3B || cu == 0x3A || cu == 0x20 || cu == 0x2C || cu == 0x3001) {
        lastSoftBreak = i + 1;
      }
      final currentLen = i - chunkStart;
      if (currentLen >= maxChunkChars) {
        var breakAt = (lastSoftBreak > chunkStart && lastSoftBreak - chunkStart >= softBreakChars)
            ? lastSoftBreak
            : i + 1;
        if (breakAt <= chunkStart) breakAt = i + 1;
        // 不要从代理对（emoji 等）中间切开
        final bcu = text.codeUnitAt(breakAt - 1);
        if (bcu >= 0xD800 && bcu <= 0xDBFF && breakAt < len) breakAt++;
        pushChunk(breakAt);
        i = breakAt;
        continue;
      }
      // 跳过代理对
      if (cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len) {
        i += 2;
      } else {
        i++;
      }
    }
    if (chunkStart < len) {
      pushChunk(len);
    }
    return chunks;
  }

  static bool _isWhitespace(int cu) => cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D || cu == 0x3000;

  static bool _isSentenceEnd(int cu) {
    return cu == 0x3002 || // 。
        cu == 0xFF01 || // ！
        cu == 0xFF1F || // ？
        cu == 0x21 || // !
        cu == 0x3F || // ?
        cu == 0x2026 || // …
        cu == 0xFF1B; // ；
  }

  static bool _isClosingQuote(int cu) {
    return cu == 0x201D || // ”
        cu == 0x2019 || // ’
        cu == 0x300D || // 」
        cu == 0x300F || // 』
        cu == 0xFF09 || // ）
        cu == 0x300B || // 》
        cu == 0x3011 || // 】
        cu == 0x22 || // "
        cu == 0x27; // '
  }
}
