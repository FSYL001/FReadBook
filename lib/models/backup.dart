import 'book.dart';

/// 备份里暂时匹配不到本地书籍的记录。
/// 以后导入同名同作者的书时，会自动把进度、书签、笔记等恢复上去。
class PendingRestore {
  final String title;
  final String author;
  final Map<String, dynamic> data;
  final DateTime savedAt;

  const PendingRestore({
    required this.title,
    required this.author,
    required this.data,
    required this.savedAt,
  });

  String get matchKey => backupMatchKey(title, author);

  Map<String, dynamic> toJson() => {
        'title': title,
        'author': author,
        'data': data,
        'savedAt': savedAt.toIso8601String(),
      };

  factory PendingRestore.fromJson(Map<String, dynamic> json) {
    final title = json['title'] as String? ?? '';
    final author = json['author'] as String? ?? '';
    final data = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : <String, dynamic>{};
    final savedAt = DateTime.tryParse(json['savedAt'] as String? ?? '') ?? DateTime.now();
    return PendingRestore(
      title: title,
      author: author,
      data: data,
      savedAt: savedAt,
    );
  }
}

/// 标题 + 作者的匹配键（忽略大小写与首尾空白）。
String backupMatchKey(String title, String author) =>
    '${title.trim().toLowerCase()}|${author.trim().toLowerCase()}';

DateTime? _dateFrom(Object? value) {
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}

/// 把一本书导出为备份条目（不包含书籍文件本体、封面等）。
Map<String, dynamic> exportBookEntry(Book book, {String? groupName}) {
  return {
    'title': book.title,
    'author': book.author,
    'type': book.type.name,
    'totalChapters': book.totalChapters,
    'wordCount': book.wordCount,
    'progress': {
      'chapterIndex': book.currentChapter,
      'charOffset': book.currentOffset,
      'chapterProgress': book.currentChapterProgress,
      if (book.currentCfi != null) 'cfi': book.currentCfi,
      'lastReadAt': book.lastReadAt?.toIso8601String(),
    },
    'readingSeconds': book.readingSeconds,
    'pinned': book.pinned,
    'onShelf': book.onShelf,
    if (groupName != null) 'groupName': groupName,
    'tags': book.tags,
    'addedAt': book.addedAt.toIso8601String(),
    'bookmarks': book.bookmarks.map((b) => b.toJson()).toList(growable: false),
    'notes': book.notes.map((n) => n.toJson()).toList(growable: false),
    'paragraphComments':
        book.paragraphComments.map((c) => c.toJson()).toList(growable: false),
  };
}

/// 把备份条目里的数据合并到本地书籍：恢复进度、阅读时长、书签、笔记、标签、分组。
///
/// [resolveGroupId]：按分组名找到/创建本地分组 id；返回 null 时保留本地原分组。
Book applyBackupEntryToBook(
  Book book,
  Map<String, dynamic> entry, {
  required String? Function(String groupName) resolveGroupId,
}) {
  var chapter = book.currentChapter;
  var offset = book.currentOffset;
  var chapterProgress = book.currentChapterProgress;
  var cfi = book.currentCfi;
  DateTime? lastReadAt = book.lastReadAt;

  final progress = entry['progress'];
  if (progress is Map) {
    final maxChapter = book.totalChapters > 0 ? book.totalChapters - 1 : 0;
    final rawChapter = (progress['chapterIndex'] as num?)?.toInt();
    if (rawChapter != null) chapter = rawChapter.clamp(0, maxChapter);
    final rawOffset = (progress['charOffset'] as num?)?.toInt();
    if (rawOffset != null) offset = rawOffset < 0 ? 0 : rawOffset;
    final rawProgress = (progress['chapterProgress'] as num?)?.toDouble();
    if (rawProgress != null) chapterProgress = rawProgress.clamp(0.0, 1.0);
    final parsedLast = _dateFrom(progress['lastReadAt']);
    if (parsedLast != null) lastReadAt = parsedLast;
    final rawCfi = progress['cfi'];
    if (rawCfi is String && rawCfi.trim().isNotEmpty) cfi = rawCfi.trim();
  }

  var readingSeconds = book.readingSeconds;
  final rawSeconds = (entry['readingSeconds'] as num?)?.toInt();
  if (rawSeconds != null && rawSeconds >= 0) readingSeconds = rawSeconds;

  var pinned = book.pinned;
  if (entry['pinned'] is bool) pinned = entry['pinned'] as bool;

  final tags = <String>[...book.tags];
  final rawTags = entry['tags'];
  if (rawTags is List) {
    for (final t in rawTags.whereType<String>()) {
      if (t.trim().isNotEmpty && !tags.contains(t)) tags.add(t);
    }
  }

  // 书签合并：按 id 去重，本地已有则跳过
  final bookmarks = <Bookmark>[...book.bookmarks];
  final existingBookmarkIds = bookmarks.map((b) => b.id).toSet();
  final rawBookmarks = entry['bookmarks'];
  if (rawBookmarks is List) {
    for (final raw in rawBookmarks.whereType<Map>()) {
      final b = Bookmark.fromJson(Map<String, dynamic>.from(raw));
      if (b.id.isNotEmpty && !existingBookmarkIds.contains(b.id)) {
        bookmarks.add(b);
        existingBookmarkIds.add(b.id);
      }
    }
  }

  // 笔记合并：按 id 去重
  final notes = <Note>[...book.notes];
  final existingNoteIds = notes.map((n) => n.id).toSet();
  final rawNotes = entry['notes'];
  if (rawNotes is List) {
    for (final raw in rawNotes.whereType<Map>()) {
      final n = Note.fromJson(Map<String, dynamic>.from(raw));
      if (n.id.isNotEmpty && !existingNoteIds.contains(n.id)) {
        notes.add(n);
        existingNoteIds.add(n.id);
      }
    }
  }

  // 段评合并：按 id 去重
  final paragraphComments = <ParagraphComment>[...book.paragraphComments];
  final existingCommentIds = paragraphComments.map((c) => c.id).toSet();
  final rawComments = entry['paragraphComments'];
  if (rawComments is List) {
    for (final raw in rawComments.whereType<Map>()) {
      final c = ParagraphComment.fromJson(Map<String, dynamic>.from(raw));
      if (c.id.isNotEmpty && !existingCommentIds.contains(c.id)) {
        paragraphComments.add(c);
        existingCommentIds.add(c.id);
      }
    }
  }

  String? groupId = book.groupId;
  final rawGroupName = entry['groupName'];
  if (rawGroupName is String && rawGroupName.trim().isNotEmpty) {
    final resolved = resolveGroupId(rawGroupName.trim());
    if (resolved != null) groupId = resolved;
  }

  return book.copyWith(
    currentChapter: chapter,
    currentOffset: offset,
    currentChapterProgress: chapterProgress,
    currentCfi: cfi,
    lastReadAt: lastReadAt,
    readingSeconds: readingSeconds,
    pinned: pinned,
    tags: tags,
    bookmarks: bookmarks,
    notes: notes,
    paragraphComments: paragraphComments,
    groupId: groupId,
  );
}
