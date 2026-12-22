import '../../models/chapter.dart';

/// 全书搜索的一条命中。
class SearchHit {
  final int chapterIndex;
  final int charOffset;
  final int length;
  final String chapterTitle;
  final String? volumeTitle;

  /// 命中的段落片段（已拼接省略号）。
  final String snippet;

  /// 关键词在 [snippet] 中的起始位置。
  final int snippetMatchStart;
  final int snippetMatchLength;

  const SearchHit({
    required this.chapterIndex,
    required this.charOffset,
    required this.length,
    required this.chapterTitle,
    this.volumeTitle,
    required this.snippet,
    required this.snippetMatchStart,
    required this.snippetMatchLength,
  });

  /// 结果标题行，例如「第一卷 上山拜师  第一章 初遇」。
  String get titleLine {
    final volume = (volumeTitle ?? '').trim();
    if (volume.isNotEmpty) return '$volume  $chapterTitle';
    return chapterTitle;
  }
}

/// 在整本书中搜索文本（不区分大小写）。
///
/// [maxHits] 限制总命中数，避免超长关键词按钮触发过多结果。
List<SearchHit> searchBookContent(
  BookContent content,
  String query, {
  int maxHits = 500,
  int contextChars = 24,
}) {
  final keyword = query.trim();
  if (keyword.isEmpty) return const [];
  final lowerKeyword = keyword.toLowerCase();
  final hits = <SearchHit>[];

  for (var ci = 0; ci < content.chapters.length; ci++) {
    final chapter = content.chapters[ci];
    final text = chapter.plainText;
    if (text.isEmpty) continue;
    final lowerText = text.toLowerCase();
    // 某些字符转小写后长度会变化（极少见），长度变化时退回原文匹配
    final useLower = lowerText.length == text.length;
    final haystack = useLower ? lowerText : text;
    final needle = useLower ? lowerKeyword : keyword;
    var from = 0;
    while (hits.length < maxHits) {
      final index = haystack.indexOf(needle, from);
      if (index < 0) break;
      final matchLen = needle.length;
      // 找到命中所在的自然段
      final prevNewline = index > 0 ? text.lastIndexOf('\n', index - 1) : -1;
      final paraStart = prevNewline + 1;
      var nextNewline = text.indexOf('\n', index + matchLen);
      if (nextNewline < 0) nextNewline = text.length;
      final paraEnd = nextNewline;
      // 自然段不长时整段展示；过长时截取命中前后若干字
      int windowStart;
      int windowEnd;
      if (paraEnd - paraStart <= 120) {
        windowStart = paraStart;
        windowEnd = paraEnd;
      } else {
        windowStart = index - contextChars;
        if (windowStart < paraStart) windowStart = paraStart;
        windowEnd = index + matchLen + contextChars;
        if (windowEnd > paraEnd) windowEnd = paraEnd;
      }
      final leading = windowStart > paraStart ? '…' : '';
      final trailing = windowEnd < paraEnd ? '…' : '';
      final preRaw = _collapseWhitespace(text.substring(windowStart, index));
      final matchRaw = _collapseWhitespace(text.substring(index, index + matchLen));
      final postRaw = _collapseWhitespace(text.substring(index + matchLen, windowEnd));
      // 保留片段内原有空格，只把连续空白折叠为一个空格
      // 去掉片段首尾多余空格（只需按拼接顺序计算 matchStart）
      final preTrimmed = preRaw.trimLeft();
      final postTrimmed = postRaw.trimRight();
      final snippet = '$leading$preTrimmed$matchRaw$postTrimmed$trailing';
      final matchPos = leading.length + preTrimmed.length;
      hits.add(SearchHit(
        chapterIndex: ci,
        charOffset: index,
        length: matchLen,
        chapterTitle: chapter.title,
        volumeTitle: chapter.volumeTitle,
        snippet: snippet,
        snippetMatchStart: matchPos,
        snippetMatchLength: matchRaw.length,
      ));
      from = index + matchLen;
    }
    if (hits.length >= maxHits) break;
  }
  return hits;
}

String _collapseWhitespace(String input) =>
    input.replaceAll(RegExp(r'\s+'), ' ');
