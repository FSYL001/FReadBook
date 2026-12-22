/// 通用格式化工具（时间、字数、文件大小、日期等）。
library;

String _two(int v) => v.toString().padLeft(2, '0');

/// 阅读时长：用于个人信息栏与书籍详情。
/// 例：0 -> 「不足 1 分钟」；125 -> 「2 分钟」；3725 -> 「1 小时 2 分钟」。
String formatDuration(int seconds) {
  if (seconds <= 0) return '不足 1 分钟';
  if (seconds < 60) return '不足 1 分钟';
  final minutes = seconds ~/ 60;
  final hours = minutes ~/ 60;
  final restMinutes = minutes % 60;
  if (hours <= 0) return '$minutes 分钟';
  if (restMinutes == 0) return '$hours 小时';
  return '$hours 小时 $restMinutes 分钟';
}

/// 紧凑阅读时长，用于卡片、详情等空间有限的地方。
String formatDurationCompact(int seconds) {
  if (seconds <= 0) return '0 分钟';
  final minutes = seconds ~/ 60;
  if (minutes < 1) return '不足 1 分钟';
  final hours = minutes ~/ 60;
  final restMinutes = minutes % 60;
  if (hours <= 0) return '$minutes 分钟';
  if (restMinutes == 0) return '$hours 小时';
  return '$hours 小时 $restMinutes 分';
}

/// 字数：10000 以上显示为「X.X 万字」。
String formatWordCount(int count) {
  if (count >= 10000) {
    final wan = count / 10000;
    final text = wan >= 100 ? wan.toStringAsFixed(0) : wan.toStringAsFixed(1);
    return '$text 万字';
  }
  return '$count 字';
}

/// 文件大小。
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

/// 日期：2026-12-22
String formatDate(DateTime dt) => '${dt.year}-${_two(dt.month)}-${_two(dt.day)}';

/// 日期时间：2026-12-22 16:30
String formatDateTime(DateTime dt) =>
    '${formatDate(dt)} ${_two(dt.hour)}:${_two(dt.minute)}';

/// 用于备份文件名的紧凑时间戳：20261222_163000
String formatTimestampCompact(DateTime dt) =>
    '${dt.year}${_two(dt.month)}${_two(dt.day)}_${_two(dt.hour)}${_two(dt.minute)}${_two(dt.second)}';

/// 阅读进度百分比文本。
String formatPercent(double value) {
  final v = (value * 100).clamp(0, 100);
  final text = v >= 100 || v == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return '$text%';
}

/// 把 16 进制颜色转成 #RRGGBB。
String colorToHex(int argb) {
  final rgb = argb & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
