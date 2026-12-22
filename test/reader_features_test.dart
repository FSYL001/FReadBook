import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fread/app.dart';
import 'package:fread/core/app_config.dart';
import 'package:fread/core/epub/epub_cfi.dart';
import 'package:fread/models/app_settings.dart';
import 'package:fread/models/book.dart';
import 'package:fread/models/chapter.dart';
import 'package:fread/screens/reader/reader_page.dart';
import 'package:fread/services/app_services.dart';

import 'helpers/test_epub.dart';

void main() {
  late Directory tempDir;
  late AppServices services;
  late Book book;
  late BookContent content;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fread_features_');
    services = await AppServices.bootstrap(dataRoot: tempDir.path);
    final bytes = buildEpubFixture(title: '链接测试书', withLinks: true);
    final parsed = await services.importer.parseBytes(bytes, '链接测试书.epub');
    book = (await services.library.importParsed(parsed, bytes)).book;
    content = await services.library.loadContent(book);
  });

  tearDown(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  void setSurface(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpFrames(WidgetTester tester, {int count = 6}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openBook(WidgetTester tester) async {
    await tester.tap(find.text('链接测试书').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> exitReaderByBack(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 120));
    }
    for (var i = 0; i < 20 && find.byType(ReaderPage).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  test('EPUB 书内链接解析为章节索引与锚点偏移', () async {
    final content = await services.library.loadContent(book);
    final first = content.chapters[0];
    final linkedBlocks = first.blocks.where((b) => b.hasLink).toList();
    expect(linkedBlocks.length, 2);
    final firstLink = linkedBlocks[0].runs.firstWhere((r) => r.isLink);
    expect(firstLink.text, '跳到第二章锚点');
    expect(firstLink.linkChapter, 1);
    expect(firstLink.linkOffset, greaterThan(0));
    final secondLink = linkedBlocks[1].runs.firstWhere((r) => r.isLink);
    expect(secondLink.linkChapter, 2);
    expect(secondLink.linkOffset, 0);
  });

  testWidgets('EPUB 打开时优先按已保存的 CFI 定位，并继续写回 CFI', (tester) async {
    final targetChapter = 1;
    final targetText = content.chapters[targetChapter].plainText;
    final targetOffset = targetText.indexOf('锚点之后的文字。');
    expect(targetOffset, greaterThanOrEqualTo(0));
    final cfi = EpubCfiLocator.cfiForPosition(
      content,
      targetChapter,
      targetOffset,
    );
    expect(cfi, isNotNull);
    // 故意把旧的章节/偏移存到开头，验证阅读页改用 CFI 定位。
    services.library.updateProgress(
      book.id,
      chapterIndex: 0,
      charOffset: 0,
      chapterProgress: 0,
      cfi: cfi,
    );

    setSurface(tester, const Size(900, 700));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);
    await pumpFrames(tester);

    final updated = services.library.byId(book.id)!;
    expect(updated.currentChapter, targetChapter);
    expect(updated.currentOffset, greaterThanOrEqualTo(0));
    expect(updated.currentCfi, isNotNull);
    expect(EpubCfi.tryParse(updated.currentCfi!), isNotNull);

    await exitReaderByBack(tester);
  });

  testWidgets('选字菜单是小长条工具栏，并可写段评', (tester) async {
    setSurface(tester, const Size(1000, 760));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);
    expect(find.byType(ReaderPage), findsOneWidget);

    final target = find.byWidgetPredicate(
      (w) => w is Text && (w.textSpan?.toPlainText().contains('第一段有') ?? false),
    );
    expect(target, findsOneWidget);
    final rect = tester.getRect(target);
    await tester.longPressAt(Offset(rect.left + 84, rect.top + rect.height / 2));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(TextSelectionToolbar), findsOneWidget);
    for (final label in ['复制', '分享', '笔记', '段评']) {
      expect(find.text(label), findsOneWidget);
    }
    final toolbarSurface = find.descendant(
      of: find.byType(TextSelectionToolbar),
      matching: find.byType(Material),
    );
    expect(toolbarSurface, findsWidgets);
    final toolbarSize = tester.getSize(toolbarSurface.first);
    expect(toolbarSize.width, lessThan(700));
    expect(toolbarSize.height, lessThan(120));

    await tester.tap(find.text('段评'));
    await pumpFrames(tester);
    expect(find.text('写段评'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '这一段写得很好');
    await tester.tap(find.text('保存'));
    await pumpFrames(tester);
    final comments = services.library.byId(book.id)!.paragraphComments;
    expect(comments.length, 1);
    expect(comments.first.content, '这一段写得很好');
    expect(comments.first.paragraphText, contains('第一段有'));
    expect(comments.first.chapterIndex, 0);

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('点击书内目录链接跳到对应章节和锚点位置', (tester) async {
    setSurface(tester, const Size(1000, 760));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    final linkBlock = find.byWidgetPredicate(
      (w) => w is Text && (w.textSpan?.toPlainText().contains('跳到第二章锚点') ?? false),
    );
    expect(linkBlock, findsOneWidget);
    await tester.tapAt(tester.getCenter(linkBlock));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    final after = services.library.byId(book.id)!;
    expect(after.currentChapter, 1);
    expect(after.currentOffset, greaterThan(0));
    final visible = tester
        .widgetList<Text>(find.byType(Text))
        .map((s) => s.textSpan?.toPlainText() ?? s.data ?? '')
        .join('\n');
    expect(visible.contains('锚点之后的文字'), isTrue);

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('跨段选择不显示段评，单段选区才显示段评', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    setSurface(tester, const Size(1000, 860));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    final first = find.byWidgetPredicate(
      (w) => w is Text && (w.textSpan?.toPlainText().contains('第一段有') ?? false),
    );
    final second = find.byWidgetPredicate(
      (w) => w is Text && (w.textSpan?.toPlainText().contains('第二段') ?? false),
    );
    final r1 = tester.getRect(first);
    final r2 = tester.getRect(second);
    // 从第一段靠后的字拖到第二段开头，形成跨段选区。
    final g = await tester.startGesture(
      Offset(r1.left + 220, r1.center.dy),
      kind: ui.PointerDeviceKind.mouse,
    );
    await g.moveTo(Offset(r2.left + 55, r2.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    await g.up();
    await tester.pump(const Duration(milliseconds: 150));
    // 右键呼出选区菜单。
    final right = await tester.startGesture(
      Offset(r2.left + 55, r2.center.dy),
      kind: ui.PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await right.up();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('复制'), findsWidgets);
    expect(find.text('分享'), findsWidgets);
    expect(find.text('笔记'), findsWidgets);
    expect(find.text('段评'), findsNothing);

    await tester.tapAt(const Offset(995, 845));
    await pumpFrames(tester);
    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('有段评的段落显示评论气泡和数量，点开可查看并继续评论', (tester) async {
    setSurface(tester, const Size(1000, 860));
    final chapter = content.chapters[0];
    final blockIndex = chapter.blocks.indexWhere((b) => b.text.contains('第一段有'));
    expect(blockIndex, greaterThanOrEqualTo(0));
    final block = chapter.blocks[blockIndex];
    final offset = chapter.offsetForBlock(blockIndex);
    services.library.addParagraphComment(
      book.id,
      chapterIndex: 0,
      charOffset: offset,
      chapterTitle: chapter.title,
      paragraphText: block.text.trim(),
      content: '第一条段评',
    );

    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    final icon = find.byKey(const ValueKey('reader-comment-bubble'));
    expect(icon, findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    // 数字必须在气泡图标内居中。
    final bubbleRect = tester.getRect(icon);
    final labelRect = tester.getRect(find.text('1'));
    expect(labelRect.center.dx, closeTo(bubbleRect.center.dx, 1.0));
    expect(labelRect.center.dy, closeTo(bubbleRect.center.dy - 0.6, 1.0));
    await tester.tapAt(tester.getCenter(icon));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('段评'), findsWidgets);
    expect(find.text('第一条段评'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '第二条段评');
    await tester.pump();
    await tester.tap(find.byTooltip('发表段评'));
    await pumpFrames(tester);
    final comments = services.library.byId(book.id)!.paragraphComments;
    expect(comments.length, 2);
    expect(find.text('第二条段评'), findsOneWidget);

    await tester.tap(find.byTooltip('关闭'));
    await pumpFrames(tester);
    expect(find.text('2'), findsOneWidget);
    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('阅读页深色/浅色切换整个应用主题，深色使用 #262626', (tester) async {
    setSurface(tester, const Size(1000, 880));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);
    await tester.tapAt(tester.getCenter(find.byType(ReaderPage)));
    await pumpFrames(tester);
    expect(find.text('深色'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await pumpFrames(tester);
    expect(services.settings.app.themeMode, AppThemeMode.dark);
    expect(services.settings.reader.backgroundColor, 0xFF262626);
    expect(
      Theme.of(tester.element(find.byType(ReaderPage))).brightness,
      Brightness.dark,
    );
    expect(find.text('浅色'), findsOneWidget);
    await tester.tap(find.text('浅色'));
    await pumpFrames(tester);
    expect(services.settings.app.themeMode, AppThemeMode.light);
    expect(services.settings.reader.backgroundColor, 0xFFFAF8F5);
    expect(
      Theme.of(tester.element(find.byType(ReaderPage))).brightness,
      Brightness.light,
    );
    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('设定页资料卡可编辑昵称与个人简介', (tester) async {
    setSurface(tester, const Size(900, 760));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    expect(find.text(AppConfig.displayName), findsWidgets);
    await tester.tap(find.text('设定'));
    await tester.pumpAndSettle();
    expect(find.text('读者'), findsOneWidget);
    expect(find.text('在文字里，遇见更大的世界。'), findsOneWidget);
    expect(find.text('点击头像可更换'), findsNothing);

    await tester.tap(find.byTooltip('编辑资料'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑资料').last);
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'Fread书友');
    await tester.enterText(fields.at(1), '喜欢看书，也喜欢写段评。');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(services.settings.app.nickname, 'Fread书友');
    expect(services.settings.app.bio, '喜欢看书，也喜欢写段评。');
    expect(find.text('Fread书友'), findsOneWidget);
    expect(find.text('喜欢看书，也喜欢写段评。'), findsOneWidget);
  });

}
