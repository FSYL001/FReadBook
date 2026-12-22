import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/utils/format.dart';
import '../../services/app_services.dart';
import '../../services/backup_service.dart';
import '../../widgets/common.dart';

/// 数据管理：导出 JSON、导入 JSON、恢复上次自动备份、清空全部数据。
class DataManagementPage extends StatefulWidget {
  const DataManagementPage({super.key});

  @override
  State<DataManagementPage> createState() => _DataManagementPageState();
}

class _DataManagementPageState extends State<DataManagementPage> {
  bool _busy = false;
  DateTime? _latestBackupTime;
  int _latestBackupSize = 0;
  bool _hasBackup = false;

  @override
  void initState() {
    super.initState();
    _loadBackupInfo();
  }

  Future<void> _loadBackupInfo() async {
    final backup = context.read<BackupService>();
    try {
      final list = await backup.listAutoBackups();
      if (!mounted) return;
      setState(() {
        _hasBackup = list.isNotEmpty;
        if (list.isNotEmpty) {
          _latestBackupTime = list.first.time;
          _latestBackupSize = list.first.size;
        }
      });
    } catch (_) {
      // 读取自动备份信息失败不影响页面使用
    }
  }

  void _setBusy(bool value) {
    if (mounted) setState(() => _busy = value);
  }

