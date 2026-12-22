import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fread/app.dart';
import 'package:fread/core/app_config.dart';
import 'package:fread/models/book.dart';
import 'package:fread/models/reading_settings.dart';
import 'package:fread/screens/reader/reader_page.dart';
import 'package:fread/screens/reader/reader_settings_widgets.dart';
import 'package:fread/screens/reader/search_page.dart';
import 'package:fread/services/app_services.dart';
import 'package:fread/services/settings_service.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

String _sampleText() {
  final buffer = StringBuffer();
  buffer.writeln('第一章 初遇');
  for (var i = 0; i < 60; i++) {
    buffer.writeln('这是第一章的第${i + 1}段测试内容，用于验证分页模式和滚动阅读都能正常工作，关键词是阅读。');
  }
  buffer.writeln('第二章 重逢');
  for (var i = 0; i < 8; i++) {
    buffer.writeln('重逢后的第${i + 1}段内容，也提到了告白。');
  }
  return buffer.toString();
}

String _shortText() {
  return '第一章 很短\n只有两段。\n这是第一段的结束。\n'
      '第二章 下一页\n这是第二章的内容。\n';
}

void main() {
  late Directory tempDir;
  late AppServices services;
  late Book book;

  Future<Book> importTxt(String name, String text) async {
    final bytes = Uint8List.fromList(utf8.encode(text));
    final parsed = await services.importer.parseBytes(bytes, name);
    final outcome = await services.library.importParsed(parsed, bytes);
    return outcome.book;
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fread_flow_');
    services = await AppServices.bootstrap(dataRoot: tempDir.path);
    book = await importTxt('测试小说.txt', _sampleText());
    // 预热内容缓存，避免 widget 测试主体里等待真实文件 I/O。
    await services.library.loadContent(book);
    final shortBook = await importTxt('短书.txt', _shortText());
    await services.library.loadContent(shortBook);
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

  Future<void> pumpReader(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// 阅读页的章节内容来自真实文件读取；widget 测试运行在 FakeAsync 中，
  /// 必须用 runAsync 留出真实事件循环，等 I/O 完成后内容才会渲染。
  Future<void> openBook(WidgetTester tester) async {
    await tester.tap(find.text('测试小说').first);
    await tester.pump();
    await pumpReader(tester);
  }

  /// 阅读页打开时不能使用 pumpAndSettle：阅读页的时钟/计时器会周期性触发帧。
  Future<void> pumpFrames(WidgetTester tester, {int count = 6, int ms = 100}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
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

  testWidgets('书架→阅读→菜单自动隐藏→2秒内3次返回才退出', (tester) async {
    setSurface(tester, const Size(900, 700));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();

    // 启动即书架
    expect(find.text('书架'), findsWidgets);
    expect(find.text('测试小说'), findsWidgets);
    expect(find.text('书源'), findsOneWidget);
    expect(find.text('设定'), findsOneWidget);

    await openBook(tester);
    expect(find.byType(ReaderPage), findsOneWidget);
    expect(find.byType(SelectionArea), findsWidgets);

    // 点中央显示菜单
    final readerCenter = tester.getCenter(find.byType(ReaderPage));
    await tester.tapAt(readerCenter);
    await tester.pump();
    expect(find.text('目录'), findsOneWidget);
    expect(find.text('书签'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('上一章'), findsOneWidget);
    expect(find.text('下一章'), findsOneWidget);

    // 5 秒无操作自动隐藏
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('上一章'), findsNothing);
    expect(find.text('目录'), findsNothing);

    // 返回一次：不退出，只提示
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.textContaining('再按 2 次返回书架'), findsOneWidget);
    expect(find.byType(ReaderPage), findsOneWidget);

    // 继续按两次（2 秒内共 3 次）→ 返回书架
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 20 && find.byType(ReaderPage).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ReaderPage), findsNothing);
    expect(find.text('测试小说'), findsWidgets);
    expect(services.library.byId(book.id)!.lastReadAt, isNotNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('分页模式：无动画/平移均可翻页且进度随之前进', (tester) async {
    setSurface(tester, const Size(420, 780));
    services.settings.updateReader(
      (r) => r.copyWith(pageTurnMode: PageTurnMode.none, fontSize: 20),
    );
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);
    expect(tester.takeException(), isNull);

    // 翻到下一页（无动画）
    final rect = tester.getRect(find.byType(ReaderPage));
    final rightTap = Offset(rect.left + rect.width * 0.88, rect.top + rect.height * 0.5);
    await tester.tapAt(rightTap);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 900));
    final afterFirst = services.library.byId(book.id)!;
    expect(afterFirst.currentChapter, 0);
    expect(afterFirst.currentOffset, greaterThan(0), reason: '翻页后章内偏移应前进');

    // 切到平移，再翻一页
    services.settings.updateReader((r) => r.copyWith(pageTurnMode: PageTurnMode.slide));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final beforeSlide = services.library.byId(book.id)!.currentOffset;
    await tester.tapAt(rightTap);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 900));
    final afterSlide = services.library.byId(book.id)!;
    expect(afterSlide.currentOffset, greaterThan(beforeSlide));
    expect(tester.takeException(), isNull);

    // 切回滚动模式仍然正常
    services.settings.updateReader((r) => r.copyWith(pageTurnMode: PageTurnMode.scroll));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ScrollablePositionedList), findsOneWidget);
    expect(tester.takeException(), isNull);

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('阅读设置面板：分页方式、字号、字体、排版与即时持久化', (tester) async {
    setSurface(tester, const Size(900, 700));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    await tester.tapAt(tester.getCenter(find.byType(ReaderPage)));
    await tester.pump();
    await tester.tap(find.text('设置'));
    await pumpFrames(tester);
    expect(find.text('A+'), findsOneWidget);
    expect(find.text('排版设置'), findsOneWidget);
    expect(find.text('翻页方式'), findsOneWidget);

    // 翻页方式：平移
    await tester.tap(find.text('平移'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(services.settings.reader.pageTurnMode, PageTurnMode.slide);

    // 字号 +
    final beforeSize = services.settings.reader.fontSize;
    await tester.tap(find.text('A+'));
    await tester.pump();
    expect(services.settings.reader.fontSize, beforeSize + 1);

    // 字体面板：切换中文为霞鹜文楷
    await tester.tap(find.text('思源宋体'));
    await pumpFrames(tester);
    expect(find.text('中文字体'), findsOneWidget);
    expect(find.text('英文字体'), findsOneWidget);
    expect(find.text('系统字体'), findsWidgets);
    await tester.tap(find.text('霞鹜文楷'));
    await tester.pump();
    expect(services.settings.reader.chineseFontId, 'lxgw_wenkai');
    expect(find.text('霞鹜文楷'), findsWidgets);

    // 返回主面板，进入排版设置
    await tester.tap(find.byTooltip('返回上一级'));
    await tester.pump();
    // 主面板：AI拆分 / 角色管理 / 朗读引擎 横向排列在「排版设置」下方
    await tester.ensureVisible(find.text('AI拆分'));
    await tester.pump();
    final aiCenter = tester.getCenter(find.text('AI拆分'));
    final rolesCenter = tester.getCenter(find.text('角色管理'));
    final voiceCenter = tester.getCenter(find.text('朗读引擎'));
    final typographyCenter = tester.getCenter(find.text('排版设置'));
    expect((aiCenter.dy - rolesCenter.dy).abs(), lessThan(1.0));
    expect((aiCenter.dy - voiceCenter.dy).abs(), lessThan(1.0));
    expect(aiCenter.dx, lessThan(rolesCenter.dx));
    expect(rolesCenter.dx, lessThan(voiceCenter.dx));
    expect(aiCenter.dy, greaterThan(typographyCenter.dy));
    InkWell featureInk(String key) => tester.widget<InkWell>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(InkWell),
          ),
        );
    expect(featureInk('reader-feature-ai-split').onTap, isNotNull);
    expect(featureInk('reader-feature-roles').onTap, isNull);
    expect(featureInk('reader-feature-voice').onTap, isNull);

    // 进入排版设置：三个功能入口不属于排版设置内部
    await tester.tap(find.text('排版设置'));
    await pumpFrames(tester);
    expect(find.text('页边距'), findsOneWidget);
    expect(find.text('自定义'), findsWidgets);
    expect(find.text('AI拆分'), findsNothing);
    expect(find.text('角色管理'), findsNothing);
    expect(find.text('朗读引擎'), findsNothing);
    // 行距预设「大」
    await tester.tap(find.text('大'));
    await tester.pump();
    expect(services.settings.reader.lineHeight, 2.05);
    // 段落间距滑杆存在（两个「行距」标签之一 + 「段距」）
    expect(find.text('段距'), findsOneWidget);

    // 返回主面板，点击 AI拆分 进入设置栏：默认关闭、开关不可打开、API Key 与其它入口灰色不可用
    await tester.tap(find.byTooltip('返回上一级'));
    await tester.pump();
    expect(find.text('排版设置'), findsOneWidget);
    await tester.ensureVisible(find.text('AI拆分'));
    await tester.pump();
    await tester.tap(find.text('AI拆分'));
    await pumpFrames(tester);
    expect(find.text('关闭（暂未开放）'), findsOneWidget);
    expect(find.text('API Key 配置'), findsOneWidget);
    final aiSwitch = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(aiSwitch.value, isFalse);
    expect(aiSwitch.onChanged, isNull);
    final apiField = tester.widget<TextField>(find.byType(TextField));
    expect(apiField.enabled, isFalse);
    expect(find.text('角色管理'), findsOneWidget);
    expect(find.text('朗读引擎'), findsOneWidget);
    // 角色管理/朗读引擎为普通灰色行，没有可点击的 InkWell
    expect(
      find.ancestor(of: find.text('角色管理'), matching: find.byType(InkWell)),
      findsNothing,
    );
    expect(
      find.ancestor(of: find.text('朗读引擎'), matching: find.byType(InkWell)),
      findsNothing,
    );

    // 返回后回到设置主面板（不是排版设置内部）
    await tester.tap(find.byTooltip('返回上一级'));
    await tester.pump();
    expect(find.text('排版设置'), findsOneWidget);
    expect(find.text('页边距'), findsNothing);
    expect(find.text('关闭（暂未开放）'), findsNothing);
    // 内存设置统一出口（设置写入文件由 tearDown 中的 flush 完成）
    await tester.pump(const Duration(milliseconds: 300));
    expect(services.settings.reader.pageTurnMode, PageTurnMode.slide);
    expect(services.settings.reader.chineseFontId, 'lxgw_wenkai');
    expect(services.settings.reader.lineHeight, 2.05);

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('本书内搜索：按章节展示结果，点击结果跳转到对应章节', (tester) async {
    setSurface(tester, const Size(900, 700));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    await tester.tapAt(tester.getCenter(find.byType(ReaderPage)));
    await tester.pump();
    await tester.tap(find.byTooltip('搜索本书'));
    await pumpFrames(tester);
    expect(find.byType(ReaderSearchPage), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '告白');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('共找到'), findsOneWidget);
    expect(find.text('第二章 重逢'), findsWidgets);

    // 点击第一条结果（第二章中的「告白」）
    final hitFinder = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('search-hit-'),
    );
    expect(hitFinder, findsWidgets);
    await tester.tap(hitFinder.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(ReaderSearchPage), findsNothing);
    expect(find.byType(ReaderPage), findsOneWidget);
    // 阅读进度已跳到第二章（保存计时器触发后写入书库）
    expect(services.library.byId(book.id)!.currentChapter, 1);
    expect(tester.takeException(), isNull);

    await exitReaderByBack(tester);
  });

  testWidgets('自定义背景：保存到收藏色位并点击应用', (tester) async {
    // 设为米黄，便于验证「保存后再应用」
    services.settings.setReaderBackground(0xFFF4ECD8);
    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsService>.value(
        value: services.settings,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: CustomBackgroundEditor(service: services.settings),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('收藏色位（点色位直接应用）'), findsOneWidget);

    // 调好颜色后点「保存」，再点第一个空色位
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(find.text('取消保存'), findsOneWidget);
    expect(find.text('点击下方色位保存当前颜色'), findsOneWidget);
    await tester.tap(find.byTooltip('空色位').first);
    await tester.pump();
    final savedColor = services.settings.reader.customBackgrounds[0];
    expect(savedColor, 0xFFF4ECD8);
    expect(find.text('收藏色位（点色位直接应用）'), findsOneWidget);

    // 切到其他背景，再点色位直接应用
    services.settings.setReaderBackground(0xFFE9E9E7);
    await tester.pump();
    expect(services.settings.reader.backgroundColor, 0xFFE9E9E7);
    final filledSlot = find.byWidgetPredicate(
      (w) => w is Tooltip && (w.message ?? '').startsWith('应用颜色'),
    );
    expect(filledSlot, findsOneWidget);
    await tester.tap(filledSlot);
    await tester.pump();
    expect(services.settings.reader.backgroundColor, 0xFFF4ECD8);
  });

  testWidgets('滚动模式：章节连续衔接，同一屏上下同时显示第一章与第二章', (tester) async {
    setSurface(tester, const Size(700, 700));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.text('短书').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // 连续滚动列表：不再有“继续下滑进入下一章”的断点/按钮。
    expect(find.text('继续下滑进入下一章'), findsNothing);

    bool visibleText(String snippet) => tester
        .widgetList<Text>(find.byType(Text))
        .any((s) => (s.textSpan?.toPlainText() ?? s.data ?? '').contains(snippet));
    expect(visibleText('这是第一段的结束'), isTrue);
    expect(visibleText('这是第二章的内容'), isTrue);
    final first = tester.getTopLeft(
      find.textContaining('这是第一段的结束'),
    );
    final second = tester.getTopLeft(
      find.textContaining('这是第二章的内容'),
    );
    expect(first.dy, lessThan(second.dy));

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('分页模式：点击、上下滑动、滚轮都能跨章来回无缝翻页', (tester) async {
    setSurface(tester, const Size(700, 700));
    services.settings.updateReader((r) => r.copyWith(pageTurnMode: PageTurnMode.slide));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.text('短书').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    bool readerHas(String text) => tester
        .widgetList<Text>(find.byType(Text))
        .any((s) => (s.textSpan?.toPlainText() ?? s.data ?? '').contains(text));
    bool chapterOneVisible() => readerHas('这是第一段的结束');
    bool chapterTwoVisible() => readerHas('这是第二章的内容');
    Future<void> settleTurn() async {
      await tester.pump(const Duration(milliseconds: 360));
    }

    expect(chapterOneVisible(), isTrue);
    // 点右侧 → 下一张（跨到第二章）
    await tester.tapAt(const Offset(630, 300));
    await settleTurn();
    expect(chapterTwoVisible(), isTrue);

    // 下滑（回到上一张）→ 跨回第一章
    await tester.dragFrom(const Offset(350, 240), const Offset(0, 220));
    await settleTurn();
    expect(chapterOneVisible(), isTrue);

    // 滚轮向下 → 跨到第二章；向上 → 跨回第一章
    final pointer = TestPointer(tester.nextPointer, ui.PointerDeviceKind.mouse);
    final center = tester.getCenter(find.byType(ReaderPage));
    await tester.sendEventToBinding(pointer.hover(center));
    await tester.pump();
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 60)));
    await settleTurn();
    expect(chapterTwoVisible(), isTrue);
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -60)));
    await settleTurn();
    expect(chapterOneVisible(), isTrue);

    // 上滑 → 下一张（跨到第二章）
    await tester.dragFrom(const Offset(350, 380), const Offset(0, -220));
    await settleTurn();
    expect(chapterTwoVisible(), isTrue);
    // 点左侧 → 上一张（跨回第一章）
    await tester.tapAt(const Offset(70, 300));
    await settleTurn();
    expect(chapterOneVisible(), isTrue);
    // 左滑 → 下一张；右滑 → 上一张，同样跨章来回
    await tester.dragFrom(const Offset(520, 300), const Offset(-220, 0));
    await settleTurn();
    expect(chapterTwoVisible(), isTrue);
    await tester.dragFrom(const Offset(180, 300), const Offset(220, 0));
    await settleTurn();
    expect(chapterOneVisible(), isTrue);

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('分页模式：多页章节从第一章末页翻到第二章，再翻回第一章末页', (tester) async {
    setSurface(tester, const Size(700, 700));
    services.settings.updateReader((r) => r.copyWith(pageTurnMode: PageTurnMode.slide));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    bool readerHas(String text) => tester
        .widgetList<Text>(find.byType(Text))
        .any((s) => (s.textSpan?.toPlainText() ?? s.data ?? '').contains(text));
    Future<void> settleTurn() async {
      await tester.pump(const Duration(milliseconds: 360));
    }

    // 连续向后翻页，直到越过章节边界进入第二章首页。
    for (var i = 0; i < 90 && !readerHas('重逢后的第1段内容'); i++) {
      await tester.tapAt(const Offset(630, 300));
      await settleTurn();
    }
    expect(readerHas('重逢后的第1段内容'), isTrue);

    // 在第二章首页下滑：回到第一章最后一页（不是第一章第一页）。
    await tester.dragFrom(const Offset(350, 240), const Offset(0, 220));
    await settleTurn();
    expect(readerHas('第60段测试内容'), isTrue);
    expect(readerHas('第1段测试内容'), isFalse);

    // 再上滑一次回到第二章首页。
    await tester.dragFrom(const Offset(350, 380), const Offset(0, -220));
    await settleTurn();
    expect(readerHas('重逢后的第1段内容'), isTrue);

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('滚动模式：章节开头继续向上滚动可看到上一章末尾', (tester) async {
    setSurface(tester, const Size(700, 700));
    services.library.updateProgress(
      book.id,
      chapterIndex: 1,
      charOffset: 0,
      chapterProgress: 0,
    );
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    bool readerHas(String text) => tester
        .widgetList<Text>(find.byType(Text))
        .any((s) => (s.textSpan?.toPlainText() ?? s.data ?? '').contains(text));
    expect(readerHas('重逢后的第1段内容'), isTrue);

    final pointer = TestPointer(tester.nextPointer, ui.PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(tester.getCenter(find.byType(ReaderPage))));
    await tester.pump();
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(readerHas('第60段测试内容'), isTrue);

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('分页模式：章节边界同一页上下同时显示第一章末尾与第二章开头', (tester) async {
    setSurface(tester, const Size(700, 700));
    services.settings.updateReader(
      (r) => r.copyWith(pageTurnMode: PageTurnMode.slide),
    );
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await openBook(tester);

    Rect? visibleTextRect(String snippet) {
      for (final element in find.byType(Text).evaluate()) {
        final widget = element.widget as Text;
        final value = widget.textSpan?.toPlainText() ?? widget.data ?? '';
        if (!value.contains(snippet)) continue;
        final render = element.renderObject;
        if (render is! RenderBox || !render.hasSize || !render.attached) {
          continue;
        }
        final rect = render.localToGlobal(Offset.zero) & render.size;
        final onScreen = rect.right > 0 &&
            rect.left < 700 &&
            rect.bottom > 0 &&
            rect.top < 700;
        if (onScreen) return rect;
      }
      return null;
    }

    Rect? firstChapterEnd;
    Rect? secondChapterStart;
    for (var i = 0; i < 30; i++) {
      firstChapterEnd = visibleTextRect('第60段测试内容');
      secondChapterStart = visibleTextRect('重逢后的第1段内容');
      if (firstChapterEnd != null && secondChapterStart != null) break;
      await tester.tapAt(const Offset(630, 300));
      await tester.pump(const Duration(milliseconds: 360));
    }
    // 同一屏（同一页）上半部分为第一章末尾，下半部分为第二章开头。
    expect(firstChapterEnd, isNotNull, reason: '应能看到第一章第 60 段结尾');
    expect(secondChapterStart, isNotNull, reason: '应能看到第二章开头');
    expect(firstChapterEnd!.top, lessThan(secondChapterStart!.top));
    expect(firstChapterEnd.bottom, lessThanOrEqualTo(700.5));
    expect(secondChapterStart.bottom, lessThanOrEqualTo(700.5));

    await exitReaderByBack(tester);
    expect(find.byType(ReaderPage), findsNothing);
  });

  testWidgets('关于页显示 1.0.0.0 版本与 GitHub 仓库地址', (tester) async {
    setSurface(tester, const Size(900, 760));
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设定'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('关于'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    expect(find.text('版本 1.0.0.0 · 支持 Windows 与 Android'), findsOneWidget);
    expect(find.text('GitHub 仓库'), findsOneWidget);
    expect(find.text('https://github.com/FSYL001/FReadBook'), findsOneWidget);
    expect(AppConfig.github, 'https://github.com/FSYL001/FReadBook');
    expect(AppConfig.version, '1.0.0.0');
  });
}
