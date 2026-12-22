import 'package:flutter_test/flutter_test.dart';
import 'package:novelreader/core/reader/book_search.dart';
import 'package:novelreader/models/chapter.dart';

BookContent _content() {
  return BookContent(
    chapters: [
      Chapter(
        title: '第一章 告白',
        volumeTitle: '第一卷 上山',
        blocks: [
          ContentBlock.text('那一刻小明鼓起勇气向着小红告白，这一刻他内心忐忑。'),
          ContentBlock.text('告白之后，两人沉默了很久。'),
        ],
      ),
      Chapter(
        title: '第二章 回响',
        blocks: [
          ContentBlock.text('他想起那天的告白，仍然觉得心跳加速。'),
          ContentBlock.text('Hello World, hello again.'),
        ],
      ),
    ],
  );
}

void main() {
  test('搜索命中、章节标题行与关键词高亮位置', () {
    final content = _content();
    final hits = searchBookContent(content, '告白');
    expect(hits, hasLength(3));
    expect(hits.map((h) => h.chapterIndex).toList(), [0, 0, 1]);
    expect(hits[0].titleLine, '第一卷 上山  第一章 告白');
    expect(hits[2].titleLine, '第二章 回响');
    expect(hits[0].charOffset, content.chapters[0].plainText.indexOf('告白'));
    for (final hit in hits) {
      final end = hit.snippetMatchStart + hit.snippetMatchLength;
      expect(end, lessThanOrEqualTo(hit.snippet.length));
      expect(hit.snippet.substring(hit.snippetMatchStart, end), '告白');
    }
    expect(searchBookContent(content, '不存在的词'), isEmpty);
    expect(searchBookContent(content, '   '), isEmpty);
  });

  test('英文不区分大小写', () {
    final hits = searchBookContent(_content(), 'hello');
    expect(hits, hasLength(2));
    for (final hit in hits) {
      final match = hit.snippet.substring(
        hit.snippetMatchStart,
        hit.snippetMatchStart + hit.snippetMatchLength,
      );
      expect(match.toLowerCase(), 'hello');
    }
  });

  test('长段落片段会被截断并带省略号，高亮位置仍然正确', () {
    final longText = '${'甲' * 200}目标词${'乙' * 200}';
    final content = BookContent(
      chapters: [
        Chapter(title: '长段落', blocks: [ContentBlock.text(longText)]),
      ],
    );
    final hits = searchBookContent(content, '目标词');
    expect(hits, hasLength(1));
    final hit = hits.single;
    expect(hit.snippet.startsWith('…'), isTrue);
    expect(hit.snippet.endsWith('…'), isTrue);
    expect(
      hit.snippet.substring(hit.snippetMatchStart, hit.snippetMatchStart + hit.snippetMatchLength),
      '目标词',
    );
    expect(hit.charOffset, 200);
  });

  test('maxHits 限制结果数量', () {
    final content = BookContent(
      chapters: [
        Chapter(title: '重复', blocks: [ContentBlock.text('啊啊啊啊啊啊啊啊')]),
      ],
    );
    final hits = searchBookContent(content, '啊', maxHits: 3);
    expect(hits, hasLength(3));
  });
}
