import 'dart:async';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../core/utils/ids.dart';
import '../models/backup.dart';
import '../models/book.dart';
import '../models/chapter.dart';
import 'app_paths.dart';
import 'import_service.dart';
import 'local_store.dart';

const Object _keepValue = Object();

/// 一次导入操作的结果。
class ImportOutcome {
  final Book book;
  final bool replaced;
  final bool restoredFromBackup;

  const ImportOutcome({
    required this.book,
    required this.replaced,
    required this.restoredFromBackup,
  });
}

/// 书库服务：书籍、分组、进度、书签、笔记、阅读时长都在这里统一管理与持久化。
class LibraryService extends ChangeNotifier {
  LibraryService({
    required this.paths,
    required this.store,
    required this.importService,
  });

  final AppPaths paths;
  final LocalStore store;
  final ImportService importService;

  final Map<String, Book> _books = {};
  final List<BookGroup> _groups = [];
  final List<PendingRestore> _pendingRestores = [];
  final Map<String, BookContent> _contentCache = {};
  int _totalReadingSeconds = 0;
  bool _loaded = false;

  Timer? _persistTimer;
  Future<void> _saveChain = Future.value();
  bool _dirty = false;

  bool get loaded => _loaded;
  int get totalReadingSeconds => _totalReadingSeconds;
  List<BookGroup> get groups => List.unmodifiable(
        _groups.toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
      );
  List<PendingRestore> get pendingRestores => List.unmodifiable(_pendingRestores);
  List<Book> get allBooks => _books.values.toList(growable: false);
  Book? byId(String id) => _books[id];
  BookGroup? groupById(String? id) {
    if (id == null) return null;
    for (final g in _groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// 书架上的书（已置顶优先，其次按最近阅读/添加时间排序）。
  List<Book> get shelfBooks {
    final list = _books.values.where((b) => b.onShelf).toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final at = a.lastReadAt ?? a.addedAt;
      final bt = b.lastReadAt ?? b.addedAt;
      final c = bt.compareTo(at);
      if (c != 0) return c;
      return a.title.compareTo(b.title);
    });
    return list;
  }

  /// 按分组筛选书架书籍；[groupId] 为 null 表示全部。
  List<Book> shelfBooksForGroup(String? groupId) {
    if (groupId == null) return shelfBooks;
    return shelfBooks.where((b) => b.groupId == groupId).toList(growable: false);
  }

  bool isGroupInUse(String groupId) => _books.values.any((b) => b.onShelf && b.groupId == groupId);

  // ---------------------------------------------------------------------------
  // 读取与持久化
  // ---------------------------------------------------------------------------

  Future<void> load() async {
    try {
      final data = await store.readJsonMap(AppPaths.libraryFile);
      if (data != null) {
        final rawBooks = data['books'];
        if (rawBooks is List) {
          for (final raw in rawBooks.whereType<Map>()) {
            final book = Book.fromJson(Map<String, dynamic>.from(raw));
            if (book.id.isNotEmpty) _books[book.id] = book;
          }
        }
        final rawGroups = data['groups'];
        if (rawGroups is List) {
          for (final raw in rawGroups.whereType<Map>()) {
            final group = BookGroup.fromJson(Map<String, dynamic>.from(raw));
            if (group.id.isNotEmpty) _groups.add(group);
          }
        }
        _totalReadingSeconds = (data['totalReadingSeconds'] as num?)?.toInt() ?? 0;
        final rawPending = data['pendingRestores'];
        if (rawPending is List) {
          for (final raw in rawPending.whereType<Map>()) {
            _pendingRestores.add(PendingRestore.fromJson(Map<String, dynamic>.from(raw)));
          }
        }
      }
    } on FormatException {
      // 书库数据损坏：把原文件另存一份，避免被后续保存直接覆盖，便于人工找回。
      try {
        final raw = await store.readBytes(AppPaths.libraryFile);
        if (raw != null) {
          final stamp = DateTime.now().millisecondsSinceEpoch;
          await store.writeBytes('backups/corrupted_library_$stamp.json', raw);
        }
      } catch (_) {}
      _books.clear();
      _groups.clear();
      _pendingRestores.clear();
      _totalReadingSeconds = 0;
    } catch (_) {
      // 其他读取异常（如权限问题）不阻止启动。
    }
    _loaded = true;
    notifyListeners();
  }

