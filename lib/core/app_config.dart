/// 应用集中配置：应用名、包名、版本等临时值都放在这里，方便以后统一修改。
class AppConfig {
  AppConfig._();

  /// 应用显示名（临时值）
  static const String appName = '阅读';

  /// 应用英文标识（用于目录名、导出文件名等）
  static const String appId = 'FreadBook';

  /// Android 包名 / applicationId（临时值）
  static const String androidPackage = 'com.example.novelreader';

  /// 应用版本号
  static const String version = '1.0.0';

  /// 支持导入的扩展名
  static const List<String> supportedExtensions = ['txt', 'epub'];

  /// 数据备份格式版本
  static const int backupFormatVersion = 1;

  /// 本机自动备份最多保留的份数
  static const int autoBackupKeepCount = 5;

  /// 卡片/内容区的最大宽度（桌面端居中显示，避免行太长）
  static const double maxContentWidth = 860;

  /// 桌面端窗口默认宽高（与 windows/runner/main.cpp 保持一致）
  static const double desktopWindowWidth = 1180;
  static const double desktopWindowHeight = 820;
}
