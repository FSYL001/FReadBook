/// 应用级设置（主题、头像等）。
library;

/// 主题模式：跟随系统 / 浅色 / 深色。
enum AppThemeMode { system, light, dark }

AppThemeMode appThemeModeFromString(String? value) {
  return AppThemeMode.values.firstWhere(
    (m) => m.name == value,
    orElse: () => AppThemeMode.system,
  );
}

String appThemeModeLabel(AppThemeMode mode) {
  switch (mode) {
    case AppThemeMode.system:
      return '跟随系统';
    case AppThemeMode.light:
      return '浅色';
    case AppThemeMode.dark:
      return '深色';
  }
}

/// 主题色预设。
class ThemeColorPreset {
  final String name;
  final int color;

  const ThemeColorPreset(this.name, this.color);
}

const List<ThemeColorPreset> themeColorPresets = [
  ThemeColorPreset('朱红', 0xFFE5483F),
  ThemeColorPreset('橙', 0xFFE8793A),
  ThemeColorPreset('青绿', 0xFF3F8F6B),
  ThemeColorPreset('靛蓝', 0xFF3B6FB6),
  ThemeColorPreset('石墨', 0xFF4A4A4A),
];

String themeColorName(int color) {
  for (final preset in themeColorPresets) {
    if (preset.color == color) return preset.name;
  }
  return '自定义';
}

class AppSettings {
  static const String defaultNickname = '读者';
  static const String defaultBio = '在文字里，遇见更大的世界。';

  final AppThemeMode themeMode;
  final int themeColor;

  /// 头像相对路径（相对于应用数据目录），null 表示默认头像。
  final String? avatarPath;

  /// 用户昵称与个人简介（仅本机保存）。
  final String nickname;
  final String bio;

  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.themeColor = 0xFFE5483F,
    this.avatarPath,
    this.nickname = defaultNickname,
    this.bio = defaultBio,
  });

  AppSettings copyWith({
    AppThemeMode? themeMode,
    int? themeColor,
    String? avatarPath,
    bool clearAvatar = false,
    String? nickname,
    String? bio,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      themeColor: themeColor ?? this.themeColor,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
      nickname: nickname ?? this.nickname,
      bio: bio ?? this.bio,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'themeColor': themeColor,
        if (avatarPath != null) 'avatarPath': avatarPath,
        'nickname': nickname,
        'bio': bio,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      themeMode: appThemeModeFromString(json['themeMode'] as String?),
      themeColor: (json['themeColor'] as num?)?.toInt() ?? 0xFFE5483F,
      avatarPath: json['avatarPath'] as String?,
      nickname: json['nickname'] as String? ?? defaultNickname,
      bio: json['bio'] as String? ?? defaultBio,
    );
  }
}
