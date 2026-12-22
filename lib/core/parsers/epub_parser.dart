import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../models/chapter.dart';
import 'txt_parser.dart';

/// EPUB 解析结果。
class EpubParseResult {
  final String title;
  final String author;
  final String description;
  final Uint8List? coverBytes;
  final String? coverExtension;

  /// 图片文件：文件名（如 img_001.jpg）→ 字节。
  final Map<String, Uint8List> images;

  final BookContent content;

  /// 书内是否有目录。
  final bool hasToc;

  /// 书内没有目录，需要询问用户是否启用智能识别。
  final bool needsSmartSplit;

  /// 是否使用了智能识别分章。
  final bool usedSmartSplit;

  final String? splitNotice;

  const EpubParseResult({
    required this.title,
    required this.author,
    required this.description,
    this.coverBytes,
    this.coverExtension,
    required this.images,
    required this.content,
    required this.hasToc,
    required this.needsSmartSplit,
    required this.usedSmartSplit,
    this.splitNotice,
  });
}

class _ManifestItem {
  final String id;
  final String href;
  final String path;
  final String mediaType;
  final String properties;

  const _ManifestItem({
    required this.id,
    required this.href,
    required this.path,
    required this.mediaType,
    required this.properties,
  });
}

class _TocNode {
  final String title;
  final String? href;
  final List<_TocNode> children;

  _TocNode(this.title, this.href, this.children);
}

class _TocFlatEntry {
  final String title;
  final String docPath;
  final String? fragment;
  final String? volumeTitle;
  final int order;

  const _TocFlatEntry({
    required this.title,
    required this.docPath,
    required this.fragment,
    required this.volumeTitle,
    required this.order,
  });
}

class _DocumentBuild {
  final String path;
  final List<ContentBlock> blocks;
  final Map<String, int> anchorPositions;

  const _DocumentBuild({
    required this.path,
    required this.blocks,
    required this.anchorPositions,
  });
}

/// 一章对应的原始文档范围（用于把书内链接解析到最终章节与偏移）。
class _ChapterSource {
  final String docPath;
  final int startBlock;
  final int endBlock;

  const _ChapterSource({
    required this.docPath,
    required this.startBlock,
    required this.endBlock,
  });
}

typedef _LinkTarget = ({String path, String? fragment});

/// EPUB 解析器。
///
/// 优先使用书内目录；书内没有目录时返回 [EpubParseResult.needsSmartSplit] 为 true，
/// 由界面询问用户后再以 `smartSplit: true` 重新解析。
///
/// 说明：
/// - 不把 EPUB 转成纯文本，图片/粗体/斜体/引用/标题都保留为结构化块；
/// - 忽略原书 CSS（只保留语义排版），避免破坏阅读界面；
/// - 解析失败抛 [FormatException]（中文提示）。
class EpubParser {
  EpubParser._();

  static const Set<String> _rasterExts = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

