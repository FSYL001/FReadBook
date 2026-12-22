/// 章节内容模型：同时支持 TXT 的纯段落和 EPUB 的富文本段落（图片、粗体、斜体、引用、标题）。
library;

/// 段落类型。
enum BlockKind { paragraph, heading, quote, image, divider, listItem }

BlockKind _blockKindFromName(String name) {
  return BlockKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => BlockKind.paragraph,
  );
}

/// 行内片段：一段文字或一张图片。
class InlineRun {
  /// 文本内容（图片片段为 null）。
  final String? text;

  /// 图片文件名（保存在本书内容目录的 `images` 子目录下）。
  final String? image;

  final bool bold;
  final bool italic;

  /// 图片原始宽高（用于分页时计算高度；未知为 null）。
  final int? imageWidth;
  final int? imageHeight;

  /// EPUB 内部链接解析后的目标章节与章内字符偏移。
  final int? linkChapter;
  final int? linkOffset;

  /// 解析阶段的临时链接目标：压缩包内文档路径与片段（不持久化）。
  final String? linkPath;
  final String? linkFragment;

  const InlineRun({
    this.text,
    this.image,
    this.bold = false,
    this.italic = false,
    this.imageWidth,
    this.imageHeight,
    this.linkChapter,
    this.linkOffset,
    this.linkPath,
    this.linkFragment,
  });

  const InlineRun.text(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.linkChapter,
    this.linkOffset,
    this.linkPath,
    this.linkFragment,
  })
      : image = null,
        imageWidth = null,
        imageHeight = null;

  const InlineRun.image(this.image, {this.imageWidth, this.imageHeight})
      : text = null,
        bold = false,
        italic = false,
        linkChapter = null,
        linkOffset = null,
        linkPath = null,
        linkFragment = null;

  bool get isImage => image != null;
  bool get isLink => linkChapter != null;

  String get plainText => text ?? '';

  InlineRun copyWith({
    String? text,
    String? image,
    bool? bold,
    bool? italic,
    int? imageWidth,
    int? imageHeight,
    int? linkChapter,
    int? linkOffset,
    String? linkPath,
    String? linkFragment,
  }) {
    return InlineRun(
      text: text ?? this.text,
      image: image ?? this.image,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      imageWidth: imageWidth ?? this.imageWidth,
      imageHeight: imageHeight ?? this.imageHeight,
      linkChapter: linkChapter ?? this.linkChapter,
      linkOffset: linkOffset ?? this.linkOffset,
      linkPath: linkPath ?? this.linkPath,
      linkFragment: linkFragment ?? this.linkFragment,
    );
  }

  Map<String, dynamic> toJson() {
    if (isImage) {
      return {
        'image': image,
        if (imageWidth != null) 'iw': imageWidth,
        if (imageHeight != null) 'ih': imageHeight,
      };
    }
    return {
      'text': text ?? '',
      if (bold) 'bold': true,
      if (italic) 'italic': true,
      if (linkChapter != null) 'linkChapter': linkChapter,
      if (linkChapter != null) 'linkOffset': linkOffset ?? 0,
    };
  }

  factory InlineRun.fromJson(Map<String, dynamic> json) {
    final img = json['image'] as String?;
    if (img != null) {
      return InlineRun.image(
        img,
        imageWidth: (json['iw'] as num?)?.toInt(),
        imageHeight: (json['ih'] as num?)?.toInt(),
      );
    }
    return InlineRun.text(
      json['text'] as String? ?? '',
      bold: json['bold'] == true,
      italic: json['italic'] == true,
      linkChapter: (json['linkChapter'] as num?)?.toInt(),
      linkOffset: (json['linkOffset'] as num?)?.toInt(),
    );
  }
}

/// 一个段落/标题/引用/图片等块级元素。
class ContentBlock {
  final BlockKind kind;
  final List<InlineRun> runs;

  /// 标题层级（1~6）或列表层级。
  final int level;

  /// 有序列表标记。
  final bool ordered;

  /// 原文锚点 id（用于 EPUB 按目录片段拆分章节）。
  final String? anchor;

  /// 是否首行缩进两字（用于正文段落）。
  final bool firstLineIndent;

  ContentBlock({
    required this.kind,
    required List<InlineRun> runs,
    this.level = 1,
    this.ordered = false,
    this.anchor,
    this.firstLineIndent = false,
  }) : runs = List.unmodifiable(runs);

