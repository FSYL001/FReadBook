/// 应用集中配置：应用名、包名、版本等临时值都放在这里，方便以后统一修改。
class AppConfig {
  AppConfig._();

  /// 应用显示名。
  static const String appName = 'Fread';
  static const String displayName = 'Fread';

  /// 作者与链接。
  static const String authorNames = '风神翼龙 / FSYL001 / 纯白蒲公英';
  static const String website = 'fread.fsyl001.sbs';
  static const String authorBlog = 'link.fsyl001.sbs';
  static const String github = 'https://github.com/FSYL001/FReadBook';
  static const String tagline = '本地 TXT / EPUB 小说阅读器';

  /// 应用英文标识（用于目录名、导出文件名等）
  static const String appId = 'fread';

  /// Android 包名 / applicationId（临时值）
  static const String androidPackage = 'com.example.fread';

  /// 应用版本号
  static const String version = '1.0.0.0';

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
