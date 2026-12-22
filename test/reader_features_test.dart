import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelreader/app.dart';
import 'package:novelreader/core/app_config.dart';
import 'package:novelreader/models/book.dart';
import 'package:novelreader/screens/reader/reader_page.dart';
import 'package:novelreader/services/app_services.dart';

import 'helpers/test_epub.dart';

void main() {
  late Directory tempDir;
  late AppServices services;
  late Book book;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('freadbook_features_');
    services = await AppServices.bootstrap(dataRoot: tempDir.path);
    final bytes = buildEpubFixture(title: '链接测试书', withLinks: true);
    final parsed = await services.importer.parseBytes(bytes, '链接测试书.epub');
    book = (await services.library.importParsed(parsed, bytes)).book;
    await services.library.loadContent(book);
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

  testWidgets('选字菜单是小长条工具栏，并可写段评', (tester) async {
    setSurface(tester, const Size(1000, 760));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);
    expect(find.byType(ReaderPage), findsOneWidget);

    final target = find.byWidgetPredicate(
      (w) => w is SelectableText && (w.textSpan?.toPlainText().contains('第一段有') ?? false),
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
      (w) => w is SelectableText && (w.textSpan?.toPlainText().contains('跳到第二章锚点') ?? false),
    );
    expect(linkBlock, findsOneWidget);
    await tester.tapAt(tester.getCenter(linkBlock));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    final after = services.library.byId(book.id)!;
    expect(after.currentChapter, 1);
    expect(after.currentOffset, greaterThan(0));
    final visible = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((s) => s.textSpan?.toPlainText() ?? '')
        .join('\n');
    expect(visible.contains('锚点之后的文字'), isTrue);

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
    await tester.enterText(fields.at(0), '风月书友');
    await tester.enterText(fields.at(1), '喜欢看书，也喜欢写段评。');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(services.settings.app.nickname, '风月书友');
    expect(services.settings.app.bio, '喜欢看书，也喜欢写段评。');
    expect(find.text('风月书友'), findsOneWidget);
    expect(find.text('喜欢看书，也喜欢写段评。'), findsOneWidget);
  });

}
