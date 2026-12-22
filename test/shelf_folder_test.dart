import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fread/app.dart';
import 'package:fread/screens/bookshelf/book_cover.dart';
import 'package:fread/screens/bookshelf/group_shelf_page.dart';
import 'package:fread/services/app_services.dart';

void main() {
  late Directory tempDir;
  late AppServices services;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fread_folder_');
    services = await AppServices.bootstrap(dataRoot: tempDir.path);
    final bytes = Uint8List.fromList(utf8.encode('第一章 开始\n这是正文第一段。\n这是正文第二段。\n'));
    final parsed = await services.importer.parseBytes(bytes, '文件夹里的书.txt');
    final outcome = await services.library.importParsed(parsed, bytes);
    final group = services.library.addGroup('测试分组')!;
    await services.library.moveToGroup([outcome.book.id], group.id);
    await services.library.flush();
  });

  tearDown(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  testWidgets('全部书架把分组显示为 2x2 封面文件夹并可点击进入', (tester) async {
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    services.library.addGroup('空分组');
    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pumpAndSettle();

    expect(find.text('测试分组'), findsWidgets);
    expect(find.text('文件夹 · 1 本'), findsOneWidget);
    expect(find.text('文件夹 · 0 本'), findsOneWidget);
    expect(find.byType(GroupFolderCard), findsNWidgets(2));
    // 空分组不显示 4 个占位封面；文件夹图标在封面右上角。
    final emptyCard = find
        .ancestor(of: find.text('空分组'), matching: find.byType(GroupFolderCard))
        .first;
    expect(find.descendant(of: emptyCard, matching: find.byType(BookCover)), findsNothing);
    expect(
      find.descendant(of: emptyCard, matching: find.byIcon(Icons.menu_book_outlined)),
      findsNothing,
    );
    final folderIcon = find.descendant(
      of: emptyCard,
      matching: find.byIcon(Icons.folder_outlined),
    );
    expect(folderIcon, findsOneWidget);
    final emptyRect = tester.getRect(emptyCard);
    final iconCenter = tester.getCenter(folderIcon);
    expect(iconCenter.dx, greaterThan(emptyRect.center.dx));
    expect(iconCenter.dy, lessThan(emptyRect.top + 80));
    // 分组筛选标签文字居中
    final chipMaterial = find
        .ancestor(of: find.text('全部'), matching: find.byType(Material))
        .first;
    final chipRect = tester.getRect(chipMaterial);
    final labelRect = tester.getRect(find.text('全部'));
    expect((chipRect.center.dx - labelRect.center.dx).abs(), lessThan(1.5));
    expect((chipRect.center.dy - labelRect.center.dy).abs(), lessThan(1.5));

    await tester.tap(
      find.ancestor(of: find.text('测试分组'), matching: find.byType(GroupFolderCard)).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(GroupShelfPage), findsOneWidget);
    expect(find.text('文件夹里的书'), findsWidgets);
  });

  testWidgets('书架多选状态下返回键 / ESC 只退出多选，不离开书架', (tester) async {
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bytes = Uint8List.fromList(utf8.encode('第一章 多选\n这是多选测试的正文。\n'));
    await tester.runAsync(() async {
      final parsed = await services.importer.parseBytes(bytes, '多选测试.txt');
      await services.library.importParsed(parsed, bytes);
    });

    await tester.pumpWidget(ReadingApp(services: services));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('多选测试'), findsWidgets);

    await tester.longPress(find.text('多选测试').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 1 项'), findsOneWidget);

    // 系统返回键（Android 返回 / Windows 返回）
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 1 项'), findsNothing);
    expect(find.text('书源'), findsOneWidget);

    // 桌面端 ESC
    await tester.longPress(find.text('多选测试').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 1 项'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 1 项'), findsNothing);
    expect(find.text('书源'), findsOneWidget);
  });
}
