import 'package:html/dom.dart' as dom;

/// EPUB CSS 解析与层叠结果。
///
/// 支持常用 CSS2.1/CSS3 子集：选择器（标签/类/id/属性/后代/子元素/兄弟/
/// :first-child/:last-child/:nth-child/:not/:root/:link 等）、
/// 外部样式表与 `<style>`、@import、@media screen/all、
/// 常用文字与盒模型属性、CSS 颜色/长度单位、var() 自定义属性。
///
/// 复杂布局（float/grid/flex 精确定位、@keyframes、伪元素生成内容等）会
/// 退化为可读的线性排版，不会丢弃正文。
class EpubStyleSheet {
  final List<EpubCssRule> rules;

  const EpubStyleSheet(this.rules);
}

typedef EpubCssImportLoader = ({String css, String baseUrl})? Function(
  String href,
  String? baseUrl,
);

class EpubCssRule {
  final List<EpubCssSelector> selectors;
  final List<EpubCssDeclaration> declarations;
  final int order;

  const EpubCssRule({
    required this.selectors,
    required this.declarations,
    required this.order,
  });
}

class EpubCssDeclaration {
  final String name;
  final String value;
  final bool important;

  const EpubCssDeclaration(this.name, this.value, this.important);
}

class EpubCssStyle {
  final String display;
  final bool hidden;
  final int color;
  final bool colorSpecified;
  final int? backgroundColor;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool lineThrough;
  final bool overline;
  final double fontScale;
  final String? fontFamily;
  final String? textAlign;
  final bool listStyleNone;
  final double textIndentEm;
  final bool textIndentSpecified;
  final bool pre;
  final double marginTopEm;
  final double marginRightEm;
  final double marginBottomEm;
  final double marginLeftEm;
  final double paddingTopEm;
  final double paddingRightEm;
  final double paddingBottomEm;
  final double paddingLeftEm;
  final double borderTopWidthEm;
  final double borderRightWidthEm;
  final double borderBottomWidthEm;
  final double borderLeftWidthEm;
  final int? borderTopColor;
  final int? borderRightColor;
  final int? borderBottomColor;
  final int? borderLeftColor;
  final double borderRadiusEm;
  final Map<String, String> variables;

  const EpubCssStyle({
    this.display = 'inline',
    this.hidden = false,
    this.color = 0xFF000000,
    this.colorSpecified = false,
    this.backgroundColor,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.lineThrough = false,
    this.overline = false,
    this.fontScale = 1.0,
    this.fontFamily,
    this.textAlign,
    this.listStyleNone = false,
    this.textIndentEm = 0,
    this.textIndentSpecified = false,
    this.pre = false,
    this.marginTopEm = 0,
    this.marginRightEm = 0,
    this.marginBottomEm = 0,
    this.marginLeftEm = 0,
    this.paddingTopEm = 0,
    this.paddingRightEm = 0,
    this.paddingBottomEm = 0,
    this.paddingLeftEm = 0,
    this.borderTopWidthEm = 0,
    this.borderRightWidthEm = 0,
    this.borderBottomWidthEm = 0,
    this.borderLeftWidthEm = 0,
    this.borderTopColor,
    this.borderRightColor,
    this.borderBottomColor,
    this.borderLeftColor,
    this.borderRadiusEm = 0,
    this.variables = const {},
  });

  bool get isBlockDisplay {
    switch (display) {
      case 'block':
      case 'list-item':
      case 'table':
      case 'table-row':
      case 'flex':
      case 'grid':
      case 'flow-root':
      case 'contents':
        return true;
      default:
        return false;
    }
  }

  bool get hasBoxDecoration {
    if (backgroundColor != null) return true;
    return borderTopWidthEm > 0 ||
        borderRightWidthEm > 0 ||
        borderBottomWidthEm > 0 ||
        borderLeftWidthEm > 0;
  }

  double get maxBorderWidthEm {
    var w = borderTopWidthEm;
    if (borderRightWidthEm > w) w = borderRightWidthEm;
    if (borderBottomWidthEm > w) w = borderBottomWidthEm;
    if (borderLeftWidthEm > w) w = borderLeftWidthEm;
    return w;
  }

  /// 哪些边有可见边框：1=上，2=右，4=下，8=左。
  int get borderSidesMask {
    var mask = 0;
    if (borderTopWidthEm > 0) mask |= 1;
    if (borderRightWidthEm > 0) mask |= 2;
    if (borderBottomWidthEm > 0) mask |= 4;
    if (borderLeftWidthEm > 0) mask |= 8;
    return mask;
  }

  /// 行内盒采用的统一边框/圆角信息。
  int? get inlineBorderColor =>
      borderTopColor ?? borderRightColor ?? borderBottomColor ?? borderLeftColor;
  double get inlineBorderWidthEm => maxBorderWidthEm;

  double get inlinePaddingHorizontalEm {
    final l = paddingLeftEm;
    final r = paddingRightEm;
    return (l > r ? l : r);
  }

  double get inlinePaddingVerticalEm {
    final t = paddingTopEm;
    final b = paddingBottomEm;
    return (t > b ? t : b);
  }
}

/// 把一组规则解析成可按元素计算的样式。
class EpubStyleResolver {
  final List<EpubCssRule> rules;

  EpubStyleResolver(EpubStyleSheet sheet) : rules = sheet.rules;

