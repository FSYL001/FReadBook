import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fread/models/app_settings.dart';
import 'package:fread/models/book.dart';
import 'package:fread/models/reading_settings.dart';
import 'package:fread/services/app_services.dart';

void main() {
  late Directory dirA;
  late Directory dirB;
  late AppServices a;
  late AppServices b;

  setUp(() async {
    dirA = await Directory.systemTemp.createTemp('fread_a_');
    dirB = await Directory.systemTemp.createTemp('fread_b_');
    a = await AppServices.bootstrap(dataRoot: dirA.path);
    b = await AppServices.bootstrap(dataRoot: dirB.path);
  });

  tearDown(() async {
    for (final dir in [dirA, dirB]) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  });

  Future<Book> importTxt(AppServices s, String fileName, String text) async {
    final bytes = Uint8List.fromList(utf8.encode(text));
    final parsed = await s.importer.parseBytes(bytes, fileName);
    final outcome = await s.library.importParsed(parsed, bytes);
    return outcome.book;
  }

  test('导出 JSON 包含要求的数据，不含书籍文件与正文', () async {
    final book = await importTxt(a, '测试书.txt', '第一章 开始\n内容一。\n第二章 继续\n内容二。');
    a.library.updateProgress(
      book.id,
      chapterIndex: 1,
      charOffset: 2,
      chapterProgress: 0.5,
      cfi: 'epubcfi(/6/2!/4/2/1:3)',
    );
    a.library.addBookmark(
      book.id,
      chapterIndex: 0,
      charOffset: 0,
      chapterTitle: '第一章 开始',
      snippet: '内容一。',
    );
    a.library.addNote(
      book.id,
      chapterIndex: 1,
      charOffset: 0,
      chapterTitle: '第二章 继续',
      selectedText: '内容二。',
      content: '笔记内容',
    );
    a.library.addReadingTime(book.id, 300);
    final group = a.library.addGroup('我的分组')!;
    await a.library.moveToGroup([book.id], group.id);
    await a.library.updateTags(book.id, ['玄幻']);
    a.settings.setThemeColor(0xFF3F8F6B);
    a.settings.updateReader(
      (r) => r.copyWith(fontSize: 24, lineHeight: 2.0, pageTurnMode: PageTurnMode.none),
    );
    await a.library.flush();
    await a.settings.flush();

    final json = a.backup.buildExportJson();
    final data = jsonDecode(json) as Map<String, dynamic>;
    expect(data['format'], 'fread-backup');
    expect(data['formatVersion'], 1);
    expect(data['books'], hasLength(1));
    final entry = (data['books'] as List).first as Map<String, dynamic>;
    expect(entry['title'], '测试书');
    expect(entry['progress']['chapterIndex'], 1);
    expect(entry['progress']['charOffset'], 2);
    expect(entry['progress']['cfi'], 'epubcfi(/6/2!/4/2/1:3)');
    expect(entry['bookmarks'], hasLength(1));
    expect(entry['notes'], hasLength(1));
    expect(entry['groupName'], '我的分组');
    expect(entry['readingSeconds'], 300);
    expect(entry['tags'], contains('玄幻'));
    expect(entry.containsKey('filePath'), isFalse);
    expect(entry.containsKey('contentFilePath'), isFalse);
    expect(json.contains('files/'), isFalse);
    expect(json.contains('blocks'), isFalse);
    expect(json.contains('plainText'), isFalse);
    expect(data['settings']['reader']['fontSize'], 24);
    expect(data['settings']['app']['themeColor'], 0xFF3F8F6B);
    expect(data['stats']['totalReadingSeconds'], 300);
  });

  test('跨设备导入：匹配进度/书签/笔记/分组/设置，未匹配保留并在导入同名书后恢复', () async {
    final bookA = await importTxt(a, '测试书.txt', '第一章 开始\n内容一。\n第二章 继续\n内容二。');
    final group = a.library.addGroup('系列')!;
    await a.library.moveToGroup([bookA.id], group.id);
    a.library.updateProgress(
      bookA.id,
      chapterIndex: 1,
      charOffset: 2,
      chapterProgress: 0.5,
      cfi: 'epubcfi(/6/2!/4/2/1:3)',
    );
    a.library.addReadingTime(bookA.id, 300);
    a.library.addBookmark(
      bookA.id,
      chapterIndex: 0,
      charOffset: 0,
      chapterTitle: '第一章 开始',
      snippet: '内容一。',
    );
    a.library.addNote(
      bookA.id,
      chapterIndex: 1,
      charOffset: 0,
      chapterTitle: '第二章 继续',
      selectedText: '内容二。',
      content: '这里写得不错',
    );
    await a.library.updateTags(bookA.id, ['仙侠']);

    final secondA = await importTxt(a, '第二本书.txt', '第一章 开始\n第二本的内容。');
    a.library.updateProgress(secondA.id, chapterIndex: 0, charOffset: 3, chapterProgress: 0.5);
    a.settings.setThemeMode(AppThemeMode.dark);
    await a.library.flush();
    await a.settings.flush();
    final export = a.backup.buildExportJson();

    final bookB = await importTxt(b, '测试书.txt', '第一章 开始\n内容一。\n第二章 继续\n内容二。');
    expect(bookB.lastReadAt, isNull);
    b.settings.setThemeMode(AppThemeMode.light);

    final summary = await b.backup.importFromJsonString(export, createBackupBefore: false);
    expect(summary.matchedBooks, 1);
    expect(summary.unmatchedCount, 1);
    expect(summary.unmatchedTitles, contains('《第二本书》'));
    final restored = b.library.byId(bookB.id)!;
    expect(restored.currentChapter, 1);
    expect(restored.currentOffset, 2);
    expect(restored.currentChapterProgress, 0.5);
    expect(restored.currentCfi, 'epubcfi(/6/2!/4/2/1:3)');
    expect(restored.bookmarks, hasLength(1));
    expect(restored.notes, hasLength(1));
    expect(restored.notes.first.content, '这里写得不错');
    expect(restored.readingSeconds, 300);
    expect(restored.tags, contains('仙侠'));
    expect(restored.groupId, isNotNull);
    expect(b.library.groupById(restored.groupId)?.name, '系列');
    expect(b.library.totalReadingSeconds, 300);
    expect(b.settings.app.themeMode, AppThemeMode.dark);
    expect(summary.settingsApplied, isTrue);

    // 未匹配的记录被保留；之后导入同名同作者的书时自动恢复
    expect(b.library.pendingRestores, hasLength(1));
    expect(b.library.pendingRestores.first.title, '第二本书');
    final secondBytes = Uint8List.fromList(utf8.encode('第一章 开始\n第二本的内容。'));
    final secondParsed = await b.importer.parseBytes(secondBytes, '第二本书.txt');
    final secondOutcome = await b.library.importParsed(secondParsed, secondBytes);
    expect(secondOutcome.restoredFromBackup, isTrue);
    expect(secondOutcome.book.currentOffset, 3);
    expect(b.library.pendingRestores, isEmpty);

    // 再次导入同一备份：匹配两本，书签/笔记不重复
    final summary2 = await b.backup.importFromJsonString(export, createBackupBefore: false);
    expect(summary2.matchedBooks, 2);
    expect(b.library.byId(bookB.id)!.bookmarks, hasLength(1));
    expect(b.library.byId(bookB.id)!.notes, hasLength(1));
    expect(b.library.pendingRestores, isEmpty);
  });

  test('无效备份文件抛出明确中文错误', () async {
    expect(
      () => a.backup.importFromJsonString('not json', createBackupBefore: false),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => a.backup.importFromJsonString('{"format":"other"}', createBackupBefore: false),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('不是本应用'))),
    );
    final v = jsonEncode({'format': 'fread-backup', 'formatVersion': 99, 'books': []});
    expect(
      () => a.backup.importFromJsonString(v, createBackupBefore: false),
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('更高版本'))),
    );
  });

  test('自动备份、清空数据后可恢复（未匹配的记录保留）', () async {
    final book = await importTxt(a, '测试书.txt', '第一章 开始\n内容一。');
    a.library.addBookmark(
      book.id,
      chapterIndex: 0,
      charOffset: 0,
      chapterTitle: '第一章 开始',
      snippet: '内容一。',
    );
    a.settings.setThemeColor(0xFFE8793A);
    await a.library.flush();
    await a.settings.flush();
    await a.backup.createAutoBackup('test');
    final autos = await a.backup.listAutoBackups();
    expect(autos, hasLength(1));

    await a.backup.clearAllData();
    expect(a.library.shelfBooks, isEmpty);
    expect(a.library.totalReadingSeconds, 0);
    expect(a.library.pendingRestores, isEmpty);
    expect(a.settings.app.themeColor, 0xFFE5483F);
    expect(await a.backup.listAutoBackups(), isNotEmpty);

    final summary = await a.backup.restoreLatestAutoBackup();
    expect(summary, isNotNull);
    expect(summary!.unmatchedCount, 1);
    expect(a.library.pendingRestores.first.title, '测试书');
    expect(a.library.pendingRestores.first.data['bookmarks'], hasLength(1));
    expect(a.settings.app.themeColor, 0xFFE8793A);
  });
}
