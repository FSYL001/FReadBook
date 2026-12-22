import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';

/// 语言设置页：当前版本仅提供简体中文，如实说明，不做假开关。
class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final systemLocale = PlatformDispatcher.instance.locale;
    final systemTag = systemLocale.toLanguageTag();
    return ContentPageScaffold(
      title: '语言',
      maxWidth: 620,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SettingsGroup(
            children: [
              SettingsTile(
                leadingIcon: Icons.check_circle_outline,
                title: '简体中文',
                subtitle: '应用界面语言',
                trailing: const ValueLabel('当前'),
                showChevron: false,
              ),
              SettingsTile(
                leadingIcon: Icons.devices_outlined,
                title: '系统语言',
                subtitle: systemTag.isEmpty ? '未知' : systemTag,
                showChevron: false,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '当前版本仅提供简体中文界面。系统语言的更改不会影响应用内语言，后续版本会补充更多语言。',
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
}