  EpubCssStyle resolve(dom.Element element, EpubCssStyle parent) {
    final tag = _localTag(element.localName);
    final variables = <String, String>{...parent.variables};
    final candidates = <String, _CascadedValue>{};
    var seq = 0;

    void add(String name, String value, {required bool important, required int a, required int b, required int c, required int order}) {
      final cand = _CascadedValue(
        value: value,
        important: important,
        a: a,
        b: b,
        c: c,
        order: order,
        seq: seq++,
      );
      final prev = candidates[name];
      if (prev == null || cand.beats(prev)) candidates[name] = cand;
    }

    // 1) 浏览器默认样式（最低优先级）
    void ua(String name, String value) {
      add(name, value, important: false, a: 0, b: 0, c: 0, order: -100000);
    }

    final defaultDisplay = _defaultDisplay(tag);
    ua('display', defaultDisplay);
    if (const {'b', 'strong', 'th', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(tag)) {
      ua('font-weight', 'bold');
    }
    if (const {'i', 'em', 'cite', 'var', 'dfn'}.contains(tag)) {
      ua('font-style', 'italic');
    }
    if (const {'u', 'ins'}.contains(tag)) ua('text-decoration', 'underline');
    if (const {'s', 'strike', 'del'}.contains(tag)) ua('text-decoration', 'line-through');
    if (const {'code', 'kbd', 'samp', 'tt', 'pre'}.contains(tag)) ua('font-family', 'monospace');
    if (tag == 'small') ua('font-size', '0.83em');
    if (tag == 'big') ua('font-size', '1.2em');
    if (tag == 'sup' || tag == 'sub') ua('font-size', '0.75em');
    if (tag == 'center') ua('text-align', 'center');
    if (tag == 'mark') {
      ua('background-color', '#ffff00');
      ua('color', '#000000');
    }
    if (tag == 'pre') ua('white-space', 'pre');
    if (tag == 'a' && (element.attributes['href'] ?? '').isNotEmpty) ua('text-decoration', 'underline');

    // 2) 作者样式表
    for (final rule in rules) {
      int? bestA;
      int? bestB;
      int? bestC;
      for (final selector in rule.selectors) {
        if (!selector.matches(element)) continue;
        final a = selector.specificityA;
        final b = selector.specificityB;
        final c = selector.specificityC;
        if (bestA == null ||
            a > bestA ||
            (a == bestA && b > bestB!) ||
            (a == bestA && b == bestB && c > bestC!)) {
          bestA = a;
          bestB = b;
          bestC = c;
        }
      }
      if (bestA == null) continue;
      for (final decl in rule.declarations) {
        add(
          decl.name,
          decl.value,
          important: decl.important,
          a: bestA,
          b: bestB!,
          c: bestC!,
          order: rule.order,
        );
      }
    }

    // 3) 元素上的 style 属性（最高优先级）
    final inlineStyle = element.attributes['style'];
    if (inlineStyle != null && inlineStyle.trim().isNotEmpty) {
      for (final decl in EpubCssParser.parseDeclarations(inlineStyle)) {
        add(
          decl.name,
          decl.value,
          important: decl.important,
          a: 1,
          b: 0,
          c: 0,
          order: 1000000,
        );
      }
    }

    // 先解析自定义属性（允许自身/父级 var()）
    for (final entry in candidates.entries) {
      if (entry.key.startsWith('--')) {
        variables[entry.key] = entry.value.value.trim();
      }
    }
    String resolveVars(String raw, [int depth = 0]) {
      if (depth > 8 || !raw.contains('var(')) return raw;
      var out = raw;
      final re = RegExp(r'var\(\s*(--[A-Za-z0-9_-]+)\s*(?:,\s*([^()]*))?\)');
      for (var i = 0; i < 20 && out.contains('var('); i++) {
        final next = out.replaceAllMapped(re, (m) {
          final name = m.group(1)!;
          final fallback = m.group(2)?.trim() ?? '';
          return variables[name] ?? fallback;
        });
        if (next == out) break;
        out = next;
      }
      out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
      return out;
    }

    String? valueOf(String name) {
      final c = candidates[name];
      if (c == null) return null;
      return resolveVars(c.value.trim());
    }

    // 从父级继承的文字属性
    var color = parent.color;
    var colorSpecified = parent.colorSpecified;
    var bold = parent.bold;
    var italic = parent.italic;
    var underline = parent.underline;
    var lineThrough = parent.lineThrough;
    var overline = parent.overline;
    var fontScale = parent.fontScale;
    var fontFamily = parent.fontFamily;
    var textAlign = parent.textAlign;
    var listStyleNone = parent.listStyleNone;
    var textIndentEm = parent.textIndentEm;
    var textIndentSpecified = parent.textIndentSpecified;
    var pre = parent.pre;
    String display = defaultDisplay;
    var hidden = element.attributes.containsKey('hidden') ||
        (element.attributes['aria-hidden'] ?? '').toLowerCase() == 'true';
    int? backgroundColor;
    var marginTop = 0.0;
    var marginRight = 0.0;
    var marginBottom = 0.0;
    var marginLeft = 0.0;
    var paddingTop = 0.0;
    var paddingRight = 0.0;
    var paddingBottom = 0.0;
    var paddingLeft = 0.0;
    var borderTopWidth = 0.0;
    var borderRightWidth = 0.0;
    var borderBottomWidth = 0.0;
    var borderLeftWidth = 0.0;
    int? borderTopColor;
    int? borderRightColor;
    int? borderBottomColor;
    int? borderLeftColor;
    var borderRadius = 0.0;

    bool isKeyword(String? value, String keyword) =>
        value != null && value.toLowerCase() == keyword;

    final colorValue = valueOf('color');
    if (colorValue != null) {
      if (isKeyword(colorValue, 'inherit')) {
        color = parent.color;
        colorSpecified = parent.colorSpecified;
      } else if (isKeyword(colorValue, 'initial')) {
        color = 0xFF000000;
        colorSpecified = true;
      } else if (!isKeyword(colorValue, 'unset')) {
        final parsed = _colorOrCurrent(colorValue, color);
        if (parsed != null) {
          color = parsed;
          colorSpecified = true;
        }
      }
    }

    final bgValue = valueOf('background-color');
    if (bgValue != null) {
      if (isKeyword(bgValue, 'inherit')) {
        backgroundColor = parent.backgroundColor;
      } else if (isKeyword(bgValue, 'initial') || isKeyword(bgValue, 'unset')) {
        backgroundColor = null;
      } else {
        final parsed = _colorOrCurrent(bgValue, color);
        if (parsed != null) {
          backgroundColor = (parsed & 0xFF000000) == 0 ? null : parsed;
        }
      }
    }

    final weightValue = valueOf('font-weight');
    if (weightValue != null) {
      final v = weightValue.toLowerCase();
      if (v == 'inherit') {
        bold = parent.bold;
      } else if (v == 'initial' || v == 'normal' || v == 'lighter') {
        bold = false;
      } else if (v == 'bold' || v == 'bolder') {
        bold = true;
      } else {
        final n = int.tryParse(v.replaceAll(RegExp(r'[^0-9]'), ''));
        if (n != null) bold = n >= 600;
      }
    }

    final styleValue = valueOf('font-style');
    if (styleValue != null) {
      final v = styleValue.toLowerCase();
      if (v == 'inherit') {
        italic = parent.italic;
      } else if (v == 'italic' || v == 'oblique') {
        italic = true;
      } else if (v == 'normal' || v == 'initial' || v == 'unset') {
        italic = false;
      }
    }

    final fontFamilyValue = valueOf('font-family');
    if (fontFamilyValue != null) {
      final v = fontFamilyValue.toLowerCase();
      if (v == 'inherit') {
        fontFamily = parent.fontFamily;
      } else if (v == 'initial' || v == 'unset') {
        fontFamily = null;
      } else if (v.contains('monospace')) {
        fontFamily = 'monospace';
      } else if (v.contains('serif') || v.contains('sans-serif') || v.contains('system-ui')) {
        // 保留阅读器自身的中文字体选择，避免通用字体族覆盖中文排版。
        fontFamily = null;
      } else {
        fontFamily = null;
      }
    }

    final fontSizeValue = valueOf('font-size');
    if (fontSizeValue != null) {
      final scale = _fontSizeScale(fontSizeValue, parentScale: parent.fontScale);
      if (scale != null) fontScale = scale;
    }

    final alignValue = valueOf('text-align');
    if (alignValue != null) {
      final v = alignValue.toLowerCase();
      if (v == 'inherit') {
        textAlign = parent.textAlign;
      } else if (v == 'initial' || v == 'unset') {
        textAlign = null;
      } else if (const {'left', 'right', 'center', 'justify', 'start', 'end'}.contains(v)) {
        textAlign = v == 'start' ? 'left' : (v == 'end' ? 'right' : v);
      }
    }

    final listStyleValue = valueOf('list-style-type') ?? valueOf('list-style');
    if (listStyleValue != null) {
      final v = listStyleValue.toLowerCase();
      if (v == 'inherit') {
        listStyleNone = parent.listStyleNone;
      } else if (v == 'initial' || v == 'unset') {
        listStyleNone = false;
      } else if (v.split(RegExp(r'\s+')).contains('none')) {
        listStyleNone = true;
      } else if (RegExp(r'\b(disc|circle|square|decimal|lower-roman|upper-roman|lower-alpha|upper-alpha)\b')
          .hasMatch(v)) {
        listStyleNone = false;
      }
    }

    final indentValue = valueOf('text-indent');
    if (indentValue != null) {
      final v = indentValue.toLowerCase();
      if (v == 'inherit') {
        textIndentEm = parent.textIndentEm;
        textIndentSpecified = parent.textIndentSpecified;
      } else if (v == 'initial' || v == 'unset') {
        textIndentEm = 0;
        textIndentSpecified = false;
      } else {
        final em = parseCssLengthEm(v);
        if (em != null) {
          textIndentEm = em;
          textIndentSpecified = true;
        }
      }
    }

    final decorValue = valueOf('text-decoration') ?? valueOf('text-decoration-line');
    if (decorValue != null) {
      final v = decorValue.toLowerCase();
      if (v == 'inherit') {
        underline = parent.underline;
        lineThrough = parent.lineThrough;
        overline = parent.overline;
      } else if (v == 'none' || v == 'initial' || v == 'unset') {
        underline = false;
        lineThrough = false;
        overline = false;
      } else {
        if (v.contains('underline')) underline = true;
        if (v.contains('line-through')) lineThrough = true;
        if (v.contains('overline')) overline = true;
      }
    }

    final whiteSpaceValue = valueOf('white-space');
    if (whiteSpaceValue != null) {
      final v = whiteSpaceValue.toLowerCase();
      if (v == 'pre' || v == 'pre-wrap' || v == 'break-spaces') {
        pre = true;
      } else if (v == 'normal' || v == 'nowrap' || v == 'initial') {
        pre = false;
      }
    }

    final displayValue = valueOf('display');
    if (displayValue != null) {
      final v = displayValue.toLowerCase();
      if (v == 'none') {
        display = 'none';
        hidden = true;
      } else if (v == 'inherit') {
        display = parent.display;
      } else if (v == 'initial' || v == 'unset') {
        display = defaultDisplay;
      } else if (const {
        'inline',
        'block',
        'inline-block',
        'list-item',
        'table',
        'table-row',
        'table-cell',
        'flex',
        'grid',
        'inline-flex',
        'inline-grid',
        'flow-root',
        'contents',
      }.contains(v)) {
        display = v;
      } else {
        // -webkit-box 等未知 display 仍按块级或行内处理。
        if (v.contains('flex') || v.contains('grid')) display = 'block';
      }
    }

    final visibilityValue = valueOf('visibility');
    if (visibilityValue != null) {
      final v = visibilityValue.toLowerCase();
      if (v == 'hidden' || v == 'collapse') hidden = true;
    }

    double readLength(String prop, double fallback) {
      final raw = valueOf(prop);
      if (raw == null) return fallback;
      final v = raw.toLowerCase();
      if (v == 'inherit') return fallback;
      if (v == 'initial' || v == 'unset' || v == 'auto') return 0;
      return parseCssLengthEm(v) ?? fallback;
    }

    marginTop = readLength('margin-top', marginTop);
    marginRight = readLength('margin-right', marginRight);
    marginBottom = readLength('margin-bottom', marginBottom);
    marginLeft = readLength('margin-left', marginLeft);
    paddingTop = readLength('padding-top', paddingTop);
    paddingRight = readLength('padding-right', paddingRight);
    paddingBottom = readLength('padding-bottom', paddingBottom);
    paddingLeft = readLength('padding-left', paddingLeft);
    borderRadius = readLength('border-radius', borderRadius);

    double borderWidthFor(String side) {
      final style = (valueOf('border-$side-style') ?? '').toLowerCase();
      if (style == 'none' || style == 'hidden') return 0;
      final raw = valueOf('border-$side-width');
      if (raw == null) return 0;
      final v = raw.toLowerCase();
      if (v == 'thin') return 1 / 16;
      if (v == 'medium') return 3 / 16;
      if (v == 'thick') return 5 / 16;
      return parseCssLengthEm(v) ?? 0;
    }

    int? borderColorFor(String side) {
      final raw = valueOf('border-$side-color');
      if (raw == null) return null;
      if (borderWidthFor(side) <= 0) return null;
      return _colorOrCurrent(raw, color);
    }

    borderTopWidth = borderWidthFor('top');
    borderRightWidth = borderWidthFor('right');
    borderBottomWidth = borderWidthFor('bottom');
    borderLeftWidth = borderWidthFor('left');
    borderTopColor = borderColorFor('top');
    borderRightColor = borderColorFor('right');
    borderBottomColor = borderColorFor('bottom');
    borderLeftColor = borderColorFor('left');

    if (hidden) {
      backgroundColor = null;
    }

    return EpubCssStyle(
      display: display,
      hidden: hidden,
      color: color,
      colorSpecified: colorSpecified,
      backgroundColor: backgroundColor,
      bold: bold,
      italic: italic,
      underline: underline,
      lineThrough: lineThrough,
      overline: overline,
      fontScale: fontScale,
      fontFamily: fontFamily,
      textAlign: textAlign,
      listStyleNone: listStyleNone,
      textIndentEm: textIndentEm,
      textIndentSpecified: textIndentSpecified,
      pre: pre,
      marginTopEm: marginTop,
      marginRightEm: marginRight,
      marginBottomEm: marginBottom,
      marginLeftEm: marginLeft,
      paddingTopEm: paddingTop,
      paddingRightEm: paddingRight,
      paddingBottomEm: paddingBottom,
      paddingLeftEm: paddingLeft,
      borderTopWidthEm: borderTopWidth,
      borderRightWidthEm: borderRightWidth,
      borderBottomWidthEm: borderBottomWidth,
      borderLeftWidthEm: borderLeftWidth,
      borderTopColor: borderTopColor,
      borderRightColor: borderRightColor,
      borderBottomColor: borderBottomColor,
      borderLeftColor: borderLeftColor,
      borderRadiusEm: borderRadius,
      variables: Map.unmodifiable(variables),
    );
  }

  static String _defaultDisplay(String tag) {
    if (const {
      'address',
      'article',
      'aside',
      'blockquote',
      'body',
      'caption',
      'center',
      'dd',
      'details',
      'dialog',
      'dir',
      'div',
      'dl',
      'dt',
      'fieldset',
      'figcaption',
      'figure',
      'footer',
      'form',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'header',
      'hgroup',
      'hr',
      'html',
      'legend',
      'li',
      'main',
      'menu',
      'nav',
      'ol',
      'p',
      'pre',
      'section',
      'summary',
      'table',
      'tbody',
      'td',
      'tfoot',
      'th',
      'thead',
      'tr',
      'ul',
    }.contains(tag)) {
      return tag == 'li' ? 'list-item' : 'block';
    }
    if (const {'svg', 'math'}.contains(tag)) return 'inline';
    return 'inline';
  }

  static String _localTag(String? localName) {
    final raw = (localName ?? '').toLowerCase().trim();
    final colon = raw.lastIndexOf(':');
    return colon >= 0 ? raw.substring(colon + 1) : raw;
  }
}

class _CascadedValue {
  final String value;
  final bool important;
  final int a;
  final int b;
  final int c;
  final int order;
  final int seq;