  Map<String, dynamic> _toJson() => {
        'version': 1,
        'books': _books.values.map((b) => b.toJson()).toList(growable: false),
        'groups': _groups.map((g) => g.toJson()).toList(growable: false),
        'totalReadingSeconds': _totalReadingSeconds,
        'pendingRestores': _pendingRestores.map((e) => e.toJson()).toList(growable: false),
      };

  void _persistSoon({bool immediate = false}) {
    _dirty = true;
    if (immediate) {
      _persistTimer?.cancel();
      _persistTimer = null;
      _flushPersist();
      return;
    }
    _persistTimer ??= Timer(const Duration(milliseconds: 800), () {
      _persistTimer = null;
      _flushPersist();
    });
  }

  Future<void> _flushPersist() {
    if (!_dirty) return _saveChain;
    _dirty = false;
    final snapshot = _toJson();
    _saveChain = _saveChain
        .then((_) => store.writeJson(AppPaths.libraryFile, snapshot))
        .catchError((Object _) {});
    return _saveChain;
  }

  /// 立即把所有未保存的改动写入磁盘（退出阅读、导入、删除等场景调用）。
  Future<void> flush() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    await _flushPersist();
    await _saveChain;
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // 内容读取与重复判断
  // ---------------------------------------------------------------------------

  /// 读取一本书的章节内容（带内存缓存）。
  Future<BookContent> loadContent(Book book) async {
    final cached = _contentCache[book.id];
    if (cached != null) return cached;
    final data = await store.readJsonMap(book.contentFilePath);
    if (data == null) {
      throw const FormatException('书籍内容文件丢失，请重新导入这本书。');
    }
    var content = BookContent.fromJson(data);
    if (book.type == BookType.epub &&
        content.parserVersion < BookContent.currentParserVersion) {
      content = await _upgradeEpubContent(book, content);
    }
    _contentCache[book.id] = content;
    return content;
  }

  /// 旧版本导入的 EPUB 内容升级：用当前解析器重新解析原始文件，
  /// 补上分卷信息、书内链接等新特性。只有在章节数量与标题完全一致时才替换，
  /// 这样阅读进度（章节索引 + 字符偏移）不会错位；否则保持原内容不变。
  Future<BookContent> _upgradeEpubContent(Book book, BookContent old) async {
    try {
      final bytes = await store.readBytes(book.filePath);
      if (bytes == null || bytes.isEmpty) return old;
      final parsed = await importService.parseBytes(
        bytes,
        'upgrade.epub',
        smartSplit: book.smartSplit,
      );
      final next = parsed.content;
      if (next.chapters.length != old.chapters.length) return old;
      for (var i = 0; i < old.chapters.length; i++) {
        if (next.chapters[i].title != old.chapters[i].title) return old;
      }
      for (final entry in parsed.images.entries) {
        await store.writeBytes(
          '${paths.bookImagesRel(book.id)}/${entry.key}',
          entry.value,
        );
      }
      await store.writeJson(book.contentFilePath, next.toJson());
      return next;
    } catch (_) {
      return old;
    }
  }

  /// 查找重复书籍：文件哈希一致，或书名/作者一致且字数相同（TXT）/同名同作者（EPUB）。
  Book? findDuplicate({
    required String fileHash,
    required String title,
    required String author,
    required BookType type,
    required int wordCount,
  }) {
    if (fileHash.isNotEmpty) {
      for (final b in _books.values) {
        if (b.fileHash == fileHash) return b;
      }
    }
    final key = backupMatchKey(title, author);
    for (final b in _books.values) {
      if (b.type != type) continue;
      if (backupMatchKey(b.title, b.author) != key) continue;
      if (type == BookType.epub || b.wordCount == wordCount) return b;
    }
    return null;
  }

