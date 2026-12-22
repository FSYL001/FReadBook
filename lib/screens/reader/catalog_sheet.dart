import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../models/chapter.dart';

/// 打开目录底部面板；返回选中的章节索引（null 表示关闭）。
Future<int?> showCatalogSheet(
  BuildContext context, {
  required BookContent content,
  required int currentChapter,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => _CatalogSheet(content: content, currentChapter: currentChapter),
  );
}

class _CatalogRow {
  final bool isVolumeHeader;
  final String title;
  final int? chapterIndex;

  const _CatalogRow.header(this.title)
      : isVolumeHeader = true,
        chapterIndex = null;

  const _CatalogRow.chapter(this.title, this.chapterIndex) : isVolumeHeader = false;

  double get height => isVolumeHeader ? 38 : 46;
}

class _CatalogSheet extends StatefulWidget {
  final BookContent content;
  final int currentChapter;

  const _CatalogSheet({required this.content, required this.currentChapter});

  @override
  State<_CatalogSheet> createState() => _CatalogSheetState();
}

class _CatalogSheetState extends State<_CatalogSheet> {
  late final List<_CatalogRow> _rows;
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _rows = _buildRows();
    // 估算当前章节所在位置，打开目录时直接滚到附近
    double offset = 0;
    double currentOffset = 0;
    for (final row in _rows) {
      if (row.chapterIndex == widget.currentChapter) {
        currentOffset = offset;
        break;
      }
      offset += row.height;
    }
    _controller = ScrollController(initialScrollOffset: math.max(0, currentOffset - 92));
  }

  List<_CatalogRow> _buildRows() {
    final rows = <_CatalogRow>[];
    String? lastVolume;
    for (var i = 0; i < widget.content.chapters.length; i++) {
      final chapter = widget.content.chapters[i];
      final volume = chapter.volumeTitle?.trim() ?? '';
      if (volume.isNotEmpty && volume != lastVolume) {
        rows.add(_CatalogRow.header(volume));
        lastVolume = volume;
      } else if (volume.isEmpty) {
        lastVolume = null;
      }
      rows.add(_CatalogRow.chapter(
        chapter.title.isEmpty ? '第 ${i + 1} 章' : chapter.title,
        i,
      ));
    }
    return rows;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxListHeight = math.min(MediaQuery.sizeOf(context).height * 0.62, 560.0);
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Row(
              children: [
                Text('目录', style: theme.textTheme.titleMedium),
                const Spacer(),
                Text(
                  '共 ${widget.content.chapters.length} 章',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (_rows.isEmpty)
            const SizedBox(
              height: 160,
              child: Center(child: Text('暂无目录')),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: ListView.builder(
                controller: _controller,
                shrinkWrap: true,
                itemCount: _rows.length,
                itemBuilder: (context, index) {
                  final row = _rows[index];
                  if (row.isVolumeHeader) {
                    return SizedBox(
                      height: row.height,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                        child: Text(
                          row.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }
                  final chapterIndex = row.chapterIndex!;
                  final selected = chapterIndex == widget.currentChapter;
                  return SizedBox(
                    height: row.height,
                    child: ColoredBox(
                      color: selected
                          ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.09), scheme.surface)
                          : Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.of(context).pop(chapterIndex),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  row.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: selected ? scheme.primary : scheme.onSurface,
                                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (selected)
                                Text(
                                  '当前',
                                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
