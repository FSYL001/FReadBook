import 'dart:convert';

import '../core/app_config.dart';
import '../core/utils/format.dart';
import '../models/app_settings.dart';
import '../models/backup.dart';
import '../models/reading_settings.dart';
import 'app_paths.dart';
import 'library_service.dart';
import 'local_store.dart';
import 'settings_service.dart';

/// 备份导入结果摘要。
class BackupImportSummary {
  final int matchedBooks;
  final List<String> unmatchedTitles;
  final bool settingsApplied;
  final int mergedBookmarks;
  final int mergedNotes;

  const BackupImportSummary({
    required this.matchedBooks,
    required this.unmatchedTitles,
    required this.settingsApplied,
    required this.mergedBookmarks,
    required this.mergedNotes,
  });

  int get unmatchedCount => unmatchedTitles.length;
}

/// 数据导出/导入/自动备份/恢复/清空。
class BackupService {
  BackupService({
    required this.paths,
    required this.store,
    required this.library,
    required this.settings,
  });

  final AppPaths paths;
  final LocalStore store;
  final LibraryService library;
  final SettingsService settings;

  static const String _formatTag = 'fread-backup';
  static const String _legacyFormatTag = 'freadbook-backup';

  // ---------------------------------------------------------------------------
  // 导出
  // ---------------------------------------------------------------------------

  /// 构建导出数据（JSON 对象），不包含书籍文件本体与封面。
  Map<String, dynamic> buildExportData({String note = 'manual'}) {
    final groupNames = <String, String>{
      for (final g in library.groups) g.id: g.name,
    };
    return {
      'format': _formatTag,
      'formatVersion': AppConfig.backupFormatVersion,
      'app': AppConfig.appName,
      'appVersion': AppConfig.version,
      'exportedAt': DateTime.now().toIso8601String(),
      'note': note,
      'settings': {
        'app': settings.app.toJson(),
        'reader': settings.reader.toJson(),
      },
      'stats': {
        'totalReadingSeconds': library.totalReadingSeconds,
        'bookCount': library.allBooks.length,
      },
      'groups': library.groups
          .map((g) => {'name': g.name, 'createdAt': g.createdAt.toIso8601String()})
          .toList(growable: false),
      'books': library.allBooks
          .map((b) => exportBookEntry(b, groupName: groupNames[b.groupId]))
          .toList(growable: false),
      'pendingRestores': library.pendingRestores.map((p) => p.toJson()).toList(growable: false),
    };
  }

  /// 导出为格式化后的 JSON 字符串。
  String buildExportJson({String note = 'manual'}) {
    return const JsonEncoder.withIndent('  ').convert(buildExportData(note: note));
  }

  // ---------------------------------------------------------------------------
  // 自动备份
  // ---------------------------------------------------------------------------

  String _autoBackupName(DateTime now) {
    final ms = now.millisecond.toString().padLeft(3, '0');
    return 'auto_${formatTimestampCompact(now)}_$ms.json';
  }

  /// 生成一份自动备份，返回相对路径；保留最近 [AppConfig.autoBackupKeepCount] 份。
  Future<String> createAutoBackup(String reason) async {
    final now = DateTime.now();
    final name = _autoBackupName(now);
    final rel = '${AppPaths.backupDirName}/$name';
    await store.writeJson(rel, buildExportData(note: 'auto:$reason'), pretty: true);
    await _pruneAutoBackups();
    return rel;
  }

  Future<void> _pruneAutoBackups() async {
    final files = await _listAutoBackupFiles();
    // 文件名以时间戳排序，越新越大；保留最新 N 份
    if (files.length <= AppConfig.autoBackupKeepCount) return;
    for (final name in files.sublist(AppConfig.autoBackupKeepCount)) {
      await store.delete('${AppPaths.backupDirName}/$name');
    }
  }