  /// 按书名/作者查找可恢复的书（优先书架上的书）。
  Book? findBookForRestore(String title, String author) {
    final key = backupMatchKey(title, author);
    final matches = _books.values
        .where((b) => backupMatchKey(b.title, b.author) == key)
        .toList()
      ..sort((a, b) {
        if (a.onShelf != b.onShelf) return a.onShelf ? -1 : 1;
        return (b.lastReadAt ?? b.addedAt).compareTo(a.lastReadAt ?? a.addedAt);
      });
    return matches.isEmpty ? null : matches.first;
  }

  // ---------------------------------------------------------------------------
  // 导入 / 删除 / 恢复
  // ---------------------------------------------------------------------------

  /// 把解析结果写入书库（文件副本、章节内容、图片、封面），生成或更新书籍记录。
  Future<ImportOutcome> importParsed(
    ParsedBook parsed,
    Uint8List originalBytes, {
    String? replaceBookId,
  }) async {
    final existing = replaceBookId == null ? null : _books[replaceBookId];
    final id = replaceBookId ?? generateId('b');
    final ext = parsed.fileExtension;
    final filePath = paths.bookFileRel(id, ext);
    final contentFilePath = paths.bookContentRel(id);
    final coverPath = parsed.coverBytes != null
        ? paths.coverRel(id, parsed.coverExtension ?? 'jpg')
        : null;

    await store.writeBytes(filePath, originalBytes);
    // 重新导入时清空旧的章节与图片目录
    await store.deleteDirectory('books/$id');
    await store.writeJson(contentFilePath, parsed.content.toJson());
    for (final entry in parsed.images.entries) {
      await store.writeBytes('${paths.bookImagesRel(id)}/${entry.key}', entry.value);
    }
    if (parsed.coverBytes != null && coverPath != null) {
      await store.writeBytes(coverPath, parsed.coverBytes!);
    }
    if (existing != null) {
      if (existing.coverPath != null && existing.coverPath != coverPath) {
        await store.delete(existing.coverPath!);
      }
      if (existing.filePath != filePath) {
        await store.delete(existing.filePath);
      }
    }

    final totalChapters = parsed.content.chapterCount;
    final now = DateTime.now();
    var book = Book(
      id: id,
      title: parsed.title,
      author: parsed.author.isEmpty ? '佚名' : parsed.author,
      description: parsed.description,
      type: parsed.type,
      filePath: filePath,
      contentFilePath: contentFilePath,
      coverPath: coverPath,
      fileHash: sha256.convert(originalBytes).toString(),
      encoding: parsed.encoding,
      totalChapters: totalChapters,
      wordCount: parsed.wordCount,
      groupId: existing?.groupId,
      pinned: existing?.pinned ?? false,
      onShelf: true,
      smartSplit: parsed.smartSplit,
      addedAt: existing?.addedAt ?? now,
      lastReadAt: existing?.lastReadAt,
      currentChapter: existing == null
          ? 0
          : existing.currentChapter.clamp(0, totalChapters > 0 ? totalChapters - 1 : 0),
      currentOffset: existing?.currentOffset ?? 0,
      currentChapterProgress: existing?.currentChapterProgress ?? 0,
      readingSeconds: existing?.readingSeconds ?? 0,
      tags: existing?.tags ?? const [],
      bookmarks: existing?.bookmarks ?? const [],
      notes: existing?.notes ?? const [],
    );

    // 如果之前导入备份时有匹配不上的记录，现在自动恢复
    var restored = false;
    final key = backupMatchKey(book.title, book.author);
    final pendingIndex = _pendingRestores.indexWhere((e) => e.matchKey == key);
    if (pendingIndex >= 0) {
      final pending = _pendingRestores.removeAt(pendingIndex);
      book = applyBackupEntryToBook(
        book,
        pending.data,
        resolveGroupId: (name) => _ensureGroupByNameInternal(name).id,
      );
      restored = true;
    }

    _books[id] = book;
    _contentCache.remove(id);
    notifyListeners();
    _persistSoon(immediate: true);
    return ImportOutcome(book: book, replaced: existing != null, restoredFromBackup: restored);
  }

