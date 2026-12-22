import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/utils/format.dart';
import '../../models/book.dart';
import '../../services/library_service.dart';
import '../../widgets/common.dart';

/// 打开书签/笔记面板时用于「添加当前页书签」的位置信息。
class BookmarkSeed {
  final int chapterIndex;
  final int charOffset;
  final String chapterTitle;
  final String snippet;

  const BookmarkSeed({
    required this.chapterIndex,
    required this.charOffset,
    required this.chapterTitle,
    required this.snippet,
  });
}

/// 书签、笔记与段评面板。
Future<void> showBookmarkNoteSheet(
  BuildContext context, {
  required String bookId,
  required BookmarkSeed seed,
  required Future<void> Function(int chapterIndex, int charOffset) onJump,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 580),
    builder: (_) => _BookmarkNoteSheet(bookId: bookId, seed: seed, onJump: onJump),
  );
}

class _BookmarkNoteSheet extends StatefulWidget {
  final String bookId;
  final BookmarkSeed seed;
  final Future<void> Function(int chapterIndex, int charOffset) onJump;

  const _BookmarkNoteSheet({
    required this.bookId,
    required this.seed,
    required this.onJump,
  });

  @override
  State<_BookmarkNoteSheet> createState() => _BookmarkNoteSheetState();
}

class _BookmarkNoteSheetState extends State<_BookmarkNoteSheet> {
  int _tab = 0; // 0 书签 / 1 笔记 / 2 段评

  void _jump(BuildContext context, int chapterIndex, int charOffset) {
    Navigator.of(context).pop();
    widget.onJump(chapterIndex, charOffset);
  }

  Future<void> _addBookmark(LibraryService library) async {
    final added = library.addBookmark(
      widget.bookId,
      chapterIndex: widget.seed.chapterIndex,
      charOffset: widget.seed.charOffset,
      chapterTitle: widget.seed.chapterTitle,
      snippet: widget.seed.snippet,
    );
    if (!mounted) return;
    if (added != null) {
      showAppSnack(context, '已添加当前页书签');
    }
  }

  Future<void> _deleteBookmark(BuildContext context, LibraryService library, Bookmark bookmark) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除这条书签？',
      message: '章节：${bookmark.chapterTitle}\n${bookmark.snippet}',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    library.removeBookmark(widget.bookId, bookmark.id);
  }

  Future<void> _deleteNote(BuildContext context, LibraryService library, Note note) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除这条笔记？',
      message: '章节：${note.chapterTitle}\n笔记：${note.content}',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    library.removeNote(widget.bookId, note.id);
  }

  Future<void> _deleteParagraphComment(
    BuildContext context,
    LibraryService library,
    ParagraphComment comment,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除这条段评？',
      message: '章节：${comment.chapterTitle}\n段评：${comment.content}',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    library.removeParagraphComment(widget.bookId, comment.id);
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final book = library.byId(widget.bookId);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final maxHeight = math.min(MediaQuery.sizeOf(context).height * 0.68, 560.0);
    final bookmarks = book == null ? const <Bookmark>[] : [...book.bookmarks]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final notes = book == null ? const <Note>[] : [...book.notes]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final comments = book == null
        ? const <ParagraphComment>[]
        : [...book.paragraphComments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return SafeArea(
      top: false,
      child: SizedBox(
        height: maxHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('书签 · 笔记 · 段评', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _SheetTab(
                        label: '书签 ${bookmarks.length}',
                        selected: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      const SizedBox(width: 6),
                      _SheetTab(
                        label: '笔记 ${notes.length}',
                        selected: _tab == 1,
                        onTap: () => setState(() => _tab = 1),
                      ),
                      const SizedBox(width: 6),
                      _SheetTab(
                        label: '段评 ${comments.length}',
                        selected: _tab == 2,
                        onTap: () => setState(() => _tab = 2),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: switch (_tab) {
                0 => _buildBookmarks(context, library, bookmarks, theme, scheme),
                1 => _buildNotes(context, library, notes, theme, scheme),
                _ => _buildParagraphComments(context, library, comments, theme, scheme),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookmarks(
    BuildContext context,
    LibraryService library,
    List<Bookmark> bookmarks,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () => _addBookmark(library),
              icon: const Icon(Icons.bookmark_add_outlined, size: 18),
              label: const Text('添加当前页书签'),
            ),
          ),
        ),
        Expanded(
          child: bookmarks.isEmpty
              ? const EmptyState(
                  icon: Icons.bookmark_border,
                  title: '还没有书签',
                  message: '阅读时点击上方按钮，把当前页面加入书签。',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                  itemCount: bookmarks.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 12, endIndent: 12),
                  itemBuilder: (context, index) {
                    final b = bookmarks[index];
                    return _ListRow(
                      onTap: () => _jump(context, b.chapterIndex, b.charOffset),
                      onDelete: () => _deleteBookmark(context, library, b),
                      title: b.chapterTitle.isEmpty ? '第 ${b.chapterIndex + 1} 章' : b.chapterTitle,
                      subtitle: b.snippet,
                      footer: formatDateTime(b.createdAt),
                      showQuote: false,
                      quote: '',
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildNotes(
    BuildContext context,
    LibraryService library,
    List<Note> notes,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    if (notes.isEmpty) {
      return const EmptyState(
        icon: Icons.sticky_note_2_outlined,
        title: '还没有笔记',
        message: '长按选中正文文字，在弹出的菜单里点「笔记」即可添加。',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
      itemCount: notes.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 12, endIndent: 12),
      itemBuilder: (context, index) {
        final n = notes[index];
        return _ListRow(
          onTap: () => _jump(context, n.chapterIndex, n.charOffset),
          onDelete: () => _deleteNote(context, library, n),
          title: n.chapterTitle.isEmpty ? '第 ${n.chapterIndex + 1} 章' : n.chapterTitle,
          quote: n.selectedText,
          subtitle: n.content,
          footer: formatDateTime(n.createdAt),
          showQuote: true,
        );
      },
    );
  }

  Widget _buildParagraphComments(
    BuildContext context,
    LibraryService library,
    List<ParagraphComment> comments,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    if (comments.isEmpty) {
      return const EmptyState(
        icon: Icons.chat_bubble_outline,
        title: '还没有段评',
        message: '选中正文文字，在弹出的菜单里点「段评」，写下你的评价或随想。',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
      itemCount: comments.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 12, endIndent: 12),
      itemBuilder: (context, index) {
        final c = comments[index];
        return _ListRow(
          onTap: () => _jump(context, c.chapterIndex, c.charOffset),
          onDelete: () => _deleteParagraphComment(context, library, c),
          title: c.chapterTitle.isEmpty ? '第 ${c.chapterIndex + 1} 章' : c.chapterTitle,
          quote: c.paragraphText,
          subtitle: c.content,
          footer: formatDateTime(c.createdAt),
          showQuote: true,
        );
      },
    );
  }
}

class _ListRow extends StatelessWidget {
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final String title;
  final String subtitle;
  final String footer;
  final bool showQuote;
  final String quote;

  const _ListRow({
    required this.onTap,
    required this.onDelete,
    required this.title,
    required this.subtitle,
    required this.footer,
    required this.showQuote,
    required this.quote,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (showQuote && quote.trim().isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        quote.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                  if (subtitle.trim().isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      subtitle.trim(),
                      maxLines: showQuote ? 5 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: showQuote ? scheme.onSurface : scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Text(
                    footer,
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '删除',
              onPressed: onDelete,
              icon: Icon(Icons.delete_outline, size: 19, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SheetTab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.13), scheme.surface)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
        ),
      ),
    );
  }
}