  Future<List<String>> _listAutoBackupFiles() async {
    final names = await store.listFiles(AppPaths.backupDirName);
    final auto = names.where((n) => n.startsWith('auto_') && n.endsWith('.json')).toList();
    auto.sort((a, b) => b.compareTo(a));
    return auto;
  }

  /// 列出本机自动备份（最新的在前）。
  Future<List<({String name, DateTime time, int size})>> listAutoBackups() async {
    final files = await _listAutoBackupFiles();
    final result = <({String name, DateTime time, int size})>[];
    for (final name in files) {
      final rel = '${AppPaths.backupDirName}/$name';
      final bytes = await store.readBytes(rel);
      DateTime time = DateTime.fromMillisecondsSinceEpoch(0);
      // auto_yyyyMMdd_HHmmss_SSS.json
      final m = RegExp(r'^auto_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})_(\d{3})\.json$').firstMatch(name);
      if (m != null) {
        time = DateTime(
          int.parse(m.group(1)!),
          int.parse(m.group(2)!),
          int.parse(m.group(3)!),
          int.parse(m.group(4)!),
          int.parse(m.group(5)!),
          int.parse(m.group(6)!),
          int.parse(m.group(7)!),
        );
      }
      result.add((name: name, time: time, size: bytes?.length ?? 0));
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // 导入 / 恢复
  // ---------------------------------------------------------------------------

  /// 从 JSON 字符串导入备份并合并到当前书库。
  Future<BackupImportSummary> importFromJsonString(
    String raw, {
    bool createBackupBefore = true,
  }) async {
    final Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('备份文件内容不是 JSON 对象。');
      }
      data = Map<String, dynamic>.from(decoded);
    } on FormatException catch (e) {
      if (e.message.contains('备份')) rethrow;
      throw const FormatException('备份文件不是有效的 JSON 格式，无法读取。');
    }
    final formatTag = data['format'];
    if (formatTag != _formatTag && formatTag != _legacyFormatTag) {
      throw const FormatException('不是本应用导出的备份文件，无法导入。');
    }
    final version = (data['formatVersion'] as num?)?.toInt();
    if (version == null || version < 1) {
      throw const FormatException('备份文件缺少版本信息，无法导入。');
    }
    if (version > AppConfig.backupFormatVersion) {
      throw FormatException('备份文件来自更高版本的应用（v$version），当前版本暂不支持导入。');
    }
    final rawBooks = data['books'];
    if (rawBooks is! List) {
      throw const FormatException('备份文件中缺少书籍数据，无法导入。');
    }

    if (createBackupBefore) {
      await createAutoBackup('before_import');
    }

    // 1. 先处理分组名称：本地已有同名分组就复用，否则新建
    final groupNames = <String>{};
    final rawGroups = data['groups'];
    if (rawGroups is List) {
      for (final g in rawGroups.whereType<Map>()) {
        final name = (g['name'] as String? ?? '').trim();
        if (name.isNotEmpty) groupNames.add(name);
      }
    }
    for (final raw in rawBooks.whereType<Map>()) {
      final name = (raw['groupName'] as String? ?? '').trim();
      if (name.isNotEmpty) groupNames.add(name);
    }
    for (final name in groupNames) {
      library.ensureGroupByName(name);
    }

    // 2. 阅读时长总计时
    final stats = data['stats'];
    if (stats is Map) {
      final total = (stats['totalReadingSeconds'] as num?)?.toInt();
      if (total != null && total >= 0) library.setTotalReadingSeconds(total);
    }

    // 3. 书名/作者匹配恢复
    var matched = 0;
    final unmatchedTitles = <String>[];
    var mergedBookmarks = 0;
    var mergedNotes = 0;

    void handleEntry(Map<String, dynamic> entry, {required bool fromPending}) {
      final title = (entry['title'] as String? ?? '').trim();
      final author = (entry['author'] as String? ?? '佚名').trim();
      if (title.isEmpty) return;
      final local = library.findBookForRestore(title, author);
      if (local != null) {
        final before = local;
        final updated = applyBackupEntryToBook(
          local,
          entry,
          resolveGroupId: (name) => library.ensureGroupByName(name).id,
        );
        library.applyBackupBook(updated);
        matched++;
        mergedBookmarks += _countNew(before.bookmarks.map((b) => b.id), updated.bookmarks.map((b) => b.id));
        mergedNotes += _countNew(before.notes.map((n) => n.id), updated.notes.map((n) => n.id));
      } else {
        final pendingData = fromPending ? (entry['data'] is Map ? Map<String, dynamic>.from(entry['data'] as Map) : entry) : entry;
        library.addPendingRestore(PendingRestore(
          title: title,
          author: author,
          data: pendingData,
          savedAt: DateTime.now(),
        ));
        if (!unmatchedTitles.contains('《$title》')) unmatchedTitles.add('《$title》');
      }
    }

    for (final raw in rawBooks.whereType<Map>()) {
      handleEntry(Map<String, dynamic>.from(raw), fromPending: false);
    }
    // 4. 备份文件里原有的「未匹配待恢复」记录也一并合并
    final rawPending = data['pendingRestores'];
    if (rawPending is List) {
      for (final raw in rawPending.whereType<Map>()) {
        final dataMap = raw['data'];
        final entry = dataMap is Map ? Map<String, dynamic>.from(dataMap) : <String, dynamic>{};
        final title = (raw['title'] as String? ?? entry['title'] as String? ?? '').trim();
        final author = (raw['author'] as String? ?? entry['author'] as String? ?? '佚名').trim();
        entry['title'] = title;
        entry['author'] = author;
        handleEntry(entry, fromPending: true);
      }
    }

    // 5. 恢复设置（主题、阅读设置；头像不覆盖）
    var settingsApplied = false;
    final rawSettings = data['settings'];
    if (rawSettings is Map) {
      final s = Map<String, dynamic>.from(rawSettings);
      ReaderSettings? reader;
      AppSettings? app;
      if (s['reader'] is Map) {
        reader = ReaderSettings.fromJson(Map<String, dynamic>.from(s['reader'] as Map));
      }
      if (s['app'] is Map) {
        app = AppSettings.fromJson(Map<String, dynamic>.from(s['app'] as Map));
      }
      if (reader != null) {
        settings.applyBackup(app: app ?? settings.app, reader: reader);
        settingsApplied = true;
      } else if (app != null) {
        settings.applyBackup(app: app, reader: settings.reader);
        settingsApplied = true;
      }
    }

    await library.flush();
    await settings.flush();
    return BackupImportSummary(
      matchedBooks: matched,
      unmatchedTitles: unmatchedTitles,
      settingsApplied: settingsApplied,
      mergedBookmarks: mergedBookmarks,
      mergedNotes: mergedNotes,
    );
  }

  int _countNew(Iterable<String> beforeIds, Iterable<String> afterIds) {
    final before = beforeIds.toSet();
    var count = 0;
    for (final id in afterIds) {
      if (!before.contains(id)) count++;
    }
    return count;
  }

  /// 从最近一份自动备份恢复；没有自动备份时返回 null。
  Future<BackupImportSummary?> restoreLatestAutoBackup() async {
    final files = await _listAutoBackupFiles();
    if (files.isEmpty) return null;
    final latest = files.first;
    final bytes = await store.readBytes('${AppPaths.backupDirName}/$latest');
    if (bytes == null) return null;
    final raw = utf8.decode(bytes, allowMalformed: true);
    return importFromJsonString(raw, createBackupBefore: true);
  }

  /// 清空全部数据（清空前自动备份，自动备份保留）。
  Future<void> clearAllData() async {
    await createAutoBackup('before_clear');
    await library.clearAllData();
    settings.resetAllDefaults();
    await library.flush();
    await settings.flush();
  }
}
