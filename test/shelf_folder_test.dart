import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelreader/app.dart';
import 'package:novelreader/screens/bookshelf/book_cover.dart';
import 'package:novelreader/screens/bookshelf/group_shelf_page.dart';
import 'package:novelreader/services/app_services.dart';

void main() {
  late Directory tempDir;
  late AppServices services;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('freadbook_folder_');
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
}
