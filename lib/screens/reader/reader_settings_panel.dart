import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/settings_service.dart';
import 'reader_settings_widgets.dart';

enum _ReaderPanelView { main, fonts, customBackground, typography, aiSplit }

/// 阅读页底部浮层里的设置面板（不改变阅读页整体布局，在原进度条位置出现）。
///
/// 主面板：字号、当前字体按钮、背景色球、翻页方式、排版设置入口。
/// 子面板：字体选择（左上角返回）、自定义背景（左上角返回）、排版设置（左上角返回）。
class ReaderSettingsPanel extends StatefulWidget {
  const ReaderSettingsPanel({super.key});

  @override
  State<ReaderSettingsPanel> createState() => _ReaderSettingsPanelState();
}

class _ReaderSettingsPanelState extends State<ReaderSettingsPanel> {
  _ReaderPanelView _view = _ReaderPanelView.main;

  @override
  Widget build(BuildContext context) {
    final service = context.read<SettingsService>();
    final settings = context.watch<SettingsService>().reader;
    switch (_view) {
      case _ReaderPanelView.main:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FontSizeControl(
              service: service,
              onFontTap: () => setState(() => _view = _ReaderPanelView.fonts),
            ),
            const SizedBox(height: 14),
            BackgroundSwatches(
              settings: settings,
              onSelect: service.setReaderBackground,
              onCustomTap: () => setState(() => _view = _ReaderPanelView.customBackground),
            ),
            const SizedBox(height: 14),
            PageTurnControl(service: service),
            const SizedBox(height: 6),
            const Divider(height: 1),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _view = _ReaderPanelView.typography),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.format_line_spacing,
                      size: 19,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '排版设置',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 2),
            ReaderFeatureBar(
              onAiSplitTap: () =>
                  setState(() => _view = _ReaderPanelView.aiSplit),
            ),
          ],
        );
      case _ReaderPanelView.fonts:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PanelHeader(title: '字体', onBack: () => setState(() => _view = _ReaderPanelView.main)),
            const SizedBox(height: 4),
            FontPickerBody(service: service),
          ],
        );
      case _ReaderPanelView.customBackground:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PanelHeader(
              title: '自定义背景',
              onBack: () => setState(() => _view = _ReaderPanelView.main),
            ),
            CustomBackgroundEditor(service: service),
          ],
        );
      case _ReaderPanelView.typography:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PanelHeader(
              title: '排版设置',
              onBack: () => setState(() => _view = _ReaderPanelView.main),
            ),
            const SizedBox(height: 4),
            TypographyControls(service: service),
          ],
        );
      case _ReaderPanelView.aiSplit:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PanelHeader(
              title: 'AI拆分',
              onBack: () => setState(() => _view = _ReaderPanelView.main),
            ),
            const SizedBox(height: 4),
            const _AiSplitSettingsBody(),
          ],
        );
    }
  }
}

/// AI 拆分设置栏：当前版本所有能力默认关闭，且开关/API Key/角色/朗读均不可用。
class _AiSplitSettingsBody extends StatelessWidget {
  const _AiSplitSettingsBody();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disabledColor = scheme.onSurface.withValues(alpha: 0.38);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            'AI拆分',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: disabledColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            '关闭（暂未开放）',
            style: theme.textTheme.bodySmall?.copyWith(color: disabledColor),
          ),
          value: false,
          onChanged: null,
        ),
        const SizedBox(height: 10),
        Text(
          'API Key 配置',
          style: theme.textTheme.labelMedium?.copyWith(color: disabledColor),
        ),
        const SizedBox(height: 6),
        const TextField(
          enabled: false,
          decoration: InputDecoration(
            hintText: '暂未开放，无法配置',
            prefixIcon: Icon(Icons.key_outlined),
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        const Divider(height: 1),
        _DisabledSettingRow(icon: Icons.people_outline, label: '角色管理'),
        const Divider(height: 1),
        _DisabledSettingRow(icon: Icons.record_voice_over_outlined, label: '朗读引擎'),
        const Divider(height: 1),
        const SizedBox(height: 8),
        Text(
          '以上功能将在后续版本开放。',
          style: theme.textTheme.labelSmall?.copyWith(color: disabledColor),
        ),
      ],
    );
  }
}

class _DisabledSettingRow extends StatelessWidget {
  final IconData icon;
  final String label;

  const _DisabledSettingRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disabledColor = theme.colorScheme.onSurface.withValues(alpha: 0.38);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
      child: Row(
        children: [
          Icon(icon, size: 19, color: disabledColor),
          const SizedBox(width: 8),
          Text(
            label,
            style: theme.textTheme.bodyLarge?.copyWith(color: disabledColor),
          ),
          const Spacer(),
          Icon(Icons.lock_outline, size: 16, color: disabledColor),
        ],
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  final String title;
  final VoidCallback onBack;

  const _PanelHeader({required this.title, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          tooltip: '返回上一级',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back, size: 20),
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: 2),
        Text(title, style: theme.textTheme.titleSmall),
      ],
    );
  }
}