  const _CascadedValue({
    required this.value,
    required this.important,
    required this.a,
    required this.b,
    required this.c,
    required this.order,
    required this.seq,
  });

  bool beats(_CascadedValue other) {
    if (important != other.important) return important;
    if (a != other.a) return a > other.a;
    if (b != other.b) return b > other.b;
    if (c != other.c) return c > other.c;
    if (order != other.order) return order > other.order;
    return seq > other.seq;
  }
}

/// CSS 选择器。
class EpubCssSelector {
  final List<_CompoundSelector> _compounds;
  final List<String> _combinators;
  final int specificityA;
  final int specificityB;
  final int specificityC;

  const EpubCssSelector._(
    this._compounds,
    this._combinators, {
    required this.specificityA,
    required this.specificityB,
    required this.specificityC,
  });

  bool get isValid => _compounds.isNotEmpty && _compounds.every((c) => !c.invalid);

  bool matches(dom.Element element) {
    if (!isValid) return false;
    return _matchAt(element, _compounds.length - 1);
  }

  bool _matchAt(dom.Element element, int index) {
    if (!_compounds[index].matches(element)) return false;
    if (index == 0) return true;
    final comb = _combinators[index - 1];
    if (comb == ' ') {
      dom.Element? parent = _parentElement(element);
      while (parent != null) {
        if (_matchAt(parent, index - 1)) return true;
        parent = _parentElement(parent);
      }
      return false;
    }
    if (comb == '>') {
      final parent = _parentElement(element);
      return parent != null && _matchAt(parent, index - 1);
    }
    if (comb == '+') {
      final prev = _previousElement(element);
      return prev != null && _matchAt(prev, index - 1);
    }
    if (comb == '~') {
      var prev = _previousElement(element);
      while (prev != null) {
        if (_matchAt(prev, index - 1)) return true;
        prev = _previousElement(prev);
      }
      return false;
    }
    return false;
  }
}

dom.Element? _parentElement(dom.Element el) {
  final parent = el.parent;
  return parent is dom.Element ? parent : null;
}

dom.Element? _previousElement(dom.Element el) {
  final parent = el.parentNode;
  if (parent == null) return null;
  final nodes = parent.nodes;
  final idx = nodes.indexOf(el);
  if (idx < 0) return null;
  for (var i = idx - 1; i >= 0; i--) {
    final n = nodes[i];
    if (n is dom.Element) return n;
  }
  return null;
}

dom.Element? _nextElement(dom.Element el) {
  final parent = el.parentNode;
  if (parent == null) return null;
  final nodes = parent.nodes;
  final idx = nodes.indexOf(el);
  if (idx < 0) return null;
  for (var i = idx + 1; i < nodes.length; i++) {
    final n = nodes[i];
    if (n is dom.Element) return n;
  }
  return null;
}

class _CompoundSelector {
  String? tag;
  String? id;
  final List<String> classes = [];
  final List<_AttrSelector> attrs = [];
  final List<_PseudoSelector> pseudos = [];
  bool invalid = false;

  int get specificityB => classes.length + attrs.length + pseudos.where((p) => p.countsForSpecificity).length;
  int get specificityC => (tag != null && tag != '*') ? 1 : 0;

  bool matches(dom.Element el) {
    if (invalid) return false;
    if (tag != null && tag != '*') {
      if (_nameOf(el) != tag) return false;
    }
    if (id != null) {
      final elId = el.id;
      if (elId != id) return false;
    }
    for (final cls in classes) {
      if (!el.classes.contains(cls)) return false;
    }
    for (final attr in attrs) {
      if (!attr.matches(el)) return false;
    }
    for (final pseudo in pseudos) {
      if (!pseudo.matches(el)) return false;
    }
    return true;
  }

