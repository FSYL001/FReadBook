import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/settings_service.dart';
import '../../widgets/common.dart';
import '../reader/reader_settings_widgets.dart';

/// 阅读偏好：在设定页里集中调整阅读相关参数（与阅读页设置面板共用同一套设置）。
class ReaderPreferencesPage extends StatelessWidget {
  const ReaderPreferencesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SettingsService>();
    final settings = service.reader;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ContentPageScaffold(
      title: '阅读偏好',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _PrefCard(
            title: '字号与字体',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FontSizeControl(
                  service: service,
                  onFontTap: () => showFontPickerSheet(context),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                FontPickerBody(service: service),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _PrefCard(
            title: '背景颜色',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BackgroundSwatches(
                  settings: settings,
                  onSelect: service.setReaderBackground,
                  onCustomTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CustomBackgroundPage()),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '最右侧铅笔按钮可自定义背景颜色，并保存 10 个收藏色位。',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _PrefCard(
            title: '翻页方式',
            child: PageTurnControl(service: service),
          ),
          const SizedBox(height: 12),
          _PrefCard(
            title: '排版设置',
            child: TypographyControls(service: service),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final ok = await showConfirmDialog(
                      context,
                      title: '恢复默认阅读设置',
                      message: '字号、字体、背景、翻页方式和排版会恢复为默认值。\n当前自定义的收藏背景色也会清空。\n\n继续吗？',
                      confirmText: '恢复默认',
                    );
                    if (ok) service.resetReaderDefaults();
                  },
                  child: const Text('恢复默认阅读设置'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrefCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _PrefCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(title, style: theme.textTheme.titleSmall),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

/// 自定义背景全屏编辑页（从阅读偏好进入）。
class CustomBackgroundPage extends StatelessWidget {
  const CustomBackgroundPage({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.read<SettingsService>();
    return ContentPageScaffold(
      title: '自定义背景',
      maxWidth: 560,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: CustomBackgroundEditor(service: service),
          ),
        ),
      ),
    );
  }
}
