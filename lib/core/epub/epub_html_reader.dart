import 'package:html/dom.dart' as dom;

import '../../models/chapter.dart';
import 'epub_cfi.dart';
import 'epub_css.dart';

/// 书内链接目标：内部文档 + 片段，或外部 URL。
class EpubLinkTarget {
  final String? docPath;
  final String? fragment;
  final String? external;

  const EpubLinkTarget({this.docPath, this.fragment, this.external});
}

class EpubDocumentResult {
  final List<ContentBlock> blocks;
  final Map<String, int> anchorPositions;

  const EpubDocumentResult({
    required this.blocks,
    required this.anchorPositions,
  });
}

/// 把 XHTML/HTML 文档按 CSS 计算样式转成阅读块。
///
/// 设计为「保留可见正文与语义」的重排阅读器：
/// - 支持块级/行内元素、标题、列表、引用、表格、图片、链接；
/// - 支持 CSS 选择器与常用文字/背景/边框/内边距/对齐等样式；
/// - 行内背景/边框由渲染层绘制，块级盒子交给块样式；
/// - 复杂定位（float/position/grid 等）退化为线性排版，不丢文本。
class EpubHtmlReader {
  final String? Function(String href) imageResolver;
  final EpubLinkTarget? Function(String href) linkResolver;
  final EpubStyleResolver styleResolver;

  /// EPUBCFI 包文档前缀（如 `/6/4[itemref-id]`）。
  final String? cfiPrefix;

  EpubHtmlReader({
    required this.imageResolver,
    required this.linkResolver,
    required this.styleResolver,
    this.cfiPrefix,
  });

  final List<ContentBlock> _blocks = [];
  final Map<String, int> _anchorPositions = {};
  List<InlineRun> _runs = [];
  bool _pendingSpace = false;
  bool _pendingHardSpace = false;
  bool _pendingHasNewline = false;
  BlockKind? _forcedKind;
  bool _listOrdered = false;
  int _listDepth = 1;
  dom.Element? _htmlRoot;

  EpubDocumentResult build(dom.Element body) {
    var style = const EpubCssStyle();
    final html = body.parent;
    _htmlRoot = html is dom.Element ? html : null;
    if (html is dom.Element) {
      style = styleResolver.resolve(html, style);
    }
    final bodyStyleValue = styleResolver.resolve(body, style);
    bodyStyle = bodyStyleValue;
    _walkElementChildren(
      body,
      bodyStyleValue,
      _InlineCtx(css: bodyStyleValue, link: null, box: null),
    );
    _flush();
    final cleaned = _finishBlocks();
    return EpubDocumentResult(blocks: cleaned, anchorPositions: _anchorPositions);
  }

  EpubCssStyle? bodyStyle;

  void _walkElementChildren(
    dom.Element parent,
    EpubCssStyle parentStyle,
    _InlineCtx parentCtx,
  ) {
    for (final node in parent.nodes) {
      _walkNode(node, parentStyle, parentCtx);
    }
  }

