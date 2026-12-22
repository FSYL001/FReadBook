import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/reading_settings.dart';
import '../../services/settings_service.dart';
import '../../widgets/color_picker.dart';

/// 字号调节行：`A-  19  A+` + 当前字体按钮。
class FontSizeControl extends StatelessWidget {
  final SettingsService service;
  final VoidCallback? onFontTap;

  const FontSizeControl({super.key, required this.service, this.onFontTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsService>().reader;
    final sizeText = settings.fontSize == settings.fontSize.roundToDouble()
        ? settings.fontSize.round().toString()
        : settings.fontSize.toStringAsFixed(1);
    final font = ReaderFonts.chineseById(settings.chineseFontId);
    return Row(
      children: [
        _SizeButton(
          label: 'A-',
          enabled: settings.fontSize > ReaderSettings.minFontSize,
          onTap: () => service.updateReader(
            (r) => r.copyWith(
              fontSize: (r.fontSize - 1)
                  .clamp(ReaderSettings.minFontSize, ReaderSettings.maxFontSize)
                  .toDouble(),
            ),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            sizeText,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        _SizeButton(
          label: 'A+',
          enabled: settings.fontSize < ReaderSettings.maxFontSize,
          onTap: () => service.updateReader(
            (r) => r.copyWith(
              fontSize: (r.fontSize + 1)
                  .clamp(ReaderSettings.minFontSize, ReaderSettings.maxFontSize)
                  .toDouble(),
            ),
          ),
        ),
        const Spacer(),
        OutlinedButton(
          onPressed: onFontTap,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.font_download_outlined, size: 16),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(font.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SizeButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  const _SizeButton({required this.label, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 46,
          height: 36,
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.3),
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 阅读背景色球行：6 个预设 + 自定义（铅笔）按钮。
class BackgroundSwatches extends StatelessWidget {
  final ReaderSettings settings;
  final ValueChanged<int> onSelect;
  final VoidCallback onCustomTap;

  const BackgroundSwatches({
    super.key,
    required this.settings,
    required this.onSelect,
    required this.onCustomTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = settings.backgroundColor;
    final presets = readerBackgroundPresets;
    // 如果当前背景既不是预设也不在自定义收藏里，也允许通过铅笔按钮继续编辑
    final colors = [
      for (final p in presets) p.color,
    ];
    final hasPresetSelected = colors.contains(current);
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < presets.length; i++) ...[
            _ColorDot(
              color: presets[i].color,
              label: presets[i].name,
              selected: current == presets[i].color,
              onTap: () => onSelect(presets[i].color),
            ),
            const SizedBox(width: 12),
          ],
          _CustomDot(
            selected: !hasPresetSelected,
            onTap: onCustomTap,
            color: scheme.surfaceContainerHigh,
          ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  final int color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2.4 : 1.2,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Color(color),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomDot extends StatelessWidget {
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _CustomDot({required this.selected, required this.onTap, required this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: '自定义背景',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2.4 : 1.2,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(Icons.edit_outlined, size: 15, color: scheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

/// 翻页方式：滚动 / 无动画 / 平移。
class PageTurnControl extends StatelessWidget {
  final SettingsService service;

  const PageTurnControl({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = context.watch<SettingsService>().reader.pageTurnMode;
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(
            '翻页方式',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Row(
            children: [
              for (final m in PageTurnMode.values) ...[
                Expanded(
                  child: _SelectPill(
                    label: pageTurnModeLabel(m),
                    selected: m == mode,
                    onTap: () => service.updateReader((r) => r.copyWith(pageTurnMode: m)),
                  ),
                ),
                if (m != PageTurnMode.values.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SelectPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SelectPill({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.14), scheme.surface)
          : scheme.surfaceContainerLow,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? Colors.transparent : scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 34,
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 字体选择面板内容：中文字体 / 英文字体 两个标签 + 2 列字体列表。
/// 只显示系统字体与内置开源字体，不支持导入字体。
class FontPickerBody extends StatefulWidget {
  final SettingsService service;

  const FontPickerBody({super.key, required this.service});

  @override
  State<FontPickerBody> createState() => _FontPickerBodyState();
}

class _FontPickerBodyState extends State<FontPickerBody> {
  bool _chineseTab = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsService>().reader;
    final fonts = _chineseTab ? chineseReaderFonts : englishReaderFonts;
    final selectedId = _chineseTab ? settings.chineseFontId : settings.englishFontId;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _FontTab(
              label: '中文字体',
              selected: _chineseTab,
              onTap: () => setState(() => _chineseTab = true),
            ),
            const SizedBox(width: 8),
            _FontTab(
              label: '英文字体',
              selected: !_chineseTab,
              onTap: () => setState(() => _chineseTab = false),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final font in fonts)
                  SizedBox(
                    width: itemWidth,
                    child: _FontCard(
                      font: font,
                      selected: font.id == selectedId,
                      onTap: () {
                        widget.service.updateReader(
                          (r) => _chineseTab
                              ? r.copyWith(chineseFontId: font.id)
                              : r.copyWith(englishFontId: font.id),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Text(
          '暂不支持导入字体；内置字体均为开源字体（SIL OFL 1.1）。',
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _FontTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FontTab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.13), scheme.surface)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
        ),
      ),
    );
  }
}

class _FontCard extends StatelessWidget {
  final ReaderFont font;
  final bool selected;
  final VoidCallback onTap;

  const _FontCard({required this.font, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final previewText = font.isChinese ? '诗意阅读' : 'Aa Bb 123';
    return Material(
      color: selected
          ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.10), scheme.surface)
          : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      font.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        fontFamily: font.family,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      previewText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFamily: font.family,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_circle, size: 18, color: scheme.primary)
              else
                const SizedBox(width: 18),
            ],
          ),
        ),
      ),
    );
  }
}

/// 以底部弹窗形式选择字体（用于「阅读偏好」页）。
Future<void> showFontPickerSheet(BuildContext context) {
  final service = context.read<SettingsService>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('选择字体', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              FontPickerBody(service: service),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 排版设置：行距（预设 + 滑杆）、段距滑杆、页边距（5 档 + 自定义）。
class TypographyControls extends StatefulWidget {
  final SettingsService service;

  const TypographyControls({super.key, required this.service});

  @override
  State<TypographyControls> createState() => _TypographyControlsState();
}

class _TypographyControlsState extends State<TypographyControls> {
  bool _marginCustom = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = context.watch<SettingsService>().reader;

    LineSpacingPreset? selectedPreset;
    for (final p in lineSpacingPresets) {
      if ((p.value - settings.lineHeight).abs() < 0.005) {
        selectedPreset = p;
        break;
      }
    }

    final marginIsPreset =
        marginPresets.any((m) => (m - settings.margin).abs() < 0.01);
    final showMarginSlider = _marginCustom || !marginIsPreset;
    const marginLabels = ['窄', '较窄', '标准', '宽', '很宽'];

    final labelStyle = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 行距预设
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 62,
              height: 32,
              child: Align(alignment: Alignment.centerLeft, child: Text('行距', style: labelStyle)),
            ),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in lineSpacingPresets)
                    _SmallPill(
                      label: p.name,
                      selected: selectedPreset == p,
                      onTap: () => widget.service.updateReader(
                        (r) => r.copyWith(lineHeight: p.value),
                      ),
                    ),
                  _SmallPill(
                    label: '自定义',
                    selected: selectedPreset == null,
                    onTap: () {
                      if (selectedPreset != null) {
                        // 预设值切换到自定义：先换成相邻的非预设值，之后可用滑杆微调
                        final next = (settings.lineHeight + 0.07)
                            .clamp(
                              ReaderSettings.minLineHeight,
                              ReaderSettings.maxLineHeight,
                            )
                            .toDouble();
                        widget.service.updateReader(
                          (r) => r.copyWith(lineHeight: next),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _LabeledSlider(
          label: '行距',
          value: settings.lineHeight,
          min: ReaderSettings.minLineHeight,
          max: ReaderSettings.maxLineHeight,
          display: settings.lineHeight.toStringAsFixed(2),
          onChanged: (v) => widget.service.updateReader((r) => r.copyWith(lineHeight: v)),
        ),
        const SizedBox(height: 4),
        _LabeledSlider(
          label: '段距',
          value: settings.paragraphSpacing,
          min: ReaderSettings.minParagraphSpacing,
          max: ReaderSettings.maxParagraphSpacing,
          display: settings.paragraphSpacing.toStringAsFixed(2),
          onChanged: (v) =>
              widget.service.updateReader((r) => r.copyWith(paragraphSpacing: v)),
        ),
        const SizedBox(height: 6),
        // 页边距预设
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 62,
              height: 32,
              child: Align(alignment: Alignment.centerLeft, child: Text('页边距', style: labelStyle)),
            ),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < marginPresets.length; i++)
                    _SmallPill(
                      label: marginLabels[i],
                      selected: !_marginCustom && (marginPresets[i] - settings.margin).abs() < 0.01,
                      onTap: () {
                        setState(() => _marginCustom = false);
                        widget.service.updateReader((r) => r.copyWith(margin: marginPresets[i]));
                      },
                    ),
                  _SmallPill(
                    label: '自定义',
                    selected: _marginCustom || !marginIsPreset,
                    onTap: () => setState(() => _marginCustom = true),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (showMarginSlider) ...[
          const SizedBox(height: 6),
          _LabeledSlider(
            label: '边距',
            value: settings.margin,
            min: ReaderSettings.minMargin,
            max: ReaderSettings.maxMargin,
            display: '${settings.margin.round()} px',
            onChanged: (v) {
              if (!_marginCustom) setState(() => _marginCustom = true);
              widget.service.updateReader((r) => r.copyWith(margin: v));
            },
          ),
        ],
      ],
    );
  }
}

/// 主设置面板中「排版设置」下方的三个横向功能入口：
/// AI拆分（可进入）、角色管理（灰色禁用）、朗读引擎（灰色禁用）。
class ReaderFeatureBar extends StatelessWidget {
  final VoidCallback? onAiSplitTap;

  const ReaderFeatureBar({super.key, this.onAiSplitTap});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _FeatureChip(
            key: const ValueKey('reader-feature-ai-split'),
            icon: Icons.auto_awesome_outlined,
            label: 'AI拆分',
            enabled: true,
            onTap: onAiSplitTap,
          ),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: _FeatureChip(
            key: ValueKey('reader-feature-roles'),
            icon: Icons.people_outline,
            label: '角色管理',
            enabled: false,
          ),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: _FeatureChip(
            key: ValueKey('reader-feature-voice'),
            icon: Icons.record_voice_over_outlined,
            label: '朗读引擎',
            enabled: false,
          ),
        ),
      ],
    );
  }
}

class _FeatureChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback? onTap;

  const _FeatureChip({
    super.key,
    required this.icon,
    required this.label,
    required this.enabled,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = enabled
        ? scheme.onSurface
        : scheme.onSurface.withValues(alpha: 0.38);
    final iconColor = enabled
        ? scheme.primary
        : scheme.onSurface.withValues(alpha: 0.32);
    final chip = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: enabled
            ? scheme.primary.withValues(alpha: 0.08)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: enabled
              ? scheme.primary.withValues(alpha: 0.32)
              : scheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: enabled ? onTap : null,
      child: chip,
    );
  }
}

class _SmallPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SmallPill({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? Color.alphaBlend(scheme.primary.withValues(alpha: 0.14), scheme.surface)
          : scheme.surfaceContainerLow,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? Colors.transparent : scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
          ),
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final String display;
  final ValueChanged<double> onChanged;

  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              display,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 自定义背景编辑器：取色盘 + 10 个收藏色位 + 「保存」按钮。
///
/// 交互：调好颜色 → 点「保存」→ 点一个色位保存；平时点色位直接应用。
class CustomBackgroundEditor extends StatefulWidget {
  final SettingsService service;

  const CustomBackgroundEditor({super.key, required this.service});

  @override
  State<CustomBackgroundEditor> createState() => _CustomBackgroundEditorState();
}

class _CustomBackgroundEditorState extends State<CustomBackgroundEditor> {
  late int _draftColor;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draftColor = widget.service.reader.backgroundColor;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final settings = context.watch<SettingsService>().reader;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ColorPickerPad(
              initialColor: _draftColor,
              onChanged: (value) => _draftColor = value,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                _saving ? '点击下方色位保存当前颜色' : '收藏色位（点色位直接应用）',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            FilledButton.tonal(
              onPressed: () => setState(() => _saving = !_saving),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: Text(_saving ? '取消保存' : '保存'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final cell = (constraints.maxWidth - 9 * 8) / 10;
            final size = cell.clamp(26.0, 40.0).toDouble();
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < 10; i++)
                  _FavoriteSlot(
                    size: size,
                    color: i < settings.customBackgrounds.length
                        ? settings.customBackgrounds[i]
                        : null,
                    applied: i < settings.customBackgrounds.length &&
                        settings.customBackgrounds[i] == settings.backgroundColor,
                    saving: _saving,
                    onTap: () {
                      if (_saving) {
                        widget.service.saveCustomBackground(i, _draftColor);
                        setState(() => _saving = false);
                        return;
                      }
                      final slotColor = i < settings.customBackgrounds.length
                          ? settings.customBackgrounds[i]
                          : null;
                      if (slotColor != null) {
                        widget.service.setReaderBackground(slotColor);
                      } else {
                        setState(() => _saving = true);
                      }
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FavoriteSlot extends StatelessWidget {
  final double size;
  final int? color;
  final bool applied;
  final bool saving;
  final VoidCallback onTap;

  const _FavoriteSlot({
    required this.size,
    required this.color,
    required this.applied,
    required this.saving,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: color == null ? '空色位' : '应用颜色 ${color!.toRadixString(16).toUpperCase()}',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: size + 6,
          height: size + 6,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: saving
                  ? scheme.primary
                  : applied
                      ? scheme.primary
                      : scheme.outlineVariant,
              width: (saving || applied) ? 2 : 1,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color != null ? Color(color!) : scheme.surfaceContainerHigh,
              border: color != null
                  ? Border.all(color: Colors.black.withValues(alpha: 0.08))
                  : null,
            ),
            child: color == null
                ? Icon(Icons.add, size: 14, color: scheme.onSurfaceVariant)
                : null,
          ),
        ),
      ),
    );
  }
}