  /// 仅从书架移除（保留本地文件、章节、进度等数据）。
  Future<void> removeFromShelf(Iterable<String> ids) async {
    var changed = false;
    for (final id in ids) {
      final b = _books[id];
      if (b == null || !b.onShelf) continue;
      _books[id] = b.copyWith(onShelf: false);
      changed = true;
    }
    if (!changed) return;
    notifyListeners();
    await flush();
  }

  /// 从「仅移除」状态恢复到书架；返回是否成功（文件是否仍在）。
  Future<bool> restoreToShelf(String id) async {
    final b = _books[id];
    if (b == null) return false;
    final hasFile = await store.exists(b.filePath);
    final hasContent = await store.exists(b.contentFilePath);
    if (!hasFile || !hasContent) return false;
    _books[id] = b.copyWith(onShelf: true);
    notifyListeners();
    await flush();
    return true;
  }

  /// 删除书籍：销毁本地文件与所有数据，或仅从书架移除。
  Future<void> deleteBooks(Iterable<String> ids, {required bool deleteLocalFiles}) async {
    for (final id in ids.toList(growable: false)) {
      final b = _books[id];
      if (b == null) continue;
      if (deleteLocalFiles) {
        await paths.deleteBookData(id, b.coverPath);
        _books.remove(id);
        _contentCache.remove(id);
      } else {
        _books[id] = b.copyWith(onShelf: false);
      }
    }
    notifyListeners();
    await flush();
  }

  /// 清空所有书库数据（书籍文件、章节、封面、进度、书签笔记、分组、备份待匹配记录）。
  /// 自动备份文件保留在 backups 目录，供「恢复上次备份」使用。
  Future<void> clearAllData() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    _dirty = false;
    _books.clear();
    _groups.clear();
    _pendingRestores.clear();
    _contentCache.clear();
    _totalReadingSeconds = 0;
    await _saveChain;
    for (final dir in ['books', 'files', 'covers']) {
      await store.deleteDirectory(dir);
    }
    await store.writeJson(AppPaths.libraryFile, _toJson());
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 封面 / 标签
  // ---------------------------------------------------------------------------

  /// 更换封面（TXT 手动更换封面时调用）。
  Future<void> updateCover(String bookId, Uint8List bytes, String ext) async {
    final b = _books[bookId];
    if (b == null) return;
    final normalizedExt = ext.toLowerCase().replaceFirst('.', '');
    final newPath = paths.coverRel(bookId, normalizedExt);
    await store.writeBytes(newPath, bytes);
    if (b.coverPath != null && b.coverPath != newPath) {
      await store.delete(b.coverPath!);
    }
    _books[bookId] = b.copyWith(coverPath: newPath);
    notifyListeners();
    await flush();
  }

  Future<void> updateTags(String bookId, List<String> tags) async {
    final b = _books[bookId];
    if (b == null) return;
    final cleaned = <String>[];
    for (final tag in tags) {
      final t = tag.trim();
      if (t.isNotEmpty && !cleaned.contains(t)) cleaned.add(t);
    }
    _books[bookId] = b.copyWith(tags: cleaned);
    notifyListeners();
    await flush();
  }

  // ---------------------------------------------------------------------------
  // 分组 / 置顶
  // ---------------------------------------------------------------------------

