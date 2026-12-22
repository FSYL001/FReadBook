import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/book.dart';
import '../../services/library_service.dart';
import '../../widgets/common.dart';
import '../reader/reader_page.dart';
import 'book_cover.dart';
import 'book_detail_sheet.dart';

/// 「全部」书架里代表一个分组的文件夹卡片：封面按 2x2 展示组内书籍封面。
class GroupFolderCard extends StatelessWidget {
  final BookGroup group;
  final List<Book> books;
  final VoidCallback onTap;

  const GroupFolderCard({
    super.key,
    required this.group,
    required this.books,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final preview = books.take(4).toList(growable: false);
    Widget cell(int index) {
      final book = index < preview.length ? preview[index] : null;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(2.5),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: book == null
                ? Container(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.menu_book_outlined,
                      size: 15,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                    ),
                  )
                : BookCover(book: book),
          ),
        ),
      );
    }

    final folderColor = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.11),
      scheme.surfaceContainerHigh,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                // 文件夹页签
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Container(
                    width: 62,
                    height: 18,
                    decoration: BoxDecoration(
                      color: folderColor,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(8),
                        topRight: Radius.circular(8),
                      ),
                      border: Border(
                        top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
                        left: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
                        right: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
                      ),
                    ),
                    child: Icon(Icons.folder_outlined, size: 13, color: scheme.primary),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: folderColor,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(0),
                        topRight: Radius.circular(10),
                        bottomLeft: Radius.circular(10),
                        bottomRight: Radius.circular(10),
                      ),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                    child: Column(
                      children: [
                        Expanded(child: Row(children: [cell(0), cell(1)])),
                        const SizedBox(height: 3),
                        Expanded(child: Row(children: [cell(2), cell(3)])),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            group.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5),
          ),
          const SizedBox(height: 2),
          Text(
            '文件夹 · ${books.length} 本',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// 点击「全部」书架里的分组文件夹后进入的书籍列表页。
class GroupShelfPage extends StatelessWidget {
  final String groupId;

  const GroupShelfPage({super.key, required this.groupId});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final theme = Theme.of(context);
    final group = library.groupById(groupId);
    final books = library.shelfBooksForGroup(groupId);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          group?.name ?? '分组',
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      body: books.isEmpty
          ? EmptyState(
              icon: Icons.folder_open_outlined,
              title: group == null ? '分组已删除' : '这个文件夹还是空的',
              message: '在书架里把书移动到该分组后，会显示在这里。',
              action: FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('返回书架'),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth - 32;
                final cols = (width / 132).floor().clamp(3, 12);
                final itemWidth = (width - (cols - 1) * 12) / cols;
                final extent = itemWidth / 0.72 + 48;
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 16,
                    mainAxisExtent: extent,
                  ),
                  itemCount: books.length,
                  itemBuilder: (context, index) {
                    final book = books[index];
                    return _GroupBookCard(
                      book: book,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => ReaderPage(bookId: book.id)),
                      ),
                      onMore: () => showBookDetailSheet(context, book.id),
                    );
                  },
                );
              },
            ),
    );
  }
}

class _GroupBookCard extends StatelessWidget {
  final Book book;
  final VoidCallback onTap;
  final VoidCallback onMore;

  const _GroupBookCard({
    required this.book,
    required this.onTap,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        BookCover(book: book),
                        if (book.pinned)
                          Positioned(
                            top: 6,
                            left: 6,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Icon(Icons.push_pin, size: 11, color: scheme.onPrimary),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: Material(
                    color: scheme.surface.withValues(alpha: 0.86),
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onMore,
                      child: SizedBox(
                        width: 30,
                        height: 30,
                        child: Icon(Icons.more_horiz, size: 17, color: scheme.onSurface),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(fontSize: 13.5),
          ),
          const SizedBox(height: 2),
          Text(
            book.shelfProgressText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
