import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'backup_service.dart';
import 'import_service.dart';
import 'library_service.dart';
import 'local_store.dart';
import 'settings_service.dart';

/// 应用服务集合：统一初始化并在 Provider 中共享。
class AppServices {
  final AppPaths paths;
  final LocalStore store;
  final SettingsService settings;
  final LibraryService library;
  final ImportService importer;
  final BackupService backup;

  const AppServices({
    required this.paths,
    required this.store,
    required this.settings,
    required this.library,
    required this.importer,
    required this.backup,
  });

  /// 初始化服务并读取本地数据。
  ///
  /// [dataRoot] 仅用于测试时注入临时目录；正式运行时使用应用数据目录。
  static Future<AppServices> bootstrap({String? dataRoot}) async {
    final root = dataRoot ?? await _defaultDataRoot();
    final paths = AppPaths(root);
    await paths.ensureBaseDirs();
    final store = LocalStore(paths);
    final importer = ImportService();
    final settings = SettingsService(store);
    final library = LibraryService(paths: paths, store: store, importService: importer);
    await settings.load();
    await library.load();
    final backup = BackupService(
      paths: paths,
      store: store,
      library: library,
      settings: settings,
    );
    return AppServices(
      paths: paths,
      store: store,
      settings: settings,
      library: library,
      importer: importer,
      backup: backup,
    );
  }

  /// 数据根目录。
  ///
  /// Windows 固定为 `%APPDATA%\NovelReader\FreadBook`：早期版本按 exe 资源里的
  /// CompanyName / ProductName 推导出这个目录，用户已有数据就在这里；
  /// 即使以后修改应用显示名或版本资源，也不能改变它，否则旧数据会“消失”。
  static Future<String> _defaultDataRoot() async {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return p.join(appData, 'NovelReader', 'FreadBook');
      }
    }
    return (await getApplicationSupportDirectory()).path;
  }
}
