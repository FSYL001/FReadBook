import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../core/parsers/epub_parser.dart';
import '../core/parsers/txt_parser.dart';
import '../core/utils/image_dimensions.dart';
import '../models/book.dart';
import '../models/chapter.dart';

/// 一次导入解析后的完整结果（尚未写入书库）。
class ParsedBook {
  final String title;
  final String author;
  final String description;
  final BookType type;
  final String? encoding;
  final BookContent content;
  final Uint8List? coverBytes;
  final String? coverExtension;
  final Map<String, Uint8List> images;
  final String fileExtension;

  /// 书内无目录，需要询问用户是否启用智能识别。
  final bool needsSmartSplit;

  /// 本次解析是否使用了智能识别分章。
  final bool smartSplit;

  const ParsedBook({
    required this.title,
    required this.author,
    required this.description,
    required this.type,
    this.encoding,
    required this.content,
    this.coverBytes,
    this.coverExtension,
    required this.images,
    required this.fileExtension,
    required this.needsSmartSplit,
    required this.smartSplit,
  });

  int get wordCount => content.chapters.fold<int>(0, (sum, c) => sum + c.wordCount);
}

/// 导入解析服务：把 TXT / EPUB 字节解析为统一的章节内容结构。
class ImportService {
  ImportService();

  /// 解析文件字节。
  ///
  /// [smartSplit] 仅在 EPUB 无目录时需要询问用户后传入；TXT 忽略此参数。
  Future<ParsedBook> parseBytes(
    Uint8List bytes,
    String fileName, {
    bool smartSplit = false,
  }) async {
    final ext = p.extension(fileName).toLowerCase().replaceFirst('.', '');
    final baseTitle = p.basenameWithoutExtension(fileName).trim();
    if (ext == 'txt') {
      try {
        final result = TxtParser.parse(bytes, fallbackTitle: baseTitle);
        return ParsedBook(
          title: baseTitle.isEmpty ? '未命名' : baseTitle,
          author: '佚名',
          description: '',
          type: BookType.txt,
          encoding: result.encoding,
          content: result.content,
          images: const {},
          fileExtension: 'txt',
          needsSmartSplit: false,
          smartSplit: false,
        );
      } on FormatException {
        rethrow;
      } catch (e) {
        throw FormatException('TXT 文件解析失败：$e');
      }
    }
    if (ext == 'epub') {
      try {
        final result = EpubParser.parse(
          bytes,
          fallbackTitle: baseTitle,
          smartSplit: smartSplit,
        );
        final content = await _fillImageDimensions(result.content, result.images);
        return ParsedBook(
          title: result.title,
          author: result.author.isEmpty ? '佚名' : result.author,
          description: result.description,
          type: BookType.epub,
          encoding: null,
          content: content,
          coverBytes: result.coverBytes,
          coverExtension: result.coverBytes == null ? null : (result.coverExtension ?? 'jpg'),
          images: result.images,
          fileExtension: 'epub',
          needsSmartSplit: result.needsSmartSplit,
          smartSplit: result.usedSmartSplit,
        );
      } on FormatException {
        rethrow;
      } catch (e) {
        throw FormatException('EPUB 文件解析失败：$e');
      }
    }
    throw FormatException('不支持的文件类型「.$ext」，仅支持导入 TXT 或 EPUB 文件。');
  }

  /// 为 EPUB 中的图片补充原始宽高（分页排版需要）。
  Future<BookContent> _fillImageDimensions(
    BookContent content,
    Map<String, Uint8List> images,
  ) async {
    final dims = <String, ({int width, int height})?>{};
    Future<({int width, int height})?> dimsOf(String name) async {
      if (dims.containsKey(name)) return dims[name];
      final bytes = images[name];
      if (bytes == null) {
        dims[name] = null;
        return null;
      }
      final d = await decodeImageDimensions(bytes);
      dims[name] = d;
      return d;
    }

    var changed = false;
    final chapters = <Chapter>[];
    for (final chapter in content.chapters) {
      if (!chapter.blocks.any((b) => b.runs.any((r) => r.isImage && r.imageWidth == null))) {
        chapters.add(chapter);
        continue;
      }
      final blocks = <ContentBlock>[];
      for (final block in chapter.blocks) {
        if (!block.runs.any((r) => r.isImage)) {
          blocks.add(block);
          continue;
        }
        final runs = <InlineRun>[];
        for (final run in block.runs) {
          if (run.isImage && (run.imageWidth == null || run.imageHeight == null)) {
            final d = await dimsOf(run.image!);
            if (d != null) {
              changed = true;
              runs.add(run.copyWith(imageWidth: d.width, imageHeight: d.height));
              continue;
            }
          }
          runs.add(run);
        }
        blocks.add(block.copyWith(runs: runs));
      }
      chapters.add(Chapter(
        title: chapter.title,
        volumeTitle: chapter.volumeTitle,
        blocks: blocks,
      ));
    }
    if (!changed) return content;
    return BookContent(chapters: chapters, splitNotice: content.splitNotice);
  }
}