  BookGroup _ensureGroupByNameInternal(String name) {
    final trimmed = name.trim();
    for (final g in _groups) {
      if (g.name == trimmed) return g;
    }
    final group = BookGroup(id: generateId('g'), name: trimmed, createdAt: DateTime.now());
    _groups.add(group);
    return group;
  }

  /// 按名称获取分组，不存在则新建。
  BookGroup ensureGroupByName(String name) {
    final trimmed = name.trim();
    for (final g in _groups) {
      if (g.name == trimmed) return g;
    }
    final group = _ensureGroupByNameInternal(trimmed);
    notifyListeners();
    _persistSoon();
    return group;
  }

  /// 新建分组；名称重复时返回 null。
  BookGroup? addGroup(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    if (_groups.any((g) => g.name == trimmed)) return null;
    final group = BookGroup(id: generateId('g'), name: trimmed, createdAt: DateTime.now());
    _groups.add(group);
    notifyListeners();
    _persistSoon(immediate: true);
    return group;
  }

  /// 重命名分组；名称重复返回 false。
  bool renameGroup(String id, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return false;
    if (_groups.any((g) => g.id != id && g.name == trimmed)) return false;
    final index = _groups.indexWhere((g) => g.id == id);
    if (index < 0) return false;
    _groups[index] = _groups[index].copyWith(name: trimmed);
    notifyListeners();
    _persistSoon(immediate: true);
    return true;
  }

  /// 删除分组：组内书籍变为未分组，不删除书籍。
  Future<void> deleteGroup(String id) async {
    _groups.removeWhere((g) => g.id == id);
    for (final b in _books.values.toList(growable: false)) {
      if (b.groupId == id) {
        _books[b.id] = b.copyWith(groupId: null);
      }
    }
    notifyListeners();
    await flush();
  }

  Future<void> setPinned(Iterable<String> ids, bool pinned) async {
    var changed = false;
    for (final id in ids) {
      final b = _books[id];
      if (b == null || b.pinned == pinned) continue;
      _books[id] = b.copyWith(pinned: pinned);
      changed = true;
    }
    if (!changed) return;
    notifyListeners();
    await flush();
  }

  Future<void> moveToGroup(Iterable<String> ids, String? groupId) async {
    if (groupId != null && !_groups.any((g) => g.id == groupId)) return;
    var changed = false;
    for (final id in ids) {
      final b = _books[id];
      if (b == null || b.groupId == groupId) continue;
      _books[id] = b.copyWith(groupId: groupId);
      changed = true;
    }
    if (!changed) return;
    notifyListeners();
    await flush();
  }

  // ---------------------------------------------------------------------------
  // 阅读进度 / 时长 / 书签 / 笔记
  // ---------------------------------------------------------------------------

  void updateProgress(
    String bookId, {
    required int chapterIndex,
    required int charOffset,
    required double chapterProgress,
    DateTime? readAt,
    bool persistNow = false,
    Object? cfi = _keepValue,
  }) {
    final b = _books[bookId];
    if (b == null) return;
    final maxChapter = b.totalChapters > 0 ? b.totalChapters - 1 : 0;
    final clampedChapter = chapterIndex.clamp(0, maxChapter);
    final nextCfi = identical(cfi, _keepValue) ? b.currentCfi : cfi;
    _books[bookId] = b.copyWith(
      currentChapter: clampedChapter,
      currentOffset: charOffset < 0 ? 0 : charOffset,
      currentChapterProgress: chapterProgress.clamp(0.0, 1.0),
      lastReadAt: readAt ?? DateTime.now(),
      currentCfi: nextCfi,
    );
    notifyListeners();
    _persistSoon(immediate: persistNow);
  }

  void addReadingTime(String bookId, int seconds) {
    if (seconds <= 0) return;
    final b = _books[bookId];
    if (b == null) return;
    _books[bookId] = b.copyWith(readingSeconds: b.readingSeconds + seconds);
    _totalReadingSeconds += seconds;
    notifyListeners();
    _persistSoon();
  }