  static String _nameOf(dom.Element el) {
    final raw = (el.localName ?? '').toLowerCase();
    final colon = raw.lastIndexOf(':');
    return colon >= 0 ? raw.substring(colon + 1) : raw;
  }
}

String? _attributeValue(dom.Element el, String name) {
  final lower = name.toLowerCase();
  for (final entry in el.attributes.entries) {
    if (entry.key.toString().toLowerCase() == lower) return entry.value;
  }
  return null;
}

class _AttrSelector {
  final String name;
  final String? operator;
  final String? value;
  final bool caseInsensitive;

  const _AttrSelector({
    required this.name,
    this.operator,
    this.value,
    this.caseInsensitive = false,
  });

  bool matches(dom.Element el) {
    final actual = _attributeValue(el, name);
    if (actual == null) return false;
    if (operator == null) return true;
    var a = actual;
    var v = value ?? '';
    if (caseInsensitive) {
      a = a.toLowerCase();
      v = v.toLowerCase();
    }
    switch (operator) {
      case '=':
        return a == v;
      case '~=':
        return a.split(RegExp(r'\s+')).contains(v);
      case '|=':
        return a == v || a.startsWith('$v-');
      case '^=':
        return v.isNotEmpty && a.startsWith(v);
      case r'$=':
        return v.isNotEmpty && a.endsWith(v);
      case '*=':
        return v.isNotEmpty && a.contains(v);
      default:
        return false;
    }
  }
}

class _PseudoSelector {
  final String name;
  final String? arg;

  const _PseudoSelector(this.name, this.arg);

  bool get countsForSpecificity => true;

  bool matches(dom.Element el) {
    switch (name) {
      case 'first-child':
        return _previousElement(el) == null;
      case 'last-child':
        return _nextElement(el) == null;
      case 'only-child':
        return _previousElement(el) == null && _nextElement(el) == null;
      case 'first-of-type':
        return _previousSameType(el) == null;
      case 'last-of-type':
        return _nextSameType(el) == null;
      case 'only-of-type':
        return _previousSameType(el) == null && _nextSameType(el) == null;
      case 'nth-child':
        return _matchesNth(_elementIndex(el), arg);
      case 'nth-last-child':
        return _matchesNth(_elementCountAfter(el) + 1, arg);
      case 'nth-of-type':
        return _matchesNth(_typeIndex(el), arg);
      case 'nth-last-of-type':
        return _matchesNth(_typeCountAfter(el) + 1, arg);
      case 'root':
        return el.parent == null || el.parent is dom.Document;
      case 'empty':
        return el.nodes.every((n) => n is dom.Text && n.data.isEmpty);
      case 'link':
        final tag = _CompoundSelector._nameOf(el);
        return (tag == 'a' || tag == 'area') && (_attributeValue(el, 'href') ?? '').isNotEmpty;
      case 'not':
        final selectorText = arg?.trim() ?? '';
        if (selectorText.isEmpty) return true;
        final parsed = EpubCssParser.parseSelectorList(selectorText);
        return parsed.isNotEmpty && !parsed.any((s) => s.matches(el));
      case 'hover':
      case 'active':
      case 'focus':
      case 'visited':
      case 'focus-visible':
      case 'focus-within':
      case 'target':
        return false;
      default:
        return true;
    }
  }

  static dom.Element? _previousSameType(dom.Element el) {
    final tag = _CompoundSelector._nameOf(el);
    var p = _previousElement(el);
    while (p != null) {
      if (_CompoundSelector._nameOf(p) == tag) return p;
      p = _previousElement(p);
    }
    return null;
  }

  static dom.Element? _nextSameType(dom.Element el) {
    final tag = _CompoundSelector._nameOf(el);
    var p = _nextElement(el);
    while (p != null) {
      if (_CompoundSelector._nameOf(p) == tag) return p;
      p = _nextElement(p);
    }
    return null;
  }

  static int _elementIndex(dom.Element el) {
    var idx = 1;
    var p = _previousElement(el);
    while (p != null) {
      idx++;
      p = _previousElement(p);
    }
    return idx;
  }

  static int _elementCountAfter(dom.Element el) {
    var n = 0;
    var p = _nextElement(el);
    while (p != null) {
      n++;
      p = _nextElement(p);
    }
    return n;
  }

  static int _typeIndex(dom.Element el) {
    final tag = _CompoundSelector._nameOf(el);
    var idx = 1;
    var p = _previousElement(el);
    while (p != null) {
      if (_CompoundSelector._nameOf(p) == tag) idx++;
      p = _previousElement(p);
    }
    return idx;
  }

  static int _typeCountAfter(dom.Element el) {
    final tag = _CompoundSelector._nameOf(el);
    var n = 0;
    var p = _nextElement(el);
    while (p != null) {
      if (_CompoundSelector._nameOf(p) == tag) n++;
      p = _nextElement(p);
    }
    return n;
  }

  static bool _matchesNth(int index, String? arg) {
    final expr = (arg ?? '').trim().toLowerCase().replaceAll(' ', '');
    if (expr.isEmpty) return false;
    if (expr == 'odd') return index.isOdd;
    if (expr == 'even') return index.isEven;
    final nOnly = int.tryParse(expr);
    if (nOnly != null) return index == nOnly;
    final m = RegExp(r'^([+-]?\d*)n([+-]\d+)?$').firstMatch(expr);
    if (m == null) return false;
    final aRaw = m.group(1) ?? '';
    final a = aRaw.isEmpty || aRaw == '+' ? 1 : (aRaw == '-' ? -1 : int.parse(aRaw));
    final b = int.tryParse(m.group(2) ?? '') ?? 0;
    if (a == 0) return index == b;
    final n = (index - b) / a;
    return n == n.roundToDouble() && n >= 0;
  }
}

/// CSS 解析器。
class EpubCssParser {
  EpubCssParser._();

  static EpubStyleSheet parse(
    String css, {
    String? baseUrl,
    EpubCssImportLoader? importLoader,
    Set<String>? seenImports,
    int startOrder = 0,
  }) {
    final context = _ParseContext(
      importLoader: importLoader,
      seenImports: seenImports ?? <String>{},
      nextOrder: startOrder,
    );
    _parseInto(css, baseUrl, context);
    return EpubStyleSheet(List.unmodifiable(context.rules));
  }

  static void _parseInto(String rawCss, String? baseUrl, _ParseContext ctx) {
    final css = _stripComments(rawCss);
    var i = 0;
    final n = css.length;
    while (i < n) {
      while (i < n && (css[i].trim().isEmpty || css[i] == ';')) {
        i++;
      }
      if (i >= n) break;
      if (css[i] == '@') {
        final preludeEnd = _scanToTopLevel(css, i, const {'{', ';'});
        if (preludeEnd >= n) break;
        final prelude = css.substring(i, preludeEnd).trim();
        if (css[preludeEnd] == ';') {
          if (prelude.toLowerCase().startsWith('@import')) {
            _handleImport(prelude, baseUrl, ctx);
          }
          i = preludeEnd + 1;
          continue;
        }
        final blockEnd = _findBlockEnd(css, preludeEnd);
        final inner = css.substring(preludeEnd + 1, blockEnd);
        final lower = prelude.toLowerCase();
        if (lower.startsWith('@media')) {
          if (_mediaMatches(lower)) {
            _parseInto(inner, baseUrl, ctx);
          }
        } else if (lower.startsWith('@supports')) {
          // 不执行特性检测；未知属性会在解析样式时被忽略，因此可安全启用。
          _parseInto(inner, baseUrl, ctx);
        } else if (lower.startsWith('@font-face') ||
            lower.startsWith('@page') ||
            lower.startsWith('@keyframes') ||
            lower.startsWith('-webkit-keyframes')) {
          // 不加载外部字体/分页/动画，忽略。
        } else {
          // 未知 at-rule：尝试按普通规则递归。
          if (lower.startsWith('@')) {
            // 忽略
          } else {
            _parseInto(inner, baseUrl, ctx);
          }
        }
        i = blockEnd + 1;
        continue;
      }
      final selectorEnd = _scanToTopLevel(css, i, const {'{'});
      if (selectorEnd >= n) break;
      final selectorText = css.substring(i, selectorEnd).trim();
      final blockEnd = _findBlockEnd(css, selectorEnd);
      final body = css.substring(selectorEnd + 1, blockEnd);
      if (selectorText.isNotEmpty) {
        final selectors = parseSelectorList(selectorText);
        if (selectors.isNotEmpty) {
          final declarations = <EpubCssDeclaration>[];
          for (final decl in parseDeclarations(body)) {
            for (final expanded in _expandDeclaration(decl.name, decl.value)) {
              declarations.add(
                EpubCssDeclaration(expanded.$1, expanded.$2, decl.important),
              );
            }
          }
          if (declarations.isNotEmpty) {
            ctx.rules.add(EpubCssRule(
              selectors: List.unmodifiable(selectors),
              declarations: List.unmodifiable(declarations),
              order: ctx.nextOrder++,
            ));
          }
        }
      }
      i = blockEnd + 1;
    }
  }

