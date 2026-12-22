import 'dart:math';

final Random _random = Random();

/// 生成一个足够唯一的本地 ID（不依赖第三方包）。
String generateId([String prefix = '']) {
  final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final rand = _random.nextInt(0x7fffffff).toRadixString(36).padLeft(6, '0');
  return '$prefix$now$rand';
}