  void _walkNode(dom.Node node, EpubCssStyle parentStyle, _InlineCtx ctx) {
    if (node is dom.Text) {
      _appendText(node.data, ctx, sourceCfi: _sourceCfiForText(node));
      return;
    }
    if (node is! dom.Element) {
      if (node is dom.Document || node is dom.DocumentFragment) {
        for (final child in node.nodes) {
          _walkNode(child, parentStyle, ctx);
        }
      }
      return;
    }
    final el = node;
    final tag = _tagOf(el);
    if (tag.isEmpty) {
      for (final child in el.nodes) {
        _walkNode(child, parentStyle, ctx);
      }
      return;
    }
    if (const {
      'script',
      'style',
      'head',
      'title',
      'meta',
      'link',
      'base',
      'noscript',
      'template',
      'param',
      'source',
      'track',
      'rt',
      'rp',
    }.contains(tag)) {
      return;
    }

    final style = styleResolver.resolve(el, parentStyle);
    checkAnchor(el);
    if (style.hidden || style.display == 'none') return;

    // 图片
    if (tag == 'img' || tag == 'image') {
      _handleImage(el, style);
      return;
    }
    if (tag == 'svg') {
      _handleSvg(el, style, ctx);
      return;
    }
    if (tag == 'br') {
      _appendLineBreak(ctx);
      return;
    }
    if (tag == 'hr') {
      _flush();
      _blocks.add(ContentBlock(kind: BlockKind.divider, runs: const []));
      return;
    }

    // 链接
    if (tag == 'a') {
      final href = el.attributes['href'] ?? '';
      final target = href.trim().isEmpty ? null : linkResolver(href);
      final inlineCtx = _InlineCtx(
        css: style,
        link: target,
        box: _boxForStyle(style) ?? ctx.box,
        legacyColor: ctx.legacyColor,
        legacyScale: ctx.legacyScale,
        legacyFont: ctx.legacyFont,
      );
      // 如果 a 自身 display:block，按块级容器处理更符合 CSS。
      if (style.isBlockDisplay) {
        _handleBlockContainer(el, style, inlineCtx, tag);
      } else {
        for (final child in el.nodes) {
          _walkNode(child, style, inlineCtx);
        }
      }
      return;
    }

    // 标题
    if (const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(tag)) {
      final level = int.tryParse(tag.substring(1)) ?? 1;
      _isolatedBlock(
        kind: BlockKind.heading,
        level: level,
        firstLineIndent: false,
        visual: _BlockVisual(css: style, alignOverride: _attrAlign(el)),
        walkChildren: () {
          _walkElementChildren(el, style, _blockChildCtx(style, ctx));
        },
      );
      return;
    }

    // 引用
    if (tag == 'blockquote') {
      _flush();
      final savedForced = _forcedKind;
      _forcedKind = BlockKind.quote;
      final visual = _BlockVisual(css: style, alignOverride: _attrAlign(el));
      for (final child in el.nodes) {
        _walkNode(child, style, ctx.copyWith(css: style));
      }
      _flush(kind: BlockKind.quote, visual: visual);
      _forcedKind = savedForced;
      return;
    }

    // 段落类
    if (const {'p', 'figcaption', 'caption', 'dt', 'dd', 'address', 'pre'}.contains(tag)) {
      final isP = tag == 'p';
      final indent = isP && _forcedKind == null
          ? (style.textIndentSpecified ? style.textIndentEm > 0.01 : true)
          : false;
      _isolatedBlock(
        kind: BlockKind.paragraph,
        firstLineIndent: indent,
        visual: _BlockVisual(css: style, alignOverride: _attrAlign(el)),
        walkChildren: () {
          _walkElementChildren(el, style, _blockChildCtx(style, ctx));
        },
      );
      return;
    }

    // 列表
    if (tag == 'ul' || tag == 'ol' || tag == 'menu' || tag == 'dir') {
      _flush();
      final savedOrdered = _listOrdered;
      final savedDepth = _listDepth;
      final wasInList = _listDepth > 1;
      _listOrdered = tag == 'ol';
      if (!wasInList) _listDepth = 1;
      for (final child in el.nodes) {
        _walkNode(child, style, ctx.copyWith(css: style));
      }
      _flush();
      _listOrdered = savedOrdered;
      _listDepth = savedDepth;
      return;
    }
    if (tag == 'li') {
      final ordered = _listOrdered;
      final level = _listDepth;
      _listDepth = level + 1;
      _isolatedBlock(
        kind: style.listStyleNone ? BlockKind.paragraph : BlockKind.listItem,
        level: level,
        ordered: ordered,
        visual: _BlockVisual(css: style, alignOverride: _attrAlign(el)),
        walkChildren: () {
          _walkElementChildren(el, style, _blockChildCtx(style, ctx));
        },
      );
      _listDepth = level;
      return;
    }

    // 表格
    if (const {'table', 'thead', 'tbody', 'tfoot', 'tr', 'dl'}.contains(tag)) {
      _flush();
      for (final child in el.nodes) {
        _walkNode(child, style, ctx.copyWith(css: style));
      }
      _flush();
      return;
    }
    if (tag == 'td' || tag == 'th') {
      final indent = false;
      _isolatedBlock(
        kind: BlockKind.paragraph,
        firstLineIndent: indent,
        visual: _BlockVisual(css: style, alignOverride: _attrAlign(el)),
        walkChildren: () {
          _walkElementChildren(el, style, _blockChildCtx(style, ctx));
        },
      );
      return;
    }

    // 块级容器
    if (style.isBlockDisplay) {
      _handleBlockContainer(el, style, ctx.copyWith(css: style), tag);
      return;
    }

    // 其余按行内元素处理（span / font / b / i / code / small / ruby / math 等）
    if (tag == 'ruby') {
      for (final child in el.nodes) {
        if (child is dom.Element) {
          final childTag = _tagOf(child);
          if (childTag == 'rt' || childTag == 'rp') continue;
        }
        _walkNode(child, style, ctx.copyWith(css: style));
      }
      return;
    }
    if (tag == 'wbr') return;

    var next = _InlineCtx(
      css: style,
      link: ctx.link,
      box: _boxForStyle(style) ?? ctx.box,
      legacyColor: ctx.legacyColor,
      legacyScale: ctx.legacyScale,
      legacyFont: ctx.legacyFont,
    );
    if (tag == 'font') {
      final colorRaw = el.attributes['color'];
      if (colorRaw != null) {
        final c = parseCssColor(colorRaw);
        if (c != null) {
          next = _InlineCtx(
            css: style,
            link: next.link,
            box: next.box,
            legacyColor: c,
            legacyScale: next.legacyScale,
            legacyFont: next.legacyFont,
          );
        }
      }
      final faceRaw = el.attributes['face'];
      if (faceRaw != null && faceRaw.toLowerCase().contains('mono')) {
        next = _InlineCtx(
          css: style,
          link: next.link,
          box: next.box,
          legacyColor: next.legacyColor,
          legacyScale: next.legacyScale,
          legacyFont: 'monospace',
        );
      }
      final sizeRaw = el.attributes['size'];
      final size = int.tryParse(sizeRaw ?? '');
      if (size != null) {
        const sizes = <double>[0.63, 0.82, 1.0, 1.13, 1.5, 2.0, 3.0];
        final factor = sizes[(size - 1).clamp(0, 6)];
        next = _InlineCtx(
          css: style,
          link: next.link,
          box: next.box,
          legacyColor: next.legacyColor,
          legacyScale: factor,
          legacyFont: next.legacyFont,
        );
      }
    }
    for (final child in el.nodes) {
      _walkNode(child, style, next);
    }
  }