  static bool _mediaMatches(String prelude) {
    final p = prelude.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (p.contains('prefers-color-scheme')) return false;
    if (p.contains('not print')) return true;
    if (p.contains('print') && !p.contains('screen') && !p.contains('all')) return false;
    return true;
  }

  static void _handleImport(String prelude, String? baseUrl, _ParseContext ctx) {
    final loader = ctx.importLoader;
    if (loader == null) return;
    String? href;
    final urlMatch = RegExp(r'''url\(\s*["']?([^"')]+)["']?\s*\)''', caseSensitive: false)
        .firstMatch(prelude);
    if (urlMatch != null) {
      href = urlMatch.group(1);
    } else {
      final strMatch = RegExp(r'''@import\s+["']([^"']+)["']''', caseSensitive: false).firstMatch(prelude);
      href = strMatch?.group(1);
    }
    if (href == null || href.trim().isEmpty) return;
    final key = '${baseUrl ?? ''}|${href.trim()}';
    if (ctx.seenImports.contains(key)) return;
    ctx.seenImports.add(key);
    final loaded = loader(href.trim(), baseUrl);
    if (loaded == null) return;
    _parseInto(loaded.css, loaded.baseUrl, ctx);
  }

  static String _stripComments(String css) {
    if (!css.contains('/*')) return css;
    final out = StringBuffer();
    var i = 0;
    final n = css.length;
    while (i < n) {
      final ch = css[i];
      if (ch == '"' || ch == "'") {
        final quote = ch;
        out.write(ch);
        i++;
        while (i < n) {
          final c = css[i];
          out.write(c);
          if (c == '\\' && i + 1 < n) {
            i++;
            out.write(css[i]);
          } else if (c == quote) {
            i++;
            break;
          }
          i++;
        }
        continue;
      }
      if (ch == '/' && i + 1 < n && css[i + 1] == '*') {
        i += 2;
        while (i + 1 < n && !(css[i] == '*' && css[i + 1] == '/')) {
          i++;
        }
        i += 2;
        continue;
      }
      out.write(ch);
      i++;
    }
    return out.toString();
  }

  static int _scanToTopLevel(String s, int start, Set<String> stops) {
    var i = start;
    final n = s.length;
    var parenDepth = 0;
    var bracketDepth = 0;
    while (i < n) {
      final ch = s[i];
      if (ch == '"' || ch == "'") {
        i = _skipString(s, i);
        continue;
      }
      if (ch == '(') parenDepth++;
      if (ch == ')' && parenDepth > 0) parenDepth--;
      if (ch == '[') bracketDepth++;
      if (ch == ']' && bracketDepth > 0) bracketDepth--;
      if (parenDepth == 0 && bracketDepth == 0 && stops.contains(ch)) return i;
      i++;
    }
    return n;
  }

  static int _findBlockEnd(String s, int openBrace) {
    var i = openBrace + 1;
    final n = s.length;
    var depth = 1;
    while (i < n) {
      final ch = s[i];
      if (ch == '"' || ch == "'") {
        i = _skipString(s, i);
        continue;
      }
      if (ch == '{') depth++;
      if (ch == '}') {
        depth--;
        if (depth == 0) return i;
      }
      i++;
    }
    return n;
  }

  static int _skipString(String s, int start) {
    final quote = s[start];
    var i = start + 1;
    while (i < s.length) {
      final ch = s[i];
      if (ch == '\\' && i + 1 < s.length) {
        i += 2;
        continue;
      }
      if (ch == quote) return i + 1;
      i++;
    }
    return s.length;
  }

  /// 解析一条声明列表（不含外层大括号）。
  static List<EpubCssDeclaration> parseDeclarations(String body) {
    final result = <EpubCssDeclaration>[];
    var start = 0;
    var paren = 0;
    var bracket = 0;
    var i = 0;
    final n = body.length;
    void push(int end) {
      final chunk = body.substring(start, end).trim();
      start = end + 1;
      if (chunk.isEmpty) return;
      final colon = _findTopLevelColon(chunk);
      if (colon <= 0) return;
      var name = chunk.substring(0, colon).trim().toLowerCase();
      var value = chunk.substring(colon + 1).trim();
      if (name.isEmpty || value.isEmpty) return;
      if (!name.startsWith('--')) name = name.toLowerCase();
      var important = false;
      final imp = RegExp(r'!\s*important\s*$', caseSensitive: false).firstMatch(value);
      if (imp != null) {
        important = true;
        value = value.substring(0, imp.start).trim();
      }
      if (value.isEmpty) return;
      result.add(EpubCssDeclaration(name, value, important));
    }

    while (i < n) {
      final ch = body[i];
      if (ch == '"' || ch == "'") {
        i = _skipString(body, i);
        continue;
      }
      if (ch == '(') paren++;
      if (ch == ')' && paren > 0) paren--;
      if (ch == '[') bracket++;
      if (ch == ']' && bracket > 0) bracket--;
      if (ch == ';' && paren == 0 && bracket == 0) {
        push(i);
      }
      i++;
    }
    push(n);
    return result;
  }

