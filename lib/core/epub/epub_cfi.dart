import '../../models/chapter.dart';

/// EPUB Canonical Fragment Identifier (CFI 1.1) 的步骤。
class EpubCfiStep {
  final int step;

  /// 步骤断言，例如 `[para05]` 或 `[;s=b]`。
  final String? assertion;

  /// 字符偏移（UTF-16 code unit，0 起）。
  final int? charOffset;

  /// 媒体时间偏移（秒）。
  final double? temporal;

  /// 媒体空间偏移（0~100）。
  final double? spatialX;
  final double? spatialY;

  /// 字符偏移之后的文本位置断言，例如 `:10[yyy]` 中的 `yyy`。
  final String? offsetAssertion;

  /// 解析时保留的断言原始转义文本，保证往返输出完全一致。
  final String? _rawAssertion;
  final String? _rawOffsetAssertion;

  const EpubCfiStep({
    required this.step,
    this.assertion,
    this.charOffset,
    this.temporal,
    this.spatialX,
    this.spatialY,
    this.offsetAssertion,
    this._rawAssertion,
    this._rawOffsetAssertion,
  });

  bool get isText => step.isOdd;

  EpubCfiStep copyWith({int? charOffset}) {
    return EpubCfiStep(
      step: step,
      assertion: assertion,
      charOffset: charOffset ?? this.charOffset,
      temporal: temporal,
      spatialX: spatialX,
      spatialY: spatialY,
      offsetAssertion: offsetAssertion,
      rawAssertion: _rawAssertion,
      rawOffsetAssertion: _rawOffsetAssertion,
    );
  }

  /// 只比较结构（忽略断言/偏移），用于 CFI 排序与匹配。
  bool sameStructure(EpubCfiStep other) => step == other.step;

  String toCfi() {
    final buffer = StringBuffer('/$step');
    if (assertion != null) {
      buffer.write('[${_rawAssertion ?? EpubCfi.escapeAssertion(assertion!)}]');
    }
    String? suffix;
    if (charOffset != null) {
      suffix = ':$charOffset';
    } else if (temporal != null && spatialX != null && spatialY != null) {
      suffix = '~${_formatNumber(temporal!)}@${_formatNumber(spatialX!)}:${_formatNumber(spatialY!)}';
    } else if (temporal != null) {
      suffix = '~${_formatNumber(temporal!)}';
    } else if (spatialX != null && spatialY != null) {
      suffix = '@${_formatNumber(spatialX!)}:${_formatNumber(spatialY!)}';
    }
    if (suffix != null) {
      buffer.write(suffix);
      if (offsetAssertion != null) {
        buffer.write('[${_rawOffsetAssertion ?? EpubCfi.escapeAssertion(offsetAssertion!)}]');
      }
    }
    return buffer.toString();
  }

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }
}

/// 两个 `!` 之间的一段 CFI 路径。
class EpubCfiPath {
  final List<EpubCfiStep> steps;

  const EpubCfiPath(this.steps);

  String toCfi() => steps.map((s) => s.toCfi()).join();

  /// 去掉断言与偏移后的结构键。
  String get structureKey => steps.map((s) => '/${s.step}').join();

  int? get finalCharOffset => steps.isEmpty ? null : steps.last.charOffset;

  String? get finalAssertion => steps.isEmpty ? null : steps.last.assertion;
}

/// 解析后的 EPUB CFI（支持普通位置与简单范围）。
class EpubCfi {
  final List<EpubCfiPath> paths;
  final EpubCfi? _rangeEnd;
  final String? _rangeParentRaw;
  final String? _rangeStartRaw;
  final String? _rangeEndRaw;

  const EpubCfi._(
    this.paths, {
    this._rangeEnd,
    this._rangeParentRaw,
    this._rangeStartRaw,
    this._rangeEndRaw,
  });

  bool get isRange => _rangeEnd != null;

  /// 范围的起点（普通 CFI 返回自身）。
  EpubCfi get start => isRange ? EpubCfi._(paths) : this;

  /// 范围的终点；非范围返回 null。
  EpubCfi? get end => _rangeEnd;

  int? get charOffset => paths.isEmpty || paths.last.steps.isEmpty
      ? null
      : paths.last.steps.last.charOffset;

