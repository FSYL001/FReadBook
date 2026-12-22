import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../models/reading_settings.dart';
import 'app_paths.dart';
import 'local_store.dart';

/// 应用设置与阅读设置（全局共享，立即生效并持久化）。
class SettingsService extends ChangeNotifier {
  SettingsService(this.store);

  final LocalStore store;

  AppSettings _app = const AppSettings();
  ReaderSettings _reader = const ReaderSettings();
  bool _loaded = false;
  Future<void> _saveChain = Future.value();

  AppSettings get app => _app;
  ReaderSettings get reader => _reader;
  bool get loaded => _loaded;

  Future<void> load() async {
    try {
      final data = await store.readJsonMap(AppPaths.settingsFile);
      if (data != null) {
        final appRaw = data['app'];
        final readerRaw = data['reader'];
        if (appRaw is Map) {
          _app = AppSettings.fromJson(Map<String, dynamic>.from(appRaw));
        }
        if (readerRaw is Map) {
          _reader = ReaderSettings.fromJson(Map<String, dynamic>.from(readerRaw));
        }
      }
    } on FormatException {
      // 配置文件损坏：保留默认设置，不覆盖原文件（下次保存时才覆盖）。
    }
    _loaded = true;
    notifyListeners();
  }

  void _scheduleSave() {
    final payload = {
      'version': 1,
      'app': _app.toJson(),
      'reader': _reader.toJson(),
    };
    _saveChain = _saveChain
        .then((_) => store.writeJson(AppPaths.settingsFile, payload))
        .catchError((Object _) {});
  }

  /// 等待已排队的保存完成。
  Future<void> flush() => _saveChain;

  // ---------------------------------------------------------------------------
  // 应用设置
  // ---------------------------------------------------------------------------

  void setThemeMode(AppThemeMode mode) {
    if (_app.themeMode == mode) return;
    _app = _app.copyWith(themeMode: mode);
    notifyListeners();
    _scheduleSave();
  }

  void setThemeColor(int color) {
    if (_app.themeColor == color) return;
    _app = _app.copyWith(themeColor: color);
    notifyListeners();
    _scheduleSave();
  }

  void setAvatarPath(String? relativePath) {
    _app = _app.copyWith(avatarPath: relativePath, clearAvatar: relativePath == null);
    notifyListeners();
    _scheduleSave();
  }

  /// 更新个人资料（昵称、简介）。
  void updateProfile({String? nickname, String? bio}) {
    final nextNickname = (nickname ?? _app.nickname).trim();
    final nextBio = (bio ?? _app.bio).trim();
    final safeNickname = nextNickname.isEmpty ? AppSettings.defaultNickname : nextNickname;
    final safeBio = nextBio.isEmpty ? AppSettings.defaultBio : nextBio;
    if (safeNickname == _app.nickname && safeBio == _app.bio) return;
    _app = _app.copyWith(nickname: safeNickname, bio: safeBio);
    notifyListeners();
    _scheduleSave();
  }

  // ---------------------------------------------------------------------------
  // 阅读设置
  // ---------------------------------------------------------------------------

  void updateReader(ReaderSettings Function(ReaderSettings current) updater) {
    final next = updater(_reader);
    _reader = next;
    notifyListeners();
    _scheduleSave();
  }

  void setReaderBackground(int color) {
    updateReader((r) {
      final dark = isDarkBackground(color);
      return r.copyWith(
        backgroundColor: color,
        lastLightBackground: dark ? r.lastLightBackground : color,
      );
    });
  }

  /// 阅读页「深色/浅色」一键切换。
  void toggleReaderDark() {
    final wasDark = isDarkBackground(_reader.backgroundColor);
    updateReader((r) {
      if (isDarkBackground(r.backgroundColor)) {
        return r.copyWith(backgroundColor: r.lastLightBackground);
      }
      return r.copyWith(
        lastLightBackground: r.backgroundColor,
        backgroundColor: ReaderSettings.darkBackgroundColor,
      );
    });
    // 整个应用一起切换深/浅色，而不是只换阅读页背景。
    setThemeMode(wasDark ? AppThemeMode.light : AppThemeMode.dark);
  }

  /// 保存到自定义背景收藏位（0~9）。
  void saveCustomBackground(int slot, int color) {
    if (slot < 0 || slot >= 10) return;
    updateReader((r) {
      final list = List<int?>.filled(10, null);
      for (var i = 0; i < 10 && i < r.customBackgrounds.length; i++) {
        list[i] = r.customBackgrounds[i];
      }
      list[slot] = color;
      return r.copyWith(customBackgrounds: list);
    });
  }

  /// 用备份中的设置覆盖当前设置（不改头像）。
  void applyBackup({
    required AppSettings app,
    required ReaderSettings reader,
  }) {
    _app = _app.copyWith(themeMode: app.themeMode, themeColor: app.themeColor);
    _reader = reader;
    notifyListeners();
    _scheduleSave();
  }

  /// 恢复默认设置（保留头像）。
  void resetReaderDefaults() {
    _reader = const ReaderSettings();
    notifyListeners();
    _scheduleSave();
  }

  void resetAllDefaults() {
    _app = AppSettings(
      avatarPath: _app.avatarPath,
      nickname: _app.nickname,
      bio: _app.bio,
    );
    _reader = const ReaderSettings();
    notifyListeners();
    _scheduleSave();
  }
}