  void _handleBlockContainer(
    dom.Element el,
    EpubCssStyle style,
    _InlineCtx ctx,
    String tag,
  ) {
    if (tag == 'html' || tag == 'body') {
      _flush();
      _walkElementChildren(el, style, ctx.copyWith(css: style));
      _flush();
      return;
    }
    final hasBlock = _hasBlockChild(el, style);
    final hasInlineText = _hasDirectInlineContent(el);
    final hasVisual = style.hasBoxDecoration || style.textAlign != null;
    if (hasVisual && !hasBlock && hasInlineText) {
      // 例如 <div class="tag">单女主</div> 或 <span style="display:inline-block">标签</span>
      _isolatedBlock(
        kind: BlockKind.paragraph,
        firstLineIndent: false,
        visual: _BlockVisual(css: style, alignOverride: _attrAlign(el)),
        walkChildren: () {
          _walkElementChildren(el, style, _blockChildCtx(style, ctx));
        },
      );
      return;
    }
    _flush();
    _walkElementChildren(el, style, ctx.copyWith(css: style));
    _flush();
  }

  bool _hasBlockChild(dom.Element el, EpubCssStyle parentStyle) {
    for (final child in el.children) {
      final tag = _tagOf(child);
      if (const {'img', 'image', 'svg', 'hr', 'br'}.contains(tag)) {
        if (tag == 'img' || tag == 'image' || tag == 'svg' || tag == 'hr') return true;
        continue;
      }
      final s = styleResolver.resolve(child, parentStyle);
      if (s.hidden || s.display == 'none') continue;
      if (s.isBlockDisplay ||
          const {'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'td', 'th', 'blockquote', 'div', 'section'}
              .contains(tag)) {
        return true;
      }
    }
    return false;
  }

  bool _hasDirectInlineContent(dom.Element el) {
    for (final child in el.nodes) {
      if (child is dom.Text && child.data.replaceAll(RegExp(r'\s+'), '').isNotEmpty) return true;
      if (child is dom.Element) {
        final t = _tagOf(child);
        if (!const {'script', 'style', 'head', 'title', 'meta', 'link'}.contains(t)) return true;
      }
    }
    return false;
  }

  _InlineCtx _blockChildCtx(EpubCssStyle style, _InlineCtx parent) {
    return _InlineCtx(
      css: style,
      link: parent.link,
      box: null,
      legacyColor: parent.legacyColor,
      legacyScale: parent.legacyScale,
      legacyFont: parent.legacyFont,
    );
  }

  void checkAnchor(dom.Element el) {
    final id = el.attributes['id'] ?? el.attributes['name'] ?? el.attributes['xml:id'];
    if (id != null && id.isNotEmpty) {
      _markAnchor(id);
    }
  }

  void _markAnchor(String id) {
    final hasText = _runs.any((r) => !r.isImage && (r.text ?? '').trim().isNotEmpty);
    if (hasText) {
      _flush();
    }
    _anchorPositions.putIfAbsent(id, () => _blocks.length);
  }

  String? _attrAlign(dom.Element el) {
    final raw = (el.attributes['align'] ?? '').trim().toLowerCase();
    if (const {'left', 'right', 'center', 'justify'}.contains(raw)) return raw;
    return null;
  }

  void _isolatedBlock({
    required BlockKind kind,
    int level = 1,
    bool ordered = false,
    bool firstLineIndent = false,
    _BlockVisual? visual,
    required void Function() walkChildren,
  }) {
    _flush();
    final savedRuns = _runs;
    final savedSpace = _pendingSpace;
    final savedHard = _pendingHardSpace;
    final savedNewline = _pendingHasNewline;
    _runs = [];
    _pendingSpace = false;
    _pendingHardSpace = false;
    _pendingHasNewline = false;
    walkChildren();
    _flush(
      kind: kind,
      level: level,
      ordered: ordered,
      firstLineIndent: firstLineIndent,
      visual: visual,
    );
    _runs = savedRuns;
    _pendingSpace = savedSpace;
    _pendingHardSpace = savedHard;
    _pendingHasNewline = savedNewline;
  }

  void _handleImage(dom.Element el, EpubCssStyle style) {
    final src = _findImageSrc(el);
    if (src == null || src.trim().isEmpty) {
      _appendAlt(el, style);
      return;
    }
    final name = imageResolver(src);
    if (name == null) {
      _appendAlt(el, style);
      return;
    }
    _flush();
    int? width;
    int? height;
    // 优先 HTML width/height 属性，其次 style 中 px 尺寸。
    int? parseAttr(String? raw) {
      if (raw == null) return null;
      final cleaned = raw.replaceAll(RegExp(r'[^0-9]'), '');
      final n = int.tryParse(cleaned);
      return (n == null || n <= 0) ? null : n;
    }

    width = parseAttr(el.attributes['width']);
    height = parseAttr(el.attributes['height']);
    if (width == null || height == null) {
      final styleDecls = EpubCssParser.parseDeclarations(el.attributes['style'] ?? '');
      double? styleWidth;
      double? styleHeight;
      for (final d in styleDecls) {
        if (d.name == 'width') styleWidth = parseCssLengthEm(d.value);
        if (d.name == 'height') styleHeight = parseCssLengthEm(d.value);
      }
      if (width == null && styleWidth != null) width = (styleWidth * 16).round();
      if (height == null && styleHeight != null) height = (styleHeight * 16).round();
    }
    _blocks.add(ContentBlock(
      kind: BlockKind.image,
      runs: [InlineRun.image(name, imageWidth: width, imageHeight: height)],
      textAlign: style.textAlign,
    ));
  }

  void _appendAlt(dom.Element el, EpubCssStyle style) {
    final alt = el.attributes['alt']?.trim() ?? '';
    if (alt.isEmpty) return;
    _appendText(alt, _InlineCtx(css: style, link: null, box: null));
  }

  void _handleSvg(dom.Element el, EpubCssStyle style, _InlineCtx ctx) {
    final images = <dom.Element>[];
    void collect(dom.Element node) {
      for (final child in node.children) {
        final tag = _tagOf(child);
        if (tag == 'image') {
          images.add(child);
        } else if (!const {'style', 'script', 'defs', 'metadata'}.contains(tag)) {
          collect(child);
        }
      }
    }

    collect(el);
    if (images.isNotEmpty) {
      for (final image in images) {
        _handleImage(image, style);
      }
      return;
    }
    final textNodes = <dom.Element>[];
    void collectText(dom.Element node) {
      for (final child in node.children) {
        final tag = _tagOf(child);
        if (tag == 'text' || tag == 'tspan' || tag == 'title' || tag == 'desc') {
          if (tag == 'title' || tag == 'desc') {
            textNodes.add(child);
          } else {
            textNodes.add(child);
          }
        } else if (!const {'style', 'script', 'defs', 'metadata'}.contains(tag)) {
          collectText(child);
        }
      }
    }

    collectText(el);
    if (textNodes.isEmpty) return;
    for (final t in textNodes) {
      final raw = t.text;
      if (raw.trim().isNotEmpty) {
        _appendText(raw, ctx.copyWith(css: style, box: null));
      }
    }
  }

  String? _findImageSrc(dom.Element el) {
    final attrs = el.attributes;
    for (final key in const ['src', 'href', 'xlink:href']) {
      final v = _attribute(el, key);
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    for (final entry in attrs.entries) {
      final k = entry.key.toString().toLowerCase();
      if (k == 'href' || k.endsWith(':href') || k == 'src') {
        if (entry.value.trim().isNotEmpty) return entry.value.trim();
      }
    }
    return null;
  }

  String? _attribute(dom.Element el, String name) {
    final lower = name.toLowerCase();
    for (final entry in el.attributes.entries) {
      if (entry.key.toString().toLowerCase() == lower) return entry.value;
    }
    return null;
  }

  void _appendLineBreak(_InlineCtx ctx) {
    _pendingSpace = false;
    _pendingHardSpace = false;
    _pendingHasNewline = false;
    _runs.add(_makeRun('\n', _InlineCtx(css: ctx.css, link: null, box: null)));
  }

  _InlineBox? _boxForStyle(EpubCssStyle style) {
    if (!style.hasBoxDecoration) return null;
    return _InlineBox(
      backgroundColor: style.backgroundColor,
      borderColor: style.inlineBorderColor,
      borderWidthEm: style.maxBorderWidthEm > 0 ? style.maxBorderWidthEm : null,
      borderSides: style.borderSidesMask,
      borderRadiusEm: style.borderRadiusEm,
      paddingHorizontalEm: style.inlinePaddingHorizontalEm,
      paddingVerticalEm: style.inlinePaddingVerticalEm,
    );
  }

  /// 计算文本节点在 XHTML/HTML DOM 中的 CFI 路径（内容文档部分）。
  ///
  /// 内容路径从文档根元素（html）的子元素开始，与 EPUB CFI 的示例路径
  /// `/4[body01]/10[para05]/3` 一致。
  String? _sourceCfiForText(dom.Text node) {
    final prefix = cfiPrefix;
    final root = _htmlRoot;
    final parent = node.parent;
    if (prefix == null || root == null || parent is! dom.Element) return null;
    final steps = <String>[];
    dom.Element? current = parent;
    while (current != null && current != root) {
      var index = 1;
      final parentNode = current.parentNode;
      if (parentNode != null) {
        for (final sibling in parentNode.nodes) {
          if (sibling == current) break;
          if (sibling is dom.Element) index++;
        }
      }
      final id = current.attributes['id'];
      final assertion = (id == null || id.isEmpty)
          ? ''
          : '[${EpubCfi.escapeAssertion(id)}]';
      steps.add('${index * 2}$assertion');
      final next = current.parent;
      current = next is dom.Element ? next : null;
    }
    if (current != root || steps.isEmpty) return null;
    var textIndex = 1;
    final siblings = parent.nodes;
    for (final sibling in siblings) {
      if (sibling == node) break;
      if (sibling is dom.Text) textIndex++;
    }
    final textStep = textIndex * 2 - 1;
    final elementPath = steps.reversed.join('/');
    return '$prefix!/$elementPath/$textStep';
  }

  void _appendText(
    String raw,
    _InlineCtx ctx, {
    String? sourceCfi,
  }) {
    if (raw.isEmpty) return;
    final style = ctx.css;
    var text = raw.replaceAll('\u00A0', ' ').replaceAll('\u200B', '');
    if (style.pre) {
      text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      _appendRunText(text, ctx, sourceCfi: sourceCfi);
      return;
    }
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      final isSpace = rune == 0x20 || rune == 0x09 || rune == 0x0A || rune == 0x0D || rune == 0x0C;
      if (isSpace) {
        if (!_pendingSpace) {
          _pendingSpace = true;
          _pendingHardSpace = false;
          _pendingHasNewline = false;
        }
        if (rune == 0x0A || rune == 0x0D) {
          _pendingHasNewline = true;
        } else if (rune == 0x20) {
          if (!_pendingHasNewline) _pendingHardSpace = true;
        }
        continue;
      }
      if (_pendingSpace) {
        if (!_needsSpaceBefore(rune, buffer)) {
          _pendingSpace = false;
        } else {
          buffer.write(' ');
          _pendingSpace = false;
        }
        _pendingHardSpace = false;
        _pendingHasNewline = false;
      }
      buffer.write(ch);
    }
    if (buffer.isNotEmpty) _appendRunText(buffer.toString(), ctx, sourceCfi: sourceCfi);
  }

  bool _needsSpaceBefore(int nextRune, StringBuffer buffer) {
    if (buffer.isEmpty && _runs.isEmpty) return false;
    String? prevText;
    if (buffer.isNotEmpty) {
      prevText = buffer.toString();
    } else {
      for (var i = _runs.length - 1; i >= 0; i--) {
        final r = _runs[i];
        if (!r.isImage && (r.text ?? '').isNotEmpty) {
          prevText = r.text;
          break;
        }
        if (r.isImage) return false;
      }
    }
    if (prevText == null) return false;
    final lastRune = prevText.runes.isEmpty ? 0 : prevText.runes.last;
    if (lastRune == 0x0A) return false;
    if (_isCjkRune(lastRune) || _isCjkRune(nextRune)) return _pendingHardSpace;
    return true;
  }

  static bool _isCjkRune(int rune) {
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0x20000 && rune <= 0x2FA1F) ||
        (rune >= 0x3000 && rune <= 0x303F) ||
        (rune >= 0xFF00 && rune <= 0xFFEF) ||
        (rune >= 0x3040 && rune <= 0x30FF) ||
        (rune >= 0xAC00 && rune <= 0xD7AF);
  }