  EpubCfiPath get contentPath => paths.isEmpty ? const EpubCfiPath([]) : paths.last;

  /// 解析一个 CFI 字符串（必须以 `epubcfi(` 开头）。
  static EpubCfi? tryParse(String raw) {
    final input = raw.trim();
    if (!input.startsWith('epubcfi(') || !input.endsWith(')')) return null;
    final inner = input.substring('epubcfi('.length, input.length - 1);
    try {
      return _parseInner(inner);
    } on FormatException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static EpubCfi parse(String raw) {
    final result = tryParse(raw);
    if (result == null) {
      throw FormatException('无效的 EPUB CFI：$raw');
    }
    return result;
  }

  /// 解析不带 `epubcfi(...)` 外壳的路径（解析结果始终是普通位置）。
  static EpubCfi? tryParsePath(String path) {
    try {
      final paths = _parsePathList(path.trim());
      if (paths.isEmpty) return null;
      return EpubCfi._(List.unmodifiable(paths));
    } catch (_) {
      return null;
    }
  }

  static EpubCfi _parseInner(String inner) {
    final parts = _splitRange(inner);
    if (parts.length == 1) {
      final paths = _parsePathList(parts[0]);
      if (paths.isEmpty) throw const FormatException('CFI 路径为空');
      return EpubCfi._(List.unmodifiable(paths));
    }
    if (parts.length != 3) {
      throw const FormatException('CFI 范围格式错误');
    }
    final parent = parts[0];
    final startLocal = parts[1];
    final endLocal = parts[2];
    if (parent.isEmpty) throw const FormatException('CFI 范围的公共路径为空');
    final startPaths = _parsePathList('$parent$startLocal');
    final endPaths = _parsePathList('$parent$endLocal');
    if (startPaths.isEmpty || endPaths.isEmpty) {
      throw const FormatException('CFI 范围起点/终点为空');
    }
    final endCfi = EpubCfi._(List.unmodifiable(endPaths));
    return EpubCfi._(
      List.unmodifiable(startPaths),
      rangeEnd: endCfi,
      rangeParentRaw: parent,
      rangeStartRaw: startLocal,
      rangeEndRaw: endLocal,
    );
  }

  /// 把 CFI 拆成公共路径、起终点子路径（忽略方括号内的逗号）。
  static List<String> _splitRange(String inner) {
    final parts = <String>[];
    var start = 0;
    var bracketDepth = 0;
    for (var i = 0; i < inner.length; i++) {
      final ch = inner[i];
      if (ch == '^') {
        i++;
        continue;
      }
      if (ch == '[') {
        bracketDepth++;
      } else if (ch == ']' && bracketDepth > 0) {
        bracketDepth--;
      } else if (ch == ',' && bracketDepth == 0) {
        parts.add(inner.substring(start, i));
        start = i + 1;
      }
    }
    parts.add(inner.substring(start));
    return parts;
  }

  static List<EpubCfiPath> _parsePathList(String raw) {
    if (raw.isEmpty) return const [];
    final paths = <EpubCfiPath>[];
    var steps = <EpubCfiStep>[];
    var i = 0;
    final n = raw.length;

    ({String value, String raw}) readAssertion() {
      // raw[i] == '['
      i++;
      final start = i;
      final out = StringBuffer();
      var closed = false;
      while (i < n) {
        final ch = raw[i];
        if (ch == '^') {
          if (i + 1 >= n) throw const FormatException('CFI 转义不完整');
          out.write(raw[i + 1]);
          i += 2;
          continue;
        }
        if (ch == '[') {
          throw const FormatException('CFI 断言不允许未转义的 [');
        }
        if (ch == ']') {
          closed = true;
          i++;
          break;
        }
        out.write(ch);
        i++;
      }
      if (!closed) throw const FormatException('CFI 断言缺少 ]');
      return (value: out.toString(), raw: raw.substring(start, i - 1));
    }

    String readDigits() {
      final start = i;
      while (i < n && _isDigit(raw.codeUnitAt(i))) {
        i++;
      }
      if (start == i) throw const FormatException('CFI 缺少整数');
      final digits = raw.substring(start, i);
      if (digits.length > 1 && digits.startsWith('0')) {
        throw const FormatException('CFI 整数不允许前导零');
      }
      return digits;
    }

    String readNumber() {
      final start = i;
      var seenDot = false;
      var seenDigit = false;
      while (i < n) {
        final ch = raw[i];
        if (_isDigit(raw.codeUnitAt(i))) {
          seenDigit = true;
          i++;
        } else if (ch == '.' && !seenDot) {
          seenDot = true;
          i++;
        } else {
          break;
        }
      }
      if (!seenDigit) throw const FormatException('CFI 缺少数字');
      return raw.substring(start, i);
    }

    while (i < n) {
      final ch = raw[i];
      if (ch == '!') {
        if (steps.isEmpty) throw const FormatException('CFI 重复的 !');
        paths.add(EpubCfiPath(List.unmodifiable(steps)));
        steps = <EpubCfiStep>[];
        i++;
        if (i >= n || raw[i] != '/') {
          throw const FormatException('CFI 的 ! 后缺少路径');
        }
        continue;
      }
      if (ch != '/') {
        // 局部偏移路径（例如范围起点 `:1`）不会出现在完整路径开头。
        throw FormatException('CFI 意外的字符：$ch');
      }
      i++;
      final step = int.parse(readDigits());
      ({String value, String raw})? assertion;
      if (i < n && raw[i] == '[') {
        assertion = readAssertion();
      }
      int? charOffset;
      double? temporal;
      double? spatialX;
      double? spatialY;
      ({String value, String raw})? offsetAssertion;
      if (i < n && raw[i] == ':') {
        i++;
        charOffset = int.parse(readDigits());
        if (i < n && raw[i] == '[') {
          offsetAssertion = readAssertion();
        }
      } else if (i < n && raw[i] == '~') {
        i++;
        temporal = double.parse(readNumber());
        if (i < n && raw[i] == '@') {
          i++;
          spatialX = double.parse(readNumber());
          if (i >= n || raw[i] != ':') {
            throw const FormatException('CFI 空间偏移缺少 :');
          }
          i++;
          spatialY = double.parse(readNumber());
        }
        if (i < n && raw[i] == '[') {
          offsetAssertion = readAssertion();
        }
      } else if (i < n && raw[i] == '@') {
        i++;
        spatialX = double.parse(readNumber());
        if (i >= n || raw[i] != ':') {
          throw const FormatException('CFI 空间偏移缺少 :');
        }
        i++;
        spatialY = double.parse(readNumber());
        if (i < n && raw[i] == '[') {
          offsetAssertion = readAssertion();
        }
      }
      steps.add(EpubCfiStep(
        step: step,
        assertion: assertion?.value,
        charOffset: charOffset,
        temporal: temporal,
        spatialX: spatialX,
        spatialY: spatialY,
        offsetAssertion: offsetAssertion?.value,
        rawAssertion: assertion?.raw,
        rawOffsetAssertion: offsetAssertion?.raw,
      ));
    }
    if (steps.isNotEmpty) {
      paths.add(EpubCfiPath(List.unmodifiable(steps)));
    }
    return paths;
  }

  static bool _isDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

  /// 转义 CFI 断言中的保留字符。
  static String escapeAssertion(String raw) {
    final buffer = StringBuffer();
    for (final rune in raw.runes) {
      final ch = String.fromCharCode(rune);
      if (const {'^', '[', ']', '(', ')', ',', ';', '='}.contains(ch)) {
        buffer.write('^');
      }
      buffer.write(ch);
    }
    return buffer.toString();
  }

  /// 生成 CFI 字符串。
  String toCfi() {
    if (isRange && _rangeParentRaw != null && _rangeStartRaw != null && _rangeEndRaw != null) {
      return 'epubcfi($_rangeParentRaw,$_rangeStartRaw,$_rangeEndRaw)';
    }
    return 'epubcfi(${paths.map((p) => p.toCfi()).join('!')})';
  }

  @override
  String toString() => toCfi();

  String get _outerStructureKey =>
      paths.map((p) => p.structureKey).join('!');

  String get _outerElementStructureKey {
    if (paths.isEmpty) return '';
    final head = paths.take(paths.length - 1).map((p) => p.structureKey).join('!');
    final last = _stripTrailingTextStep(paths.last.structureKey);
    return head.isEmpty ? last : '$head!$last';
  }

  static String _stripTrailingTextStep(String key) {
    final slash = key.lastIndexOf('/');
    if (slash < 0) return key;
    final last = int.tryParse(key.substring(slash + 1));
    if (last != null && last.isOdd) return key.substring(0, slash);
    return key;
  }

  /// 生成一个只修改末步字符偏移的新 CFI。
  EpubCfi withFinalCharOffset(int offset) {
    if (paths.isEmpty) return this;
    final newPaths = <EpubCfiPath>[];
    for (var i = 0; i < paths.length; i++) {
      final path = paths[i];
      if (i != paths.length - 1 || path.steps.isEmpty) {
        newPaths.add(path);
        continue;
      }
      final newSteps = List<EpubCfiStep>.from(path.steps);
      newSteps[newSteps.length - 1] = newSteps.last.copyWith(charOffset: offset);
      newPaths.add(EpubCfiPath(List.unmodifiable(newSteps)));
    }
    return EpubCfi._(List.unmodifiable(newPaths));
  }
}

/// 阅读位置（章节 + 章内偏移）与 EPUB CFI 的双向转换。
///
/// 该实现使用解析时记录的 DOM 路径（每个文字 run 的来源元素/文本节点），
/// 因此生成的 CFI 可以定位回原文（忽略断言时按结构匹配）。
class EpubCfiLocator {
  EpubCfiLocator._();

