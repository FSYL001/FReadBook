import 'dart:io';

import 'package:path/path.dart' as p;

/// 应用数据目录结构集中管理。所有持久化路径都是相对于 [root] 的相对路径，
/// 便于测试时注入临时目录、也便于以后迁移数据根目录。
class AppPaths {
  final String root;

  AppPaths(this.root);

  String abs(String relativePath) => p.join(root, relativePath);

  Directory get rootDir => Directory(root);

  static const String libraryFile = 'library.json';
  static const String settingsFile = 'settings.json';
  static const String backupDirName = 'backups';
  static const String latestBackupPointer = 'backups/latest.txt';

  String bookContentRel(String bookId) => 'books/$bookId/chapters.json';

  String bookImagesRel(String bookId) => 'books/$bookId/images';

  String bookFileRel(String bookId, String ext) =>
      'files/$bookId.${ext.toLowerCase()}';

  String coverRel(String bookId, String ext) =>
      'covers/$bookId.${ext.toLowerCase()}';

  String avatarRel(String ext) => 'avatars/avatar.${ext.toLowerCase()}';

  /// 创建所有基础目录。
  Future<void> ensureBaseDirs() async {
    for (final dir in ['books', 'files', 'covers', 'avatars', backupDirName]) {
      await Directory(abs(dir)).create(recursive: true);
    }
  }

  /// 删除某本书的全部数据（章节、图片、封面、原始文件副本）。
  Future<void> deleteBookData(String bookId, String? coverPath) async {
    await _deleteIfExists(abs('books/$bookId'));
    if (coverPath != null && coverPath.isNotEmpty) {
      await _deleteIfExists(abs(coverPath));
    }
    final booksDir = Directory(abs('books/../files'));
    if (await booksDir.exists()) {
      await for (final entity in booksDir.list()) {
        final name = p.basename(entity.path);
        if (name.startsWith('$bookId.')) {
          await _deleteIfExists(entity.path);
        }
      }
    }
  }

  Future<void> _deleteIfExists(String path) async {
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.notFound) return;
    try {
      await FileSystemEntity.type(path) == FileSystemEntityType.directory
          ? Directory(path).delete(recursive: true)
          : File(path).delete();
    } catch (_) {
      // 删除失败时忽略（例如文件被占用），下次清理时再处理。
    }
  }
}