  InlineRun _makeRun(String text, _InlineCtx ctx, {String? sourceCfi}) {
    final style = ctx.css;
    final box = ctx.box;
    final scale = style.fontScale * (ctx.legacyScale ?? 1.0);
    return InlineRun.text(
      text,
      bold: style.bold,
      italic: style.italic,
      underline: style.underline,
      strikethrough: style.lineThrough,
      overline: style.overline,
      color: ctx.legacyColor ?? (style.colorSpecified ? style.color : null),
      backgroundColor: box?.backgroundColor,
      borderColor: box?.borderColor,
      borderWidth: box?.borderWidthEm,
      borderSides: box?.borderSides ?? 15,
      borderRadius: box?.borderRadiusEm,
      paddingHorizontal: box?.paddingHorizontalEm,
      paddingVertical: box?.paddingVerticalEm,
      fontScale: (scale - 1.0).abs() > 0.001 ? scale : null,
      fontFamily: ctx.legacyFont ?? style.fontFamily,
      linkPath: ctx.link?.docPath,
      linkFragment: ctx.link?.fragment,
      linkHref: ctx.link?.external,
      sourceCfi: sourceCfi,
      sourceOffset: sourceCfi == null ? null : 0,
    );
  }

  static bool _sameInlineStyle(InlineRun a, InlineRun b) {
    return !a.isImage &&
        !b.isImage &&
        a.bold == b.bold &&
        a.italic == b.italic &&
        a.underline == b.underline &&
        a.strikethrough == b.strikethrough &&
        a.overline == b.overline &&
        a.color == b.color &&
        a.backgroundColor == b.backgroundColor &&
        a.borderColor == b.borderColor &&
        a.borderWidth == b.borderWidth &&
        a.borderSides == b.borderSides &&
        a.borderRadius == b.borderRadius &&
        a.paddingHorizontal == b.paddingHorizontal &&
        a.paddingVertical == b.paddingVertical &&
        a.fontScale == b.fontScale &&
        a.fontFamily == b.fontFamily &&
        a.linkPath == b.linkPath &&
        a.linkFragment == b.linkFragment &&
        a.linkHref == b.linkHref &&
        a.sourceCfi == b.sourceCfi &&
        a.sourceOffset == b.sourceOffset;
  }

