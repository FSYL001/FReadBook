/// 阅读设置与字体/背景预设（纯数据模型，颜色全部用 int 的 ARGB 值）。
library;

/// 翻页方式：滚动 / 无动画 / 平移。
enum PageTurnMode { scroll, none, slide }

PageTurnMode pageTurnModeFromString(String? value) {
  return PageTurnMode.values.firstWhere(
    (m) => m.name == value,
    orElse: () => PageTurnMode.scroll,
  );
}

String pageTurnModeLabel(PageTurnMode mode) {
  switch (mode) {
    case PageTurnMode.scroll:
      return '滚动';
    case PageTurnMode.none:
      return '无动画';
    case PageTurnMode.slide:
      return '平移';
  }
}

/// 阅读字体描述。family 为 null 表示使用系统字体。
class ReaderFont {
  final String id;
  final String name;
  final String? family;
  final bool isChinese;

  const ReaderFont({
    required this.id,
    required this.name,
    required this.family,
    required this.isChinese,
  });

  bool get isSystem => family == null;
}

/// 中文字体列表（系统字体 + 内置开源字体）。
const List<ReaderFont> chineseReaderFonts = [
  ReaderFont(id: 'system', name: '系统字体', family: null, isChinese: true),
  ReaderFont(id: 'noto_serif_sc', name: '思源宋体', family: 'NotoSerifSC', isChinese: true),
  ReaderFont(id: 'noto_sans_sc', name: '思源黑体', family: 'NotoSansSC', isChinese: true),
  ReaderFont(id: 'lxgw_wenkai', name: '霞鹜文楷', family: 'LXGWWenKai', isChinese: true),
];

/// 英文字体列表（系统字体 + 内置开源字体）。
const List<ReaderFont> englishReaderFonts = [
  ReaderFont(id: 'system', name: '系统字体', family: null, isChinese: false),
  ReaderFont(id: 'literata', name: 'Literata', family: 'Literata', isChinese: false),
  ReaderFont(id: 'inter', name: 'Inter', family: 'Inter', isChinese: false),
];

/// 内置字体工具方法。
class ReaderFonts {
  ReaderFonts._();

  static ReaderFont chineseById(String id) {
    return chineseReaderFonts.firstWhere(
      (f) => f.id == id,
      orElse: () => chineseReaderFonts.first,
    );
  }

  static ReaderFont englishById(String id) {
    return englishReaderFonts.firstWhere(
      (f) => f.id == id,
      orElse: () => englishReaderFonts.first,
    );
  }

  /// 组合中英文字体的 fontFamily 与 fallback。
  /// 让英文（拉丁字符）使用英文字体，中文使用中文字体；缺字时自然回退到系统字体。
  static ({String? family, List<String>? fallback}) resolve({
    required String chineseId,
    required String englishId,
  }) {
    final cn = chineseById(chineseId);
    final en = englishById(englishId);
    if (cn.isSystem && en.isSystem) {
      return (family: null, fallback: null);
    }
    if (en.isSystem) {
      // 英文用系统字体，中文用内置字体：主字体留空，fallback 指定中文字体。
      return (family: null, fallback: [cn.family!]);
    }
    if (cn.isSystem) {
      // 英文用内置字体：中文缺字时由系统字体回退。
      return (family: en.family, fallback: null);
    }
    return (family: en.family, fallback: [cn.family!]);
  }
}

/// 阅读背景预设。
class ReaderBackgroundPreset {
  final String name;
  final int color;

  const ReaderBackgroundPreset(this.name, this.color);
}

const List<ReaderBackgroundPreset> readerBackgroundPresets = [
  ReaderBackgroundPreset('纸白', 0xFFFAF8F5),
  ReaderBackgroundPreset('米黄', 0xFFF4ECD8),
  ReaderBackgroundPreset('护眼绿', 0xFFDDE8D5),
  ReaderBackgroundPreset('灰', 0xFFE9E9E7),
  ReaderBackgroundPreset('深色', ReaderSettings.darkBackgroundColor),
  ReaderBackgroundPreset('纯黑', 0xFF000000),
];

/// 行距预设。
class LineSpacingPreset {
  final String name;
  final double value;

  const LineSpacingPreset(this.name, this.value);
}

const List<LineSpacingPreset> lineSpacingPresets = [
  LineSpacingPreset('小', 1.35),
  LineSpacingPreset('较小', 1.55),
  LineSpacingPreset('中', 1.8),
  LineSpacingPreset('大', 2.05),
  LineSpacingPreset('较大', 2.3),
];

/// 页边距预设（逻辑像素，左右两侧各留白）。
const List<double> marginPresets = [8, 14, 20, 28, 36];

/// 基于颜色的亮度判断（0~255，越大越亮）。
double colorLuminance(int argb) {
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  return 0.299 * r + 0.587 * g + 0.114 * b;
}

/// 阅读背景是否为深色。
bool isDarkBackground(int argb) => colorLuminance(argb) < 128;

/// 阅读背景上的正文颜色。
int readerTextColor(int background) =>
    isDarkBackground(background) ? 0xFFD8D5CE : 0xFF2B2926;

