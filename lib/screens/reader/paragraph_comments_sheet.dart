import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/utils/format.dart';
import '../../models/book.dart';
import '../../services/library_service.dart';
import '../../widgets/common.dart';

/// 点击正文旁的段评图标时打开：查看该段全部段评，并可直接继续写。
Future<void> showParagraphCommentsSheet(
  BuildContext context, {
  required String bookId,
  required int chapterIndex,
  required int blockOffset,
  required String chapterTitle,
  required String quote,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 580),
    builder: (_) => _ParagraphCommentsSheet(
      bookId: bookId,
      chapterIndex: chapterIndex,
      blockOffset: blockOffset,
      chapterTitle: chapterTitle,
      quote: quote,
    ),
  );
}

class _ParagraphCommentsSheet extends StatefulWidget {
  final String bookId;
  final int chapterIndex;
  final int blockOffset;
  final String chapterTitle;
  final String quote;

  const _ParagraphCommentsSheet({
    required this.bookId,
    required this.chapterIndex,
    required this.blockOffset,
    required this.chapterTitle,
    required this.quote,
  });

  @override
  State<_ParagraphCommentsSheet> createState() => _ParagraphCommentsSheetState();
}

class _ParagraphCommentsSheetState extends State<_ParagraphCommentsSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  List<ParagraphComment> _commentsFor(LibraryService library) {
    final all = library.byId(widget.bookId)?.paragraphComments ?? const <ParagraphComment>[];
    final list = all
        .where((c) =>
            c.chapterIndex == widget.chapterIndex &&
            (c.charOffset == widget.blockOffset || c.paragraphText == widget.quote))
        .toList();
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  void _send(LibraryService library) {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    library.addParagraphComment(
      widget.bookId,
      chapterIndex: widget.chapterIndex,
      charOffset: widget.blockOffset,
      chapterTitle: widget.chapterTitle,
      paragraphText: widget.quote,
      content: text,
    );
    _controller.clear();
  }

  Future<void> _delete(LibraryService library, ParagraphComment comment) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除这条段评？',
      message: comment.content,
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    library.removeParagraphComment(widget.bookId, comment.id);
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final comments = _commentsFor(library);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '段评',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    widget.quote,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.6,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              if (comments.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 26, 20, 26),
                  child: Text(
                    '还没有段评，写下第一条吧。',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                    itemCount: comments.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 2),
                    itemBuilder: (context, index) {
                      final c = comments[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.content,
                                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    formatDateTime(c.createdAt),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: '删除段评',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _delete(library, c),
                              icon: Icon(
                                Icons.delete_outline,
                                size: 19,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.newline,
                        decoration: const InputDecoration(
                          hintText: '写下你这一段的想法…',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      tooltip: '发表段评',
                      onPressed: _controller.text.trim().isEmpty ? null : () => _send(library),
                      icon: const Icon(Icons.send_rounded, size: 19),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
