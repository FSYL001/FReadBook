import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/utils/format.dart';
import '../../models/book.dart';
import '../../services/app_services.dart';
import '../../services/library_service.dart';
import '../../widgets/common.dart';
import 'book_cover.dart';
import 'group_pages.dart';

/// 删除书籍时用户选择的处理方式。
enum BookDeleteAction { removeFromShelf, deleteLocal }

/// 删除确认弹窗（危险操作二次确认）：
/// 让用户选择「仅从书架移除」或「删除本地文件」，取消返回 null。
Future<BookDeleteAction?> showDeleteBooksDialog(
  BuildContext context, {
  required List<Book> books,
}) async {
  if (books.isEmpty) return null;
  final String title;
  final String message;
  if (books.length == 1) {
    title = '删除《${books.first.title}》？';
    message = '请选择删除方式：\n\n'
        '· 仅从书架移除：保留本地文件和阅读进度，之后重新导入同一本书可以恢复。\n'
        '· 删除本地文件：同时删除本地保存的书籍文件、封面和阅读数据，无法恢复。';
  } else {
    title = '删除选中的 ${books.length} 本书？';
    message = '请选择删除方式：\n\n'
        '· 仅从书架移除：保留本地文件和阅读进度。\n'
        '· 删除本地文件：同时删除本地保存的书籍文件、封面和阅读数据，无法恢复。';
  }
  final result = await showDialog<BookDeleteAction>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(BookDeleteAction.removeFromShelf),
            child: const Text('仅从书架移除'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(BookDeleteAction.deleteLocal),
            child: const Text('删除本地文件'),
          ),
        ],
      );
    },
  );
  return result;
}

/// 打开书籍详情底部面板。
Future<void> showBookDetailSheet(BuildContext context, String bookId) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (_) => BookDetailSheet(bookId: bookId),
  );
}

class BookDetailSheet extends StatelessWidget {
  final String bookId;

  const BookDetailSheet({super.key, required this.bookId});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final book = library.byId(bookId);
    if (book == null) {
      return const SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('这本书已不存在')),
        ),
      );
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: Column(
                      children: [
                        AspectRatio(
                          aspectRatio: 0.72,
                          child: GestureDetector(
                            onLongPress: book.type == BookType.txt
                                ? () => _changeCover(context, book)
                                : null,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: BookCover(book: book),
                            ),
                          ),
                        ),
                        if (book.type == BookType.txt) ...[
                          const SizedBox(height: 6),
                          Text(
                            '长按封面更换',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          book.title,
                          style: theme.textTheme.titleLarge,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          book.author.isEmpty ? '佚名' : book.author,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _ProgressLine(
                          text: '读到：第 ${book.currentChapterNumber} 章（共 ${book.totalChapters} 章）',
                        ),
                        const SizedBox(height: 4),
                        _ProgressLine(text: '时长：${formatDuration(book.readingSeconds)}'),
                        const SizedBox(height: 4),
                        _ProgressLine(
                          text: '剩余：${book.remainingChapters} 章 / ${formatWordCount(book.wordCount)}',
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _MetaBadge(
                              label: book.type == BookType.epub ? 'EPUB' : 'TXT',
                            ),
                            if (book.encoding != null)
                              _MetaBadge(label: book.encoding!),
                            if (book.pinned)
                              const _MetaBadge(label: '已置顶'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              Text('简介', style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              Text(
                book.description.trim().isEmpty ? '暂无简介' : book.description.trim(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.55,
                ),
                maxLines: 10,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),
              Text('标签', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final tag in book.tags)
                    _TagChip(
                      label: tag,
                      onDelete: () {
                        library.updateTags(
                          book.id,
                          book.tags.where((t) => t != tag).toList(growable: false),
                        );
                      },
                    ),
                  _AddTagChip(
                    onTap: () => _addTag(context, book, library),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => _moveToGroup(context, book, library),
                      icon: const Icon(Icons.folder_outlined, size: 18),
                      label: const Text('移动到分组'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                        side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
                      ),
                      onPressed: () => _deleteBook(context, book, library),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('删除书籍'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addTag(
    BuildContext context,
    Book book,
    LibraryService library,
  ) async {
    final value = await showTextInputDialog(
      context,
      title: '添加标签',
      hintText: '例如：玄幻、已读完',
      validator: (v) {
        if (v.isEmpty) return '请输入标签';
        if (book.tags.contains(v)) return '已有同名标签';
        return null;
      },
    );
    if (value == null) return;
    await library.updateTags(book.id, [...book.tags, value]);
  }

  Future<void> _moveToGroup(
    BuildContext context,
    Book book,
    LibraryService library,
  ) async {
    final result = await showGroupPickerSheet(context, library, selectedId: book.groupId);
    if (!result.picked) return;
    await library.moveToGroup([book.id], result.groupId);
    if (!context.mounted) return;
    final groupName = result.groupId == null
        ? '未分组'
        : (library.groupById(result.groupId)?.name ?? '未分组');
    showAppSnack(context, '已移动到「$groupName」');
  }

  Future<void> _deleteBook(
    BuildContext context,
    Book book,
    LibraryService library,
  ) async {
    final navigator = Navigator.of(context);
    final action = await showDeleteBooksDialog(context, books: [book]);
    if (action == null) return;
    final messengerContext = context;
    await library.deleteBooks([book.id], deleteLocalFiles: action == BookDeleteAction.deleteLocal);
    if (!messengerContext.mounted) return;
    showAppSnack(
      messengerContext,
      action == BookDeleteAction.deleteLocal ? '已删除《${book.title}》' : '已从书架移除《${book.title}》',
    );
    navigator.pop();
  }

  Future<void> _changeCover(BuildContext context, Book book) async {
    final services = context.read<AppServices>();
    final library = context.read<LibraryService>();
    final oldCover = book.coverPath;
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: '选择封面图片',
        type: FileType.image,
      );
      if (picked == null) return;
      final ext = p.extension(picked.name).toLowerCase().replaceFirst('.', '');
      const allowed = {'jpg', 'jpeg', 'png', 'webp', 'bmp'};
      if (!allowed.contains(ext)) {
        if (context.mounted) {
          await showErrorDialog(context, '请选择 JPG、PNG、WEBP 或 BMP 格式的图片。', title: '无法使用该图片');
        }
        return;
      }
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        if (context.mounted) {
          await showErrorDialog(context, '图片内容为空，请更换一张图片。', title: '封面更换失败');
        }
        return;
      }
      await library.updateCover(book.id, bytes, ext);
      imageCache.evict(FileImage(File(services.paths.abs(services.paths.coverRel(book.id, ext)))));
      if (oldCover != null) {
        imageCache.evict(FileImage(File(services.paths.abs(oldCover))));
      }
      if (context.mounted) showAppSnack(context, '封面已更新');
    } catch (e) {
      if (context.mounted) {
        await showErrorDialog(context, '封面更换失败，请重试或换一张图片。', title: '封面更换失败');
      }
    }
  }
}

class _ProgressLine extends StatelessWidget {
  final String text;

  const _ProgressLine({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  final String label;

  const _MetaBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String label;
  final VoidCallback onDelete;

  const _TagChip({required this.label, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 4, 5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(width: 2),
          InkWell(
            customBorder: const CircleBorder(),
            onTap: onDelete,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Icon(Icons.close, size: 14, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddTagChip extends StatelessWidget {
  final VoidCallback onTap;

  const _AddTagChip({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 14, color: scheme.onSurfaceVariant),
            const SizedBox(width: 3),
            Text(
              '添加标签',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