  static int _findTopLevelColon(String s) {
    var paren = 0;
    var bracket = 0;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '"' || ch == "'") {
        i = _skipString(s, i) - 1;
        continue;
      }
      if (ch == '(') paren++;
      if (ch == ')' && paren > 0) paren--;
      if (ch == '[') bracket++;
      if (ch == ']' && bracket > 0) bracket--;
      if (ch == ':' && paren == 0 && bracket == 0) return i;
    }
    return -1;
  }

  /// 解析 CSS 选择器列表（逗号分隔）。
  static List<EpubCssSelector> parseSelectorList(String text) {
    final parts = _splitTopLevel(text, ',');
    final result = <EpubCssSelector>[];
    for (final part in parts) {
      final sel = parseSelector(part.trim());
      if (sel != null && sel.isValid) result.add(sel);
    }
    return result;
  }

  static EpubCssSelector? parseSelector(String text) {
    if (text.isEmpty) return null;
    final compounds = <_CompoundSelector>[];
    final combinators = <String>[];
    var i = 0;
    final n = text.length;
    var pendingCombinator = '';
    while (i < n) {
      while (i < n && text[i].trim().isEmpty) {
        i++;
      }
      if (i >= n) break;
      if (const {'>', '+', '~'}.contains(text[i])) {
        pendingCombinator = text[i];
        i++;
        continue;
      }
      final start = i;
      var paren = 0;
      var bracket = 0;
      while (i < n) {
        final ch = text[i];
        if (ch == '"' || ch == "'") {
          i = _skipString(text, i);
          continue;
        }
        if (ch == '(') paren++;
        if (ch == ')' && paren > 0) paren--;
        if (ch == '[') bracket++;
        if (ch == ']' && bracket > 0) bracket--;
        if (paren == 0 && bracket == 0 && (ch.trim().isEmpty || ch == '>' || ch == '+' || ch == '~')) {
          break;
        }
        i++;
      }
      final token = text.substring(start, i).trim();
      if (token.isEmpty) continue;
      final compound = _parseCompound(token);
      if (compounds.isNotEmpty) {
        combinators.add(pendingCombinator.isEmpty ? ' ' : pendingCombinator);
      } else if (pendingCombinator.isNotEmpty) {
        return null;
      }
      pendingCombinator = '';
      compounds.add(compound);
    }
    if (compounds.isEmpty) return null;
    if (pendingCombinator.isNotEmpty) return null;
    var a = 0;
    var b = 0;
    var c = 0;
    for (final comp in compounds) {
      a += comp.id != null ? 1 : 0;
      b += comp.specificityB;
      c += comp.specificityC;
    }
    return EpubCssSelector._(
      List.unmodifiable(compounds),
      List.unmodifiable(combinators),
      specificityA: a,
      specificityB: b,
      specificityC: c,
    );
  }

  static _CompoundSelector _parseCompound(String token) {
    final comp = _CompoundSelector();
    var i = 0;
    final n = token.length;
    bool isIdentChar(String ch) {
      final code = ch.codeUnitAt(0);
      return ch == '-' ||
          ch == '_' ||
          (code >= 0x30 && code <= 0x39) ||
          (code >= 0x41 && code <= 0x5A) ||
          (code >= 0x61 && code <= 0x7A) ||
          code >= 0x80;
    }

    String readIdent() {
      final start = i;
      while (i < n && isIdentChar(token[i])) {
        i++;
      }
      return token.substring(start, i);
    }

    if (i < n && token[i] == '*') {
      comp.tag = '*';
      i++;
    } else if (i < n && isIdentChar(token[i])) {
      comp.tag = readIdent().toLowerCase();
      // 命名空间前缀 epub|tag
      if (i < n && token[i] == '|') {
        i++;
        comp.tag = readIdent().toLowerCase();
      }
    }
    while (i < n) {
      final ch = token[i];
      if (ch == '#') {
        i++;
        final id = readIdent();
        if (id.isEmpty) {
          comp.invalid = true;
          break;
        }
        comp.id = id;
      } else if (ch == '.') {
        i++;
        final cls = readIdent();
        if (cls.isEmpty) {
          comp.invalid = true;
          break;
        }
        comp.classes.add(cls);
      } else if (ch == '[') {
        final end = _findClosing(token, i, '[', ']');
        if (end < 0) {
          comp.invalid = true;
          break;
        }
        final attr = _parseAttr(token.substring(i + 1, end).trim());
        if (attr == null) {
          comp.invalid = true;
          break;
        }
        comp.attrs.add(attr);
        i = end + 1;
      } else if (ch == ':') {
        var doubleColon = false;
        i++;
        if (i < n && token[i] == ':') {
          doubleColon = true;
          i++;
        }
        final name = readIdent().toLowerCase();
        if (name.isEmpty) {
          comp.invalid = true;
          break;
        }
        String? arg;
        if (i < n && token[i] == '(') {
          final end = _findClosing(token, i, '(', ')');
          if (end < 0) {
            comp.invalid = true;
            break;
          }
          arg = token.substring(i + 1, end).trim();
          i = end + 1;
        }
        if (doubleColon ||
            const {'before', 'after', 'first-line', 'first-letter', 'marker', 'placeholder'}.contains(name)) {
          comp.invalid = true;
          break;
        }
        comp.pseudos.add(_PseudoSelector(name, arg));
      } else {
        comp.invalid = true;
        break;
      }
    }
    return comp;
  }

  static int _findClosing(String s, int start, String open, String close) {
    var depth = 0;
    for (var i = start; i < s.length; i++) {
      final ch = s[i];
      if (ch == '"' || ch == "'") {
        i = _skipString(s, i) - 1;
        continue;
      }
      if (ch == open) depth++;
      if (ch == close) {
        depth--;
        if (depth == 0) return i;
      }
    }
    return -1;
  }

  static _AttrSelector? _parseAttr(String inner) {
    if (inner.isEmpty) return null;
    final m = RegExp(
      r'''^\s*([^\s~|^$*=\]]+)\s*(?:(~=|\|=|\^=|\$=|\*=|==|=)\s*(?:"([^"]*)"|'([^']*)'|([^\s\]]+)))?\s*(i|s)?\s*$''',
      caseSensitive: false,
    ).firstMatch(inner);
    if (m == null) return null;
    final name = m.group(1)!.toLowerCase();
    var op = m.group(2);
    if (op == '==') op = '=';
    final value = m.group(3) ?? m.group(4) ?? m.group(5);
    return _AttrSelector(
      name: name,
      operator: op,
      value: value,
      caseInsensitive: (m.group(6) ?? '').toLowerCase() == 'i',
    );
  }

  static List<String> _splitTopLevel(String text, String separator) {
    final result = <String>[];
    var start = 0;
    var paren = 0;
    var bracket = 0;
    var i = 0;
    while (i < text.length) {
      final ch = text[i];
      if (ch == '"' || ch == "'") {
        i = _skipString(text, i);
        continue;
      }
      if (ch == '(') paren++;
      if (ch == ')' && paren > 0) paren--;
      if (ch == '[') bracket++;
      if (ch == ']' && bracket > 0) bracket--;
      if (ch == separator && paren == 0 && bracket == 0) {
        result.add(text.substring(start, i));
        start = i + 1;
      }
      i++;
    }
    result.add(text.substring(start));
    return result;
  }

  static List<String> _splitWhitespaceTokens(String value) {
    final result = <String>[];
    var paren = 0;
    var current = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final ch = value[i];
      if (ch == '"' || ch == "'") {
        final end = _skipString(value, i);
        current.write(value.substring(i, end));
        i = end - 1;
        continue;
      }
      if (ch == '(') paren++;
      if (ch == ')' && paren > 0) paren--;
      if (ch.trim().isEmpty && paren == 0) {
        if (current.isNotEmpty) {
          result.add(current.toString());
          current = StringBuffer();
        }
      } else {
        current.write(ch);
      }
    }
    if (current.isNotEmpty) result.add(current.toString());
    return result;
  }

  static List<(String, String)> _expandDeclaration(String property, String value) {
    final prop = property.toLowerCase();
    final lower = value.trim().toLowerCase();
    if (prop.startsWith('--')) return [(prop, value.trim())];
    if (lower == 'inherit' || lower == 'initial' || lower == 'unset') {
      return _expandInherit(prop, lower) ?? [(prop, lower)];
    }
    switch (prop) {
      case 'margin':
      case 'padding': {
        final tokens = _splitWhitespaceTokens(value);
        if (tokens.isEmpty) return const [];
        final top = tokens[0];
        final right = tokens.length > 1 ? tokens[1] : top;
        final bottom = tokens.length > 2 ? tokens[2] : top;
        final left = tokens.length > 3 ? tokens[3] : right;
        return [
          ('$prop-top', top),
          ('$prop-right', right),
          ('$prop-bottom', bottom),
          ('$prop-left', left),
        ];
      }
      case 'border':
      case 'border-top':
      case 'border-right':
      case 'border-bottom':
      case 'border-left': {
        final parsed = _parseBorderShorthand(value);
        final sides = prop == 'border'
            ? const ['top', 'right', 'bottom', 'left']
            : [prop.substring('border-'.length)];
        final result = <(String, String)>[];
        for (final side in sides) {
          result.add(('border-$side-width', parsed.$1));
          result.add(('border-$side-style', parsed.$2));
          result.add(('border-$side-color', parsed.$3));
        }
        return result;
      }
      case 'border-width':
      case 'border-color':
      case 'border-style': {
        final suffix = prop.substring('border-'.length);
        final tokens = _splitWhitespaceTokens(value);
        if (tokens.isEmpty) return const [];
        final t = tokens[0];
        final r = tokens.length > 1 ? tokens[1] : t;
        final b = tokens.length > 2 ? tokens[2] : t;
        final l = tokens.length > 3 ? tokens[3] : r;
        return [
          ('border-top-$suffix', t),
          ('border-right-$suffix', r),
          ('border-bottom-$suffix', b),
          ('border-left-$suffix', l),
        ];
      }
      case 'background': {
        final tokens = _splitWhitespaceTokens(value);
        String color = 'transparent';
        for (final token in tokens) {
          final lowerToken = token.toLowerCase();
          if (lowerToken == 'transparent' || lowerToken == 'none' || lowerToken == 'currentcolor') {
            color = lowerToken;
            break;
          }
          if (parseCssColorColor(lowerToken) != null) {
            color = lowerToken;
            break;
          }
        }
        return [('background-color', color)];
      }
      case 'font': {
        final tokens = _splitWhitespaceTokens(value);
        String? style;
        String? weight;
        String? size;
        String? family;
        var i = 0;
        while (i < tokens.length) {
          final t = tokens[i].toLowerCase();
          if (t == 'italic' || t == 'oblique') {
            style = t;
            i++;
          } else if (t == 'bold' || t == 'bolder' || t == 'lighter' || RegExp(r'^[1-9]00$').hasMatch(t)) {
            weight = t;
            i++;
          } else if (t == 'normal' || t == 'small-caps') {
            i++;
          } else if (_looksLikeFontSize(t)) {
            size = t;
            i++;
            if (i < tokens.length && tokens[i].startsWith('/')) {
              i++;
            } else if (i < tokens.length && RegExp(r'^\d').hasMatch(tokens[i])) {
              i++;
            }
            family = tokens.skip(i).join(' ');
            break;
          } else {
            i++;
          }
        }
        return [
          if (style != null) ('font-style', style),
          if (weight != null) ('font-weight', weight),
          if (size != null) ('font-size', size),
          if (family != null && family.trim().isNotEmpty) ('font-family', family.trim()),
        ];
      }
      case '-webkit-border-radius':
      case 'border-radius':
        return [('border-radius', _splitWhitespaceTokens(value).first)];
      case 'text-decoration':
        return [('text-decoration', value)];
      default:
        return [(prop, value.trim())];
    }
  }

  static List<(String, String)>? _expandInherit(String prop, String keyword) {
    switch (prop) {
      case 'margin':
      case 'padding':
        return [
          for (final side in const ['top', 'right', 'bottom', 'left'])
            ('$prop-$side', keyword),
        ];
      case 'border':
        return [
          for (final side in const ['top', 'right', 'bottom', 'left']) ...[
            ('border-$side-width', keyword),
            ('border-$side-style', keyword),
            ('border-$side-color', keyword),
          ],
        ];
      case 'background':
        return [('background-color', keyword)];
      default:
        return null;
    }
  }

  static bool _looksLikeFontSize(String token) {
    if (RegExp(r'^[0-9.]+(px|em|rem|%|pt|pc|cm|mm|in|vmin|vmax|vw|vh)$').hasMatch(token)) return true;
    return const {
      'xx-small',
      'x-small',
      'small',
      'medium',
      'large',
      'x-large',
      'xx-large',
      'smaller',
      'larger',
    }.contains(token);
  }

  static (String, String, String) _parseBorderShorthand(String raw) {
    final tokens = _splitWhitespaceTokens(raw);
    String? style;
    String? width;
    String? color;
    for (final token in tokens) {
      final t = token.toLowerCase();
      if (const {'none', 'hidden', 'solid', 'dashed', 'dotted', 'double', 'groove', 'ridge', 'inset', 'outset'}.contains(t)) {
        style = t;
      } else if (const {'thin', 'medium', 'thick'}.contains(t) ||
          RegExp(r'^[0-9.]+(px|em|rem|pt|pc|cm|mm|in)$').hasMatch(t) ||
          RegExp(r'^0$').hasMatch(t)) {
        width = t;
      } else if (t == 'currentcolor' || parseCssColorColor(t) != null) {
        color = t;
      }
    }
    style ??= 'none';
    if (style == 'none' || style == 'hidden') {
      return ('0', style, color ?? 'currentcolor');
    }
    width ??= 'medium';
    return (width, style, color ?? 'currentcolor');
  }
}

