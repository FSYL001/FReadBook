import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fread/core/parsers/epub_parser.dart';
import 'package:fread/models/chapter.dart';

import 'helpers/test_epub.dart';

String _plain(EpubParseResult r) =>
    r.content.chapters.expand((c) => c.blocks).map((b) => b.text).join('\n');

void main() {
  group('EPUB3（nav 目录）', () {
    late EpubParseResult result;

    setUpAll(() {
      result = EpubParser.parse(buildEpubFixture(), fallbackTitle: '备用书名');
    });

    test('读取书名、作者、简介、封面', () {
      expect(result.title, '测试之书');
      expect(result.author, '测试作者');
      expect(result.description, '一段简介');
      expect(result.coverBytes, isNotNull);
      expect(result.coverExtension, 'png');
      expect(result.coverBytes!.length, tinyPng.length);
    });

    test('使用书内目录：卷、章节顺序与锚点拆分', () {
      expect(result.hasToc, isTrue);
      expect(result.needsSmartSplit, isFalse);
      expect(result.usedSmartSplit, isFalse);
      expect(result.content.chapters.map((c) => c.title).toList(), [
        '第一章 初见',
        '第二章 图片',
        '第三章 尾声',
      ]);
      expect(result.content.chapters[0].volumeTitle, '第一卷 起程');
      expect(result.content.chapters[1].volumeTitle, '第一卷 起程');
      expect(result.content.chapters[2].volumeTitle, isNull);
      final ch2 = result.content.chapters[1];
      expect(ch2.blocks.any((b) => b.text == '开头的文字。'), isTrue);
      expect(ch2.blocks.any((b) => b.text == '锚点之后的文字。'), isTrue);
    });

    test('保留粗体、斜体、标题、图片等结构，不转成纯文本', () {
      final ch1 = result.content.chapters[0];
      expect(ch1.blocks.first.kind, BlockKind.heading);
      expect(ch1.blocks.first.text, '第一章 初见');
      final para = ch1.blocks.firstWhere((b) => b.text.startsWith('第一段'));
      expect(para.runs.any((r) => r.bold && r.text == '粗体'), isTrue);
      expect(para.runs.any((r) => r.italic && r.text == '斜体'), isTrue);
      expect(ch1.plainText, contains('第二段 & 特殊<符号>。'));

      final ch2 = result.content.chapters[1];
      final imageBlock = ch2.blocks.firstWhere((b) => b.hasImage);
      final imageRun = imageBlock.runs.firstWhere((r) => r.isImage);
      expect(imageRun.image, isNotNull);
      expect(result.images.containsKey(imageRun.image), isTrue);
      expect(result.images[imageRun.image]!.length, tinyPng.length);
      expect(ch2.plainText.contains('开头的文字。'), isTrue);
      expect(ch2.plainText.contains('锚点之后的文字。'), isTrue);
      expect(ch2.plainText.contains('第一章 初见'), isFalse);
    });

    test('忽略原书 CSS 与脚本，不破坏阅读内容', () {
      final text = _plain(result);
      expect(text.contains('font-family'), isFalse);
      expect(text.contains('secret-css'), isFalse);
      expect(text.contains('<style>'), isFalse);
      expect(text.contains('全书完。'), isTrue);
    });
  });

  test('EPUB2（NCX 目录）解析结果与 nav 一致', () {
    final result = EpubParser.parse(
      buildEpubFixture(useNcx: true),
      fallbackTitle: '备用书名',
    );
    expect(result.hasToc, isTrue);
    expect(result.needsSmartSplit, isFalse);
    expect(result.content.chapters.map((c) => c.title).toList(), [
      '第一章 初见',
      '第二章 图片',
      '第三章 尾声',
    ]);
    expect(result.content.chapters[0].volumeTitle, '第一卷 起程');
    expect(result.content.chapters[1].volumeTitle, '第一卷 起程');
    expect(result.content.chapters[2].volumeTitle, isNull);
  });

  group('无目录 EPUB：询问是否智能识别', () {
    test('未启用智能识别：提示需要询问，按原始文档分章', () {
      final result = EpubParser.parse(
        buildEpubFixture(includeToc: false),
        fallbackTitle: '无目录之书',
      );
      expect(result.hasToc, isFalse);
      expect(result.needsSmartSplit, isTrue);
      expect(result.usedSmartSplit, isFalse);
      expect(result.title, '测试之书');
      expect(result.content.chapters.length, 3);
      expect(result.content.chapters[0].title, '第一章 初见');
      expect(result.content.chapters[1].title, '第二章 图片');
      expect(result.content.chapters[2].title, '第三章 尾声');
      expect(result.splitNotice, contains('没有目录'));
      expect(_plain(result).contains('全书完。'), isTrue);
      expect(result.content.chapters[1].blocks.any((b) => b.hasImage), isTrue);
    });

    test('启用智能识别：从正文标题识别章节', () {
      final result = EpubParser.parse(
        buildEpubFixture(includeToc: false),
        fallbackTitle: '无目录之书',
        smartSplit: true,
      );
      expect(result.needsSmartSplit, isTrue);
      expect(result.usedSmartSplit, isTrue);
      expect(result.content.chapters.map((c) => c.title).toList(), [
        '第一章 初见',
        '第二章 图片',
        '第三章 尾声',
      ]);
      final text = _plain(result);
      expect(text.contains('第一段有粗体和斜体文字。'), isTrue);
      expect(text.contains('锚点之后的文字。'), isTrue);
      expect(text.contains('全书完。'), isTrue);
      // 标题块作为章节标题使用，不再重复出现在正文里
      expect(result.content.chapters[0].blocks.any((b) => b.text == '第一章 初见'), isFalse);
    });

    test('正文没有可用标题时自动分段兜底，内容完整保留', () {
      final result = EpubParser.parse(
        buildEpubFixture(includeToc: false, useHeadings: false),
        fallbackTitle: '无标题之书',
        smartSplit: true,
      );
      expect(result.needsSmartSplit, isTrue);
      expect(result.usedSmartSplit, isTrue);
      expect(result.content.chapters, isNotEmpty);
      expect(result.content.chapters.first.title, startsWith('第 1 部分'));
      expect(result.splitNotice, contains('自动分段'));
      final text = _plain(result);
      for (final s in ['普通段落一', '普通段落二', '普通段落三', '普通段落四', '普通段落五', '普通段落六']) {
        expect(text.contains(s), isTrue, reason: '丢失内容：$s');
      }
      final imageCount = result.content.chapters
          .expand((c) => c.blocks)
          .where((b) => b.hasImage)
          .length;
      expect(imageCount, 1);
    });
  });

  test('损坏文件抛出明确中文错误', () {
    expect(
      () => EpubParser.parse(Uint8List.fromList(utf8.encode('这不是一个 zip 文件')), fallbackTitle: '坏文件'),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('EPUB'))),
    );
  });

  test('EPUB 的图片尺寸回填（ImportService 层）', () async {
    // ImportService 解析时会用 dart:ui 读取图片原始宽高
    // 这里仅验证 EPUB 解析出的图片引用与字节是合法的 PNG
    final result = EpubParser.parse(buildEpubFixture(), fallbackTitle: '书名');
    final run = result.content.chapters[1].blocks
        .firstWhere((b) => b.hasImage)
        .runs
        .firstWhere((r) => r.isImage);
    final bytes = result.images[run.image];
    expect(bytes, isNotNull);
    // PNG 文件头
    expect(bytes!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
  });

  test('SVG 封面与 SVG 插图按 SVG 资源保存', () {
    final result = EpubParser.parse(
      buildEpubFixture(useSvgAssets: true),
      fallbackTitle: 'SVG 书',
    );
    expect(result.coverExtension, 'svg');
    expect(utf8.decode(result.coverBytes!), contains('<svg'));
    final imageRun = result.content.chapters
        .expand((c) => c.blocks)
        .expand((b) => b.runs)
        .firstWhere((r) => r.isImage);
    expect(imageRun.image, endsWith('.svg'));
    expect(utf8.decode(result.images[imageRun.image]!), contains('<svg'));
  });
}