  /// 找到指定阅读位置对应的 CFI；没有来源信息时返回 null。
  static String? cfiForPosition(
    BookContent content,
    int chapterIndex,
    int charOffset,
  ) {
    if (content.chapters.isEmpty) return null;
    final ci = chapterIndex.clamp(0, content.chapters.length - 1);
    final first = _cfiInChapter(content.chapters[ci], charOffset, preferOffset: true);
    if (first != null) return first;
    final chapter = content.chapters[ci];
    // 当前段落没有来源路径（例如纯图片），向后、向前找最近的可定位文字。
    final blockIndex = chapter.blockIndexForOffset(charOffset);
    for (var bi = blockIndex + 1; bi < chapter.blocks.length; bi++) {
      final cfi = _firstRunCfi(chapter.blocks[bi], 0);
      if (cfi != null) return cfi;
    }
    for (var bi = blockIndex - 1; bi >= 0; bi--) {
      final cfi = _lastRunCfi(chapter.blocks[bi]);
      if (cfi != null) return cfi;
    }
    for (var next = ci + 1; next < content.chapters.length; next++) {
      for (final block in content.chapters[next].blocks) {
        final cfi = _firstRunCfi(block, 0);
        if (cfi != null) return cfi;
      }
    }
    for (var prev = ci - 1; prev >= 0; prev--) {
      final blocks = content.chapters[prev].blocks;
      for (var bi = blocks.length - 1; bi >= 0; bi--) {
        final cfi = _lastRunCfi(blocks[bi]);
        if (cfi != null) return cfi;
      }
    }
    return null;
  }

