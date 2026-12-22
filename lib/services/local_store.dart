import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'app_paths.dart';

/// 简单的本地 JSON / 二进制文件存储。
class LocalStore {
  final AppPaths paths;

  LocalStore(this.paths);

  File file(String relativePath) => File(paths.abs(relativePath));

  Future<bool> exists(String relativePath) => file(relativePath).exists();

  /// 读取 JSON（对象或数组）；文件不存在返回 null；JSON 非法时抛 [FormatException]。
  Future<dynamic> readJson(String relativePath) async {
    final f = file(relativePath);
    if (!await f.exists()) return null;
    final text = await f.readAsString();
    if (text.trim().isEmpty) return null;
    return jsonDecode(text);
  }

  Future<Map<String, dynamic>?> readJsonMap(String relativePath) async {
    final data = await readJson(relativePath);
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  /// 写入 JSON（先写临时文件再替换，避免写到一半损坏）。
  Future<void> writeJson(String relativePath, Object? data, {bool pretty = false}) async {
    final text = pretty
        ? const JsonEncoder.withIndent('  ').convert(data)
        : jsonEncode(data);
    await writeString(relativePath, text);
  }

  Future<void> writeString(String relativePath, String text) async {
    final target = file(relativePath);
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await _replace(tmp, target);
  }

  Future<void> writeBytes(String relativePath, List<int> bytes) async {
    final target = file(relativePath);
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await _replace(tmp, target);
  }

  Future<void> _replace(File tmp, File target) async {
    try {
      await tmp.rename(target.path);
    } on FileSystemException {
      // Windows 上目标文件已存在时 rename 可能失败，先删除再重命名。
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
    }
  }

  Future<Uint8List?> readBytes(String relativePath) async {
    final f = file(relativePath);
    if (!await f.exists()) return null;
    return f.readAsBytes();
  }

  Future<void> delete(String relativePath) async {
    final f = file(relativePath);
    if (await f.exists()) await f.delete();
  }

  Future<void> deleteDirectory(String relativePath) async {
    final d = Directory(paths.abs(relativePath));
    if (await d.exists()) await d.delete(recursive: true);
  }

  /// 读取文本文件内容（UTF-8），用于字体许可等资源。
  Future<String> readAssetText(String assetPath) async {
    return File(assetPath).readAsString();
  }

  /// 列出某目录下的文件（相对路径）。目录不存在返回空。
  Future<List<String>> listFiles(String relativeDir) async {
    final d = Directory(paths.abs(relativeDir));
    if (!await d.exists()) return const [];
    final files = <String>[];
    await for (final entity in d.list(recursive: false, followLinks: false)) {
      if (entity is File) {
        files.add(p.basename(entity.path));
      }
    }
    files.sort();
    return files;
  }

  /// 递归计算目录内文件总大小（字节）。
  Future<int> directorySize(String relativeDir) async {
    final d = Directory(paths.abs(relativeDir));
    if (!await d.exists()) return 0;
    var total = 0;
    await for (final entity in d.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }
}
