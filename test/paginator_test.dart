import 'package:flutter_test/flutter_test.dart';
import 'package:fread/core/reader/paginator.dart';
import 'package:fread/models/chapter.dart';
import 'package:fread/models/reading_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('分页保持全部文字、顺序与图片，页码定位正确', () {
    final longPara = List.generate(
      30,
      (i) => '这是第${i + 1}个句子，用来测试长段落分页会不会丢字。',
    ).join();
    final chapter = Chapter(
      title: '测试章节',
      blocks: [
        ContentBlock.text('章节标题', kind: BlockKind.heading),
        ContentBlock.text(longPara, firstLineIndent: true),
        ContentBlock.text('短段落一。', firstLineIndent: true),
        ContentBlock(
          kind: BlockKind.image,
          runs: const [InlineRun.image('pic.png', imageWidth: 800, imageHeight: 600)],
        ),
        ContentBlock.text('引用内容。', kind: BlockKind.quote),
        ContentBlock(kind: BlockKind.divider, runs: const []),
        ContentBlock.text('最后一段。', firstLineIndent: true),
      ],
    );
    const settings = ReaderSettings(
      fontSize: 18,
      lineHeight: 1.8,
      paragraphSpacing: 0.8,
      margin: 20,
    );
    final pages = ReaderPaginator.paginate(
      chapter: chapter,
      settings: settings,
      contentWidth: 320,
      pageHeight: 420,
      imageSizes: const {},
    );
    expect(pages.length, greaterThan(2));
    expect(pages.first.startCharOffset, 0);

    final rebuilt = <int, StringBuffer>{};
    var imageCount = 0;
    var dividerCount = 0;
    for (final page in pages) {
      expect(page.units, isNotEmpty);
      for (final unit in page.units) {
        if (unit.isImage) {
          imageCount++;
          expect(unit.imageName, 'pic.png');
          expect(unit.imageDisplayWidth, lessThanOrEqualTo(320));
          expect(unit.imageDisplayHeight, lessThanOrEqualTo(420 * 0.82 + 0.01));
          continue;
        }
        if (unit.isDivider) {
          dividerCount++;
          continue;
        }
        final block = chapter.blocks[unit.blockIndex];
        expect(unit.startChar, greaterThanOrEqualTo(0));
        expect(unit.endChar, lessThanOrEqualTo(block.text.length));
        expect(unit.endChar, greaterThan(unit.startChar));
        rebuilt
            .putIfAbsent(unit.blockIndex, () => StringBuffer())
            .write(block.text.substring(unit.startChar, unit.endChar));
      }
    }
    for (final index in [0, 1, 2, 4, 6]) {
      expect(rebuilt[index]?.toString(), chapter.blocks[index].text, reason: '块 $index 的文字应在分页中完整保留');
    }
    expect(imageCount, 1);
    expect(dividerCount, 1);
    // 已生成片段的块，其第一片应起始于块首（缩进/列表前缀只加在第一片上）
    expect(pages.where((p) => p.units.any((u) => u.blockIndex == 1 && u.isBlockStart)).length, 1);

    // 页码范围定位
    expect(ReaderPaginator.pageIndexForOffset(pages, 0), 0);
    expect(ReaderPaginator.pageIndexForOffset(pages, chapter.plainText.length), pages.length - 1);
    for (var i = 0; i < pages.length; i++) {
      if (i > 0) {
        expect(pages[i].startCharOffset, greaterThanOrEqualTo(pages[i - 1].startCharOffset));
      }
      final found = ReaderPaginator.pageIndexForOffset(pages, pages[i].startCharOffset);
      expect(found, inInclusiveRange(0, i));
    }
  });

  test('超长无标点段落会被切成多个单元，不丢字', () {
    final text = '字' * 5000;
    final chapter = Chapter(
      title: '长段落',
      blocks: [ContentBlock.text(text, firstLineIndent: true)],
    );
    const settings = ReaderSettings(fontSize: 18, lineHeight: 1.8, paragraphSpacing: 0.5);
    final pages = ReaderPaginator.paginate(
      chapter: chapter,
      settings: settings,
      contentWidth: 300,
      pageHeight: 300,
      imageSizes: const {},
    );
    expect(pages.length, greaterThan(1));
    final buffer = StringBuffer();
    var unitCount = 0;
    for (final page in pages) {
      for (final unit in page.units) {
        unitCount++;
        buffer.write(text.substring(unit.startChar, unit.endChar));
      }
    }
    // 切片长度不超过上限附近（允许为避让代理对多 1 个字）
    expect(unitCount, greaterThan(5));
    for (final page in pages) {
      for (final unit in page.units) {
        expect(unit.endChar - unit.startChar, lessThanOrEqualTo(ReaderPaginator.maxChunkChars + 1));
      }
    }
    expect(buffer.toString(), text);
  });

  test('空章节返回一个空页面', () {
    final chapter = Chapter(title: '空', blocks: const []);
    final pages = ReaderPaginator.paginate(
      chapter: chapter,
      settings: const ReaderSettings(),
      contentWidth: 300,
      pageHeight: 400,
      imageSizes: const {},
    );
    expect(pages, hasLength(1));
    expect(pages.first.units, isEmpty);
    expect(pages.first.startCharOffset, 0);
  });

  test('跨章节连续分页：同一页可以同时包含上一章结尾与下一章开头', () {
    final ch1 = Chapter(
      title: '第一章',
      blocks: [
        ContentBlock.text(
          List.generate(14, (i) => '第一章第${i + 1}句测试内容。').join(),
          firstLineIndent: true,
        ),
      ],
    );
    final ch2 = Chapter(
      title: '第二章',
      blocks: [
        ContentBlock.text('第二章开头第一句。', firstLineIndent: true),
        ContentBlock.text('第二章开头第二句。', firstLineIndent: true),
        ContentBlock.text('第二章最后一句。', firstLineIndent: true),
      ],
    );
    final ch3 = Chapter(
      title: '第三章',
      blocks: [
        ContentBlock.text('第三章结尾句。', firstLineIndent: true),
      ],
    );
    const settings = ReaderSettings(
      fontSize: 18,
      lineHeight: 1.8,
      paragraphSpacing: 0.8,
      margin: 20,
    );
    final pages = ReaderPaginator.paginateChapters(
      chapters: [ch1, ch2, ch3],
      startChapterIndex: 2,
      settings: settings,
      contentWidth: 300,
      pageHeight: 180,
      imageSizes: const {},
    );
    expect(pages.length, greaterThan(1));
    // 页内 unit 的章节顺序必须单调不回头，且页面起始章节/偏移与首个 unit 对齐。
    for (final page in pages) {
      expect(page.units, isNotEmpty);
      var lastChapter = -1;
      for (final unit in page.units) {
        expect(unit.chapterIndex, greaterThanOrEqualTo(lastChapter));
        lastChapter = unit.chapterIndex;
      }
      expect(page.startChapterIndex, page.units.first.chapterIndex);
    }
    expect(pages.first.startChapterIndex, 2);

    final mixed = pages
        .where((p) =>
            p.units.any((u) => u.chapterIndex == 2) &&
            p.units.any((u) => u.chapterIndex == 3))
        .toList();
    expect(mixed, isNotEmpty, reason: '第一章剩余高度应继续排入第二章开头');
    expect(mixed.first.startChapterIndex, 2);
    // 第一章末尾和第二章开头确实处于同一页；
    expect(
      mixed.first.units.where((u) => u.chapterIndex == 2).length,
      greaterThan(0),
    );
    expect(
      mixed.first.units.where((u) => u.chapterIndex == 3).length,
      greaterThan(0),
    );

    final rebuilt = <int, Map<int, StringBuffer>>{};
    for (final page in pages) {
      for (final unit in page.units) {
        final chapter = [ch1, ch2, ch3][unit.chapterIndex - 2];
        final block = chapter.blocks[unit.blockIndex];
        rebuilt
            .putIfAbsent(unit.chapterIndex, () => {})
            .putIfAbsent(unit.blockIndex, () => StringBuffer())
            .write(block.text.substring(unit.startChar, unit.endChar));
      }
    }
    for (final entry in {
      2: (ch1, 1),
      3: (ch2, 3),
      4: (ch3, 1),
    }.entries) {
      final (chapter, blockCount) = entry.value;
      for (var bi = 0; bi < blockCount; bi++) {
        expect(
          rebuilt[entry.key]?[bi]?.toString(),
          chapter.blocks[bi].text,
          reason: '第 ${entry.key - 1} 章第 $bi 段文字应完整保留',
        );
      }
    }

    // 定位：页面起始位置可在跨章流中正确定位。
    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      final found = ReaderPaginator.pageIndexForPosition(
        pages,
        page.startChapterIndex,
        page.startCharOffset,
      );
      expect(found, inInclusiveRange(0, i));
    }
    // 第一章开头（偏移 0）所在的页应能定位到混合页或其开头页。
    final ch2StartPage = ReaderPaginator.pageIndexForPosition(pages, 3, 0);
    expect(ch2StartPage, inInclusiveRange(0, pages.length - 1));
  });
}
