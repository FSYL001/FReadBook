import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/book.dart';
import '../../services/library_service.dart';
import '../../widgets/common.dart';

/// 移动分组选择器的返回结果。
class GroupPickResult {
  final bool picked;
  final String? groupId;

  const GroupPickResult({required this.picked, this.groupId});

  const GroupPickResult.cancelled() : picked = false, groupId = null;
}

/// 从底部弹出分组选择器（含「未分组」与「新建分组…」）。
Future<GroupPickResult> showGroupPickerSheet(
  BuildContext context,
  LibraryService library, {
  String? selectedId,
}) async {
  final result = await showModalBottomSheet<GroupPickResult>(
    context: context,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (ctx) => _GroupPickerSheet(selectedId: selectedId),
  );
  return result ?? const GroupPickResult.cancelled();
}

class _GroupPickerSheet extends StatelessWidget {
  final String? selectedId;

  const _GroupPickerSheet({this.selectedId});

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final theme = Theme.of(context);
    final groups = library.groups;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('移动到分组', style: theme.textTheme.titleMedium),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.folder_off_outlined),
                      title: const Text('未分组'),
                      trailing: selectedId == null
                          ? Icon(Icons.check, color: theme.colorScheme.primary)
                          : null,
                      onTap: () => Navigator.of(context).pop(
                        const GroupPickResult(picked: true, groupId: null),
                      ),
                    ),
                    for (final g in groups)
                      ListTile(
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(g.name),
                        trailing: selectedId == g.id
                            ? Icon(Icons.check, color: theme.colorScheme.primary)
                            : null,
                        onTap: () => Navigator.of(context).pop(
                          GroupPickResult(picked: true, groupId: g.id),
                        ),
                      ),
                    const Divider(height: 8),
                    ListTile(
                      leading: Icon(Icons.create_new_folder_outlined, color: theme.colorScheme.primary),
                      title: Text(
                        '新建分组…',
                        style: TextStyle(color: theme.colorScheme.primary),
                      ),
                      onTap: () async {
                        final name = await showTextInputDialog(
                          context,
                          title: '新建分组',
                          hintText: '输入分组名称',
                          validator: (value) {
                            if (value.isEmpty) return '请输入分组名称';
                            if (groups.any((g) => g.name == value)) return '已存在同名分组';
                            return null;
                          },
                        );
                        if (name == null) return;
                        final group = library.addGroup(name);
                        if (group != null && context.mounted) {
                          Navigator.of(context).pop(
                            GroupPickResult(picked: true, groupId: group.id),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 分组管理页：新建 / 重命名 / 删除分组。
class GroupManagePage extends StatefulWidget {
  const GroupManagePage({super.key});

  @override
  State<GroupManagePage> createState() => _GroupManagePageState();
}

class _GroupManagePageState extends State<GroupManagePage> {
  Future<void> _createGroup() async {
    final library = context.read<LibraryService>();
    final name = await showTextInputDialog(
      context,
      title: '新建分组',
      hintText: '输入分组名称',
      validator: (value) {
        if (value.isEmpty) return '请输入分组名称';
        if (library.groups.any((g) => g.name == value)) return '已存在同名分组';
        return null;
      },
    );
    if (name == null) return;
    final group = library.addGroup(name);
    if (!mounted) return;
    if (group == null) {
      showAppSnack(context, '已存在同名分组');
    } else {
      showAppSnack(context, '已创建分组「${group.name}」');
    }
  }

  Future<void> _renameGroup(BookGroup group) async {
    final library = context.read<LibraryService>();
    final name = await showTextInputDialog(
      context,
      title: '重命名分组',
      initialValue: group.name,
      hintText: '输入新的分组名称',
      validator: (value) {
        if (value.isEmpty) return '请输入分组名称';
        if (library.groups.any((g) => g.id != group.id && g.name == value)) {
          return '已存在同名分组';
        }
        return null;
      },
    );
    if (name == null || !mounted) return;
    final ok = library.renameGroup(group.id, name);
    showAppSnack(context, ok ? '已重命名为「$name」' : '重命名失败：已存在同名分组');
  }

  Future<void> _deleteGroup(BookGroup group) async {
    final library = context.read<LibraryService>();
    final confirmed = await showConfirmDialog(
      context,
      title: '删除分组「${group.name}」？',
      message: '组内的书籍会变为「未分组」，不会被删除。',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await library.deleteGroup(group.id);
    if (!mounted) return;
    showAppSnack(context, '已删除分组「${group.name}」');
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryService>();
    final groups = library.groups;
    return ContentPageScaffold(
      title: '分组管理',
      maxWidth: 620,
      actions: [
        IconButton(
          tooltip: '新建分组',
          onPressed: _createGroup,
          icon: const Icon(Icons.add),
        ),
      ],
      body: groups.isEmpty
          ? EmptyState(
              icon: Icons.folder_outlined,
              title: '还没有分组',
              message: '把书按系列或类型整理成分组，找书更方便。',
              action: FilledButton.icon(
                onPressed: _createGroup,
                icon: const Icon(Icons.add),
                label: const Text('新建分组'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < groups.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                        _GroupRow(
                          group: groups[i],
                          count: library.shelfBooksForGroup(groups[i].id).length,
                          onRename: () => _renameGroup(groups[i]),
                          onDelete: () => _deleteGroup(groups[i]),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '删除分组不会删除书籍；书籍会回到「未分组」。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  final BookGroup group;
  final int count;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _GroupRow({
    required this.group,
    required this.count,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(Icons.folder_outlined, size: 18, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(group.name, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(
                  '$count 本书',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: '更多操作',
            icon: Icon(Icons.more_horiz, color: theme.colorScheme.onSurfaceVariant),
            onSelected: (value) {
              if (value == 'rename') onRename();
              if (value == 'delete') onDelete();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'rename',
                child: Row(
                  children: [Icon(Icons.edit_outlined, size: 18), SizedBox(width: 10), Text('重命名')],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [Icon(Icons.delete_outline, size: 18), SizedBox(width: 10), Text('删除分组')],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