  /// 解析 EPUB 字节。
  ///
  /// [fallbackTitle]：原文件名（不含扩展名），元数据缺书名时使用。
  /// [smartSplit]：没有目录时是否启用智能识别分章。
  static EpubParseResult parse(
    Uint8List bytes, {
    String? fallbackTitle,
    bool smartSplit = false,
  }) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('EPUB 文件已损坏或不是有效的 ZIP 压缩包。');
    }

    final entries = <String, ArchiveFile>{};
    final entriesLower = <String, ArchiveFile>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = _normalizeZipPath(file.name);
      if (name.isEmpty) continue;
      entries[name] = file;
      entriesLower[name.toLowerCase()] = file;
    }

    ArchiveFile? findEntry(String path) {
      final normalized = _normalizeZipPath(path);
      return entries[normalized] ?? entriesLower[normalized.toLowerCase()];
    }

    String readText(ArchiveFile f) {
      final data = f.readBytes() ?? f.content;
      final text = utf8.decode(data, allowMalformed: true);
      // 去掉可能存在的 BOM
      if (text.isNotEmpty && text.codeUnitAt(0) == 0xFEFF) return text.substring(1);
      return text;
    }

    // 1. META-INF/container.xml → OPF 路径
    String? opfPath;
    final containerFile = findEntry('META-INF/container.xml');
    if (containerFile != null) {
      try {
        final doc = XmlDocument.parse(readText(containerFile));
        for (final rootFile in _byLocal(doc.rootElement, 'rootfile')) {
          final fullPath = rootFile.getAttribute('full-path');
          if (fullPath != null && fullPath.trim().isNotEmpty) {
            opfPath = _normalizeZipPath(Uri.decodeFull(fullPath.trim()));
            break;
          }
        }
      } catch (_) {
        // 忽略，后面用回退查找
      }
    }
    if (opfPath == null || findEntry(opfPath) == null) {
      // 回退：寻找第一个 .opf 文件
      final candidate = entries.keys.where((k) => k.toLowerCase().endsWith('.opf')).toList()..sort();
      if (candidate.isNotEmpty) {
        opfPath = candidate.first;
      }
    }
    if (opfPath == null) {
      throw const FormatException('EPUB 缺少内容清单（OPF），无法解析。');
    }
    final opfDir = p.posix.dirname(opfPath) == '.' ? '' : p.posix.dirname(opfPath);

    String resolvePath(String baseDir, String href) {
      var raw = href.trim();
      final hash = raw.indexOf('#');
      if (hash >= 0) raw = raw.substring(0, hash);
      if (raw.isEmpty) return '';
      String decoded = raw;
      try {
        decoded = Uri.decodeFull(raw);
      } catch (_) {}
      if (decoded.startsWith('/')) decoded = decoded.substring(1);
      final joined = baseDir.isEmpty ? decoded : p.posix.join(baseDir, decoded);
      return _normalizeZipPath(p.posix.normalize(joined));
    }

    // 2. 解析 OPF
    XmlDocument opfDoc;
    try {
      opfDoc = XmlDocument.parse(readText(findEntry(opfPath)!));
    } catch (_) {
      throw const FormatException('EPUB 内容清单（OPF）格式错误，无法解析。');
    }
    final opfRoot = opfDoc.rootElement;
    final metadataEl = _firstLocal(opfRoot, 'metadata');
    final manifestEl = _firstLocal(opfRoot, 'manifest');
    final spineEl = _firstLocal(opfRoot, 'spine');
    if (manifestEl == null || spineEl == null) {
      throw const FormatException('EPUB 内容清单缺少 manifest 或 spine，无法解析。');
    }

    String textOfFirst(XmlElement? root, String local) {
      if (root == null) return '';
      for (final e in _byLocal(root, local)) {
        final text = e.innerText.trim();
        if (text.isNotEmpty) return text;
      }
      return '';
    }

    var title = textOfFirst(metadataEl, 'title');
    if (title.isEmpty) title = (fallbackTitle ?? '').trim();
    if (title.isEmpty) title = '未命名';

    final creators = <String>[];
    if (metadataEl != null) {
      for (final e in _byLocal(metadataEl, 'creator')) {
        final t = e.innerText.trim();
        if (t.isNotEmpty && !creators.contains(t)) creators.add(t);
      }
    }
    final author = creators.isEmpty ? '佚名' : creators.join('、');

    var description = '';
    if (metadataEl != null) {
      final descEl = _firstLocal(metadataEl, 'description');
      if (descEl != null) {
        final rawDesc = descEl.innerText.trim();
        if (rawDesc.isNotEmpty) {
          try {
            final parsed = html_parser.parseFragment(rawDesc).text ?? '';
            description = parsed.replaceAll(RegExp(r'\s+'), ' ').trim();
          } catch (_) {
            description = rawDesc.replaceAll(RegExp(r'<[^>]+>'), '').trim();
          }
        }
      }
    }

    // manifest
    final manifest = <String, _ManifestItem>{};
    for (final item in _byLocal(manifestEl, 'item')) {
      final id = item.getAttribute('id') ?? '';
      final href = item.getAttribute('href') ?? '';
      if (id.isEmpty || href.isEmpty) continue;
      final path = resolvePath(opfDir, href);
      manifest[id] = _ManifestItem(
        id: id,
        href: href,
        path: path,
        mediaType: (item.getAttribute('media-type') ?? '').toLowerCase(),
        properties: (item.getAttribute('properties') ?? '').toLowerCase(),
      );
    }
    if (manifest.isEmpty) {
      throw const FormatException('EPUB 内容清单为空，无法解析。');
    }

    // spine
    final spineTocId = spineEl.getAttribute('toc');
    final spineItems = <_ManifestItem>[];
    final spinePaths = <String>[];
    for (final itemref in _byLocal(spineEl, 'itemref')) {
      if ((itemref.getAttribute('linear') ?? '').toLowerCase() == 'no') continue;
      final idref = itemref.getAttribute('idref');
      if (idref == null) continue;
      final item = manifest[idref];
      if (item == null) continue;
      if (!spinePaths.contains(item.path)) {
        spineItems.add(item);
        spinePaths.add(item.path);
      }
    }
    if (spineItems.isEmpty) {
      throw const FormatException('EPUB 没有可阅读的章节文件（spine 为空）。');
    }

    // 3. 目录（EPUB3 nav 优先，其次 NCX）
    List<_TocNode> tocNodes = [];
    String tocBaseDir = opfDir;
    _ManifestItem? navItem;
    for (final item in manifest.values) {
      if (item.properties.split(RegExp(r'\s+')).contains('nav')) {
        navItem = item;
        break;
      }
    }
    if (navItem != null) {
      final navFile = findEntry(navItem.path);
      if (navFile != null) {
        try {
          tocNodes = _parseNavDocument(readText(navFile));
          tocBaseDir = p.posix.dirname(navItem.path) == '.' ? '' : p.posix.dirname(navItem.path);
        } catch (_) {
          tocNodes = [];
        }
      }
    }
    if (tocNodes.isEmpty) {
      _ManifestItem? ncxItem;
      if (spineTocId != null && manifest.containsKey(spineTocId)) {
        ncxItem = manifest[spineTocId];
      }
      ncxItem ??= manifest.values
          .where((i) => i.mediaType == 'application/x-dtbncx+xml')
          .cast<_ManifestItem?>()
          .firstWhere((i) => true, orElse: () => null);
      if (ncxItem != null) {
        final ncxFile = findEntry(ncxItem.path);
        if (ncxFile != null) {
          try {
            tocNodes = _parseNcxDocument(readText(ncxFile));
            tocBaseDir = p.posix.dirname(ncxItem.path) == '.' ? '' : p.posix.dirname(ncxItem.path);
          } catch (_) {
            tocNodes = [];
          }
        }
      }
    }
    final hasToc = tocNodes.isNotEmpty;

    // 展开目录：记录每项对应的文件、片段和所属分卷
    final tocEntries = <_TocFlatEntry>[];
    void flattenToc(List<_TocNode> nodes, String? volumeTitle) {
      for (final node in nodes) {
        final titleText = node.title.trim();
        if (titleText.isEmpty) continue;
        final hasChildren = node.children.isNotEmpty;
        final nextVolume = hasChildren ? titleText : volumeTitle;
        final href = node.href;
        if (href != null && href.trim().isNotEmpty) {
          final resolved = _splitHref(href, tocBaseDir, resolvePath);
          if (resolved.docPath.isNotEmpty) {
            tocEntries.add(_TocFlatEntry(
              title: titleText,
              docPath: resolved.docPath,
              fragment: resolved.fragment,
              volumeTitle: nextVolume,
              order: tocEntries.length,
            ));
          }
        }
        if (hasChildren) flattenToc(node.children, nextVolume);
      }
    }

    if (hasToc) flattenToc(tocNodes, null);

    // 4. 提取封面
    Uint8List? coverBytes;
    String? coverExt;
    String coverId = '';
    if (metadataEl != null) {
      for (final meta in _byLocal(metadataEl, 'meta')) {
        if ((meta.getAttribute('name') ?? '').toLowerCase() == 'cover') {
          coverId = (meta.getAttribute('content') ?? '').trim();
          break;
        }
      }
    }

    bool tryExtractCoverFromItem(_ManifestItem? item) {
      if (item == null) return false;
      final ext = _extOf(item.path);
      if (!_rasterExts.contains(ext)) return false;
      final entry = findEntry(item.path);
      if (entry == null) return false;
      final data = entry.readBytes() ?? entry.content;
      if (data.isEmpty) return false;
      coverBytes = data;
      coverExt = ext;
      return true;
    }

    // 第一优先：properties 含 cover-image
    for (final item in manifest.values) {
      if (item.properties.split(RegExp(r'\s+')).contains('cover-image')) {
        if (tryExtractCoverFromItem(item)) break;
      }
    }
    // 第二优先：meta name="cover"
    if (coverBytes == null && coverId.isNotEmpty) {
      tryExtractCoverFromItem(manifest[coverId]);
    }
    // 第三优先：guide reference type="cover" 指向的页面中的第一张图片
    if (coverBytes == null) {
      final guide = _firstLocal(opfRoot, 'guide');
      if (guide != null) {
        for (final ref in _byLocal(guide, 'reference')) {
          if ((ref.getAttribute('type') ?? '').toLowerCase() != 'cover') continue;
          final href = ref.getAttribute('href');
          if (href == null) continue;
          final coverPagePath = resolvePath(opfDir, href);
          final pageEntry = findEntry(coverPagePath);
          if (pageEntry == null) continue;
          try {
            final doc = html_parser.parse(readText(pageEntry));
            final baseDir = p.posix.dirname(coverPagePath) == '.' ? '' : p.posix.dirname(coverPagePath);
            for (final img in doc.querySelectorAll('img, image')) {
              final src = _imageSrcOf(img);
              if (src == null || src.startsWith('data:')) continue;
              final imgPath = resolvePath(baseDir, src);
              final ext = _extOf(imgPath);
              if (!_rasterExts.contains(ext)) continue;
              final imgEntry = findEntry(imgPath);
              if (imgEntry != null) {
                final data = imgEntry.readBytes() ?? imgEntry.content;
                if (data.isNotEmpty) {
                  coverBytes = data;
                  coverExt = ext;
                  break;
                }
              }
            }
          } catch (_) {}
          if (coverBytes != null) break;
        }
      }
    }
    // 第四优先：清单中名称含 cover 的图片
    if (coverBytes == null) {
      final candidates = manifest.values
          .where((i) => _rasterExts.contains(_extOf(i.path)))
          .where((i) => i.id.toLowerCase().contains('cover') || i.href.toLowerCase().contains('cover'))
          .toList();
      for (final item in candidates) {
        if (tryExtractCoverFromItem(item)) break;
      }
    }

    // 5. 解析每个 spine 文档
    final images = <String, Uint8List>{};
    final imageNameByPath = <String, String>{};
    var imageCounter = 0;

    String? registerImageBytes(Uint8List data, String ext) {
      if (!_rasterExts.contains(ext)) return null;
      if (data.isEmpty) return null;
      final name = 'img_${(++imageCounter).toString().padLeft(4, '0')}.$ext';
      images[name] = data;
      return name;
    }

    String? dataUriImage(String href) {
      // data:image/png;base64,xxxx
      final comma = href.indexOf(',');
      if (!href.startsWith('data:') || comma < 0) return null;
      final header = href.substring(5, comma);
      final payload = href.substring(comma + 1);
      if (!header.toLowerCase().contains(';base64')) return null;
      try {
        final ext = _extOfMime(header.split(';').first);
        final data = base64Decode(payload);
        return registerImageBytes(Uint8List.fromList(data), ext);
      } catch (_) {
        return null;
      }
    }

    String? resolveImage(String docPath, String href) {
      final raw = href.trim();
      if (raw.isEmpty) return null;
      if (raw.toLowerCase().startsWith('data:')) return dataUriImage(raw);
      if (raw.startsWith('http://') || raw.startsWith('https://')) return null;
      final baseDir = p.posix.dirname(docPath) == '.' ? '' : p.posix.dirname(docPath);
      final path = resolvePath(baseDir, raw);
      if (path.isEmpty) return null;
      final cached = imageNameByPath[path];
      if (cached != null) return cached;
      final ext = _extOf(path);
      if (!_rasterExts.contains(ext)) return null;
      final entry = findEntry(path);
      if (entry == null) return null;
      final data = entry.readBytes() ?? entry.content;
      final name = registerImageBytes(data, ext);
      if (name != null) imageNameByPath[path] = name;
      return name;
    }

    /// 解析书内链接：返回压缩包内目标文档路径与片段；外部链接/无效链接返回 null。
    _LinkTarget? resolveLinkTarget(String docPath, String href) {
      final raw = href.trim();
      if (raw.isEmpty) return null;
      final lower = raw.toLowerCase();
      if (lower.startsWith('http://') ||
          lower.startsWith('https://') ||
          lower.startsWith('mailto:') ||
          lower.startsWith('javascript:') ||
          lower.startsWith('data:') ||
          lower.startsWith('tel:') ||
          lower.startsWith('ftp:') ||
          lower.startsWith('//')) {
        return null;
      }
      var pathPart = raw;
      String? fragment;
      final hash = raw.indexOf('#');
      if (hash >= 0) {
        pathPart = raw.substring(0, hash);
        final f = raw.substring(hash + 1);
        try {
          fragment = Uri.decodeComponent(f);
        } catch (_) {
          fragment = f;
        }
      }
      pathPart = pathPart.split('?').first.trim();
      String targetPath;
      if (pathPart.isEmpty) {
        targetPath = docPath;
      } else {
        final baseDir = p.posix.dirname(docPath) == '.' ? '' : p.posix.dirname(docPath);
        targetPath = resolvePath(baseDir, pathPart);
      }
      if (targetPath.isEmpty) return null;
      return (path: targetPath, fragment: fragment == null || fragment.isEmpty ? null : fragment);
    }

    final docBuilds = <_DocumentBuild>[];
    for (final item in spineItems) {
      final entry = findEntry(item.path);
      if (entry == null) continue;
      List<ContentBlock> blocks;
      Map<String, int> anchors;
      try {
        final text = readText(entry);
        final doc = html_parser.parse(text);
        final body = doc.body;
        if (body == null) {
          blocks = const [];
          anchors = const {};
        } else {
          final builder = _XHtmlBlockBuilder(
            imageResolver: (href) => resolveImage(item.path, href),
            linkResolver: (href) => resolveLinkTarget(item.path, href),
          );
          blocks = builder.build(body);
          anchors = builder.anchorPositions;
        }
      } catch (_) {
        blocks = const [];
        anchors = const {};
      }
      docBuilds.add(_DocumentBuild(path: item.path, blocks: blocks, anchorPositions: anchors));
    }

    // 遇到 XHTML 解析失败等情况时，至少保留可读的段落；全部为空则报错。
    final hasAnyContent = docBuilds.any((d) => d.blocks.any((b) => b.hasImage || b.text.trim().isNotEmpty));
    if (!hasAnyContent) {
      throw const FormatException('EPUB 中没有可显示的文本或图片内容。');
    }

    // 6. 生成章节
    final List<Chapter> chapters;
    final chapterSources = <_ChapterSource>[];
    bool usedSmartSplit = false;
    String? splitNotice;
    final needsSmartSplit = !hasToc;

    if (hasToc) {
      chapters = _buildChaptersFromToc(docBuilds, tocEntries, spineItems, chapterSources);
    } else if (smartSplit) {
      usedSmartSplit = true;
      final result = _smartSplitAll(docBuilds);
      chapters = result.chapters;
      splitNotice = result.notice;
    } else {
      chapters = _buildDefaultDocuments(docBuilds, chapterSources);
      splitNotice = '书内没有目录，未启用智能识别，已按原始文档分章。';
    }

    final rawChapters = chapters.isEmpty
        ? <Chapter>[Chapter(title: '正文', blocks: const [])]
        : chapters;
    final finalChapters = _resolveChapterLinks(rawChapters, chapterSources, docBuilds);

    return EpubParseResult(
      title: title,
      author: author,
      description: description,
      coverBytes: coverBytes,
      coverExtension: coverExt,
      images: images,
      content: BookContent(chapters: finalChapters, splitNotice: splitNotice),
      hasToc: hasToc,
      needsSmartSplit: needsSmartSplit,
      usedSmartSplit: usedSmartSplit,
      splitNotice: splitNotice,
    );
  }

  // ---------------------------------------------------------------------------
  // 章节构建
  // ---------------------------------------------------------------------------

  /// 按目录构建章节：一个 spine 文档可以按锚点拆成多章；卷信息来自目录层级。
  static List<Chapter> _buildChaptersFromToc(
    List<_DocumentBuild> docs,
    List<_TocFlatEntry> entries,
    List<_ManifestItem> spineItems,
    List<_ChapterSource> sources,
  ) {
    final chapters = <Chapter>[];
    final entriesByPath = <String, List<_TocFlatEntry>>{};
    for (final e in entries) {
      entriesByPath.putIfAbsent(e.docPath, () => []).add(e);
    }

    for (final doc in docs) {
      final docEntries = entriesByPath[doc.path];
      if (docEntries == null || docEntries.isEmpty) {
        final blocks = doc.blocks;
        if (blocks.isEmpty) continue;
        chapters.add(Chapter(
          title: _firstHeadingTitle(blocks) ?? '第 ${chapters.length + 1} 章',
          blocks: blocks,
        ));
        sources.add(_ChapterSource(
          docPath: doc.path,
          startBlock: 0,
          endBlock: doc.blocks.length,
        ));
        continue;
      }
      // 目录项在文档中的顺序保持目录顺序
      docEntries.sort((a, b) => a.order.compareTo(b.order));

      final boundaries = <({int index, _TocFlatEntry entry})>[];
      for (final entry in docEntries) {
        int? idx;
        if (entry.fragment == null || entry.fragment!.isEmpty) {
          idx = 0;
        } else {
          idx = doc.anchorPositions[entry.fragment!];
          if (idx == null) {
            // 大小写/转义不一致时再做一次宽松匹配
            final lower = entry.fragment!.toLowerCase();
            for (final kv in doc.anchorPositions.entries) {
              if (kv.key.toLowerCase() == lower) {
                idx = kv.value;
                break;
              }
            }
          }
        }
        if (idx == null) continue;
        boundaries.add((index: idx.clamp(0, doc.blocks.length), entry: entry));
      }
      if (boundaries.isEmpty) {
        // 目录项都没找到锚点：整篇作为一章，使用第一个目录项的标题
        if (doc.blocks.isEmpty) continue;
        chapters.add(Chapter(
          title: docEntries.first.title,
          volumeTitle: docEntries.first.volumeTitle,
          blocks: doc.blocks,
        ));
        sources.add(_ChapterSource(
          docPath: doc.path,
          startBlock: 0,
          endBlock: doc.blocks.length,
        ));
        continue;
      }
      // 去掉相同起点的重复项（保留靠后的、更具体的条目）
      final deduped = <({int index, _TocFlatEntry entry})>[];
      for (final b in boundaries) {
        if (deduped.isNotEmpty && deduped.last.index == b.index) {
          deduped[deduped.length - 1] = b;
        } else {
          deduped.add(b);
        }
      }
      for (var i = 0; i < deduped.length; i++) {
        final start = i == 0 ? 0 : deduped[i].index;
        final end = i + 1 < deduped.length ? deduped[i + 1].index : doc.blocks.length;
        if (end <= start) continue;
        final slice = doc.blocks.sublist(start, end);
        chapters.add(Chapter(
          title: deduped[i].entry.title,
          volumeTitle: deduped[i].entry.volumeTitle,
          blocks: slice,
        ));
        sources.add(_ChapterSource(
          docPath: doc.path,
          startBlock: start,
          endBlock: end,
        ));
      }
    }
    return chapters;
  }

  /// 没有目录且用户未启用智能识别：每个原始文档一章。
  static List<Chapter> _buildDefaultDocuments(
    List<_DocumentBuild> docs,
    List<_ChapterSource> sources,
  ) {
    final chapters = <Chapter>[];
    for (final doc in docs) {
      if (doc.blocks.isEmpty) continue;
      final title = _firstHeadingTitle(doc.blocks) ?? '第 ${chapters.length + 1} 章';
      chapters.add(Chapter(title: title, blocks: doc.blocks));
      sources.add(_ChapterSource(
        docPath: doc.path,
        startBlock: 0,
        endBlock: doc.blocks.length,
      ));
    }
    return chapters;
  }

  /// 把解析阶段记录的书内链接（目标文档 + 片段）解析为「章节索引 + 章内字符偏移」。
  ///
  /// 无法解析的链接（目标文档不在正文/目录范围、外部链接等）会退化为普通文本。
  static List<Chapter> _resolveChapterLinks(
    List<Chapter> chapters,
    List<_ChapterSource> sources,
    List<_DocumentBuild> docs,
  ) {
    if (chapters.isEmpty) return chapters;
    final docsByPath = <String, _DocumentBuild>{for (final d in docs) d.path: d};
    final canResolve = sources.length == chapters.length;
    final chaptersByPath = <String, List<int>>{};
    if (canResolve) {
      for (var i = 0; i < sources.length; i++) {
        chaptersByPath.putIfAbsent(sources[i].docPath, () => []).add(i);
      }
    }
    final result = <Chapter>[];
    for (var ci = 0; ci < chapters.length; ci++) {
      final chapter = chapters[ci];
      var changed = false;
      final newBlocks = <ContentBlock>[];
      for (final block in chapter.blocks) {
        if (!block.hasLink) {
          newBlocks.add(block);
          continue;
        }
        final newRuns = <InlineRun>[];
        for (final run in block.runs) {
          if (run.isImage || (run.linkPath == null && run.linkChapter == null)) {
            newRuns.add(run);
            continue;
          }
          if (run.linkChapter != null && run.linkPath == null) {
            // 已经解析过的链接原样保留。
            newRuns.add(run);
            continue;
          }
          int? targetChapter;
          var targetOffset = 0;
          final linkPath = run.linkPath;
          if (canResolve && linkPath != null) {
            final candidates = chaptersByPath[linkPath];
            if (candidates != null && candidates.isNotEmpty) {
              targetChapter = candidates.first;
              final fragment = run.linkFragment;
              if (fragment != null) {
                final doc = docsByPath[linkPath];
                int? anchorBlock = doc?.anchorPositions[fragment];
                if (anchorBlock == null && doc != null) {
                  final lower = fragment.toLowerCase();
                  for (final entry in doc.anchorPositions.entries) {
                    if (entry.key.toLowerCase() == lower) {
                      anchorBlock = entry.value;
                      break;
                    }
                  }
                }
                if (anchorBlock != null) {
                  for (final candidate in candidates) {
                    final source = sources[candidate];
                    if (anchorBlock >= source.startBlock && anchorBlock < source.endBlock) {
                      targetChapter = candidate;
                      final target = chapters[candidate];
                      final localIndex = anchorBlock - source.startBlock;
                      targetOffset = target.blocks.isEmpty
                          ? 0
                          : (localIndex >= target.blocks.length
                              ? target.plainText.length
                              : target.offsetForBlock(localIndex));
                      break;
                    }
                  }
                }
              }
            }
          }
          newRuns.add(InlineRun.text(
            run.text ?? '',
            bold: run.bold,
            italic: run.italic,
            linkChapter: targetChapter,
            linkOffset: targetChapter == null ? null : targetOffset,
          ));
          changed = true;
        }
        newBlocks.add(ContentBlock(
          kind: block.kind,
          runs: newRuns,
          level: block.level,
          ordered: block.ordered,
          anchor: block.anchor,
          firstLineIndent: block.firstLineIndent,
        ));
      }
      result.add(changed
          ? Chapter(
              title: chapter.title,
              volumeTitle: chapter.volumeTitle,
              blocks: newBlocks,
            )
          : chapter);
    }
    return result;
  }

  /// 从正文标题智能识别章节（无目录时用户选择启用）。
  static ({List<Chapter> chapters, String? notice}) _smartSplitAll(List<_DocumentBuild> docs) {
    // 合并所有文档的块（保留图片/锚点等）
    final allBlocks = <ContentBlock>[];
    for (final doc in docs) {
      allBlocks.addAll(doc.blocks);
    }

    bool isCandidateBlock(ContentBlock b) {
      if (b.kind == BlockKind.heading) {
        final t = b.text.trim();
        return t.isNotEmpty && t.length <= 60;
      }
      if (b.kind == BlockKind.paragraph) {
        final t = b.text.trim();
        if (t.isEmpty || t.length > 50) return false;
        return TxtParser.isChapterTitleLine(t) || TxtParser.isVolumeTitleLine(t);
      }
      return false;
    }

    // 优先使用「第X章/回/节…」或常见标题词；否则把所有标题（h1~h6）当作章节起点
    var candidates = <int>[];
    for (var i = 0; i < allBlocks.length; i++) {
      final b = allBlocks[i];
      final t = b.text.trim();
      if (isCandidateBlock(b) &&
          (TxtParser.isChapterTitleLine(t) || TxtParser.isVolumeTitleLine(t))) {
        candidates.add(i);
      }
    }
    if (candidates.isEmpty) {
      for (var i = 0; i < allBlocks.length; i++) {
        final b = allBlocks[i];
        if (b.kind == BlockKind.heading && b.text.trim().isNotEmpty) {
          candidates.add(i);
        }
      }
    }

    if (candidates.isEmpty) {
      // 兜底：按块累计字数分段
      final chapters = <Chapter>[];
      final pending = <ContentBlock>[];
      var count = 0;
      void flushChunk() {
        if (pending.isEmpty) return;
        chapters.add(Chapter(
          title: '第 ${chapters.length + 1} 部分',
          blocks: List<ContentBlock>.from(pending),
        ));
        pending.clear();
        count = 0;
      }

      for (final b in allBlocks) {
        final len = b.text.length;
        if (count > 0 && count + len > TxtParser.fallbackChunkSize) flushChunk();
        pending.add(b);
        count += len;
      }
      flushChunk();
      return (
        chapters: chapters,
        notice: '正文中没有识别到标题，已按每约 ${TxtParser.fallbackChunkSize} 字自动分段，内容完整保留。',
      );
    }

    // 按标题切分，支持分卷
    final chapters = <Chapter>[];
    final preface = <ContentBlock>[];
    var currentBlocks = <ContentBlock>[];
    String? currentTitle;
    String? currentVolume;
    String? pendingVolume;

    void flushCurrent() {
      if (currentTitle == null) return;
      chapters.add(Chapter(
        title: currentTitle!,
        volumeTitle: currentVolume,
        blocks: List<ContentBlock>.from(currentBlocks),
      ));
      currentTitle = null;
      currentBlocks = <ContentBlock>[];
    }

    final candidateSet = candidates.toSet();
    for (var i = 0; i < allBlocks.length; i++) {
      final block = allBlocks[i];
      if (candidateSet.contains(i)) {
        final t = block.text.trim();
        final isVolume = TxtParser.isVolumeTitleLine(t);
        final titlesAreRegex = TxtParser.isChapterTitleLine(t) || isVolume;
        // 如果候选来自标题（非正则），把 h1~h6 都当作章节
        if (isVolume) {
          flushCurrent();
          currentVolume = t;
          pendingVolume = t;
          continue;
        }
        flushCurrent();
        final volume = pendingVolume ?? currentVolume;
        if (pendingVolume != null) {
          currentVolume = pendingVolume;
          pendingVolume = null;
        }
        currentTitle = t;
        currentVolume = volume;
        if (!titlesAreRegex) {
          // 非正则标题：保留原标题判断逻辑（上面 if 中 else 分支已处理）
        }
        continue;
      }
      // 普通内容块
      if (currentTitle == null) {
        if (pendingVolume != null) {
          currentTitle = pendingVolume;
          currentVolume = pendingVolume;
          pendingVolume = null;
        } else if (chapters.isEmpty) {
          preface.add(block);
          continue;
        } else {
          // 兜底：不应出现，归入前言/上一章末尾
          preface.add(block);
          continue;
        }
      }
      currentBlocks.add(block);
    }
    flushCurrent();

    if (chapters.isNotEmpty && preface.isNotEmpty) {
      // 章节前的内容作为「开篇」保留
      chapters.insert(0, Chapter(title: '开篇', blocks: preface));
    } else if (chapters.isEmpty && preface.isNotEmpty) {
      chapters.add(Chapter(title: '开篇', blocks: preface));
    }

    return (chapters: chapters, notice: null);
  }

  static String? _firstHeadingTitle(List<ContentBlock> blocks) {
    for (final b in blocks) {
      if (b.kind == BlockKind.heading) {
        final t = b.text.trim();
        if (t.isNotEmpty && t.length <= 60) return t;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // 目录 / 工具
  // ---------------------------------------------------------------------------

  static List<XmlElement> _byLocal(XmlElement root, String local) {
    return root.descendantElements.where((e) => e.name.local == local).toList(growable: false);
  }

  static XmlElement? _firstLocal(XmlElement root, String local) {
    for (final e in root.descendantElements) {
      if (e.name.local == local) return e;
    }
    return null;
  }

  static String _normalizeZipPath(String name) {
    var path = name.replaceAll('\\', '/');
    while (path.startsWith('./')) {
      path = path.substring(2);
    }
    while (path.startsWith('/')) {
      path = path.substring(1);
    }
    return path;
  }

  static String _extOf(String path) {
    final ext = p.posix.extension(path).toLowerCase();
    return ext.startsWith('.') ? ext.substring(1) : ext;
  }

  static String _extOfMime(String mime) {
    switch (mime.toLowerCase().trim()) {
      case 'image/jpeg':
      case 'image/jpg':
        return 'jpg';
      case 'image/gif':
        return 'gif';
      case 'image/webp':
        return 'webp';
      case 'image/bmp':
        return 'bmp';
      case 'image/png':
      default:
        return 'png';
    }
  }

  static ({String docPath, String? fragment}) _splitHref(
    String href,
    String baseDir,
    String Function(String baseDir, String href) resolvePath,
  ) {
    var raw = href.trim();
    String? fragment;
    final hash = raw.indexOf('#');
    if (hash >= 0) {
      try {
        fragment = Uri.decodeComponent(raw.substring(hash + 1));
      } catch (_) {
        fragment = raw.substring(hash + 1);
      }
      raw = raw.substring(0, hash);
    }
    final docPath = raw.trim().isEmpty ? '' : resolvePath(baseDir, raw);
    return (docPath: docPath, fragment: fragment?.isEmpty == true ? null : fragment);
  }

  /// 解析 EPUB3 nav 文档中的目录。
  static List<_TocNode> _parseNavDocument(String xhtml) {
    final doc = html_parser.parse(xhtml);
    dom.Element? tocNav;
    final navs = doc.querySelectorAll('nav');
    for (final nav in navs) {
      final type = (nav.attributes['epub:type'] ?? '').toLowerCase();
      final role = (nav.attributes['role'] ?? '').toLowerCase();
      if (type.split(RegExp(r'\s+')).contains('toc') || role == 'doc-toc') {
        tocNav = nav;
        break;
      }
    }
    tocNav ??= navs.isNotEmpty ? navs.first : null;
    if (tocNav == null) return [];
    final ol = tocNav.querySelector('ol');
    if (ol == null) return [];
    List<_TocNode> parseOl(dom.Element olEl) {
      final nodes = <_TocNode>[];
      for (final li in olEl.children.where((e) => e.localName == 'li')) {
        String? label;
        String? href;
        dom.Element? nestedOl;
        for (final child in li.children) {
          if (child.localName == 'ol' || child.localName == 'ul') {
            nestedOl = child;
            break;
          }
          if (label == null && (child.localName == 'a' || child.localName == 'span')) {
            label = child.text.replaceAll(RegExp(r'\s+'), ' ').trim();
            href = child.localName == 'a' ? child.attributes['href'] : null;
          }
        }
        // 处理 <li><span>卷名</span><ol>...</ol></li> 或文本直接写在 li 里
        if (label == null) {
          final a = li.querySelector('a');
          if (a != null) {
            label = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
            href = a.attributes['href'];
          }
        }
        final children = nestedOl == null ? <_TocNode>[] : parseOl(nestedOl);
        if ((label ?? '').isNotEmpty || children.isNotEmpty) {
          nodes.add(_TocNode(label ?? '', href, children));
        }
      }
      return nodes;
    }

    return parseOl(ol);
  }

  /// 解析 EPUB2 NCX 目录。
  static List<_TocNode> _parseNcxDocument(String xmlText) {
    final doc = XmlDocument.parse(xmlText);
    final navMap = _firstLocal(doc.rootElement, 'navMap');
    if (navMap == null) return [];
    List<_TocNode> parsePoints(XmlElement parent) {
      final nodes = <_TocNode>[];
      for (final point in parent.childElements.where((e) => e.name.local == 'navPoint')) {
        var label = '';
        final navLabel = point.childElements.where((e) => e.name.local == 'navLabel').toList();
        if (navLabel.isNotEmpty) {
          final textEl = navLabel.first.childElements.where((e) => e.name.local == 'text').toList();
          if (textEl.isNotEmpty) {
            label = textEl.first.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
          }
        }
        String? href;
        final contentEls = point.childElements.where((e) => e.name.local == 'content').toList();
        if (contentEls.isNotEmpty) {
          href = contentEls.first.getAttribute('src');
        }
        final children = parsePoints(point);
        if (label.isNotEmpty || children.isNotEmpty) {
          nodes.add(_TocNode(label, href, children));
        }
      }
      return nodes;
    }

    return parsePoints(navMap);
  }

  static String? _imageSrcOf(dom.Element img) {
    if (img.localName == 'img') {
      return img.attributes['src'];
    }
    final attrs = img.attributes;
    for (final entry in attrs.entries) {
      final key = entry.key.toString().toLowerCase();
      if (key == 'href' || key == 'xlink:href' || key == 'src') {
        return entry.value;
      }
    }
    return null;
  }
}

// -----------------------------------------------------------------------------
// XHTML → ContentBlock 构建器
// -----------------------------------------------------------------------------

class _InlineStyle {
  final bool bold;
  final bool italic;
  final String? linkPath;
  final String? linkFragment;

  const _InlineStyle({
    this.bold = false,
    this.italic = false,
    this.linkPath,
    this.linkFragment,
  });

  _InlineStyle copyWith({bool? bold, bool? italic}) => _InlineStyle(
        bold: bold ?? this.bold,
        italic: italic ?? this.italic,
        linkPath: linkPath,
        linkFragment: linkFragment,
      );

  _InlineStyle withLink(String? path, String? fragment) => _InlineStyle(
        bold: bold,
        italic: italic,
        linkPath: path,
        linkFragment: fragment,
      );
}

class _XHtmlBlockBuilder {
  _XHtmlBlockBuilder({required this.imageResolver, required this.linkResolver});

  final String? Function(String href) imageResolver;
  final _LinkTarget? Function(String href) linkResolver;

  final List<ContentBlock> blocks = [];
  final Map<String, int> anchorPositions = {};

  List<InlineRun> _runs = [];
  bool _pendingSpace = false;
  bool _pendingHardSpace = false;
  bool _pendingHasNewline = false;
  bool _preserveSpace = false;
  BlockKind? _forcedKind;
  bool _listOrdered = false;
  int _listDepth = 1;

  List<ContentBlock> build(dom.Element root) {
    _walk(root, const _InlineStyle());
    _flush();
    final kept = <ContentBlock>[];
    final indexMap = <int, int>{};
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (b.kind == BlockKind.divider || b.hasImage || b.text.trim().isNotEmpty) {
        indexMap[i] = kept.length;
        kept.add(b);
      }
    }
    // 锚点在 _walk 阶段按未过滤的 blocks 下标记录；这里换算成过滤后的下标，
    // 否则遇到空段落时目录跳转/链接定位会偏移。
    if (kept.length != blocks.length && anchorPositions.isNotEmpty) {
      final remapped = <String, int>{};
      for (final entry in anchorPositions.entries) {
        final old = entry.value;
        if (old >= blocks.length) {
          remapped[entry.key] = kept.length;
          continue;
        }
        int? idx;
        for (var j = old; j < blocks.length; j++) {
          if (indexMap.containsKey(j)) {
            idx = indexMap[j];
            break;
          }
        }
        remapped[entry.key] = idx ?? kept.length;
      }
      anchorPositions
        ..clear()
        ..addAll(remapped);
    }
    return kept;
  }

  void _walk(dom.Node node, _InlineStyle style) {
    if (node is dom.Text) {
      _appendText(node.data, style);
      return;
    }
    if (node is! dom.Element) {
      if (node is dom.Document || node is dom.DocumentFragment) {
        for (final child in node.nodes) {
          _walk(child, style);
        }
      }
      return;
    }
    final el = node;
    final tag = el.localName?.toLowerCase() ?? '';
    if (tag.isEmpty) {
      for (final child in el.nodes) {
        _walk(child, style);
      }
      return;
    }
    // 忽略脚本/样式/注释类节点
    if (const {'script', 'style', 'head', 'title', 'meta', 'link', 'noscript', 'template'}.contains(tag)) {
      return;
    }
    if (const {'rt', 'rp'}.contains(tag)) return; // 拼音注释不进入正文

    // 记录锚点
    final id = el.attributes['id'];
    if (id != null && id.isNotEmpty) {
      _markAnchor(id);
    }

    // 图片
    if (tag == 'img' || tag == 'image') {
      _handleImage(el);
      return;
    }
    if (tag == 'svg') {
      _flush();
      for (final imageEl in el.querySelectorAll('image')) {
        _handleImage(imageEl);
      }
      return;
    }
    if (tag == 'br') {
      _appendLineBreak();
      return;
    }
    if (tag == 'hr') {
      _flush();
      blocks.add(ContentBlock(kind: BlockKind.divider, runs: const []));
      return;
    }

    // 标题
    if (const {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'}.contains(tag)) {
      final level = int.parse(tag.substring(1));
      _isolatedBlock(
        kind: BlockKind.heading,
        level: level,
        walkChildren: () {
          for (final child in el.nodes) {
            _walk(child, style);
          }
        },
      );
      return;
    }
    // 引用
    if (tag == 'blockquote') {
      _flush();
      final savedKind = _forcedKind;
      _forcedKind = BlockKind.quote;
      for (final child in el.nodes) {
        _walk(child, style);
      }
      _flush();
      _forcedKind = savedKind;
      return;
    }
    // 段落类
    if (const {'p', 'figcaption', 'caption', 'dt', 'dd', 'address', 'pre'}.contains(tag)) {
      final isPre = tag == 'pre';
      final savedPreserve = _preserveSpace;
      if (isPre) _preserveSpace = true;
      _isolatedBlock(
        kind: BlockKind.paragraph,
        firstLineIndent: tag == 'p' && _forcedKind == null,
        walkChildren: () {
          for (final child in el.nodes) {
            _walk(child, style);
          }
        },
      );
      _preserveSpace = savedPreserve;
      return;
    }
    // 列表
    if (tag == 'ul' || tag == 'ol') {
      _flush();
      final savedOrdered = _listOrdered;
      final savedDepth = _listDepth;
      final wasInList = _listDepth > 1;
      _listOrdered = tag == 'ol';
      if (!wasInList) _listDepth = 1;
      for (final child in el.nodes) {
        _walk(child, style);
      }
      _flush();
      _listOrdered = savedOrdered;
      _listDepth = savedDepth;
      return;
    }
    if (tag == 'li') {
      final ordered = _listOrdered;
      final level = _listDepth;
      _listDepth = level + 1;
      _isolatedBlock(
        kind: BlockKind.listItem,
        level: level,
        ordered: ordered,
        walkChildren: () {
          for (final child in el.nodes) {
            _walk(child, style);
          }
        },
      );
      _listDepth = level;
      return;
    }
    // 表格：单元格按段落处理
    if (const {'table', 'thead', 'tbody', 'tfoot', 'tr', 'dl'}.contains(tag)) {
      _flush();
      for (final child in el.nodes) {
        _walk(child, style);
      }
      return;
    }
    if (tag == 'td' || tag == 'th') {
      _isolatedBlock(
        kind: BlockKind.paragraph,
        walkChildren: () {
          for (final child in el.nodes) {
            _walk(child, style);
          }
        },
      );
      return;
    }
    // 块级容器
    if (const {
      'div',
      'section',
      'article',
      'main',
      'aside',
      'header',
      'footer',
      'nav',
      'figure',
      'center',
      'body',
      'html',
      'details',
      'summary',
      'hgroup',
    }.contains(tag)) {
      _flush();
      for (final child in el.nodes) {
        _walk(child, style);
      }
      _flush();
      return;
    }

    // 链接：记录目标文档路径与片段，解析成章节后统一换算成章节索引 + 偏移
    if (tag == 'a') {
      final href = el.attributes['href'];
      final target = href == null ? null : linkResolver(href);
      final nextStyle = style.withLink(target?.path, target?.fragment);
      for (final child in el.nodes) {
        _walk(child, nextStyle);
      }
      return;
    }

    // 行内标签
    var nextStyle = style;
    var name = tag;
    if (const {'b', 'strong'}.contains(name)) {
      nextStyle = style.copyWith(bold: true);
    } else if (const {'i', 'em', 'cite', 'var', 'dfn'}.contains(name)) {
      nextStyle = style.copyWith(italic: true);
    } else if (name == 'span' || name == 'font' || const {'small', 'big', 'sub', 'sup', 'mark', 'code', 'kbd', 'samp', 'u', 's', 'del', 'ins', 'q', 'abbr'}.contains(name)) {
      final inlineStyle = (el.attributes['style'] ?? '').toLowerCase();
      if (inlineStyle.contains('font-weight') &&
          (inlineStyle.contains('bold') || RegExp(r'font-weight\s*:\s*[6-9]00').hasMatch(inlineStyle))) {
        nextStyle = nextStyle.copyWith(bold: true);
      }
      if (inlineStyle.contains('font-style') && inlineStyle.contains('italic')) {
        nextStyle = nextStyle.copyWith(italic: true);
      }
    } else if (name == 'math') {
      // 公式保底：保留文本内容
    }
    for (final child in el.nodes) {
      _walk(child, nextStyle);
    }
  }

  void _markAnchor(String id) {
    final hasText = _runs.any((r) => !r.isImage && (r.text ?? '').trim().isNotEmpty);
    if (hasText) {
      _flush();
    }
    anchorPositions.putIfAbsent(id, () => blocks.length);
  }

  void _isolatedBlock({
    required BlockKind kind,
    int level = 1,
    bool ordered = false,
    bool firstLineIndent = false,
    required void Function() walkChildren,
  }) {
    _flush();
    final savedRuns = _runs;
    final savedSpace = _pendingSpace;
    final savedHard = _pendingHardSpace;
    final savedNewline = _pendingHasNewline;
    _runs = [];
    _pendingSpace = false;
    _pendingHardSpace = false;
    _pendingHasNewline = false;
    walkChildren();
    _flush(
      kind: kind,
      level: level,
      ordered: ordered,
      firstLineIndent: firstLineIndent,
    );
    _runs = savedRuns;
    _pendingSpace = savedSpace;
    _pendingHardSpace = savedHard;
    _pendingHasNewline = savedNewline;
  }

  void _handleImage(dom.Element el) {
    final src = _findImageSrc(el);
    if (src == null || src.trim().isEmpty) return;
    final name = imageResolver(src);
    if (name == null) return;
    _flush();
    int? width;
    int? height;
    final rawW = el.attributes['width'];
    final rawH = el.attributes['height'];
    if (rawW != null && rawH != null) {
      width = int.tryParse(rawW.replaceAll(RegExp(r'[^0-9]'), ''));
      height = int.tryParse(rawH.replaceAll(RegExp(r'[^0-9]'), ''));
      if (width == 0 || height == 0) {
        width = null;
        height = null;
      }
    }
    blocks.add(ContentBlock(
      kind: BlockKind.image,
      runs: [InlineRun.image(name, imageWidth: width, imageHeight: height)],
    ));
  }

  String? _findImageSrc(dom.Element el) {
    final attrs = el.attributes;
    for (final key in const ['src', 'href', 'xlink:href']) {
      final v = attrs[key];
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    for (final entry in attrs.entries) {
      final k = entry.key.toString().toLowerCase();
      if (k == 'href' || k.endsWith(':href') || k == 'src') {
        if (entry.value.trim().isNotEmpty) return entry.value.trim();
      }
    }
    return null;
  }

  void _appendLineBreak() {
    _pendingSpace = false;
    _pendingHardSpace = false;
    _pendingHasNewline = false;
    _runs.add(const InlineRun.text('\n'));
  }

  void _appendText(String raw, _InlineStyle style) {
    if (raw.isEmpty) return;
    final text = raw.replaceAll('\u00A0', ' ').replaceAll('\u200B', '');
    if (_preserveSpace) {
      _appendRunText(text, style);
      return;
    }
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      final isSpace = rune == 0x20 || rune == 0x09 || rune == 0x0A || rune == 0x0D || rune == 0x0C;
      if (isSpace) {
        if (!_pendingSpace) {
          _pendingSpace = true;
          _pendingHardSpace = false;
          _pendingHasNewline = false;
        }
        if (rune == 0x0A || rune == 0x0D) {
          _pendingHasNewline = true;
        } else if (rune == 0x20) {
          // 源文件里没有换行的单个空格视为有意义的空格（例如标题「第一章 初见」）；
          // 换行后的缩进空白视为排版换行，不插入空格。
          if (!_pendingHasNewline) _pendingHardSpace = true;
        }
        continue;
      }
      if (_pendingSpace) {
        if (!_needsSpaceBefore(rune, buffer)) {
          _pendingSpace = false;
        } else {
          buffer.write(' ');
          _pendingSpace = false;
        }
        _pendingHardSpace = false;
        _pendingHasNewline = false;
      }
      buffer.write(ch);
    }
    if (buffer.isNotEmpty) _appendRunText(buffer.toString(), style);
  }

  bool _needsSpaceBefore(int nextRune, StringBuffer buffer) {
    if (buffer.isEmpty && _runs.isEmpty) return false;
    String? prevText;
    if (buffer.isNotEmpty) {
      prevText = buffer.toString();
    } else {
      for (var i = _runs.length - 1; i >= 0; i--) {
        final r = _runs[i];
        if (!r.isImage && (r.text ?? '').isNotEmpty) {
          prevText = r.text;
          break;
        }
        if (r.isImage) return false;
      }
    }
    if (prevText == null) return false;
    final lastRune = prevText.runes.isEmpty ? 0 : prevText.runes.last;
    if (lastRune == 0x0A) return false;
    if (_isCjkRune(lastRune) || _isCjkRune(nextRune)) return _pendingHardSpace;
    return true;
  }

  static bool _isCjkRune(int rune) {
    return (rune >= 0x4E00 && rune <= 0x9FFF) ||
        (rune >= 0x3400 && rune <= 0x4DBF) ||
        (rune >= 0x20000 && rune <= 0x2FA1F) ||
        (rune >= 0x3000 && rune <= 0x303F) ||
        (rune >= 0xFF00 && rune <= 0xFFEF) ||
        (rune >= 0x3040 && rune <= 0x30FF) ||
        (rune >= 0xAC00 && rune <= 0xD7AF);
  }

  void _appendRunText(String text, _InlineStyle style) {
    if (text.isEmpty) return;
    if (_runs.isNotEmpty) {
      final last = _runs.last;
      if (!last.isImage &&
          last.bold == style.bold &&
          last.italic == style.italic &&
          last.linkPath == style.linkPath &&
          last.linkFragment == style.linkFragment) {
        _runs[_runs.length - 1] = InlineRun.text(
          '${last.text ?? ''}$text',
          bold: style.bold,
          italic: style.italic,
          linkPath: style.linkPath,
          linkFragment: style.linkFragment,
        );
        return;
      }
    }
    _runs.add(InlineRun.text(
      text,
      bold: style.bold,
      italic: style.italic,
      linkPath: style.linkPath,
      linkFragment: style.linkFragment,
    ));
  }

  void _flush({
    BlockKind? kind,
    int level = 1,
    bool ordered = false,
    bool firstLineIndent = false,
  }) {
    if (_runs.isEmpty) {
      _pendingSpace = false;
      _pendingHardSpace = false;
      _pendingHasNewline = false;
      return;
    }
    final cleaned = <InlineRun>[];
    for (final run in _runs) {
      if (run.isImage) {
        cleaned.add(run);
      } else {
        final t = run.text ?? '';
        if (t.isNotEmpty) {
          cleaned.add(InlineRun.text(
            t,
            bold: run.bold,
            italic: run.italic,
            linkPath: run.linkPath,
            linkFragment: run.linkFragment,
            linkChapter: run.linkChapter,
            linkOffset: run.linkOffset,
          ));
        }
      }
    }
    if (cleaned.isEmpty) {
      _runs = [];
      _pendingSpace = false;
      _pendingHardSpace = false;
      _pendingHasNewline = false;
      return;
    }
    // 去掉开头/结尾的空白（保留图片的位置关系）
    if (!cleaned.first.isImage) {
      cleaned[0] = InlineRun.text(
        (cleaned[0].text ?? '').replaceFirst(RegExp(r'^[ \t\n\r]+'), ''),
        bold: cleaned[0].bold,
        italic: cleaned[0].italic,
        linkPath: cleaned[0].linkPath,
        linkFragment: cleaned[0].linkFragment,
        linkChapter: cleaned[0].linkChapter,
        linkOffset: cleaned[0].linkOffset,
      );
    }
    if (!cleaned.last.isImage) {
      cleaned[cleaned.length - 1] = InlineRun.text(
        (cleaned.last.text ?? '').replaceFirst(RegExp(r'[ \t\n\r]+$'), ''),
        bold: cleaned.last.bold,
        italic: cleaned.last.italic,
        linkPath: cleaned.last.linkPath,
        linkFragment: cleaned.last.linkFragment,
        linkChapter: cleaned.last.linkChapter,
        linkOffset: cleaned.last.linkOffset,
      );
    }
    final finalRuns = cleaned.where((r) => r.isImage || (r.text ?? '').isNotEmpty).toList();
    if (finalRuns.isNotEmpty) {
      final resolvedKind = (kind == null || kind == BlockKind.paragraph) && _forcedKind != null
          ? _forcedKind!
          : (kind ?? BlockKind.paragraph);
      blocks.add(ContentBlock(
        kind: resolvedKind,
        runs: finalRuns,
        level: level,
        ordered: ordered,
        firstLineIndent: firstLineIndent,
      ));
    }
    _runs = [];
    _pendingSpace = false;
    _pendingHardSpace = false;
    _pendingHasNewline = false;
  }
}
