import 'dart:convert';
import 'dart:typed_data';

import 'package:chinese_codec/chinese_codec.dart' as cc;
import 'package:flutter_test/flutter_test.dart';
import 'package:novelreader/core/parsers/txt_parser.dart';
import 'package:novelreader/models/chapter.dart';

List<int> _utf16le(String text, {bool bom = true}) {
  final out = <int>[];
  if (bom) out.addAll([0xFF, 0xFE]);
  for (final unit in text.codeUnits) {
    out.add(unit & 0xFF);
    out.add((unit >> 8) & 0xFF);
  }
  return out;
}

List<int> _utf16be(String text, {bool bom = true}) {
  final out = <int>[];
  if (bom) out.addAll([0xFE, 0xFF]);
  for (final unit in text.codeUnits) {
    out.add((unit >> 8) & 0xFF);
    out.add(unit & 0xFF);
  }
  return out;
}

String _allParagraphText(BookContent content) {
  return content.chapters.expand((c) => c.blocks).map((b) => b.text).join('\n');
}

void main() {
  group('TXT 编码识别', () {
    const sample = '第一章 初遇\n这是一段简体中文测试文本，包含标点符号。\n第二段内容。';

    test('UTF-8（无 BOM / 有 BOM）', () {
      final plain = utf8.encode(sample);
      final r1 = TxtParser.decode(plain);
      expect(r1.text, sample);
      expect(r1.encoding, 'UTF-8');

      final withBom = <int>[0xEF, 0xBB, 0xBF, ...plain];
      final r2 = TxtParser.decode(withBom);
      expect(r2.text, sample);
      expect(r2.encoding, 'UTF-8');
    });

    test('GBK / GB18030', () {
      final gbkBytes = cc.gbk.encode(sample);
      final r = TxtParser.decode(gbkBytes);
      expect(r.text, sample);
      expect(r.encoding, contains('GB'));

      // GB18030 四字节字符（𠮷）
      const rare = '第一章 𠮷测试\n生僻字也要原样保留：𠮷、𪚥。';
      final gb18030Bytes = cc.gb18030.encode(rare);
      final r2 = TxtParser.decode(gb18030Bytes);
      expect(r2.text, rare);
      expect(r2.encoding, 'GB18030');
    });

    test('Big5', () {
      const traditional =
          '第一章 初遇\n這是一個繁體中文小說的測試，主角說：「我們今天去臺北，好嗎？」\n'
          '這裡的每個字都應該被完整還原，不能被當成亂碼，也不能丟失。\n'
          '他點了點頭，心裡想著明天的計畫。';
      final big5Bytes = cc.big5.encode(traditional);
      final r = TxtParser.decode(big5Bytes);
      expect(r.text, traditional);
      expect(r.encoding, 'Big5');
    });

    test('UTF-16 LE / BE（含 BOM）', () {
      final le = TxtParser.decode(_utf16le(sample));
      expect(le.text, sample);
      expect(le.encoding, 'UTF-16LE');
      final be = TxtParser.decode(_utf16be(sample));
      expect(be.text, sample);
      expect(be.encoding, 'UTF-16BE');
    });

    test('UTF-16 LE（无 BOM，以 ASCII 为主的文本）', () {
      const text = 'Chapter 1\nHello novel reader 2026.\nThis is a test file with numbers 1234567890.';
      final bytes = _utf16le(text, bom: false);
      final r = TxtParser.decode(bytes);
      expect(r.encoding, 'UTF-16LE');
      expect(r.text, text);
    });
  });

  group('TXT 章节切分', () {
    test('识别章/回/节、分卷与开篇，文字不丢', () {
      const text = '序言内容第一行。\n序言第二行。\n\n'
          '第一章 初遇\n段落一\n段落二\n\n'
          '第2回 重逢\n段落三\n\n'
          '第一卷 风云\n第三章 变局\n段落四\n\n'
          '番外 后日谈\n段落五';
      final result = TxtParser.parse(utf8.encode(text), fallbackTitle: '测试');
      final chapters = result.content.chapters;
      expect(result.usedFallbackSplit, isFalse);
      expect(chapters.map((c) => c.title).toList(), [
        '开篇',
        '第一章 初遇',
        '第2回 重逢',
        '第三章 变局',
        '番外 后日谈',
      ]);
      expect(chapters[0].blocks.map((b) => b.text).toList(), ['序言内容第一行。', '序言第二行。']);
      expect(chapters[1].blocks.map((b) => b.text).toList(), ['段落一', '段落二']);
      expect(chapters[2].blocks.map((b) => b.text).toList(), ['段落三']);
      expect(chapters[3].volumeTitle, '第一卷 风云');
      expect(chapters[3].blocks.map((b) => b.text).toList(), ['段落四']);
      expect(chapters[4].blocks.map((b) => b.text).toList(), ['段落五']);

      final all = _allParagraphText(result.content);
      for (final expected in ['序言内容第一行。', '序言第二行。', '段落一', '段落二', '段落三', '段落四', '段落五']) {
        expect(all.contains(expected), isTrue, reason: '丢失内容：$expected');
      }
    });

    test('句子里的「第一章」不会被误切成章节', () {
      const text = '开头段落。\n第一章 开始\n这一章的第一句话。\n第一章的内容是这样的，很长的正文句子。\n第二章 继续\n结束。';
      final result = TxtParser.parse(utf8.encode(text), fallbackTitle: '测试');
      final chapters = result.content.chapters;
      expect(chapters.map((c) => c.title).toList(), ['开篇', '第一章 开始', '第二章 继续']);
      expect(chapters[0].blocks.map((b) => b.text).toList(), ['开头段落。']);
      expect(chapters[1].blocks.any((b) => b.text == '第一章的内容是这样的，很长的正文句子。'), isTrue);
    });

    test('找不到章节标题时自动分段兜底，内容完整保留', () {
      final buffer = StringBuffer();
      for (var i = 0; i < 400; i++) {
        buffer.writeln('这是第 $i 段普通正文，没有任何章节标题，只有连续的文字内容。');
      }
      final text = buffer.toString();
      final result = TxtParser.parse(utf8.encode(text), fallbackTitle: '无章节');
      expect(result.usedFallbackSplit, isTrue);
      expect(result.splitNotice, contains('自动分段'));
      expect(result.content.chapters.length, greaterThan(1));
      expect(result.content.chapters.first.title, '第 1 部分');
      final all = _allParagraphText(result.content);
      for (var i = 0; i < 400; i++) {
        expect(all.contains('这是第 $i 段普通正文'), isTrue, reason: '丢失第 $i 段');
      }
    });

    test('CRLF 换行与首尾空白不影响解析', () {
      const text = '\r\n第一章　初遇\r\n　　段落一。\r\n\r\n第二章 重逢\r\n段落二。\r\n';
      final result = TxtParser.parse(utf8.encode(text), fallbackTitle: '测试');
      expect(result.content.chapters.map((c) => c.title).toList(), ['第一章 初遇', '第二章 重逢']);
      expect(result.content.chapters[0].blocks.map((b) => b.text).toList(), ['段落一。']);
      expect(result.content.chapters[1].blocks.map((b) => b.text).toList(), ['段落二。']);
    });

    test('只有章节标题、没有正文时保留标题', () {
      final result = TxtParser.parse(utf8.encode('第一章 空章节\n第二章 也是空章节\n'), fallbackTitle: '测试');
      expect(result.content.chapters.length, 2);
      expect(result.content.chapters[0].title, '第一章 空章节');
      expect(result.content.chapters[0].blocks, isEmpty);
    });

    test('空文件抛出明确中文错误', () {
      expect(
        () => TxtParser.parse(Uint8List.fromList(utf8.encode('   \n\n  ')), fallbackTitle: '空'),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('内容为空'))),
      );
    });
  });

  test('Chapter 偏移映射与纯文本一致', () {
    final chapter = Chapter(
      title: '测试',
      blocks: [
        ContentBlock.text('第一段'),
        ContentBlock.text('第二段更长一些'),
        ContentBlock(kind: BlockKind.image, runs: [const InlineRun.image('a.png')]),
        ContentBlock.text('第四段'),
      ],
    );
    expect(chapter.plainText, '第一段\n第二段更长一些\n第四段');
    expect(chapter.blockIndexForOffset(0), 0);
    expect(chapter.blockIndexForOffset(4), 1);
    expect(chapter.blockIndexForOffset(100), 3);
    expect(chapter.offsetForBlock(2), chapter.offsetForBlock(3));
  });
}
