import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../models/chapter.dart';
import '../epub/epub_cfi.dart';
import '../epub/epub_css.dart';
import '../epub/epub_html_reader.dart';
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
  final String? fallback;

  const _ManifestItem({
    required this.id,
    required this.href,
    required this.path,
    required this.mediaType,
    required this.properties,
    this.fallback,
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
  static const Set<String> _imageExts = {..._rasterExts, 'svg'};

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
      String text;
      if (data.length >= 2 &&
          ((data[0] == 0xFF && data[1] == 0xFE) || (data[0] == 0xFE && data[1] == 0xFF))) {
        // EPUB 3.3 要求内容文档使用 UTF-8 或 UTF-16；按 BOM 识别 UTF-16。
        final littleEndian = data[0] == 0xFF && data[1] == 0xFE;
        final units = <int>[];
        for (var i = 2; i + 1 < data.length; i += 2) {
          units.add(littleEndian ? data[i] | (data[i + 1] << 8) : (data[i] << 8) | data[i + 1]);
        }
        text = String.fromCharCodes(units);
      } else {
        text = utf8.decode(data, allowMalformed: true);
      }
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
        fallback: item.getAttribute('fallback'),
      );
    }
    if (manifest.isEmpty) {
      throw const FormatException('EPUB 内容清单为空，无法解析。');
    }

    // spine
    final spineTocId = spineEl.getAttribute('toc');
    final spineItems = <_ManifestItem>[];
    final spinePaths = <String>[];
    final spineCfiByPath = <String, String>{};
    int xmlChildStep(XmlElement parent, XmlElement child) {
      final children = parent.childElements.toList();
      final idx = children.indexOf(child);
      return (idx < 0 ? 1 : idx + 1) * 2;
    }
    final spineStep = xmlChildStep(opfRoot, spineEl);
    final spineId = spineEl.getAttribute('id');
    final spineStepText = '/$spineStep${(spineId == null || spineId.isEmpty) ? '' : '[${EpubCfi.escapeAssertion(spineId)}]'}';
    final itemrefs = _byLocal(spineEl, 'itemref');
    for (final itemref in itemrefs) {
      final itemrefStep = xmlChildStep(spineEl, itemref);
      // 即使 linear=no 也计入 itemref 的元素序号，保证 CFI 稳定。
      final itemrefId = itemref.getAttribute('id');
      final prefix = '$spineStepText/$itemrefStep${(itemrefId == null || itemrefId.isEmpty) ? '' : '[${EpubCfi.escapeAssertion(itemrefId)}]'}';
      final isLinear = (itemref.getAttribute('linear') ?? '').toLowerCase() != 'no';
      final idref = itemref.getAttribute('idref');
      if (idref == null) continue;
      final item = manifest[idref];
      if (item == null) continue;
      // 非线性 spine 项通常用于脚注/补充页面。目录导航文档（nav）不重复当正文，
      // 其余非线性项保留，确保书内链接目标不丢失。
      final isNav = item.properties.split(RegExp(r'\s+')).contains('nav');
      if (!isLinear && isNav) continue;
      // 按 EPUB 规范沿 manifest fallback 链寻找可阅读的内容类型。
      var resolved = item;
      var fallbackDepth = 0;
      while (!_isReadableSpineItem(resolved) &&
          resolved.fallback != null &&
          manifest.containsKey(resolved.fallback)) {
        if (fallbackDepth++ > 16) break;
        final next = manifest[resolved.fallback]!;
        if (identical(next, resolved)) break;
        resolved = next;
      }
      if (!_isReadableSpineItem(resolved)) continue;
      if (!spinePaths.contains(resolved.path)) {
        spineItems.add(resolved);
        spinePaths.add(resolved.path);
        spineCfiByPath[resolved.path] = prefix;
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
      final entry = findEntry(item.path);
      if (entry == null) return false;
      final data = entry.readBytes() ?? entry.content;
      if (data.isEmpty) return false;
      if (_rasterExts.contains(ext)) {
        coverBytes = data;
        coverExt = ext;
        return true;
      }
      if (ext == 'svg') {
        // SVG 封面：提取内嵌栅格图片作为书架封面。
        try {
          final svgDoc = html_parser.parse(readText(entry));
          final baseDir = p.posix.dirname(item.path) == '.' ? '' : p.posix.dirname(item.path);
          for (final image in svgDoc.querySelectorAll('image')) {
            final src = _imageSrcOf(image);
            if (src == null || src.startsWith('data:')) continue;
            final imgPath = resolvePath(baseDir, src);
            final imgExt = _extOf(imgPath);
            if (!_rasterExts.contains(imgExt)) continue;
            final imgEntry = findEntry(imgPath);
            if (imgEntry == null) continue;
            final imgData = imgEntry.readBytes() ?? imgEntry.content;
            if (imgData.isEmpty) continue;
            coverBytes = imgData;
            coverExt = imgExt;
            return true;
          }
        } catch (_) {}
        // 纯矢量 SVG 也可直接保存为封面（由阅读器用 SVG 渲染器显示）。
        coverBytes = data;
        coverExt = 'svg';
        return true;
      }
      return false;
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
              if (!_imageExts.contains(ext)) continue;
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
          .where((i) => _imageExts.contains(_extOf(i.path)))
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
      if (!_imageExts.contains(ext)) return null;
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
      if (!_imageExts.contains(ext)) return null;
      final entry = findEntry(path);
      if (entry == null) return null;
      final data = entry.readBytes() ?? entry.content;
      final name = registerImageBytes(data, ext);
      if (name != null) imageNameByPath[path] = name;
      return name;
    }

    /// 解析书内链接：内部链接返回目标文档路径与片段，外部链接返回 URL。
    EpubLinkTarget? resolveLinkTarget(String docPath, String href) {
      final raw = href.trim();
      if (raw.isEmpty) return null;
      final lower = raw.toLowerCase();
      if (lower.startsWith('http://') ||
          lower.startsWith('https://') ||
          lower.startsWith('mailto:') ||
          lower.startsWith('tel:')) {
        return EpubLinkTarget(external: raw);
      }
      if (lower.startsWith('//')) {
        return EpubLinkTarget(external: 'https:$raw');
      }
      if (lower.startsWith('javascript:') ||
          lower.startsWith('data:') ||
          lower.startsWith('ftp:') ||
          lower.startsWith('file:')) {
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
      return EpubLinkTarget(
        docPath: targetPath,
        fragment: fragment == null || fragment.isEmpty ? null : fragment,
      );
    }

    // CSS 文件解析缓存：同一本书的多个章节通常链接同一份样式表。
    final cssFileCache = <String, List<EpubCssRule>>{};

    List<EpubCssRule> loadCssFile(String cssPath) {
      final cached = cssFileCache[cssPath];
      if (cached != null) return cached;
      final entry = findEntry(cssPath);
      if (entry == null) {
        cssFileCache[cssPath] = const [];
        return const [];
      }
      try {
        final sheet = EpubCssParser.parse(
          readText(entry),
          baseUrl: cssPath,
          importLoader: (href, baseUrl) {
            final clean = href.split('#').first.split('?').first.trim();
            if (clean.isEmpty) return null;
            final baseDir = (baseUrl == null || baseUrl.isEmpty)
                ? ''
                : (p.posix.dirname(baseUrl) == '.' ? '' : p.posix.dirname(baseUrl));
            final target = resolvePath(baseDir, clean);
            final imported = findEntry(target);
            if (imported == null) return null;
            return (css: readText(imported), baseUrl: target);
          },
        );
        cssFileCache[cssPath] = sheet.rules;
        return sheet.rules;
      } catch (_) {
        cssFileCache[cssPath] = const [];
        return const [];
      }
    }

    List<EpubCssRule> collectDocumentStyles(dom.Document doc, String docPath) {
      final rules = <EpubCssRule>[];
      var order = 0;
      void append(List<EpubCssRule> source) {
        for (final r in source) {
          rules.add(EpubCssRule(
            selectors: r.selectors,
            declarations: r.declarations,
            order: order++,
          ));
        }
      }

      final docDir = p.posix.dirname(docPath) == '.' ? '' : p.posix.dirname(docPath);
      for (final el in doc.querySelectorAll('link, style')) {
        final tag = (el.localName ?? '').toLowerCase();
        if (tag == 'style') {
          final cssText = el.text;
          if (cssText.trim().isEmpty) continue;
          try {
            final sheet = EpubCssParser.parse(
              cssText,
              baseUrl: docPath,
              importLoader: (href, baseUrl) {
                final clean = href.split('#').first.split('?').first.trim();
                if (clean.isEmpty) return null;
                final baseDir = (baseUrl == null || baseUrl.isEmpty)
                    ? ''
                    : (p.posix.dirname(baseUrl) == '.' ? '' : p.posix.dirname(baseUrl));
                final target = resolvePath(baseDir, clean);
                final imported = findEntry(target);
                if (imported == null) return null;
                return (css: readText(imported), baseUrl: target);
              },
            );
            append(sheet.rules);
          } catch (_) {}
          continue;
        }
        final rel = (el.attributes['rel'] ?? '').toLowerCase().split(RegExp(r'\s+'));
        if (!rel.contains('stylesheet') || rel.contains('alternate')) continue;
        final media = (el.attributes['media'] ?? '').toLowerCase();
        if (media.contains('print') && !media.contains('screen') && !media.contains('all')) {
          continue;
        }
        final href = el.attributes['href'];
        if (href == null || href.trim().isEmpty) continue;
        final clean = href.split('#').first.split('?').first.trim();
        final cssPath = resolvePath(docDir, clean);
        if (cssPath.isEmpty) continue;
        append(loadCssFile(cssPath));
      }
      return rules;
    }

    final docBuilds = <_DocumentBuild>[];
    for (final item in spineItems) {
      final entry = findEntry(item.path);
      if (entry == null) continue;
      final isSvgSpine =
          item.mediaType == 'image/svg+xml' || item.path.toLowerCase().endsWith('.svg');
      if (isSvgSpine) {
        final svgText = readText(entry);
        final imageName = resolveImage(item.path, p.posix.basename(item.path));
        if (imageName != null) {
          final dims = _svgImageDimensions(svgText);
          docBuilds.add(_DocumentBuild(
            path: item.path,
            blocks: [
              ContentBlock(
                kind: BlockKind.image,
                runs: [
                  InlineRun.image(
                    imageName,
                    imageWidth: dims?.$1,
                    imageHeight: dims?.$2,
                  ),
                ],
              ),
            ],
            anchorPositions: const {},
          ));
        }
        continue;
      }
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
          final rules = collectDocumentStyles(doc, item.path);
          final reader = EpubHtmlReader(
            imageResolver: (href) => resolveImage(item.path, href),
            linkResolver: (href) => resolveLinkTarget(item.path, href),
            styleResolver: EpubStyleResolver(EpubStyleSheet(rules)),
            cfiPrefix: spineCfiByPath[item.path],
          );
          final result = reader.build(body);
          blocks = result.blocks;
          anchors = result.anchorPositions;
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
          if (run.isImage ||
              run.linkHref != null ||
              (run.linkPath == null && run.linkChapter == null)) {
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
          newRuns.add(InlineRun(
            text: run.text,
            bold: run.bold,
            italic: run.italic,
            underline: run.underline,
            strikethrough: run.strikethrough,
            overline: run.overline,
            color: run.color,
            backgroundColor: run.backgroundColor,
            borderColor: run.borderColor,
            borderWidth: run.borderWidth,
            borderSides: run.borderSides,
            borderRadius: run.borderRadius,
            paddingHorizontal: run.paddingHorizontal,
            paddingVertical: run.paddingVertical,
            fontScale: run.fontScale,
            fontFamily: run.fontFamily,
            sourceCfi: run.sourceCfi,
            sourceOffset: run.sourceOffset,
            linkChapter: targetChapter,
            linkOffset: targetChapter == null ? null : targetOffset,
          ));
          changed = true;
        }
        newBlocks.add(block.copyWith(runs: newRuns));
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

  /// spine 项是否可直接作为阅读内容解析（XHTML/HTML/SVG）。
  static bool _isReadableSpineItem(_ManifestItem item) {
    final media = item.mediaType.trim().toLowerCase();
    final ext = _extOf(item.path);
    if (media == 'application/xhtml+xml' || media == 'text/html' || media == 'image/svg+xml') {
      return true;
    }
    if (const {'xhtml', 'html', 'htm', 'svg'}.contains(ext) &&
        (media.isEmpty || media.contains('xml') || media.contains('html'))) {
      return true;
    }
    return false;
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
      case 'image/svg+xml':
        return 'svg';
      case 'image/png':
      default:
        return 'png';
    }
  }

  /// 读取 SVG 的 width/height（无则回退 viewBox 尺寸）。
  static (int, int)? _svgImageDimensions(String svgText) {
    final tagMatch = RegExp(r'<svg\b[^>]*>', caseSensitive: false, dotAll: true).firstMatch(svgText);
    if (tagMatch == null) return null;
    final tag = tagMatch.group(0)!;
    String? attr(String name) {
      final m = RegExp('$name\\s*=\\s*["\']([^"\']+)["\']', caseSensitive: false)
          .firstMatch(tag);
      return m?.group(1);
    }

    int? parseDim(String? raw) {
      if (raw == null) return null;
      final m = RegExp(r'^\s*([0-9]+(?:\.[0-9]+)?)').firstMatch(raw);
      if (m == null) return null;
      final v = double.tryParse(m.group(1)!);
      if (v == null || v <= 0) return null;
      return v.round();
    }

    var w = parseDim(attr('width'));
    var h = parseDim(attr('height'));
    if (w == null || h == null) {
      final vb = attr('viewBox')?.trim().split(RegExp(r'[\s,]+')) ?? const [];
      if (vb.length == 4) {
        w ??= parseDim(vb[2]);
        h ??= parseDim(vb[3]);
      }
    }
    if (w == null || h == null) return null;
    return (w, h);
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
