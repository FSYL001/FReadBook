import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_config.dart';
import '../../widgets/common.dart';

class _FontLicense {
  final String name;
  final String asset;

  const _FontLicense(this.name, this.asset);
}

const List<_FontLicense> _fontLicenses = [
  _FontLicense('思源宋体（Noto Serif SC）', 'assets/fonts/licenses/OFL-NotoSerifSC.txt'),
  _FontLicense('思源黑体（Noto Sans SC）', 'assets/fonts/licenses/OFL-NotoSansSC.txt'),
  _FontLicense('霞鹜文楷（LXGW WenKai）', 'assets/fonts/licenses/OFL-LXGWWenKai.txt'),
  _FontLicense('Literata', 'assets/fonts/licenses/OFL-Literata.txt'),
  _FontLicense('Inter', 'assets/fonts/licenses/OFL-Inter.txt'),
];

/// 关于页：应用信息 + 开源字体许可。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ContentPageScaffold(
      title: '关于',
      maxWidth: 640,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      scheme.primary.withValues(alpha: 0.12),
                      scheme.surface,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(Icons.menu_book_outlined, size: 34, color: scheme.primary),
                ),
                const SizedBox(height: 12),
                Text(AppConfig.appName, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  '版本 ${AppConfig.version}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    '简洁的本地 TXT / EPUB 小说阅读器，支持 Windows 与 Android。',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SettingsGroup(
            title: '应用信息',
            children: [
              SettingsTile(
                title: '应用名称',
                trailing: ValueLabel(AppConfig.appName),
                showChevron: false,
              ),
              SettingsTile(
                title: '支持格式',
                trailing: const ValueLabel('TXT / EPUB'),
                showChevron: false,
              ),
              SettingsTile(
                title: '运行平台',
                trailing: const ValueLabel('Windows 10+ / Android 8.0+'),
                showChevron: false,
              ),
              SettingsTile(
                title: '联网情况',
                trailing: const ValueLabel('离线可用'),
                showChevron: false,
              ),
            ],
          ),
          SettingsGroup(
            title: '开源字体许可',
            children: [
              for (final font in _fontLicenses)
                SettingsTile(
                  leadingIcon: Icons.font_download_outlined,
                  title: font.name,
                  subtitle: 'SIL Open Font License 1.1',
                  onTap: () => _showLicense(context, font),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '内置字体均为开源字体，可在上方查看各自的许可协议。本应用不收集任何个人数据。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showLicense(BuildContext context, _FontLicense font) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(font.name),
        content: SizedBox(
          width: 560,
          height: 400,
          child: FutureBuilder<String>(
            future: rootBundle.loadString(font.asset),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('无法读取许可文件'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return Scrollbar(
                child: SingleChildScrollView(
                  child: SelectableText(
                    snapshot.data!,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(height: 1.55),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}
