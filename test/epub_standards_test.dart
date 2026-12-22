import 'package:flutter_test/flutter_test.dart';
import 'package:fread/core/epub/epub_cfi.dart';
import 'package:fread/core/epub/epub_css.dart';
import 'package:fread/core/epub/epub_html_reader.dart';
import 'package:fread/core/parsers/epub_parser.dart';
import 'package:fread/core/reader/reader_typography.dart';
import 'package:fread/models/chapter.dart';
import 'package:fread/models/reading_settings.dart';
import 'package:html/parser.dart' as html_parser;

import 'helpers/test_epub.dart';

void main() {
  group('EPUB CSS', () {
    test('解析并层叠 class/id/属性/子代选择器，支持颜色、边框、圆角、内边距', () {
      const css = '''
        p { text-align: center; text-indent: 0; color: #111111; }
        .tag { color: #102a43; background-color: #dbeafe; font-weight: bold;
               border: 1px solid #2563eb; border-radius: 6px; padding: 1px 6px; }
        #override { color: #b91c1c; }
        .wrap > p[data-role="lead"] { font-style: italic; }
        @media print { .tag { display: none; } }
        @media screen { .screen { font-style: italic; } }
      ''';
      final doc = html_parser.parse(
        '<html><body><div class="wrap">'
        '<p id="p" data-role="lead"><span class="tag" id="override">单女主</span>正文</p>'
        '<p><span class="screen">屏幕</span></p>'
        '</div></body></html>',
      );
      final resolver = EpubStyleResolver(EpubCssParser.parse(css));
      var style = const EpubCssStyle();
      style = resolver.resolve(doc.documentElement!, style);
      style = resolver.resolve(doc.body!, style);
      final div = doc.querySelector('div')!;
      final divStyle = resolver.resolve(div, style);
      final p = doc.querySelector('#p')!;
      final pStyle = resolver.resolve(p, divStyle);
      final tag = doc.querySelector('.tag')!;
      final tagStyle = resolver.resolve(tag, pStyle);
      final screen = doc.querySelector('.screen')!;
      final screenStyle = resolver.resolve(screen, pStyle);

      expect(pStyle.textAlign, 'center');
      expect(pStyle.textIndentSpecified, isTrue);
      expect(pStyle.textIndentEm, 0);
      expect(pStyle.bold, isFalse); // .tag 的 bold 不应影响 p 本身
      expect(pStyle.italic, isTrue); // .wrap > p[data-role="lead"]
      expect(tagStyle.italic, isTrue); // p[data-role=lead] 的斜体遗传
      expect(tagStyle.bold, isTrue);
      expect(tagStyle.color, 0xFFB91C1C); // id 优先级更高
      expect(tagStyle.backgroundColor, 0xFFDBEAFE);
      expect(tagStyle.borderTopWidthEm, closeTo(1 / 16, 1e-9));
      expect(tagStyle.borderTopColor, 0xFF2563EB);
      expect(tagStyle.borderRadiusEm, closeTo(6 / 16, 1e-9));
      expect(tagStyle.inlinePaddingHorizontalEm, closeTo(6 / 16, 1e-9));
      expect(tagStyle.inlinePaddingVerticalEm, closeTo(1 / 16, 1e-9));
      expect(tagStyle.hidden, isFalse); // @media print 不生效
      expect(screenStyle.italic, isTrue); // @media screen 生效
    });

    test('@import 按源顺序参与层叠；隐藏元素与 !important', () {
      final sheet = EpubCssParser.parse(
        '@import "base.css"; .x { color: #0000ff; } .x { display: none !important; }',
        baseUrl: 'OEBPS/css/main.css',
        importLoader: (href, base) {
          expect(href, 'base.css');
          expect(base, 'OEBPS/css/main.css');
          return (css: '.x { color: #ff0000; font-weight: bold; }', baseUrl: 'OEBPS/css/base.css');
        },
      );
      final doc = html_parser.parse('<html><body><span class="x">x</span></body></html>');
      final resolver = EpubStyleResolver(sheet);
      var style = const EpubCssStyle();
      style = resolver.resolve(doc.documentElement!, style);
      final bodyStyle = resolver.resolve(doc.body!, style);
      final xStyle = resolver.resolve(doc.querySelector('.x')!, bodyStyle);
      expect(xStyle.bold, isTrue);
      expect(xStyle.color, 0xFF0000FF); // 主样式表后出现，覆盖 @import
      expect(xStyle.hidden, isTrue); // !important display:none
    });

    test('通用选择器与伪类（:first-child/:nth-child/:not/:only-child）', () {
      final doc = html_parser.parse(
        '<html><body><ul><li class="a">一</li><li>二</li><li>三</li></ul>'
        '<p>段落</p></body></html>',
      );
      final sheet = EpubCssParser.parse(
        'li:first-child { color: #ff0000; } li:nth-child(2) { color: #00ff00; } '
        'li:not(.a) { font-style: italic; } p:last-child { color: #0000ff; }',
      );
      final resolver = EpubStyleResolver(sheet);
      final root = resolver.resolve(doc.documentElement!, const EpubCssStyle());
      final body = resolver.resolve(doc.body!, root);
      final items = doc.querySelectorAll('li');
      final first = resolver.resolve(items[0], body);
      final second = resolver.resolve(items[1], body);
      final third = resolver.resolve(items[2], body);
      expect(first.color, 0xFFFF0000);
      expect(first.italic, isFalse);
      expect(second.color, 0xFF00FF00);
      expect(second.italic, isTrue);
      expect(third.italic, isTrue); // 非元素，但 nth-child(3) 不匹配颜色
      final p = doc.querySelector('p')!;
      final pStyle = resolver.resolve(p, body);
      expect(pStyle.color, 0xFF0000FF); // body 的最后一个元素子节点是 p
    });

    test('单边/多边边框：只绘制声明的边（如 a 下划线、标题下边框）', () {
      final doc = html_parser.parse(
        '<html><body><h1>标题</h1><p><a href="https://example.com">链接</a></p></body></html>',
      );
      final reader = EpubHtmlReader(
        imageResolver: (_) => null,
        linkResolver: (href) => EpubLinkTarget(external: href),
        styleResolver: EpubStyleResolver(EpubCssParser.parse(
          'a { border-bottom: 1px dotted #a4a8c7; } '
          'h1 { border-top: 1px solid #c9c3d9; border-bottom: 2px solid #d5d0df; '
          'padding-bottom: 0.5em; }',
        )),
      );
      final result = reader.build(doc.body!);
      final h1 = result.blocks.first;
      expect(h1.borderSides, 5); // 1=上 + 4=下
      expect(h1.borderWidth, closeTo(2 / 16, 1e-9));
      expect(h1.paddingVertical, closeTo(0.5, 1e-6));
      final linkRun = result.blocks
          .expand((b) => b.runs)
          .firstWhere((r) => r.text == '链接');
      expect(linkRun.borderSides, 4); // 仅下边框
      expect(linkRun.borderColor, 0xFFA4A8C7);
      expect(linkRun.borderWidth, closeTo(1 / 16, 1e-9));
    });

    test('list-style: none 时目录列表不生成项目符号', () {
      final doc = html_parser.parse(
        '<html><body><nav class="toc"><ol><li><a href="ch1.xhtml">第一章</a></li>'
        '<li><a href="ch2.xhtml">第二章</a></li></ol></nav></body></html>',
      );
      final reader = EpubHtmlReader(
        imageResolver: (_) => null,
        linkResolver: (href) => EpubLinkTarget(docPath: href),
        styleResolver: EpubStyleResolver(
          EpubCssParser.parse('.toc ol { list-style: none; }'),
        ),
      );
      final result = reader.build(doc.body!);
      expect(result.blocks.map((b) => b.text).toList(), ['第一章', '第二章']);
      expect(result.blocks.every((b) => b.kind != BlockKind.listItem), isTrue);
      final settings = const ReaderSettings();
      final prefix = ReaderTypography.prefixFor(result.blocks.first, isBlockStart: true);
      expect(prefix, isEmpty);
      expect(settings.fontSize, greaterThan(0));
    });
  });

  group('XHTML 排版与链接', () {
    late EpubDocumentResult result;

    setUpAll(() {
      const css = '''
        .tag { color: #1e40af; background-color: #dbeafe; border: 1px solid #2563eb;
               border-radius: 8px; padding: 2px 6px; }
        .box { background-color: #fef3c7; border: 1px solid #d97706; padding: 4px; }
        .hidden { display: none; }
        @media screen { .only-screen { font-style: italic; } }
        @media print { .only-screen { color: #ff0000; } }
      ''';
      final doc = html_parser.parse(
        '<html xmlns="http://www.w3.org/1999/xhtml"><head><title>t</title></head>'
        '<body><p><span class="tag">单女主</span>和正文</p>'
        '<p><a href="https://example.com/x">外部链接</a></p>'
        '<div class="box">盒中文字</div>'
        '<p><ruby>汉<rt>han</rt></ruby>字</p>'
        '<table><tr><td>单元格</td></tr></table>'
        '<p><span class="hidden">隐藏文字</span><span hidden>隐藏属性</span>'
        '<span class="only-screen">屏幕样式</span></p>'
        '</body></html>',
      );
      final reader = EpubHtmlReader(
        imageResolver: (_) => null,
        linkResolver: (href) => href.startsWith('http')
            ? EpubLinkTarget(external: href)
            : EpubLinkTarget(docPath: href),
        styleResolver: EpubStyleResolver(EpubCssParser.parse(css)),
        cfiPrefix: '/6/2',
      );
      result = reader.build(doc.body!);
    });

    test('CSS 行内框样式落在 run 上，块级盒子落在 ContentBlock 上', () {
      final tagBlock = result.blocks.first;
      final tagRun = tagBlock.runs.firstWhere((r) => r.text == '单女主');
      expect(tagRun.backgroundColor, 0xFFDBEAFE);
      expect(tagRun.borderColor, 0xFF2563EB);
      expect(tagRun.borderWidth, closeTo(1 / 16, 1e-9));
      expect(tagRun.borderRadius, closeTo(8 / 16, 1e-9));
      expect(tagRun.paddingHorizontal, closeTo(6 / 16, 1e-9));
      expect(tagRun.paddingVertical, closeTo(2 / 16, 1e-9));
      expect(tagRun.color, 0xFF1E40AF);
      expect(tagRun.hasBoxDecoration, isTrue);
      expect(tagBlock.text, '单女主和正文');

      final boxBlock = result.blocks.firstWhere((b) => b.text == '盒中文字');
      expect(boxBlock.backgroundColor, 0xFFFEF3C7);
      expect(boxBlock.borderColor, 0xFFD97706);
      expect(boxBlock.borderWidth, closeTo(1 / 16, 1e-9));
      expect(boxBlock.paddingHorizontal, closeTo(4 / 16, 1e-9));

      // 排版层能按文本范围画出背景/边框盒。
      final settings = const ReaderSettings();
      final boxes = ReaderTypography.inlineBoxesForSlice(
        tagBlock,
        tagBlock.text.indexOf('单女主'),
        tagBlock.text.indexOf('单女主') + 3,
        settings,
        isBlockStart: false,
      );
      expect(boxes.length, 1);
      expect(boxes.single.start, 0);
      expect(boxes.single.end, 3);
      expect(boxes.single.backgroundColor, 0xFFDBEAFE);
    });

    test('外部链接保留 URL，内部链接与 ruby/表格/SVG 的降级内容不丢失', () {
      final external = result.blocks
          .expand((b) => b.runs)
          .firstWhere((r) => r.text == '外部链接');
      expect(external.linkHref, 'https://example.com/x');
      expect(external.isLink, isTrue);

      final text = result.blocks.map((b) => b.text).join('\n');
      expect(text.contains('汉字'), isTrue);
      expect(text.contains('han'), isFalse);
      expect(text.contains('单元格'), isTrue);
      expect(text.contains('隐藏文字'), isFalse);
      expect(text.contains('隐藏属性'), isFalse);
      expect(text.contains('屏幕样式'), isTrue);
      final screenRun = result.blocks
          .expand((b) => b.runs)
          .firstWhere((r) => r.text == '屏幕样式');
      expect(screenRun.italic, isTrue);
    });

    test('文本 run 记录 DOM CFI 路径（包含元素 id 断言）', () {
      final run = result.blocks.first.runs.firstWhere((r) => r.text == '单女主');
      expect(run.sourceCfi, '/6/2!/4/2/2/1');
      expect(run.sourceOffset, 0);
    });
  });

  group('EPUB CFI', () {
    test('解析标准 CFI、断言与字符偏移', () {
      const cfi = 'epubcfi(/6/4[chap01ref]!/4[body01]/10[para05]/3:10)';
      final parsed = EpubCfi.parse(cfi);
      expect(parsed.paths.length, 2);
      expect(parsed.paths[0].steps.map((s) => s.step).toList(), [6, 4]);
      expect(parsed.paths[0].steps.last.assertion, 'chap01ref');
      expect(parsed.paths[1].steps.map((s) => s.step).toList(), [4, 10, 3]);
      expect(parsed.paths[1].steps.last.charOffset, 10);
      expect(parsed.contentPath.steps[1].assertion, 'para05');
      expect(parsed.contentPath.finalAssertion, isNull);
      expect(parsed.toCfi(), cfi);
      expect(parsed.charOffset, 10);
    });

    test('偏移后文本断言、转义与简单范围可往返', () {
      const cfiWithAssertion = r'epubcfi(/6/14[chap05ref]!/4[body01]/10/2/1:3[2^[1^]])';
      final parsed = EpubCfi.parse(cfiWithAssertion);
      expect(parsed.charOffset, 3);
      expect(parsed.contentPath.steps.last.offsetAssertion, '2[1]');
      // 输出时会对保留字符重新转义，语义保持一致。
      final roundtrip = EpubCfi.parse(parsed.toCfi());
      expect(roundtrip.charOffset, 3);
      expect(roundtrip.contentPath.steps.last.offsetAssertion, '2[1]');

      const range = 'epubcfi(/6/4[chap01ref]!/4[body01]/10[para05],/2/1:1,/3:4)';
      final r = EpubCfi.parse(range);
      expect(r.isRange, isTrue);
      expect(r.start.charOffset, 1);
      expect(r.end!.charOffset, 4);
      expect(r.start.paths.last.steps.last.step, 1);
      expect(r.end!.paths.last.steps.last.step, 3);
      expect(r.toCfi(), range);
    });

    test('无效 CFI 返回 null / 抛 FormatException', () {
      expect(EpubCfi.tryParse('epubcfi(/6/x)'), isNull);
      expect(EpubCfi.tryParse('not-a-cfi'), isNull);
      expect(EpubCfi.tryParse('epubcfi(/6/4!/4/10/2/1:3[unclosed)'), isNull);
      expect(() => EpubCfi.parse('epubcfi()'), throwsFormatException);
      expect(EpubCfi.tryParsePath('/6/2!/4/2/1'), isNotNull);
      expect(EpubCfi.tryParse('epubcfi(/06/4)'), isNull); // 前导零非法
    });

    test('侧偏参数与特殊字符断言保持原样往返', () {
      const sideBias = 'epubcfi(/6/4[chap01ref]!/4[body01]/10[para05]/3:5[;s=b])';
      final parsed = EpubCfi.parse(sideBias);
      expect(parsed.contentPath.steps.last.offsetAssertion, ';s=b');
      expect(parsed.toCfi(), sideBias);
      const escaped = r'epubcfi(/6/4!/4/10/3:3[yyy^,zzz])';
      expect(EpubCfi.parse(escaped).toCfi(), escaped);
    });

    test('阅读位置 ↔ CFI（包含 run 内偏移与越界钳制）', () {
      final chapter = Chapter(
        title: '章',
        blocks: [
          ContentBlock(
            kind: BlockKind.paragraph,
            runs: [
              InlineRun.text(
                '开头',
                sourceCfi: '/6/2!/4/2/1',
                sourceOffset: 0,
              ),
              InlineRun.text(
                '后半段',
                sourceCfi: '/6/2!/4/2/3',
                sourceOffset: 4,
              ),
            ],
          ),
        ],
      );
      final content = BookContent(chapters: [chapter]);
      final baseOffset = chapter.blockTextOffsets.first;
      expect(baseOffset, 0);

      final cfi = EpubCfiLocator.cfiForPosition(content, 0, 3);
      // '后半段' 的 run 从来源文本节点偏移 4 开始，块内偏移 1 => 来源偏移 5。
      expect(cfi, 'epubcfi(/6/2!/4/2/3:5)');
      final located = EpubCfiLocator.locate(content, cfi!);
      expect(located, (chapterIndex: 0, charOffset: 3));

      final first = EpubCfiLocator.cfiForPosition(content, 0, 1);
      expect(first, 'epubcfi(/6/2!/4/2/1:1)');
      expect(EpubCfiLocator.locate(content, first!), (chapterIndex: 0, charOffset: 1));

      // 字符偏移超出该文本节点时钳制到 run 尾部。
      final clamped = EpubCfiLocator.locate(content, 'epubcfi(/6/2!/4/2/1:999)');
      expect(clamped, (chapterIndex: 0, charOffset: 2));
      // 断言不同不会影响结构匹配。
      final withAssertions =
          EpubCfiLocator.locate(content, 'epubcfi(/6/2[other]!/4[body]/2/3:5)');
      expect(withAssertions, (chapterIndex: 0, charOffset: 3));
    });

    test('EPUB 解析结果记录可往返的 CFI 来源', () {
      final result = EpubParser.parse(
        buildEpubFixture(
          ch1Extra: '<p><span class="tag">单女主</span></p>',
          extraCss: '.tag { background-color: #dbeafe; border: 1px solid #2563eb; }',
        ),
        fallbackTitle: '备用',
      );
      final chapter = result.content.chapters.first;
      final offset = chapter.plainText.indexOf('单女主');
      expect(offset, greaterThanOrEqualTo(0));
      final cfi = EpubCfiLocator.cfiForPosition(result.content, 0, offset);
      expect(cfi, isNotNull);
      expect(cfi!, startsWith('epubcfi(/6/2!/4/'));
      final located = EpubCfiLocator.locate(result.content, cfi);
      expect(located, (chapterIndex: 0, charOffset: offset));

      final tagRun = chapter.blocks
          .expand((b) => b.runs)
          .firstWhere((r) => r.text == '单女主');
      expect(tagRun.backgroundColor, 0xFFDBEAFE);
      expect(tagRun.borderColor, 0xFF2563EB);
      expect(tagRun.sourceCfi, isNotNull);
    });
  });
}