  static String? _cfiInChapter(
    Chapter chapter,
    int charOffset, {
    required bool preferOffset,
  }) {
    if (chapter.blocks.isEmpty) return null;
    final bi = chapter.blockIndexForOffset(charOffset);
    if (bi < 0 || bi >= chapter.blocks.length) return null;
    final block = chapter.blocks[bi];
    final blockStart = bi < chapter.blockTextOffsets.length
        ? chapter.blockTextOffsets[bi]
        : -1;
    if (blockStart < 0) return null;
    final local = (charOffset - blockStart).clamp(0, block.text.length);
    var pos = 0;
    InlineRun? chosen;
    var chosenRunStart = 0;
    var chosenDelta = 0;
    for (final run in block.runs) {
      if (run.isImage) continue;
      final text = run.text ?? '';
      if (text.isEmpty) continue;
      final runStart = pos;
      final runEnd = pos + text.length;
      if (local <= runEnd) {
        final delta = (local - runStart).clamp(0, text.length);
        if (run.sourceCfi != null) {
          chosen = run;
          chosenRunStart = runStart;
          chosenDelta = delta;
          break;
        }
      }
      pos = runEnd;
    }
    if (chosen == null) {
      // 本块没有来源路径：找块内下一个 run。
      pos = 0;
      for (final run in block.runs) {
        if (run.isImage) continue;
        final text = run.text ?? '';
        if (run.sourceCfi != null) {
          chosen = run;
          chosenRunStart = pos;
          chosenDelta = 0;
          break;
        }
        pos += text.length;
      }
    }
    if (chosen == null) return null;
    final base = EpubCfi.tryParsePath(chosen.sourceCfi!);
    if (base == null) return null;
    final offset = (chosen.sourceOffset ?? 0) + chosenDelta;
    // preferOffset: 保持与运行来源一致；否则也使用字符偏移。
    assert(preferOffset || chosenRunStart >= 0);
    return base.withFinalCharOffset(offset).toCfi();
  }