  void _appendRunText(String text, _InlineCtx ctx, {String? sourceCfi}) {
    if (text.isEmpty) return;
    final run = _makeRun(text, ctx, sourceCfi: sourceCfi);
    if (_runs.isNotEmpty) {
      final last = _runs.last;
      if (_sameInlineStyle(last, run)) {
        _runs[_runs.length - 1] = last.copyWith(text: '${last.text ?? ''}$text');
        return;
      }
    }
    _runs.add(run);
  }

  InlineRun _runWithText(InlineRun src, String text) {
    return InlineRun(
      text: text,
      bold: src.bold,
      italic: src.italic,
      underline: src.underline,
      strikethrough: src.strikethrough,
      overline: src.overline,
      color: src.color,
      backgroundColor: src.backgroundColor,
      borderColor: src.borderColor,
      borderWidth: src.borderWidth,
      borderSides: src.borderSides,
      borderRadius: src.borderRadius,
      paddingHorizontal: src.paddingHorizontal,
      paddingVertical: src.paddingVertical,
      fontScale: src.fontScale,
      fontFamily: src.fontFamily,
      linkChapter: src.linkChapter,
      linkOffset: src.linkOffset,
      linkPath: src.linkPath,
      linkFragment: src.linkFragment,
      linkHref: src.linkHref,
      sourceCfi: src.sourceCfi,
      sourceOffset: src.sourceOffset,
    );
  }