  Bookmark? addBookmark(
    String bookId, {
    required int chapterIndex,
    required int charOffset,
    required String chapterTitle,
    required String snippet,
  }) {
    final b = _books[bookId];
    if (b == null) return null;
    final bookmark = Bookmark(
      id: generateId('bm'),
      chapterIndex: chapterIndex,
      charOffset: charOffset,
      chapterTitle: chapterTitle,
      snippet: snippet,
      createdAt: DateTime.now(),
    );
    _books[bookId] = b.copyWith(bookmarks: [...b.bookmarks, bookmark]);
    notifyListeners();
    _persistSoon(immediate: true);
    return bookmark;
  }

  void removeBookmark(String bookId, String bookmarkId) {
    final b = _books[bookId];
    if (b == null) return;
    _books[bookId] = b.copyWith(
      bookmarks: b.bookmarks.where((x) => x.id != bookmarkId).toList(growable: false),
    );
    notifyListeners();
    _persistSoon(immediate: true);
  }

  Note? addNote(
    String bookId, {
    required int chapterIndex,
    required int charOffset,
    required String chapterTitle,
    required String selectedText,
    required String content,
  }) {
    final b = _books[bookId];
    if (b == null) return null;
    final note = Note(
      id: generateId('note'),
      chapterIndex: chapterIndex,
      charOffset: charOffset,
      chapterTitle: chapterTitle,
      selectedText: selectedText,
      content: content,
      createdAt: DateTime.now(),
    );
    _books[bookId] = b.copyWith(notes: [...b.notes, note]);
    notifyListeners();
    _persistSoon(immediate: true);
    return note;
  }

  void removeNote(String bookId, String noteId) {
    final b = _books[bookId];
    if (b == null) return;
    _books[bookId] = b.copyWith(
      notes: b.notes.where((x) => x.id != noteId).toList(growable: false),
    );
    notifyListeners();
    _persistSoon(immediate: true);
  }

  ParagraphComment? addParagraphComment(
    String bookId, {
    required int chapterIndex,
    required int charOffset,
    required String chapterTitle,
    required String paragraphText,
    required String content,
  }) {
    final b = _books[bookId];
    if (b == null) return null;
    final comment = ParagraphComment(
      id: generateId('pc'),
      chapterIndex: chapterIndex,
      charOffset: charOffset,
      chapterTitle: chapterTitle,
      paragraphText: paragraphText,
      content: content,
      createdAt: DateTime.now(),
    );
    _books[bookId] = b.copyWith(
      paragraphComments: [...b.paragraphComments, comment],
    );
    notifyListeners();
    _persistSoon(immediate: true);
    return comment;
  }

  void removeParagraphComment(String bookId, String commentId) {
    final b = _books[bookId];
    if (b == null) return;
    _books[bookId] = b.copyWith(
      paragraphComments:
          b.paragraphComments.where((x) => x.id != commentId).toList(growable: false),
    );
    notifyListeners();
    _persistSoon(immediate: true);
  }

  // ---------------------------------------------------------------------------
  // 供备份服务使用的接口
  // ---------------------------------------------------------------------------

  void setTotalReadingSeconds(int seconds) {
    _totalReadingSeconds = seconds < 0 ? 0 : seconds;
    notifyListeners();
    _persistSoon();
  }

  void addPendingRestore(PendingRestore pending) {
    _pendingRestores.removeWhere((e) => e.matchKey == pending.matchKey);
    _pendingRestores.add(pending);
    notifyListeners();
    _persistSoon();
  }

  /// 备份恢复时用合并后的书籍替换本地记录。
  void applyBackupBook(Book book) {
    _books[book.id] = book;
    notifyListeners();
    _persistSoon();
  }

  /// 供外部在文件丢失时检查。
  Future<bool> bookFilesExist(Book book) async {
    return await store.exists(book.filePath) && await store.exists(book.contentFilePath);
  }
}
