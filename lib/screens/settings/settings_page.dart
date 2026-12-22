import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/utils/format.dart';
import '../../models/app_settings.dart';
import '../../services/app_services.dart';
import '../../services/library_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/common.dart';
import 'about_page.dart';
import 'cloud_sync_page.dart';
import 'data_page.dart';
import 'language_page.dart';
import 'reader_preferences_page.dart';
import 'storage_page.dart';
import 'theme_color_page.dart';

/// 设定页：个人信息栏 + 个性化设置 + 通用设置。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsService = context.watch<SettingsService>();
    final app = settingsService.app;
    final library = context.watch<LibraryService>();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '设定',
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                _ProfileCard(
                  avatarPath: app.avatarPath,
                  totalSeconds: library.totalReadingSeconds,
                  nickname: app.nickname,
                  bio: app.bio,
                ),
                const SizedBox(height: 20),
                SettingsGroup(
                  title: '个性化设置',
                  children: [
                    SettingsTile(
                      leadingIcon: Icons.contrast,
                      title: '主题模式',
                      trailing: ValueLabel(appThemeModeLabel(app.themeMode)),
                      onTap: () => _showThemeModeSheet(context, settingsService),
                    ),
                    SettingsTile(
                      leadingIcon: Icons.palette_outlined,
                      title: '主题色',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ValueLabel(themeColorName(app.themeColor)),
                          const SizedBox(width: 8),
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: Color(app.themeColor),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const ThemeColorPage()),
                      ),
                    ),
                    SettingsTile(
                      leadingIcon: Icons.menu_book_outlined,
                      title: '阅读偏好',
                      subtitle: '字号、字体、背景、翻页方式、排版',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const ReaderPreferencesPage()),
                      ),
                    ),
                  ],
                ),
                SettingsGroup(
                  title: '通用设置',
                  children: [
                    SettingsTile(
                      leadingIcon: Icons.storage_outlined,
                      title: '存储信息',
                      subtitle: '查看本地数据占用与保存位置',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const StoragePage()),
                      ),
                    ),
                    SettingsTile(
                      leadingIcon: Icons.language,
                      title: '语言',
                      trailing: const ValueLabel('简体中文'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const LanguagePage()),
                      ),
                    ),
                    SettingsTile(
                      leadingIcon: Icons.folder_copy_outlined,
                      title: '数据管理',
                      subtitle: '导出、导入、恢复与清空',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const DataManagementPage()),
                      ),
                    ),
                    SettingsTile(
                      leadingIcon: Icons.cloud_outlined,
                      title: '云同步',
                      trailing: const ValueLabel('暂未开放'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const CloudSyncPage()),
                      ),
                    ),
                    SettingsTile(
                      leadingIcon: Icons.info_outline,
                      title: '关于',
                      trailing: ValueLabel('版本 ${AppConfig.version}'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const AboutPage()),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showThemeModeSheet(BuildContext context, SettingsService service) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) {
        final current = service.app.themeMode;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text('主题模式', style: Theme.of(ctx).textTheme.titleMedium),
                ),
                for (final mode in AppThemeMode.values)
                  ListTile(
                    leading: Icon(_themeModeIcon(mode)),
                    title: Text(appThemeModeLabel(mode)),
                    trailing: mode == current
                        ? Icon(Icons.check, color: Theme.of(ctx).colorScheme.primary)
                        : null,
                    onTap: () {
                      service.setThemeMode(mode);
                      Navigator.of(ctx).pop();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  IconData _themeModeIcon(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.system:
        return Icons.brightness_auto_outlined;
      case AppThemeMode.light:
        return Icons.light_mode_outlined;
      case AppThemeMode.dark:
        return Icons.dark_mode_outlined;
    }
  }
}

class _ProfileCard extends StatelessWidget {
  final String? avatarPath;
  final int totalSeconds;
  final String nickname;
  final String bio;

  const _ProfileCard({
    required this.avatarPath,
    required this.totalSeconds,
    required this.nickname,
    required this.bio,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final services = context.read<AppServices>();
    Widget avatar;
    if (avatarPath != null && avatarPath!.isNotEmpty) {
      final file = File(services.paths.abs(avatarPath!));
      avatar = ClipOval(
        child: Image.file(
          file,
          width: 88,
          height: 88,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _defaultAvatar(scheme),
        ),
      );
    } else {
      avatar = _defaultAvatar(scheme);
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 8, 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => _pickAvatar(context),
              child: Stack(
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: ClipOval(
                      child: SizedBox.expand(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: 84,
                            height: 84,
                            child: Center(child: avatar),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.surface, width: 2),
                      ),
                      child: Icon(Icons.edit_outlined, size: 13, color: scheme.onPrimary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4, right: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nickname,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      bio,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_outlined,
                          size: 15,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '累计阅读 ${formatDuration(totalSeconds)}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: '编辑资料',
              icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
              onSelected: (value) {
                if (value == 'edit') _editProfile(context);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 18),
                      SizedBox(width: 10),
                      Text('编辑资料'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _defaultAvatar(ColorScheme scheme) {
    return Container(
      color: scheme.surfaceContainerHigh,
      alignment: Alignment.center,
      child: Icon(Icons.person_outline, size: 46, color: scheme.onSurfaceVariant),
    );
  }

  Future<void> _editProfile(BuildContext context) async {
    final service = context.read<SettingsService>();
    final nicknameController = TextEditingController(text: service.app.nickname);
    final bioController = TextEditingController(text: service.app.bio);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑资料'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nicknameController,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: '昵称',
                  hintText: '输入你的昵称',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: bioController,
                minLines: 3,
                maxLines: 5,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: '个人简介',
                  hintText: '写一句介绍自己的话',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (saved == true) {
      service.updateProfile(
        nickname: nicknameController.text,
        bio: bioController.text,
      );
      if (context.mounted) showAppSnack(context, '资料已更新');
    }
  }

  Future<void> _pickAvatar(BuildContext context) async {
    final services = context.read<AppServices>();
    final settings = context.read<SettingsService>();
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: '选择头像图片',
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
          await showErrorDialog(context, '图片内容为空，请更换一张图片。', title: '头像更换失败');
        }
        return;
      }
      final old = settings.app.avatarPath;
      final rel = services.paths.avatarRel(ext);
      await services.store.writeBytes(rel, bytes);
      settings.setAvatarPath(rel);
      imageCache.evict(FileImage(File(services.paths.abs(rel))));
      if (old != null && old != rel) {
        await services.store.delete(old);
        imageCache.evict(FileImage(File(services.paths.abs(old))));
      }
      if (context.mounted) showAppSnack(context, '头像已更新');
    } catch (e) {
      if (context.mounted) {
        await showErrorDialog(context, '头像更换失败，请重试或换一张图片。', title: '头像更换失败');
      }
    }
  }
}