  void _flush({
    BlockKind? kind,
    int level = 1,
    bool ordered = false,
    bool firstLineIndent = false,
    _BlockVisual? visual,
  }) {
    if (_runs.isEmpty) {
      _pendingSpace = false;
      _pendingHardSpace = false;
      _pendingHasNewline = false;
      return;
    }
    final cleaned = <InlineRun>[];
    for (final run in _runs) {
      if (run.isImage) {
        cleaned.add(run);
      } else {
        final t = run.text ?? '';
        if (t.isNotEmpty) cleaned.add(_runWithText(run, t));
      }
    }
    if (cleaned.isEmpty) {
      _runs = [];
      _pendingSpace = false;
      _pendingHardSpace = false;
      _pendingHasNewline = false;
      return;
    }
    if (!cleaned.first.isImage) {
      cleaned[0] = _runWithText(
        cleaned[0],
        (cleaned[0].text ?? '').replaceFirst(RegExp(r'^[ \t\n\r]+'), ''),
      );
    }
    if (!cleaned.last.isImage) {
      cleaned[cleaned.length - 1] = _runWithText(
        cleaned[cleaned.length - 1],
        (cleaned.last.text ?? '').replaceFirst(RegExp(r'[ \t\n\r]+$'), ''),
      );
    }
    final finalRuns = cleaned.where((r) => r.isImage || (r.text ?? '').isNotEmpty).toList();
    if (finalRuns.isNotEmpty) {
      final resolvedKind = (kind == null || kind == BlockKind.paragraph) && _forcedKind != null
          ? _forcedKind!
          : (kind ?? BlockKind.paragraph);
      final css = visual?.css;
      final hasBorder = css != null && css.maxBorderWidthEm > 0;
      final paddingX = css == null
          ? 0.0
          : (css.paddingLeftEm > css.paddingRightEm ? css.paddingLeftEm : css.paddingRightEm);
      final paddingY = css == null
          ? 0.0
          : (css.paddingTopEm > css.paddingBottomEm ? css.paddingTopEm : css.paddingBottomEm);
      _blocks.add(ContentBlock(
        kind: resolvedKind,
        runs: finalRuns,
        level: level,
        ordered: ordered,
        firstLineIndent: firstLineIndent,
        textAlign: visual?.alignOverride ?? css?.textAlign,
        backgroundColor: css?.backgroundColor,
        borderColor: hasBorder ? css.inlineBorderColor : null,
        borderWidth: hasBorder ? css.maxBorderWidthEm : null,
        borderSides: hasBorder ? css.borderSidesMask : 15,
        borderRadius: css != null && css.borderRadiusEm > 0 ? css.borderRadiusEm : null,
        paddingHorizontal: paddingX > 0 ? paddingX : null,
        paddingVertical: paddingY > 0 ? paddingY : null,
        marginBottom: css != null && css.marginBottomEm > 0 ? css.marginBottomEm : null,
      ));
    }
    _runs = [];
    _pendingSpace = false;
    _pendingHardSpace = false;
    _pendingHasNewline = false;
  }