  static String? _firstRunCfi(ContentBlock block, int localOffset) {
    for (final run in block.runs) {
      if (run.isImage || run.sourceCfi == null) continue;
      final base = EpubCfi.tryParsePath(run.sourceCfi!);
      if (base == null) continue;
      return base.withFinalCharOffset((run.sourceOffset ?? 0) + localOffset).toCfi();
    }
    return null;
  }

  static String? _lastRunCfi(ContentBlock block) {
    for (var i = block.runs.length - 1; i >= 0; i--) {
      final run = block.runs[i];
      if (run.isImage || run.sourceCfi == null) continue;
      final base = EpubCfi.tryParsePath(run.sourceCfi!);
      if (base == null) continue;
      final text = run.text ?? '';
      return base
          .withFinalCharOffset((run.sourceOffset ?? 0) + text.length)
          .toCfi();
    }
    return null;
  }

  /// 根据 CFI 查找阅读位置（章节索引与章内字符偏移）。
  static ({int chapterIndex, int charOffset})? locate(
    BookContent content,
    String cfi, {
    bool useRangeEnd = false,
  }) {
    final parsed = EpubCfi.tryParse(cfi);
    if (parsed == null) return null;
    final target = useRangeEnd ? (parsed.end ?? parsed.start) : parsed.start;
    final targetKey = target._outerStructureKey;
    final targetElementKey = target._outerElementStructureKey;
    final targetPackageKey = _packageKeyOf(target);
    int? fallbackChapter;
    int? fallbackOffset;
    int? packageChapter;
    int? packageOffset;

    for (var ci = 0; ci < content.chapters.length; ci++) {
      final chapter = content.chapters[ci];
      for (var bi = 0; bi < chapter.blocks.length; bi++) {
        final block = chapter.blocks[bi];
        final blockStart = bi < chapter.blockTextOffsets.length
            ? chapter.blockTextOffsets[bi]
            : -1;
        if (blockStart < 0) continue;
        var pos = 0;
        for (final run in block.runs) {
          if (run.isImage) continue;
          final text = run.text ?? '';
          final runStart = pos;
          pos += text.length;
          if (run.sourceCfi == null || text.isEmpty) continue;
          final base = EpubCfi.tryParsePath(run.sourceCfi!);
          if (base == null) continue;
          final runKey = base._outerStructureKey;
          if (runKey == targetKey) {
            final delta = (target.charOffset ?? 0) - (run.sourceOffset ?? 0);
            final clamped = delta.clamp(0, text.length);
            return (
              chapterIndex: ci,
              charOffset: blockStart + runStart + clamped,
            );
          }
          if (fallbackChapter == null) {
            final runElementKey = base._outerElementStructureKey;
            if (targetElementKey.isNotEmpty &&
                (runElementKey == targetElementKey ||
                    runElementKey.startsWith('$targetElementKey/'))) {
              fallbackChapter = ci;
              fallbackOffset = blockStart + runStart;
            }
          }
          if (packageChapter == null && targetPackageKey.isNotEmpty) {
            final runPackage = _packageKeyOf(base);
            if (runPackage == targetPackageKey) {
              packageChapter = ci;
              packageOffset = blockStart;
            }
          }
        }
      }
    }
    if (fallbackChapter != null) {
      return (chapterIndex: fallbackChapter, charOffset: fallbackOffset ?? 0);
    }
    if (packageChapter != null) {
      return (chapterIndex: packageChapter, charOffset: packageOffset ?? 0);
    }
    return null;
  }

  static String _packageKeyOf(EpubCfi cfi) {
    if (cfi.paths.length <= 1) return '';
    return cfi.paths.take(cfi.paths.length - 1).map((p) => p.structureKey).join('!');
  }
}