  Future<void> _exportData() async {
    if (_busy) return;
    final backup = context.read<BackupService>();
    final services = context.read<AppServices>();
    _setBusy(true);
    try {
      final jsonText = backup.buildExportJson(note: 'manual');
      final bytes = Uint8List.fromList(utf8.encode(jsonText));
    final fileName = 'Fread备份_${formatTimestampCompact(DateTime.now())}.json';
      bool saved = false;
      try {
        final uri = await FilePicker.saveFile(
          fileName: fileName,
          bytes: bytes,
          mimeType: 'application/json',
          dialogTitle: '导出阅读数据',
        );
        if (uri == null) {
          return; // 用户取消
        }
        saved = true;
        if (!mounted) return;
        await showInfoDialog(
          context,
          title: '导出成功',
          message: '已导出：$fileName\n\n'
              '导出内容包含：书籍信息、阅读进度、阅读设置、书签、笔记和阅读时长。\n'
              '不包含书籍文件本体（TXT / EPUB 文件）。\n\n'
              '在另一台设备上，通过「数据管理 → 导入数据」选择这个文件即可恢复。',
        );
      } catch (_) {
        // 系统保存对话框不可用时，退回到应用数据目录
      }
      if (!saved) {
        final rel = 'backups/exports/$fileName';
        await services.store.writeBytes(rel, bytes);
        final path = services.paths.abs(rel);
        if (!mounted) return;
        await showInfoDialog(
          context,
          title: '已保存到应用数据目录',
          message: '无法打开系统保存对话框，备份文件已写入：\n\n$path\n\n'
              '可以复制上面的路径，自行把文件复制到其他位置。',
        );
      }
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, '导出失败：$e', title: '导出失败');
      }
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _importData() async {
    if (_busy) return;
    final backup = context.read<BackupService>();
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        dialogTitle: '选择阅读备份文件（.json）',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, '无法打开系统文件选择器，请稍后重试。\n\n（$e）');
      }
      return;
    }
    if (picked == null || !mounted) return;
    final String raw;
    try {
      raw = utf8.decode(await picked.readAsBytes());
    } catch (_) {
      if (mounted) {
        await showErrorDialog(context, '选择的文件不是有效的 UTF-8 文本文件，无法读取。', title: '导入失败');
      }
      return;
    }
    if (!mounted) return;
    final confirmed = await showConfirmDialog(
      context,
      title: '导入数据',
      message: '导入会把备份中的阅读进度、阅读设置、书签和笔记合并到本机：\n\n'
          '· 书名和作者都相同的书：恢复阅读进度，合并书签与笔记\n'
          '· 本机还没有的书：先保留记录，之后导入对应的书会自动恢复\n'
          '· 导入前会自动备份当前数据\n\n继续导入吗？',
      confirmText: '开始导入',
    );
    if (!confirmed || !mounted) return;
    _setBusy(true);
    try {
      final summary = await backup.importFromJsonString(raw);
      if (!mounted) return;
      await _loadBackupInfo();
      if (!mounted) return;
      await showInfoDialog(
        context,
        title: '导入完成',
        message: _summaryMessage(summary),
      );
    } on FormatException catch (e) {
      if (mounted) await showErrorDialog(context, e.message, title: '导入失败');
    } catch (e) {
      if (mounted) await showErrorDialog(context, '导入失败：$e', title: '导入失败');
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _restoreLatest() async {
    if (_busy) return;
    final backup = context.read<BackupService>();
    List<({String name, DateTime time, int size})> list;
    try {
      list = await backup.listAutoBackups();
    } catch (e) {
      if (mounted) await showErrorDialog(context, '读取自动备份失败：$e');
      return;
    }
    if (!mounted) return;
    if (list.isEmpty) {
      await showInfoDialog(
        context,
        title: '恢复上次备份',
        message: '本机还没有自动备份。\n\n自动备份会在导入数据、恢复、清空数据等操作前自动生成。',
      );
      return;
    }
    final latest = list.first;
    final confirmed = await showConfirmDialog(
      context,
      title: '恢复上次备份',
      message: '将使用最近一次自动备份恢复：\n'
          '时间：${formatDateTime(latest.time)}\n'
          '大小：${formatFileSize(latest.size)}\n\n'
          '恢复前会先自动备份当前数据。备份中的进度、书签、笔记和阅读设置会合并恢复到本机。\n\n继续吗？',
      confirmText: '开始恢复',
    );
    if (!confirmed || !mounted) return;
    _setBusy(true);
    try {
      final summary = await backup.restoreLatestAutoBackup();
      if (!mounted) return;
      if (summary == null) {
        await showErrorDialog(context, '没有找到可用的自动备份文件。', title: '恢复失败');
        return;
      }
      await _loadBackupInfo();
      if (!mounted) return;
      await showInfoDialog(
        context,
        title: '恢复完成',
        message: _summaryMessage(summary),
      );
    } on FormatException catch (e) {
      if (mounted) await showErrorDialog(context, e.message, title: '恢复失败');
    } catch (e) {
      if (mounted) await showErrorDialog(context, '恢复失败：$e', title: '恢复失败');
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _clearAllData() async {
    if (_busy) return;
    final backup = context.read<BackupService>();
    final first = await showConfirmDialog(
      context,
      title: '清空全部数据',
      message: '将删除：书架上所有书籍、本地书籍文件、章节与图片、阅读进度、书签、笔记、分组和阅读时长，并把主题、阅读设置恢复默认。\n\n'
          '自动备份会保留，之后可以在「恢复上次备份」里找回。\n\n继续吗？',
      confirmText: '继续',
      destructive: true,
    );
    if (!first || !mounted) return;
    final second = await showConfirmDialog(
      context,
      title: '再次确认',
      message: '确定要清空全部数据吗？\n\n清空后书库会变空，除自动备份外无法恢复。',
      confirmText: '确认清空',
      destructive: true,
    );
    if (!second || !mounted) return;
    _setBusy(true);
    try {
      await backup.clearAllData();
      await _loadBackupInfo();
      if (mounted) showAppSnack(context, '已清空全部数据（自动备份已保留）');
    } catch (e) {
      if (mounted) await showErrorDialog(context, '清空数据失败：$e', title: '清空失败');
    } finally {
      _setBusy(false);
    }
  }

  String _summaryMessage(BackupImportSummary s) {
    final buffer = StringBuffer();
    buffer.writeln('已匹配并恢复 ${s.matchedBooks} 本书的阅读进度、书签与笔记。');
    if (s.settingsApplied) {
      buffer.writeln('已恢复主题与阅读设置。');
    }
    if (s.mergedBookmarks > 0 || s.mergedNotes > 0) {
      buffer.writeln('新增书签 ${s.mergedBookmarks} 条，新增笔记 ${s.mergedNotes} 条。');
    }
    if (s.unmatchedCount > 0) {
      buffer.writeln();
      buffer.writeln('以下 ${s.unmatchedCount} 本书本机还没有，信息已保留：');
      for (final title in s.unmatchedTitles) {
        buffer.writeln('· $title');
      }
      buffer.writeln();
      buffer.writeln('之后导入书名和作者都相同的书时，会自动恢复它们的进度、书签和笔记。');
    }
    return buffer.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ContentPageScaffold(
      title: '数据管理',
      maxWidth: 640,
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  '所有数据都保存在本机。可以导出 JSON 备份文件，在另一台设备上导入；备份文件不包含书籍文件本体。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),
              ),
              SettingsGroup(
                children: [
                  SettingsTile(
                    leadingIcon: Icons.upload_file_outlined,
                    title: '导出数据',
                    subtitle: '导出为 JSON 备份文件',
                    onTap: _busy ? null : _exportData,
                  ),
                  SettingsTile(
                    leadingIcon: Icons.download_for_offline_outlined,
                    title: '导入数据',
                    subtitle: '按书名 / 作者匹配恢复进度、书签与笔记',
                    onTap: _busy ? null : _importData,
                  ),
                  SettingsTile(
                    leadingIcon: Icons.restore,
                    title: '恢复上次备份',
                    subtitle: _hasBackup && _latestBackupTime != null
                        ? '最近自动备份：${formatDateTime(_latestBackupTime!)}（${formatFileSize(_latestBackupSize)}）'
                        : '暂无自动备份',
                    onTap: _busy ? null : _restoreLatest,
                  ),
                ],
              ),
              SettingsGroup(
                title: '危险操作',
                children: [
                  SettingsTile(
                    leadingIcon: Icons.delete_forever_outlined,
                    title: '清空全部数据',
                    subtitle: '删除全部书籍与阅读数据（自动备份保留）',
                    onTap: _busy ? null : _clearAllData,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '导入不会覆盖本机已有的书籍文件；主题、阅读设置和阅读时长会以备份中的为准。未被匹配的备份记录会保留下来，等对应的书导入后自动恢复。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),
              ),
            ],
          ),
          if (_busy)
            const Positioned.fill(
              child: ColoredBox(
                color: Color(0x52000000),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}