class _ParseContext {
  final List<EpubCssRule> rules = [];
  final EpubCssImportLoader? importLoader;
  final Set<String> seenImports;
  int nextOrder;

  _ParseContext({
    required this.importLoader,
    required this.seenImports,
    required this.nextOrder,
  });
}

/// 解析 CSS 长度并转为相对阅读基准字号（16px）的 em 倍数。
double? parseCssLengthEm(String raw) {
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return null;
  if (value == '0') return 0;
  if (value == 'auto') return null;
  final m = RegExp(r'^([+-]?(?:\d+\.?\d*|\.\d+))(px|em|rem|pt|pc|cm|mm|in|%)?$').firstMatch(value);
  if (m == null) return null;
  final number = double.tryParse(m.group(1)!);
  if (number == null) return null;
  final unit = m.group(2) ?? '';
  switch (unit) {
    case '':
    case 'px':
      return number / 16.0;
    case 'em':
    case 'rem':
      return number;
    case 'pt':
      return number * 1.3333333 / 16.0;
    case 'pc':
      return number * 16 / 16.0;
    case 'cm':
      return number * 37.7952756 / 16.0;
    case 'mm':
      return number * 3.77952756 / 16.0;
    case 'in':
      return number * 96 / 16.0;
    case '%':
      return null; // 百分比在调用方按上下文处理
    default:
      return null;
  }
}

double? _fontSizeScale(String raw, {required double parentScale}) {
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return null;
  if (value == 'inherit') return parentScale;
  if (value == 'initial' || value == 'medium' || value == 'unset') return 1.0;
  if (const {'xx-small', 'x-small', 'small', 'large', 'x-large', 'xx-large', 'smaller', 'larger'}.contains(value)) {
    switch (value) {
      case 'xx-small':
        return parentScale * 0.6;
      case 'x-small':
        return parentScale * 0.75;
      case 'small':
        return parentScale * 0.83;
      case 'large':
        return parentScale * 1.2;
      case 'x-large':
        return parentScale * 1.5;
      case 'xx-large':
        return parentScale * 2.0;
      case 'smaller':
        return parentScale * 0.83;
      case 'larger':
        return parentScale * 1.2;
    }
  }
  final m = RegExp(r'^([+-]?(?:\d+\.?\d*|\.\d+))(px|em|rem|pt|pc|cm|mm|in|%)$').firstMatch(value);
  if (m == null) return null;
  final number = double.tryParse(m.group(1)!);
  if (number == null) return null;
  final unit = m.group(2)!;
  switch (unit) {
    case '%':
      return parentScale * number / 100.0;
    case 'em':
      return parentScale * number;
    case 'rem':
      return number;
    case 'px':
      return number / 16.0;
    case 'pt':
      return number * 1.3333333 / 16.0;
    case 'pc':
      return number;
    case 'cm':
      return number * 37.7952756 / 16.0;
    case 'mm':
      return number * 3.77952756 / 16.0;
    case 'in':
      return number * 96 / 16.0;
    default:
      return null;
  }
}

int? _colorOrCurrent(String raw, int currentColor) {
  final value = raw.trim().toLowerCase();
  if (value == 'currentcolor') return currentColor;
  if (value == 'inherit') return currentColor;
  final c = parseCssColorColor(value);
  if (c != null) return c;
  return null;
}

/// 解析 CSS 颜色为不透明/带 alpha 的 ARGB。
int? parseCssColor(String raw) => parseCssColorColor(raw);

int? parseCssColorColor(String raw) {
  final value = raw.trim().toLowerCase();
  if (value.isEmpty) return null;
  if (value == 'transparent') return 0x00000000;
  if (value.startsWith('#')) {
    var hex = value.substring(1);
    if (hex.length == 3 || hex.length == 4) {
      hex = hex.split('').map((c) => '$c$c').join();
    }
    if (hex.length == 6) hex = 'ff$hex';
    if (hex.length != 8) return null;
    final n = int.tryParse(hex, radix: 16);
    if (n == null) return null;
    return n;
  }
  final rgb = RegExp(r'^rgba?\((.*)\)$').firstMatch(value);
  if (rgb != null) {
    final parts = rgb.group(1)!.split(',').map((s) => s.trim()).toList();
    if (parts.length < 3) return null;
    int channel(String s) {
      if (s.endsWith('%')) {
        final p = double.tryParse(s.substring(0, s.length - 1));
        return ((p ?? 0) * 2.55).round().clamp(0, 255);
      }
      return (double.tryParse(s) ?? 0).round().clamp(0, 255);
    }

    final r = channel(parts[0]);
    final g = channel(parts[1]);
    final b = channel(parts[2]);
    int a = 255;
    if (parts.length > 3) {
      final s = parts[3];
      if (s.endsWith('%')) {
        a = (((double.tryParse(s.substring(0, s.length - 1)) ?? 1) * 2.55)).round().clamp(0, 255);
      } else {
        a = ((double.tryParse(s) ?? 1) * 255).round().clamp(0, 255);
      }
    }
    return (a << 24) | (r << 16) | (g << 8) | b;
  }
  final hsl = RegExp(r'^hsla?\((.*)\)$').firstMatch(value);
  if (hsl != null) {
    final parts = hsl.group(1)!.split(',').map((s) => s.trim()).toList();
    if (parts.length < 3) return null;
    final h = (double.tryParse(parts[0].replaceAll('deg', '')) ?? 0) % 360;
    final s = (double.tryParse(parts[1].replaceAll('%', '')) ?? 0) / 100;
    final l = (double.tryParse(parts[2].replaceAll('%', '')) ?? 0) / 100;
    double a = 1;
    if (parts.length > 3) {
      if (parts[3].endsWith('%')) {
        a = (double.tryParse(parts[3].replaceAll('%', '')) ?? 100) / 100;
      } else {
        a = double.tryParse(parts[3]) ?? 1;
      }
    }
    final c = (1 - (2 * l - 1).abs()) * s;
    final hp = h / 60;
    final x = c * (1 - (hp % 2 - 1).abs());
    double r1 = 0, g1 = 0, b1 = 0;
    if (hp < 1) {
      r1 = c;
      g1 = x;
    } else if (hp < 2) {
      r1 = x;
      g1 = c;
    } else if (hp < 3) {
      g1 = c;
      b1 = x;
    } else if (hp < 4) {
      g1 = x;
      b1 = c;
    } else if (hp < 5) {
      r1 = x;
      b1 = c;
    } else {
      r1 = c;
      b1 = x;
    }
    final m = l - c / 2;
    final r = ((r1 + m) * 255).round().clamp(0, 255);
    final g = ((g1 + m) * 255).round().clamp(0, 255);
    final b = ((b1 + m) * 255).round().clamp(0, 255);
    final alpha = (a * 255).round().clamp(0, 255);
    return (alpha << 24) | (r << 16) | (g << 8) | b;
  }
  final named = _cssNamedColors[value];
  return named;
}

