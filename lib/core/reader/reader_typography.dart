import 'package:material_ui/material_ui.dart';

import '../../models/chapter.dart';
import '../../models/reading_settings.dart';

/// 阅读页统一排版计算：滚动模式、分页模式、分页测量都共用这里的样式，
/// 保证「测量出来的高度」和「实际渲染出来的高度」一致。
class ReaderTypography {
  ReaderTypography._();

  static const String listBullet = '• ';
  static const String firstLineIndent = '\u3000\u3000';

  static TextStyle bodyStyle(ReaderSettings settings, Color color) {
    final fonts = ReaderFonts.resolve(
      chineseId: settings.chineseFontId,
      englishId: settings.englishFontId,
    );
    return TextStyle(
      fontFamily: fonts.family,
      fontFamilyFallback: fonts.fallback,
      fontSize: settings.fontSize,
      height: settings.lineHeight,
      color: color,
      fontWeight: FontWeight.w400,
      fontStyle: FontStyle.normal,
      letterSpacing: 0.1,
      decoration: TextDecoration.none,
    );
  }

  static double headingScale(int level) {
    switch (level) {
      case 1:
        return 1.35;
      case 2:
        return 1.25;
      case 3:
        return 1.15;
      default:
        return 1.05;
    }
  }

  static TextStyle blockStyle(
    ContentBlock block,
    ReaderSettings settings, {
    required Color textColor,
    required Color secondaryColor,
  }) {
    final base = bodyStyle(settings, textColor);
    switch (block.kind) {
      case BlockKind.heading:
        return base.copyWith(
          fontSize: settings.fontSize * headingScale(block.level),
          fontWeight: FontWeight.w700,
          height: settings.lineHeight < 1.4 ? 1.4 : settings.lineHeight,
        );
      case BlockKind.quote:
        return base.copyWith(
          fontSize: settings.fontSize * 0.96,
          color: secondaryColor,
        );
      case BlockKind.listItem:
        return base.copyWith(fontSize: settings.fontSize * 0.97);
      case BlockKind.paragraph:
      case BlockKind.image:
      case BlockKind.divider:
        return base;
    }
  }

  /// 段落左右额外留白（引用、列表）。
  static double horizontalInset(ContentBlock block, ReaderSettings settings) {
    switch (block.kind) {
      case BlockKind.quote:
        return settings.fontSize * 1.1;
      case BlockKind.listItem:
        return settings.fontSize * 0.6;
      default:
        return 0;
    }
  }

  /// 段落与下一段之间的间距（逻辑像素）。
  static double spacingAfter(ContentBlock block, ReaderSettings settings) {
    final unit = settings.fontSize * settings.paragraphSpacing;
    switch (block.kind) {
      case BlockKind.heading:
        return unit * 1.2 + 6;
      case BlockKind.divider:
        return unit + 8;
      case BlockKind.paragraph:
      case BlockKind.quote:
      case BlockKind.listItem:
      case BlockKind.image:
        return unit;
    }
  }

  /// 块内前缀：列表符号 / 首行缩进（仅块的第一片）。
  static String prefixFor(ContentBlock block, {required bool isBlockStart}) {
    if (!isBlockStart) return '';
    if (block.kind == BlockKind.listItem) return listBullet;
    if (block.firstLineIndent) return firstLineIndent;
    return '';
  }

  /// 取 [start, end) 范围内的行内片段（相对块纯文本的字符偏移）。
  static List<InlineRun> sliceRuns(ContentBlock block, int start, int end) {
    final result = <InlineRun>[];
    var pos = 0;
    for (final run in block.runs) {
      if (run.isImage) continue;
      final text = run.text ?? '';
      final runStart = pos;
      final runEnd = pos + text.length;
      pos = runEnd;
      final from = start > runStart ? start : runStart;
      final to = end < runEnd ? end : runEnd;
      if (to <= from) continue;
      final piece = text.substring(from - runStart, to - runStart);
      if (piece.isEmpty) continue;
      result.add(InlineRun.text(
        piece,
        bold: run.bold,
        italic: run.italic,
        linkChapter: run.linkChapter,
        linkOffset: run.linkOffset,
      ));
    }
    return result;
  }

  /// 构建一块文本（可指定 [start, end) 切片）的富文本 Span。
  static TextSpan buildSpanForSlice(
    ContentBlock block,
    int start,
    int end,
    ReaderSettings settings, {
    required Color textColor,
    required Color secondaryColor,
    required bool isBlockStart,
    Color? linkColor,
  }) {
    final base = blockStyle(
      block,
      settings,
      textColor: textColor,
      secondaryColor: secondaryColor,
    );
    final prefix = prefixFor(block, isBlockStart: isBlockStart);
    final children = <InlineSpan>[];
    if (prefix.isNotEmpty) {
      children.add(TextSpan(text: prefix));
    }
    for (final run in sliceRuns(block, start, end)) {
      TextStyle? style;
      if (run.bold || run.italic || run.linkChapter != null) {
        style = base.copyWith(
          fontWeight: run.bold ? FontWeight.w700 : null,
          fontStyle: run.italic ? FontStyle.italic : null,
          color: run.linkChapter != null ? (linkColor ?? base.color) : null,
          decoration: run.linkChapter != null ? TextDecoration.underline : null,
          decorationColor: run.linkChapter != null ? (linkColor ?? base.color) : null,
        );
      }
      children.add(TextSpan(text: run.text, style: style));
    }
    if (children.isEmpty) {
      children.add(TextSpan(text: prefix));
    }
    return TextSpan(style: base, children: children);
  }
}