  List<ContentBlock> _finishBlocks() {
    final kept = <ContentBlock>[];
    final indexMap = <int, int>{};
    for (var i = 0; i < _blocks.length; i++) {
      final b = _blocks[i];
      if (b.kind == BlockKind.divider || b.hasImage || b.text.trim().isNotEmpty) {
        indexMap[i] = kept.length;
        kept.add(b);
      }
    }
    if (kept.length != _blocks.length && _anchorPositions.isNotEmpty) {
      final remapped = <String, int>{};
      for (final entry in _anchorPositions.entries) {
        final old = entry.value;
        if (old >= _blocks.length) {
          remapped[entry.key] = kept.length;
          continue;
        }
        int? idx;
        for (var j = old; j < _blocks.length; j++) {
          if (indexMap.containsKey(j)) {
            idx = indexMap[j];
            break;
          }
        }
        remapped[entry.key] = idx ?? kept.length;
      }
      _anchorPositions
        ..clear()
        ..addAll(remapped);
    }
    return kept;
  }

  static String _tagOf(dom.Element el) {
    final raw = (el.localName ?? '').toLowerCase();
    final colon = raw.lastIndexOf(':');
    return colon >= 0 ? raw.substring(colon + 1) : raw;
  }
}

class _BlockVisual {
  final EpubCssStyle css;
  final String? alignOverride;