/// 阅读背景上的次要文字颜色。
int readerSecondaryTextColor(int background) =>
    isDarkBackground(background) ? 0xFF9C9890 : 0xFF7A756C;

/// 阅读设置（全局共享，立即生效并持久化，包含在导出数据中）。
class ReaderSettings {
  /// 深色模式背景（替换旧版近黑 #1E1E1E）。
  static const int darkBackgroundColor = 0xFF262626;
  static const int legacyDarkBackgroundColor = 0xFF1E1E1E;

  final double fontSize;
  final String chineseFontId;
  final String englishFontId;
  final int backgroundColor;
  final int lastLightBackground;
  final List<int?> customBackgrounds;
  final double lineHeight;
  final double paragraphSpacing;
  final double margin;
  final PageTurnMode pageTurnMode;

  const ReaderSettings({
    this.fontSize = 19,
    this.chineseFontId = 'noto_serif_sc',
    this.englishFontId = 'system',
    this.backgroundColor = 0xFFFAF8F5,
    this.lastLightBackground = 0xFFFAF8F5,
    this.customBackgrounds = const [null, null, null, null, null, null, null, null, null, null],
    this.lineHeight = 1.8,
    this.paragraphSpacing = 0.6,
    this.margin = 20,
    this.pageTurnMode = PageTurnMode.scroll,
  });

  static const double minFontSize = 12;
  static const double maxFontSize = 32;
  static const double minLineHeight = 1.1;
  static const double maxLineHeight = 3.0;
  static const double minParagraphSpacing = 0.0;
  static const double maxParagraphSpacing = 2.0;
  static const double minMargin = 0;
  static const double maxMargin = 64;

  bool get isDark => isDarkBackground(backgroundColor);

  bool get usesCustomChineseFont => chineseFontId != 'system';
  bool get usesCustomEnglishFont => englishFontId != 'system';

  ReaderSettings copyWith({
    double? fontSize,
    String? chineseFontId,
    String? englishFontId,
    int? backgroundColor,
    int? lastLightBackground,
    List<int?>? customBackgrounds,
    double? lineHeight,
    double? paragraphSpacing,
    double? margin,
    PageTurnMode? pageTurnMode,
  }) {
    return ReaderSettings(
      fontSize: (fontSize ?? this.fontSize).clamp(minFontSize, maxFontSize),
      chineseFontId: chineseFontId ?? this.chineseFontId,
      englishFontId: englishFontId ?? this.englishFontId,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      lastLightBackground: lastLightBackground ?? this.lastLightBackground,
      customBackgrounds: customBackgrounds ?? this.customBackgrounds,
      lineHeight: (lineHeight ?? this.lineHeight).clamp(minLineHeight, maxLineHeight),
      paragraphSpacing:
          (paragraphSpacing ?? this.paragraphSpacing).clamp(minParagraphSpacing, maxParagraphSpacing),
      margin: (margin ?? this.margin).clamp(minMargin, maxMargin),
      pageTurnMode: pageTurnMode ?? this.pageTurnMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'fontSize': fontSize,
        'chineseFontId': chineseFontId,
        'englishFontId': englishFontId,
        'backgroundColor': backgroundColor,
        'lastLightBackground': lastLightBackground,
        'customBackgrounds': customBackgrounds,
        'lineHeight': lineHeight,
        'paragraphSpacing': paragraphSpacing,
        'margin': margin,
        'pageTurnMode': pageTurnMode.name,
      };

  factory ReaderSettings.fromJson(Map<String, dynamic> json) {
    final rawCustom = json['customBackgrounds'];
    final custom = List<int?>.filled(10, null);
    if (rawCustom is List) {
      for (var i = 0; i < 10 && i < rawCustom.length; i++) {
        final v = rawCustom[i];
        if (v is num) custom[i] = v.toInt();
      }
    }
    final rawBg = (json['backgroundColor'] as num?)?.toInt() ?? 0xFFFAF8F5;
    final bg = rawBg == legacyDarkBackgroundColor ? darkBackgroundColor : rawBg;
    return ReaderSettings(
      fontSize: ((json['fontSize'] as num?)?.toDouble() ?? 19).clamp(minFontSize, maxFontSize),
      chineseFontId: json['chineseFontId'] as String? ?? 'noto_serif_sc',
      englishFontId: json['englishFontId'] as String? ?? 'system',
      backgroundColor: bg,
      lastLightBackground:
          (json['lastLightBackground'] as num?)?.toInt() ?? (isDarkBackground(bg) ? 0xFFFAF8F5 : bg),
      customBackgrounds: custom,
      lineHeight: ((json['lineHeight'] as num?)?.toDouble() ?? 1.8).clamp(minLineHeight, maxLineHeight),
      paragraphSpacing:
          ((json['paragraphSpacing'] as num?)?.toDouble() ?? 0.6).clamp(minParagraphSpacing, maxParagraphSpacing),
      margin: ((json['margin'] as num?)?.toDouble() ?? 20).clamp(minMargin, maxMargin),
      pageTurnMode: pageTurnModeFromString(json['pageTurnMode'] as String?),
    );
  }
}
