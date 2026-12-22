import 'dart:math' as math;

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
    final cssMargin = (block.marginBottom ?? 0) * settings.fontSize;
    switch (block.kind) {
      case BlockKind.heading:
        return unit * 1.2 + 6 + cssMargin;
      case BlockKind.divider:
        return unit + 8 + cssMargin;
      case BlockKind.paragraph:
      case BlockKind.quote:
      case BlockKind.listItem:
      case BlockKind.image:
        return unit + cssMargin;
    }
  }

  /// CSS 对齐方式对应的 Flutter 文本对齐。
  static TextAlign? textAlignFor(ContentBlock block) {
    switch (block.textAlign) {
      case 'center':
        return TextAlign.center;
      case 'right':
      case 'end':
        return TextAlign.right;
      case 'justify':
        return TextAlign.justify;
      case 'left':
      case 'start':
        return TextAlign.left;
      default:
        return null;
    }
  }

  /// 块级 CSS 内边距（px，随阅读字号缩放）。
  static EdgeInsets blockPadding(ContentBlock block, ReaderSettings settings) {
    final scale = settings.fontSize;
    return EdgeInsets.symmetric(
      horizontal: (block.paddingHorizontal ?? 0) * scale,
      vertical: (block.paddingVertical ?? 0) * scale,
    );
  }

  /// 块级边框宽度（px）。
  static double blockBorderWidth(ContentBlock block, ReaderSettings settings) {
    if (block.borderColor == null || (block.borderWidth ?? 0) <= 0) return 0;
    return math.max(1.0, (block.borderWidth ?? 0) * settings.fontSize);
  }

  /// 块级边框占用的四边空间（px），与块级 CSS 边框边一致。
  static EdgeInsets blockBorderInsets(ContentBlock block, ReaderSettings settings) {
    final bw = blockBorderWidth(block, settings);
    if (bw <= 0) return EdgeInsets.zero;
    final mask = block.borderSides;
    return EdgeInsets.fromLTRB(
      (mask & 8) != 0 ? bw : 0,
      (mask & 1) != 0 ? bw : 0,
      (mask & 2) != 0 ? bw : 0,
      (mask & 4) != 0 ? bw : 0,
    );
  }

  /// 块级 CSS 盒子装饰。
  static BoxDecoration? blockDecoration(ContentBlock block, ReaderSettings settings) {
    final hasBg = block.backgroundColor != null;
    final bw = blockBorderWidth(block, settings);
    if (!hasBg && bw <= 0) return null;
    final radius = (block.borderRadius ?? 0) * settings.fontSize;
    final mask = block.borderSides;
    Border? border;
    if (bw > 0) {
      final side = BorderSide(color: Color(block.borderColor!), width: bw);
      border = Border(
        top: (mask & 1) != 0 ? side : BorderSide.none,
        right: (mask & 2) != 0 ? side : BorderSide.none,
        bottom: (mask & 4) != 0 ? side : BorderSide.none,
        left: (mask & 8) != 0 ? side : BorderSide.none,
      );
    }
    return BoxDecoration(
      color: hasBg ? Color(block.backgroundColor!) : null,
      border: border,
      borderRadius: bw <= 0 || mask == 15
          ? BorderRadius.circular(radius > 0 ? radius : 0)
          : null,
    );
  }

  static double blockHorizontalExtra(ContentBlock block, ReaderSettings settings) {
    final insets = blockBorderInsets(block, settings);
    return (block.paddingHorizontal ?? 0) * 2 * settings.fontSize +
        insets.left +
        insets.right;
  }

  static double blockVerticalExtra(ContentBlock block, ReaderSettings settings) {
    final insets = blockBorderInsets(block, settings);
    return (block.paddingVertical ?? 0) * 2 * settings.fontSize +
        insets.top +
        insets.bottom;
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
        underline: run.underline,
        strikethrough: run.strikethrough,
        overline: run.overline,
        color: run.color,
        backgroundColor: run.backgroundColor,
        borderColor: run.borderColor,
        borderWidth: run.borderWidth,
        borderSides: run.borderSides,
        borderRadius: run.borderRadius,
        paddingHorizontal: run.paddingHorizontal,
        paddingVertical: run.paddingVertical,
        fontScale: run.fontScale,
        fontFamily: run.fontFamily,
        linkChapter: run.linkChapter,
        linkOffset: run.linkOffset,
        linkHref: run.linkHref,
        sourceCfi: run.sourceCfi,
        sourceOffset: run.sourceOffset,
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
    int? blockBackground,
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
      final style = _runStyle(
        run,
        base: base,
        settings: settings,
        fallbackTextColor: textColor,
        linkColor: linkColor,
        blockBackground: blockBackground,
      );
      children.add(TextSpan(text: run.text, style: style));
    }
    if (children.isEmpty) {
      children.add(TextSpan(text: prefix));
    }
    return TextSpan(style: base, children: children);
  }

  static TextStyle _runStyle(
    InlineRun run, {
    required TextStyle base,
    required ReaderSettings settings,
    required Color fallbackTextColor,
    Color? linkColor,
    int? blockBackground,
  }) {
    final isLink = run.isLink;
    Color? resolvedColor;
    if (isLink && linkColor != null) {
      resolvedColor = linkColor;
    } else if (run.color != null) {
      resolvedColor = _safeCssColor(
        Color(run.color!),
        run.backgroundColor != null ? Color(run.backgroundColor!) : (blockBackground != null ? Color(blockBackground) : null),
        base.color ?? fallbackTextColor,
        Color(settings.backgroundColor),
      );
    }

    final decorations = <TextDecoration>[];
    if (run.underline || isLink) decorations.add(TextDecoration.underline);
    if (run.strikethrough) decorations.add(TextDecoration.lineThrough);
    if (run.overline) decorations.add(TextDecoration.overline);
    final decoration = decorations.isEmpty
        ? null
        : (decorations.length == 1 ? decorations.first : TextDecoration.combine(decorations));
    final decorationColor = decorations.isEmpty
        ? null
        : (isLink ? (linkColor ?? resolvedColor ?? base.color) : (resolvedColor ?? base.color));

    final fontSize = run.fontScale != null && base.fontSize != null
        ? base.fontSize! * run.fontScale!
        : null;
    final family = run.fontFamily == 'monospace' ? 'monospace' : null;
    final hasChange = run.bold ||
        run.italic ||
        run.underline ||
        run.strikethrough ||
        run.overline ||
        isLink ||
        resolvedColor != null ||
        fontSize != null ||
        family != null ||
        decoration != null;
    if (!hasChange) return base;
    return base.copyWith(
      fontWeight: run.bold ? FontWeight.w700 : null,
      fontStyle: run.italic ? FontStyle.italic : null,
      fontSize: fontSize,
      fontFamily: family,
      color: resolvedColor,
      decoration: decoration,
      decorationColor: decorationColor,
    );
  }

  static Color _safeCssColor(
    Color css,
    Color? background,
    Color fallback,
    Color readerBackground,
  ) {
    final bg = background ?? readerBackground;
    if (_contrastRatio(css, bg) >= 2.0) return css;
    if (_contrastRatio(fallback, bg) >= 2.0) return fallback;
    return bg.computeLuminance() > 0.45
        ? const Color(0xFF1E1D1B)
        : const Color(0xFFF3EFE8);
  }

  static double _contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final hi = l1 > l2 ? l1 : l2;
    final lo = l1 > l2 ? l2 : l1;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// 行内 CSS 背景/边框盒范围（按 span 内字符偏移；prefix 计入坐标）。
  static List<ReaderInlineBox> inlineBoxesForSlice(
    ContentBlock block,
    int start,
    int end,
    ReaderSettings settings, {
    required bool isBlockStart,
  }) {
    final result = <ReaderInlineBox>[];
    final prefix = prefixFor(block, isBlockStart: isBlockStart);
    var pos = prefix.length;
    for (final run in sliceRuns(block, start, end)) {
      final text = run.text ?? '';
      if (text.isEmpty) continue;
      if (run.hasBoxDecoration) {
        result.add(ReaderInlineBox(
          start: pos,
          end: pos + text.length,
          backgroundColor: run.backgroundColor,
          borderColor: run.borderColor,
          borderWidth: run.borderWidth ?? 0,
          borderSides: run.borderSides,
          borderRadius: run.borderRadius ?? 0,
          paddingHorizontal: run.paddingHorizontal ?? 0,
          paddingVertical: run.paddingVertical ?? 0,
        ));
      }
      pos += text.length;
    }
    return result;
  }
}

class ReaderInlineBox {
  final int start;
  final int end;
  final int? backgroundColor;
  final int? borderColor;
  final double borderWidth;
  final int borderSides;
  final double borderRadius;
  final double paddingHorizontal;
  final double paddingVertical;

  const ReaderInlineBox({
    required this.start,
    required this.end,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 0,
    this.borderSides = 15,
    this.borderRadius = 0,
    this.paddingHorizontal = 0,
    this.paddingVertical = 0,
  });
}