const Map<String, int> _cssNamedColors = {
  'aliceblue': 0xFFF0F8FF,
  'antiquewhite': 0xFFFAEBD7,
  'aqua': 0xFF00FFFF,
  'aquamarine': 0xFF7FFFD4,
  'azure': 0xFFF0FFFF,
  'beige': 0xFFF5F5DC,
  'bisque': 0xFFFFE4C4,
  'black': 0xFF000000,
  'blanchedalmond': 0xFFFFEBCD,
  'blue': 0xFF0000FF,
  'blueviolet': 0xFF8A2BE2,
  'brown': 0xFFA52A2A,
  'burlywood': 0xFFDEB887,
  'cadetblue': 0xFF5F9EA0,
  'chartreuse': 0xFF7FFF00,
  'chocolate': 0xFFD2691E,
  'coral': 0xFFFF7F50,
  'cornflowerblue': 0xFF6495ED,
  'cornsilk': 0xFFFFF8DC,
  'crimson': 0xFFDC143C,
  'cyan': 0xFF00FFFF,
  'darkblue': 0xFF00008B,
  'darkcyan': 0xFF008B8B,
  'darkgoldenrod': 0xFFB8860B,
  'darkgray': 0xFFA9A9A9,
  'darkgreen': 0xFF006400,
  'darkgrey': 0xFFA9A9A9,
  'darkkhaki': 0xFFBDB76B,
  'darkmagenta': 0xFF8B008B,
  'darkolivegreen': 0xFF556B2F,
  'darkorange': 0xFFFF8C00,
  'darkorchid': 0xFF9932CC,
  'darkred': 0xFF8B0000,
  'darksalmon': 0xFFE9967A,
  'darkseagreen': 0xFF8FBC8F,
  'darkslateblue': 0xFF483D8B,
  'darkslategray': 0xFF2F4F4F,
  'darkslategrey': 0xFF2F4F4F,
  'darkturquoise': 0xFF00CED1,
  'darkviolet': 0xFF9400D3,
  'deeppink': 0xFFFF1493,
  'deepskyblue': 0xFF00BFFF,
  'dimgray': 0xFF696969,
  'dimgrey': 0xFF696969,
  'dodgerblue': 0xFF1E90FF,
  'firebrick': 0xFFB22222,
  'floralwhite': 0xFFFFFAF0,
  'forestgreen': 0xFF228B22,
  'fuchsia': 0xFFFF00FF,
  'gainsboro': 0xFFDCDCDC,
  'ghostwhite': 0xFFF8F8FF,
  'gold': 0xFFFFD700,
  'goldenrod': 0xFFDAA520,
  'gray': 0xFF808080,
  'green': 0xFF008000,
  'greenyellow': 0xFFADFF2F,
  'grey': 0xFF808080,
  'honeydew': 0xFFF0FFF0,
  'hotpink': 0xFFFF69B4,
  'indianred': 0xFFCD5C5C,
  'indigo': 0xFF4B0082,
  'ivory': 0xFFFFFFF0,
  'khaki': 0xFFF0E68C,
  'lavender': 0xFFE6E6FA,
  'lavenderblush': 0xFFFFF0F5,
  'lawngreen': 0xFF7CFC00,
  'lemonchiffon': 0xFFFFFACD,
  'lightblue': 0xFFADD8E6,
  'lightcoral': 0xFFF08080,
  'lightcyan': 0xFFE0FFFF,
  'lightgoldenrodyellow': 0xFFFAFAD2,
  'lightgray': 0xFFD3D3D3,
  'lightgreen': 0xFF90EE90,
  'lightgrey': 0xFFD3D3D3,
  'lightpink': 0xFFFFB6C1,
  'lightsalmon': 0xFFFFA07A,
  'lightseagreen': 0xFF20B2AA,
  'lightskyblue': 0xFF87CEFA,
  'lightslategray': 0xFF778899,
  'lightslategrey': 0xFF778899,
  'lightsteelblue': 0xFFB0C4DE,
  'lightyellow': 0xFFFFFFE0,
  'lime': 0xFF00FF00,
  'limegreen': 0xFF32CD32,
  'linen': 0xFFFAF0E6,
  'magenta': 0xFFFF00FF,
  'maroon': 0xFF800000,
  'mediumaquamarine': 0xFF66CDAA,
  'mediumblue': 0xFF0000CD,
  'mediumorchid': 0xFFBA55D3,
  'mediumpurple': 0xFF9370DB,
  'mediumseagreen': 0xFF3CB371,
  'mediumslateblue': 0xFF7B68EE,
  'mediumspringgreen': 0xFF00FA9A,
  'mediumturquoise': 0xFF48D1CC,
  'mediumvioletred': 0xFFC71585,
  'midnightblue': 0xFF191970,
  'mintcream': 0xFFF5FFFA,
  'mistyrose': 0xFFFFE4E1,
  'moccasin': 0xFFFFE4B5,
  'navajowhite': 0xFFFFDEAD,
  'navy': 0xFF000080,
  'oldlace': 0xFFFDF5E6,
  'olive': 0xFF808000,
  'olivedrab': 0xFF6B8E23,
  'orange': 0xFFFFA500,
  'orangered': 0xFFFF4500,
  'orchid': 0xFFDA70D6,
  'palegoldenrod': 0xFFEEE8AA,
  'palegreen': 0xFF98FB98,
  'paleturquoise': 0xFFAFEEEE,
  'palevioletred': 0xFFDB7093,
  'papayawhip': 0xFFFFEFD5,
  'peachpuff': 0xFFFFDAB9,
  'peru': 0xFFCD853F,
  'pink': 0xFFFFC0CB,
  'plum': 0xFFDDA0DD,
  'powderblue': 0xFFB0E0E6,
  'purple': 0xFF800080,
  'rebeccapurple': 0xFF663399,
  'red': 0xFFFF0000,
  'rosybrown': 0xFFBC8F8F,
  'royalblue': 0xFF4169E1,
  'saddlebrown': 0xFF8B4513,
  'salmon': 0xFFFA8072,
  'sandybrown': 0xFFF4A460,
  'seagreen': 0xFF2E8B57,
  'seashell': 0xFFFFF5EE,
  'sienna': 0xFFA0522D,
  'silver': 0xFFC0C0C0,
  'skyblue': 0xFF87CEEB,
  'slateblue': 0xFF6A5ACD,
  'slategray': 0xFF708090,
  'slategrey': 0xFF708090,
  'snow': 0xFFFFFAFA,
  'springgreen': 0xFF00FF7F,
  'steelblue': 0xFF4682B4,
  'tan': 0xFFD2B48C,
  'teal': 0xFF008080,
  'thistle': 0xFFD8BFD8,
  'tomato': 0xFFFF6347,
  'turquoise': 0xFF40E0D0,
  'violet': 0xFFEE82EE,
  'wheat': 0xFFF5DEB3,
  'white': 0xFFFFFFFF,
  'whitesmoke': 0xFFF5F5F5,
  'yellow': 0xFFFFFF00,
  'yellowgreen': 0xFF9ACD32,
};