  factory ContentBlock.text(
    String text, {
    BlockKind kind = BlockKind.paragraph,
    int level = 1,
    bool firstLineIndent = false,
    String? anchor,
  }) {
    return ContentBlock(
      kind: kind,
      runs: [InlineRun.text(text)],
      level: level,
      anchor: anchor,
      firstLineIndent: firstLineIndent,
    );
  }

  bool get hasImage => runs.any((r) => r.isImage);

  bool get hasLink => runs.any((r) => r.isLink || r.linkPath != null);

  bool get isEmpty {
    if (kind == BlockKind.divider) return false;
    if (hasImage) return false;
    return text.trim().isEmpty;
  }

  /// 纯文本（图片不带文字）。
  String get text {
    if (kind == BlockKind.divider) return '';
    final buffer = StringBuffer();
    for (final run in runs) {
      if (!run.isImage && run.text != null) buffer.write(run.text);
    }
    return buffer.toString();
  }

  ContentBlock copyWith({
    BlockKind? kind,
    List<InlineRun>? runs,
    int? level,
    bool? ordered,
    String? anchor,
    bool? firstLineIndent,
  }) {
    return ContentBlock(
      kind: kind ?? this.kind,
      runs: runs ?? this.runs,
      level: level ?? this.level,
      ordered: ordered ?? this.ordered,
      anchor: anchor ?? this.anchor,
      firstLineIndent: firstLineIndent ?? this.firstLineIndent,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'kind': kind.name,
      if (kind == BlockKind.heading || kind == BlockKind.listItem) 'level': level,
      if (ordered) 'ordered': true,
      if (anchor != null) 'anchor': anchor,
      if (firstLineIndent) 'indent': true,
      'runs': runs.map((r) => r.toJson()).toList(growable: false),
    };
  }

  factory ContentBlock.fromJson(Map<String, dynamic> json) {
    final rawRuns = (json['runs'] as List?) ?? const [];
    return ContentBlock(
      kind: _blockKindFromName(json['kind'] as String? ?? 'paragraph'),
      runs: rawRuns
          .whereType<Map>()
          .map((m) => InlineRun.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      level: (json['level'] as num?)?.toInt() ?? 1,
      ordered: json['ordered'] == true,
      anchor: json['anchor'] as String?,
      firstLineIndent: json['indent'] == true,
    );
  }
}

/// 一章内容。
class Chapter {
  final String title;

  /// 所属分卷名（没有分卷时为 null）。
  final String? volumeTitle;

  final List<ContentBlock> blocks;

  /// 本章纯文本，用于搜索、进度和朗读切分；段落之间以 \n 连接。
  final String plainText;

  /// 非空文字块在 [plainText] 中的起始偏移；图片块/分隔线为 -1。
  final List<int> blockTextOffsets;

  Chapter({
    required this.title,
    this.volumeTitle,
    required List<ContentBlock> blocks,
  })  : blocks = List.unmodifiable(blocks),
        plainText = _buildPlainText(blocks),
        blockTextOffsets = _buildOffsets(blocks);

  static String _buildPlainText(List<ContentBlock> blocks) {
    final buffer = StringBuffer();
    var first = true;
    for (final block in blocks) {
      if (block.kind == BlockKind.divider) continue;
      final text = block.text;
      if (text.isEmpty) continue;
      if (!first) buffer.write('\n');
      buffer.write(text);
      first = false;
    }
    return buffer.toString();
  }

  static List<int> _buildOffsets(List<ContentBlock> blocks) {
    final offsets = <int>[];
    var pos = 0;
    var anyText = false;
    for (final block in blocks) {
      final text = block.kind == BlockKind.divider ? '' : block.text;
      if (text.isEmpty) {
        offsets.add(-1);
      } else {
        if (anyText) pos += 1;
        offsets.add(pos);
        pos += text.length;
        anyText = true;
      }
    }
    return offsets;
  }

  /// 本章字数（不含空白字符）。
  int get wordCount {
    var count = 0;
    for (final rune in plainText.runes) {
      if (rune == 0x20 || rune == 0x09 || rune == 0x0A || rune == 0x0D) continue;
      count++;
    }
    return count;
  }

  /// 根据纯文本偏移找到所属块索引；找不到时返回 -1。
  int blockIndexForOffset(int offset) {
    if (offset <= 0) {
      for (var i = 0; i < blockTextOffsets.length; i++) {
        if (blockTextOffsets[i] >= 0) return i;
      }
      return blocks.isEmpty ? -1 : 0;
    }
    for (var i = 0; i < blockTextOffsets.length; i++) {
      final start = blockTextOffsets[i];
      if (start < 0) continue;
      final text = blocks[i].text;
      if (offset < start + text.length) return i;
      // 如果偏移正好等于下一段的起点，也归到下一段。
      if (offset == start + text.length) {
        for (var j = i + 1; j < blockTextOffsets.length; j++) {
          if (blockTextOffsets[j] >= 0) return j;
        }
        return i;
      }
    }
    for (var i = blockTextOffsets.length - 1; i >= 0; i--) {
      if (blockTextOffsets[i] >= 0) return i;
    }
    return blocks.isEmpty ? -1 : blocks.length - 1;
  }