  const _BlockVisual({required this.css, this.alignOverride});
}

class _InlineBox {
  final int? backgroundColor;
  final int? borderColor;
  final double? borderWidthEm;
  final int borderSides;
  final double borderRadiusEm;
  final double paddingHorizontalEm;
  final double paddingVerticalEm;

  const _InlineBox({
    this.backgroundColor,
    this.borderColor,
    this.borderWidthEm,
    this.borderSides = 15,
    this.borderRadiusEm = 0,
    this.paddingHorizontalEm = 0,
    this.paddingVerticalEm = 0,
  });
}

class _InlineCtx {
  final EpubCssStyle css;
  final EpubLinkTarget? link;
  final _InlineBox? box;
  final int? legacyColor;
  final double? legacyScale;
  final String? legacyFont;

  const _InlineCtx({
    required this.css,
    required this.link,
    required this.box,
    this.legacyColor,
    this.legacyScale,
    this.legacyFont,
  });

  _InlineCtx copyWith({
    EpubCssStyle? css,
    EpubLinkTarget? link,
    _InlineBox? box,
  }) {
    return _InlineCtx(
      css: css ?? this.css,
      link: link ?? this.link,
      box: box ?? this.box,
      legacyColor: legacyColor,
      legacyScale: legacyScale,
      legacyFont: legacyFont,
    );
  }
}
