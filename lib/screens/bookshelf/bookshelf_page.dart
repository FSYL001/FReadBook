import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../models/book.dart';
import '../../services/app_services.dart';
import '../../services/library_service.dart';
import '../../widgets/common.dart';
import '../reader/reader_page.dart';
import 'book_cover.dart';
import 'book_detail_sheet.dart';
import 'group_pages.dart';
import 'group_shelf_page.dart';

/// 书架页：网格展示、导入、多选、分组筛选、详情面板入口。
class BookshelfPage extends StatefulWidget {
  const BookshelfPage({super.key});

  @override
  State<BookshelfPage> createState() => _BookshelfPageState();
}

class _BookshelfPageState extends State<BookshelfPage> {
  static const String _ungrouped = '__ungrouped__';

  bool _multiSelect = false;
  final Set<String> _selected = {};
  String? _filterGroupId;
  bool _importing = false;
  String _importingText = '';

  // ---------------------------------------------------------------------------
  // 导航与选择
  // ---------------------------------------------------------------------------

  void _openBook(Book book) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReaderPage(bookId: book.id)),
    );
  }

  void _enterMultiSelect([String? firstId]) {
    setState(() {
      _multiSelect = true;
      _selected.clear();
      if (firstId != null) _selected.add(firstId);
    });
  }

  void _exitMultiSelect() {
    setState(() {
      _multiSelect = false;
      _selected.clear();
    });
  }

  void _toggleSelect(String id) {
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  List<Book> _filteredBooks(LibraryService library, String? effectiveFilter) {
    final shelf = library.shelfBooks;
    if (effectiveFilter == null) return shelf;
    if (effectiveFilter == _ungrouped) {
      return shelf.where((b) => b.groupId == null).toList(growable: false);
    }
    return shelf.where((b) => b.groupId == effectiveFilter).toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // 导入
  // ---------------------------------------------------------------------------

  Future<void> _importBooks() async {
    final services = context.read<AppServices>();
    final library = context.read<LibraryService>();
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: '选择要导入的 TXT / EPUB 文件',
        type: FileType.custom,
        allowedExtensions: ['txt', 'epub'],
      );
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, '无法打开系统文件选择器，请稍后重试。\n\n（$e）');
      }
      return;
    }
    if (files.isEmpty || !mounted) return;

    final imported = <String>[];
    final restored = <String>[];
    final errors = <String>[];

    setState(() {
      _importing = true;
      _importingText = '正在导入…';
    });
    try {
      for (var i = 0; i < files.length; i++) {
        final file = files[i];
        if (!mounted) break;
        setState(() => _importingText = '正在解析 ${i + 1}/${files.length}：${file.name}');
        try {
          final bytes = await file.readAsBytes();
          if (bytes.isEmpty) {
            errors.add('${file.name}：文件内容为空');
            continue;
          }
          final ext = p.extension(file.name).toLowerCase();
          if (ext != '.txt' && ext != '.epub') {
            errors.add('${file.name}：仅支持导入 TXT 或 EPUB 文件');
            continue;
          }
          var parsed = await services.importer.parseBytes(bytes, file.name);
          if (parsed.needsSmartSplit) {
            if (!mounted) break;
            final choice = await _askSmartSplit(parsed.title);
            if (choice == null) continue; // 取消导入这一本
            if (choice) {
              setState(() => _importingText = '正在智能识别章节：${file.name}');
              parsed = await services.importer.parseBytes(bytes, file.name, smartSplit: true);
            }
          }

          final fileHash = sha256.convert(bytes).toString();
          final duplicate = library.findDuplicate(
            fileHash: fileHash,
            title: parsed.title,
            author: parsed.author,
            type: parsed.type,
            wordCount: parsed.wordCount,
          );
          if (duplicate != null) {
            if (!mounted) break;
            if (duplicate.onShelf) {
              final overwrite = await _askOverwriteExisting(duplicate);
              if (!overwrite) continue;
              setState(() => _importingText = '正在保存《${parsed.title}》…');
              final outcome = await library.importParsed(
                parsed,
                bytes,
                replaceBookId: duplicate.id,
              );
              imported.add(outcome.book.title);
            } else {
              final restore = await _askRestoreHidden(duplicate);
              if (!restore) continue;
              setState(() => _importingText = '正在恢复《${duplicate.title}》…');
              final ok = await library.restoreToShelf(duplicate.id);
              if (ok) {
                restored.add(duplicate.title);
              } else {
                // 本地文件丢失：用本次选择的文件重新写入并恢复到书架
                final outcome = await library.importParsed(
                  parsed,
                  bytes,
                  replaceBookId: duplicate.id,
                );
                restored.add(outcome.book.title);
              }
            }
          } else {
            setState(() => _importingText = '正在保存《${parsed.title}》…');
            final outcome = await library.importParsed(parsed, bytes);
            imported.add(outcome.book.title);
            if (outcome.restoredFromBackup) restored.add(outcome.book.title);
          }
        } on FormatException catch (e) {
          errors.add('${file.name}：${e.message}');
        } catch (e) {
          errors.add('${file.name}：导入失败（$e）');
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
          _importingText = '';
        });
      }
    }
    if (!mounted) return;

    if (errors.isNotEmpty) {
      final buffer = StringBuffer();
      if (imported.isNotEmpty) buffer.writeln('成功导入 ${imported.length} 本书。');
      if (restored.isNotEmpty) buffer.writeln('已恢复 ${restored.length} 本书到书架。');
      buffer.writeln('以下文件没有导入成功：\n${errors.join('\n')}');
      await showInfoDialog(context, title: '导入结果', message: buffer.toString().trim());
    } else if (imported.isNotEmpty || restored.isNotEmpty) {
      final parts = <String>[];
      if (imported.isNotEmpty) parts.add('已导入 ${imported.length} 本书');
      if (restored.isNotEmpty) parts.add('已恢复 ${restored.length} 本书');
      showAppSnack(context, parts.join('，'));
    }
  }

  /// 返回 true=智能识别，false=保持原样，null=取消导入。
  Future<bool?> _askSmartSplit(String title) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('未找到书内目录'),
        content: Text('《$title》书内没有目录。\n\n是否根据正文标题智能识别章节？\n识别后仍会完整保留全部正文内容。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消导入'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('保持原样'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('智能识别'),
          ),
        ],
      ),
    );
  }

  Future<bool> _askOverwriteExisting(Book book) async {
    final result = await showConfirmDialog(
      context,
      title: '发现重复书籍',
      message: '《${book.title}》已经在书架里了。\n\n'
          '要使用这次选择的文件重新导入并覆盖原书吗？\n'
          '书籍内容会更新，阅读进度会尽量保留。',
      confirmText: '覆盖导入',
    );
    return result;
  }

  Future<bool> _askRestoreHidden(Book book) async {
    final result = await showConfirmDialog(
      context,
      title: '书籍已在库中',
      message: '《${book.title}》之前从书架移除了，本地文件和阅读进度仍然保留。\n\n'
          '要把它恢复到书架吗？',
      confirmText: '恢复到书架',
    );
    return result;
  }

  // ---------------------------------------------------------------------------
  // 多选操作
  // ---------------------------------------------------------------------------

  Future<void> _multiPin(LibraryService library, bool allPinned) async {
    final ids = _selected.toList(growable: false);
    if (ids.isEmpty) return;
    await library.setPinned(ids, !allPinned);
    if (!mounted) return;
    showAppSnack(context, allPinned ? '已取消置顶' : '已置顶 ${ids.length} 本书');
  }

  Future<void> _multiMove(LibraryService library) async {
    final ids = _selected.toList(growable: false);
    if (ids.isEmpty) return;
    final result = await showGroupPickerSheet(context, library);
    if (!result.picked || !mounted) return;
    await library.moveToGroup(ids, result.groupId);
    if (!mounted) return;
    final name = result.groupId == null
        ? '未分组'
        : (library.groupById(result.groupId)?.name ?? '未分组');
    showAppSnack(context, '已将 ${ids.length} 本书移动到「$name」');
  }

  Future<void> _multiDelete(LibraryService library) async {
    final books = _selected
        .map((id) => library.byId(id))
        .whereType<Book>()
        .toList(growable: false);
    if (books.isEmpty) return;
    final action = await showDeleteBooksDialog(context, books: books);
    if (action == null || !mounted) return;
    await library.deleteBooks(
      books.map((b) => b.id),
      deleteLocalFiles: action == BookDeleteAction.deleteLocal,
    );
    if (!mounted) return;
    setState(() {
      _multiSelect = false;
      _selected.clear();
    });
    showAppSnack(
      context,
      action == BookDeleteAction.deleteLocal
          ? '已删除 ${books.length} 本书'
          : '已将 ${books.length} 本书从书架移除',
    );
  }

  // ---------------------------------------------------------------------------
  // 布局
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final theme = Theme.of(context);
    final groups = library.groups;
    var filter = _filterGroupId;
    if (filter != null && filter != _ungrouped && library.groupById(filter) == null) {
      filter = null;
    }
    final showingAll = filter == null;
    final books = showingAll
        ? library.shelfBooks.where((b) => b.groupId == null).toList(growable: false)
        : _filteredBooks(library, filter);
    final entries = <_ShelfEntry>[
      if (showingAll)
        for (final g in groups)
          _ShelfEntry.folder(g, library.shelfBooksForGroup(g.id)),
      for (final b in books) _ShelfEntry.book(b),
    ];
    _selected.removeWhere((id) => library.byId(id)?.onShelf != true);

    final selectedBooks = _selected
        .map((id) => library.byId(id))
        .whereType<Book>()
        .toList(growable: false);
    final allSelectedPinned =
        selectedBooks.isNotEmpty && selectedBooks.every((b) => b.pinned);

    final appBar = AppBar(
      title: Text(
        _multiSelect ? '已选 ${_selected.length} 项' : AppConfig.displayName,
        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      actions: _multiSelect
          ? [
              TextButton(
                onPressed: () {
                  setState(() {
                    final ids = books.map((b) => b.id).toSet();
                    if (books.isNotEmpty && books.every((b) => _selected.contains(b.id))) {
                      _selected.removeAll(ids);
                    } else {
                      _selected.addAll(ids);
                    }
                  });
                },
                child: Text(books.isNotEmpty && books.every((b) => _selected.contains(b.id)) ? '取消全选' : '全选'),
              ),
              IconButton(
                tooltip: '退出多选',
                onPressed: _exitMultiSelect,
                icon: const Icon(Icons.close),
              ),
              const SizedBox(width: 4),
            ]
          : [
              PopupMenuButton<String>(
                tooltip: '更多',
                icon: const Icon(Icons.more_horiz),
                onSelected: (value) {
                  if (value == 'import') _importBooks();
                  if (value == 'multi') _enterMultiSelect();
                  if (value == 'groups') {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const GroupManagePage()),
                    );
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'import',
                    child: Row(
                      children: [
                        Icon(Icons.file_download_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('导入书'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'multi',
                    child: Row(
                      children: [
                        Icon(Icons.checklist, size: 18),
                        SizedBox(width: 10),
                        Text('多选'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'groups',
                    child: Row(
                      children: [
                        Icon(Icons.folder_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('分组管理'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
            ],
    );

    Widget body;
    if (entries.isEmpty) {
      final shelfEmpty = library.shelfBooks.isEmpty && groups.isEmpty;
      body = EmptyState(
        icon: Icons.menu_book_outlined,
        title: shelfEmpty ? '书架还是空的' : '这个分组下还没有书',
        message: shelfEmpty
            ? '点击右上角「⋯」选择「导入书」，\n导入本地的 TXT 或 EPUB 小说即可开始阅读。'
            : '可以在书籍详情里把书移动到这个分组。',
        action: shelfEmpty
            ? FilledButton.icon(
                onPressed: _importBooks,
                icon: const Icon(Icons.file_download_outlined, size: 18),
                label: const Text('导入书'),
              )
            : null,
      );
    } else {
      body = LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth - 32;
          final cols = (width / 132).floor().clamp(3, 12);
          final itemWidth = (width - (cols - 1) * 12) / cols;
          final extent = itemWidth / 0.72 + 48;
          return GridView.builder(
            padding: EdgeInsets.fromLTRB(16, 8, 16, _multiSelect ? 92 : 24),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 16,
              mainAxisExtent: extent,
            ),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              if (entry.group != null) {
                final group = entry.group!;
                return GroupFolderCard(
                  group: group,
                  books: entry.books,
                  onTap: () {
                    if (_multiSelect) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GroupShelfPage(groupId: group.id),
                      ),
                    );
                  },
                );
              }
              final book = entry.book!;
              return _BookCard(
                book: book,
                multiSelect: _multiSelect,
                selected: _selected.contains(book.id),
                onTap: () => _multiSelect ? _toggleSelect(book.id) : _openBook(book),
                onLongPress: () => _multiSelect ? _toggleSelect(book.id) : _enterMultiSelect(book.id),
                onMore: () => showBookDetailSheet(context, book.id),
              );
            },
          );
        },
      );
    }

    return PopScope(
      canPop: !_multiSelect,
      onPopInvokedWithResult: (didPop, result) {
        // 多选状态下按返回（Android 返回键 / Windows ESC）先退出多选，不离开书架。
        if (!didPop && _multiSelect) _exitMultiSelect();
      },
      child: Scaffold(
        appBar: appBar,
        body: Stack(
        children: [
          Column(
            children: [
              if (groups.isNotEmpty)
                SizedBox(
                  height: 46,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    children: [
                      _FilterChip(
                        label: '全部',
                        selected: filter == null,
                        onTap: () => setState(() => _filterGroupId = null),
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: '未分组',
                        selected: filter == _ungrouped,
                        onTap: () => setState(() => _filterGroupId = _ungrouped),
                      ),
                      for (final g in groups) ...[
                        const SizedBox(width: 8),
                        _FilterChip(
                          label: g.name,
                          selected: filter == g.id,
                          onTap: () => setState(() => _filterGroupId = g.id),
                        ),
                      ],
                    ],
                  ),
                ),
              Expanded(child: body),
            ],
          ),
          if (_multiSelect)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    border: Border(
                      top: BorderSide(color: theme.colorScheme.outlineVariant),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _BarAction(
                        icon: allSelectedPinned ? Icons.push_pin_outlined : Icons.push_pin_outlined,
                        label: allSelectedPinned ? '取消置顶' : '置顶',
                        onTap: selectedBooks.isEmpty
                            ? null
                            : () => _multiPin(library, allSelectedPinned),
                      ),
                      _BarAction(
                        icon: Icons.drive_file_move_outline,
                        label: '移到分组',
                        onTap: selectedBooks.isEmpty ? null : () => _multiMove(library),
                      ),
                      _BarAction(
                        icon: Icons.delete_outline,
                        label: '删除',
                        destructive: true,
                        onTap: selectedBooks.isEmpty ? null : () => _multiDelete(library),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_importing)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.32),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(strokeWidth: 2.6),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _importingText,
                            style: theme.textTheme.bodyMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '请稍候，不要关闭应用',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
        ),
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  final Book book;
  final bool multiSelect;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onMore;

  const _BookCard({
    required this.book,
    required this.multiSelect,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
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
                if (multiSelect)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? scheme.primary : scheme.surface.withValues(alpha: 0.92),
                        border: Border.all(
                          color: selected ? scheme.primary : scheme.outline,
                        ),
                      ),
                      child: Icon(
                        selected ? Icons.check : Icons.circle_outlined,
                        size: selected ? 17 : 0,
                        color: scheme.onPrimary,
                      ),
                    ),
                  )
                else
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

/// 书架网格中的一项：一本书，或一个分组文件夹。
class _ShelfEntry {
  final Book? book;
  final BookGroup? group;
  final List<Book> books;

  const _ShelfEntry.book(this.book)
      : group = null,
        books = const [];

  const _ShelfEntry.folder(this.group, this.books) : book = null;
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.14), scheme.surface)
          : scheme.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? Colors.transparent : scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 36),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: selected ? scheme.primary : scheme.onSurfaceVariant,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      height: 1.25,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;

  const _BarAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final color = !enabled
        ? scheme.onSurface.withValues(alpha: 0.3)
        : destructive
            ? scheme.error
            : scheme.onSurface;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: color,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