  /// 某文字块开头的纯文本偏移；图片块返回最近的后继文字块起点（或本章末尾）。
  int offsetForBlock(int blockIndex) {
    final idx = blockIndex.clamp(0, blocks.isEmpty ? 0 : blocks.length - 1);
    if (idx < blockTextOffsets.length && blockTextOffsets[idx] >= 0) {
      return blockTextOffsets[idx];
    }
    for (var i = idx + 1; i < blockTextOffsets.length; i++) {
      if (blockTextOffsets[i] >= 0) return blockTextOffsets[i];
    }
    return plainText.length;
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      if (volumeTitle != null) 'volume': volumeTitle,
      'blocks': blocks.map((b) => b.toJson()).toList(growable: false),
    };
  }

  factory Chapter.fromJson(Map<String, dynamic> json) {
    final rawBlocks = (json['blocks'] as List?) ?? const [];
    return Chapter(
      title: json['title'] as String? ?? '',
      volumeTitle: json['volume'] as String?,
      blocks: rawBlocks
          .whereType<Map>()
          .map((m) => ContentBlock.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
    );
  }
}

/// 一本书的全部章节（持久化到 `books/<id>/chapters.json`）。
class BookContent {
  /// 当前解析器内容版本。旧版本缓存（没有该字段，视为 0）在打开 EPUB 时会自动升级。
  static const int currentParserVersion = 2;

  /// 生成这份内容的解析器版本。
  final int parserVersion;

  final List<Chapter> chapters;

  /// 解析时给用户的提示（例如 TXT 未识别到章节、自动分段）。
  final String? splitNotice;

  /// 各章纯文本长度。
  final List<int> chapterCharCounts;

  /// 全书纯文本总长度（各章长度之和）。
  final int totalChars;

  BookContent({
    required List<Chapter> chapters,
    this.splitNotice,
    this.parserVersion = currentParserVersion,
  })
      : chapters = List.unmodifiable(chapters),
        chapterCharCounts = List.unmodifiable(chapters.map((c) => c.plainText.length)),
        totalChars = chapters.fold<int>(0, (sum, c) => sum + c.plainText.length);

  int get chapterCount => chapters.length;

  /// 精确的整本书阅读进度（按章节与章内字符位置）。
  double progressOf(int chapterIndex, int charOffset) {
    if (chapters.isEmpty || totalChars <= 0) return 0;
    final ci = chapterIndex.clamp(0, chapters.length - 1);
    var before = 0;
    for (var i = 0; i < ci; i++) {
      before += chapterCharCounts[i];
    }
    final within = charOffset.clamp(0, chapterCharCounts[ci]);
    return (before + within) / totalChars;
  }

  /// 根据整本书进度（0~1）反查章节与章内字符偏移。
  ({int chapterIndex, int charOffset}) locateProgress(double progress) {
    if (chapters.isEmpty) return (chapterIndex: 0, charOffset: 0);
    final target = (progress.clamp(0.0, 1.0) * totalChars).round();
    var acc = 0;
    for (var i = 0; i < chapters.length; i++) {
      final len = chapterCharCounts[i];
      if (target <= acc + len || i == chapters.length - 1) {
        return (
          chapterIndex: i,
          charOffset: (target - acc).clamp(0, len),
        );
      }
      acc += len;
    }
    return (chapterIndex: chapters.length - 1, charOffset: chapters.last.plainText.length);
  }

  Map<String, dynamic> toJson() {
    return {
      'version': 1,
      'parserVersion': parserVersion,
      if (splitNotice != null) 'splitNotice': splitNotice,
      'chapters': chapters.map((c) => c.toJson()).toList(growable: false),
    };
  }

  factory BookContent.fromJson(Map<String, dynamic> json) {
    final rawChapters = (json['chapters'] as List?) ?? const [];
    return BookContent(
      splitNotice: json['splitNotice'] as String?,
      parserVersion: (json['parserVersion'] as num?)?.toInt() ?? 0,
      chapters: rawChapters
          .whereType<Map>()
          .map((m) => Chapter.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
    );
  }
}
