import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/utils/format.dart';
import '../../services/app_services.dart';
import '../../widgets/common.dart';

/// 存储信息页：显示数据保存位置与各类数据占用。
class StoragePage extends StatefulWidget {
  const StoragePage({super.key});

  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  bool _loading = true;
  int _filesSize = 0;
  int _booksSize = 0;
  int _coversSize = 0;
  int _backupsSize = 0;
  int _avatarsSize = 0;
  int _jsonSize = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    final services = context.read<AppServices>();
    final store = services.store;
    final files = await store.directorySize('files');
    final books = await store.directorySize('books');
    final covers = await store.directorySize('covers');
    final backups = await store.directorySize('backups');
    final avatars = await store.directorySize('avatars');
    var json = 0;
    for (final name in ['library.json', 'settings.json']) {
      final bytes = await store.readBytes(name);
      json += bytes?.length ?? 0;
    }
    if (!mounted) return;
    setState(() {
      _filesSize = files;
      _booksSize = books;
      _coversSize = covers;
      _backupsSize = backups;
      _avatarsSize = avatars;
      _jsonSize = json;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final services = context.read<AppServices>();
    final total = _filesSize + _booksSize + _coversSize + _backupsSize + _avatarsSize + _jsonSize;
    return ContentPageScaffold(
      title: '存储信息',
      actions: [
        IconButton(
          tooltip: '重新计算',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('数据保存位置', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  SelectableText(
                    services.paths.root,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: services.paths.root));
                        if (context.mounted) showAppSnack(context, '路径已复制');
                      },
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('复制路径'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '所有书籍文件、阅读进度与设置都只保存在这台设备上，不会上传到网络。',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : Column(
                      children: [
                        _SizeRow(label: '书籍文件（导入副本）', value: _filesSize),
                        _SizeRow(label: '章节内容与图片', value: _booksSize),
                        _SizeRow(label: '封面', value: _coversSize),
                        _SizeRow(label: '自动备份', value: _backupsSize),
                        _SizeRow(label: '头像', value: _avatarsSize),
                        _SizeRow(label: '书库索引与设置', value: _jsonSize),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Divider(height: 1),
                        ),
                        _SizeRow(label: '合计', value: total, bold: true),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '自动备份会在导入数据、恢复、清空数据前自动生成，最多保留最近 5 份；可在「数据管理」中恢复上次备份。',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _SizeRow extends StatelessWidget {
  final String label;
  final int value;
  final bool bold;

  const _SizeRow({required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            formatFileSize(value),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              color: bold ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
