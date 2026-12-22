/// 书籍格式。
enum BookType { txt, epub }

BookType bookTypeFromString(String? value) {
  return value == 'epub' ? BookType.epub : BookType.txt;
}

DateTime? _parseDate(Object? value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}

/// 书签（记录章节与章内字符偏移）。
class Bookmark {
  final String id;
  final int chapterIndex;
  final int charOffset;
  final String chapterTitle;
  final String snippet;
  final DateTime createdAt;

  const Bookmark({
    required this.id,
    required this.chapterIndex,
    required this.charOffset,
    required this.chapterTitle,
    required this.snippet,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'chapterIndex': chapterIndex,
        'charOffset': charOffset,
        'chapterTitle': chapterTitle,
        'snippet': snippet,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Bookmark.fromJson(Map<String, dynamic> json) => Bookmark(
        id: json['id'] as String? ?? '',
        chapterIndex: (json['chapterIndex'] as num?)?.toInt() ?? 0,
        charOffset: (json['charOffset'] as num?)?.toInt() ?? 0,
        chapterTitle: json['chapterTitle'] as String? ?? '',
        snippet: json['snippet'] as String? ?? '',
        createdAt: _parseDate(json['createdAt']) ?? DateTime.now(),
      );
}

/// 笔记（选中文字 + 自己的内容）。
class Note {
  final String id;
  final int chapterIndex;
  final int charOffset;
  final String chapterTitle;
  final String selectedText;
  final String content;
  final DateTime createdAt;

  const Note({
    required this.id,
    required this.chapterIndex,
    required this.charOffset,
    required this.chapterTitle,
    required this.selectedText,
    required this.content,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'chapterIndex': chapterIndex,
        'charOffset': charOffset,
        'chapterTitle': chapterTitle,
        'selectedText': selectedText,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Note.fromJson(Map<String, dynamic> json) => Note(
        id: json['id'] as String? ?? '',
        chapterIndex: (json['chapterIndex'] as num?)?.toInt() ?? 0,
        charOffset: (json['charOffset'] as num?)?.toInt() ?? 0,
        chapterTitle: json['chapterTitle'] as String? ?? '',
        selectedText: json['selectedText'] as String? ?? '',
        content: json['content'] as String? ?? '',
        createdAt: _parseDate(json['createdAt']) ?? DateTime.now(),
      );
}

/// 段评：针对某一整段正文写下的评价/随感。
class ParagraphComment {
  final String id;
  final int chapterIndex;
  final int charOffset;
  final String chapterTitle;

  /// 被评价的段落原文。
  final String paragraphText;
  final String content;
  final DateTime createdAt;

  const ParagraphComment({
    required this.id,
    required this.chapterIndex,
    required this.charOffset,
    required this.chapterTitle,
    required this.paragraphText,
    required this.content,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'chapterIndex': chapterIndex,
        'charOffset': charOffset,
        'chapterTitle': chapterTitle,
        'paragraphText': paragraphText,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ParagraphComment.fromJson(Map<String, dynamic> json) => ParagraphComment(
        id: json['id'] as String? ?? '',
        chapterIndex: (json['chapterIndex'] as num?)?.toInt() ?? 0,
        charOffset: (json['charOffset'] as num?)?.toInt() ?? 0,
        chapterTitle: json['chapterTitle'] as String? ?? '',
        paragraphText: json['paragraphText'] as String? ?? '',
        content: json['content'] as String? ?? '',
        createdAt: _parseDate(json['createdAt']) ?? DateTime.now(),
      );
}

/// 书架分组。
class BookGroup {
  final String id;
  final String name;
  final DateTime createdAt;

  const BookGroup({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  BookGroup copyWith({String? name}) =>
      BookGroup(id: id, name: name ?? this.name, createdAt: createdAt);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory BookGroup.fromJson(Map<String, dynamic> json) => BookGroup(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '未命名分组',
        createdAt: _parseDate(json['createdAt']) ?? DateTime.now(),
      );
}

const Object _unset = Object();

/// 书籍元数据 + 阅读进度 + 书签笔记。
class Book {
  final String id;
  final String title;
  final String author;
  final String description;
  final BookType type;

  /// 原始文件副本的路径（相对于应用数据目录），例如 `files/<id>.txt`。
  final String filePath;

  /// 章节内容文件路径（相对于应用数据目录）。
  final String contentFilePath;

  /// 封面路径（相对于应用数据目录）；null 表示使用统一默认封面。
  final String? coverPath;

  /// 导入文件的 SHA-256，用于重复导入判断。
  final String fileHash;

  /// TXT 自动识别出的编码（EPUB 为 null）。
  final String? encoding;

  final int totalChapters;
  final int wordCount;

  /// 分组 id；null 表示未分组。
  final String? groupId;
  final bool pinned;

  /// 是否在书架上；false 表示「仅从书架移除」但保留了本地文件和阅读数据。
  final bool onShelf;

  /// EPUB 无目录时是否启用了智能识别（或 TXT 自动分段提示）。
  final bool smartSplit;

  final DateTime addedAt;
  final DateTime? lastReadAt;

  /// 当前章节（从 0 开始）与章内字符偏移。
  final int currentChapter;
  final int currentOffset;

  /// EPUB 当前阅读位置的标准 CFI（可选；用于跨阅读系统定位）。
  final String? currentCfi;

  /// 当前章内阅读进度（0~1），用于精确显示整本书进度。
  final double currentChapterProgress;

  /// 本书累计阅读时长（秒）。
  final int readingSeconds;

  final List<String> tags;
  final List<Bookmark> bookmarks;
  final List<Note> notes;
  final List<ParagraphComment> paragraphComments;

  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.description,
    required this.type,
    required this.filePath,
    required this.contentFilePath,
    this.coverPath,
    required this.fileHash,
    this.encoding,
    required this.totalChapters,
    required this.wordCount,
    this.groupId,
    this.pinned = false,
    this.onShelf = true,
    this.smartSplit = false,
    required this.addedAt,
    this.lastReadAt,
    this.currentChapter = 0,
    this.currentOffset = 0,
    this.currentCfi,
    this.currentChapterProgress = 0,
    this.readingSeconds = 0,
    this.tags = const [],
    this.bookmarks = const [],
    this.notes = const [],
    this.paragraphComments = const [],
  });

  /// 是否已经开始阅读。
  bool get started =>
      lastReadAt != null ||
      currentChapter > 0 ||
      currentOffset > 0 ||
      currentChapterProgress > 0;

  /// 读到第几章（从 1 开始）。
  int get currentChapterNumber => totalChapters == 0 ? 0 : currentChapter + 1;

  /// 还剩几章。
  int get remainingChapters {
    if (totalChapters == 0) return 0;
    final remaining = totalChapters - currentChapter - 1;
    return remaining < 0 ? 0 : remaining;
  }

  /// 整本书阅读进度（0~1）。
  double get progress {
    if (totalChapters <= 0) return 0;
    final within = currentChapterProgress.clamp(0.0, 1.0);
    return ((currentChapter + within) / totalChapters).clamp(0.0, 1.0);
  }

  String? get group => groupId;

  /// 书架卡片上的进度文案。
  String get shelfProgressText {
    if (totalChapters == 0) return '暂无章节';
    if (!started) return '未开始 · 共 $totalChapters 章';
    return '读到第 $currentChapterNumber 章 · 还剩 $remainingChapters 章';
  }

  Book copyWith({
    String? title,
    String? author,
    String? description,
    BookType? type,
    String? filePath,
    String? contentFilePath,
    Object? coverPath = _unset,
    String? fileHash,
    Object? encoding = _unset,
    int? totalChapters,
    int? wordCount,
    Object? groupId = _unset,
    bool? pinned,
    bool? onShelf,
    bool? smartSplit,
    DateTime? addedAt,
    Object? lastReadAt = _unset,
    int? currentChapter,
    int? currentOffset,
    Object? currentCfi = _unset,
    double? currentChapterProgress,
    int? readingSeconds,
    List<String>? tags,
    List<Bookmark>? bookmarks,
    List<Note>? notes,
    List<ParagraphComment>? paragraphComments,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      description: description ?? this.description,
      type: type ?? this.type,
      filePath: filePath ?? this.filePath,
      contentFilePath: contentFilePath ?? this.contentFilePath,
      coverPath: identical(coverPath, _unset) ? this.coverPath : coverPath as String?,
      fileHash: fileHash ?? this.fileHash,
      encoding: identical(encoding, _unset) ? this.encoding : encoding as String?,
      totalChapters: totalChapters ?? this.totalChapters,
      wordCount: wordCount ?? this.wordCount,
      groupId: identical(groupId, _unset) ? this.groupId : groupId as String?,
      pinned: pinned ?? this.pinned,
      onShelf: onShelf ?? this.onShelf,
      smartSplit: smartSplit ?? this.smartSplit,
      addedAt: addedAt ?? this.addedAt,
      lastReadAt:
          identical(lastReadAt, _unset) ? this.lastReadAt : lastReadAt as DateTime?,
      currentChapter: currentChapter ?? this.currentChapter,
      currentOffset: currentOffset ?? this.currentOffset,
      currentCfi:
          identical(currentCfi, _unset) ? this.currentCfi : currentCfi as String?,
      currentChapterProgress:
          currentChapterProgress ?? this.currentChapterProgress,
      readingSeconds: readingSeconds ?? this.readingSeconds,
      tags: tags ?? this.tags,
      bookmarks: bookmarks ?? this.bookmarks,
      notes: notes ?? this.notes,
      paragraphComments: paragraphComments ?? this.paragraphComments,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'description': description,
        'type': type.name,
        'filePath': filePath,
        'contentFilePath': contentFilePath,
        if (coverPath != null) 'coverPath': coverPath,
        'fileHash': fileHash,
        if (encoding != null) 'encoding': encoding,
        'totalChapters': totalChapters,
        'wordCount': wordCount,
        if (groupId != null) 'groupId': groupId,
        'pinned': pinned,
        'onShelf': onShelf,
        'smartSplit': smartSplit,
        'addedAt': addedAt.toIso8601String(),
        if (lastReadAt != null) 'lastReadAt': lastReadAt!.toIso8601String(),
        'currentChapter': currentChapter,
        'currentOffset': currentOffset,
        if (currentCfi != null) 'currentCfi': currentCfi,
        'currentChapterProgress': currentChapterProgress,
        'readingSeconds': readingSeconds,
        'tags': tags,
        'bookmarks': bookmarks.map((b) => b.toJson()).toList(growable: false),
        'notes': notes.map((n) => n.toJson()).toList(growable: false),
        'paragraphComments':
            paragraphComments.map((c) => c.toJson()).toList(growable: false),
      };

  factory Book.fromJson(Map<String, dynamic> json) {
    return Book(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '未命名',
      author: json['author'] as String? ?? '',
      description: json['description'] as String? ?? '',
      type: bookTypeFromString(json['type'] as String?),
      filePath: json['filePath'] as String? ?? '',
      contentFilePath: json['contentFilePath'] as String? ?? '',
      coverPath: json['coverPath'] as String?,
      fileHash: json['fileHash'] as String? ?? '',
      encoding: json['encoding'] as String?,
      totalChapters: (json['totalChapters'] as num?)?.toInt() ?? 0,
      wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
      groupId: json['groupId'] as String?,
      pinned: json['pinned'] == true,
      onShelf: json['onShelf'] != false,
      smartSplit: json['smartSplit'] == true,
      addedAt: _parseDate(json['addedAt']) ?? DateTime.now(),
      lastReadAt: _parseDate(json['lastReadAt']),
      currentChapter: (json['currentChapter'] as num?)?.toInt() ?? 0,
      currentOffset: (json['currentOffset'] as num?)?.toInt() ?? 0,
      currentCfi: json['currentCfi'] as String?,
      currentChapterProgress:
          (json['currentChapterProgress'] as num?)?.toDouble() ?? 0,
      readingSeconds: (json['readingSeconds'] as num?)?.toInt() ?? 0,
      tags: ((json['tags'] as List?) ?? const [])
          .whereType<String>()
          .toList(growable: false),
      bookmarks: ((json['bookmarks'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => Bookmark.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      notes: ((json['notes'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => Note.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      paragraphComments: ((json['paragraphComments'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => ParagraphComment.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
    );
  }
}
