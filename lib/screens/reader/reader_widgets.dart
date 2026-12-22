import 'package:material_ui/material_ui.dart';

/// 选字菜单的扩展动作。后续新增功能（例如朗读、翻译、高亮等）时，
/// 只需向 [SelectionMenuRegistry.extraActions] 添加一项，菜单会自动追加，无需重做菜单结构。
class SelectionMenuAction {
  final String label;

  /// 回调参数：当前上下文、选中的文字。
  final void Function(BuildContext context, String selectedText) onSelected;

  const SelectionMenuAction({required this.label, required this.onSelected});
}

class SelectionMenuRegistry {
  SelectionMenuRegistry._();

  /// 预留的可扩展位置（目前为空）。
  static final List<SelectionMenuAction> extraActions = [];
}

/// 长按选字后弹出的圆角矩形菜单：复制、分享、笔记 + 预留扩展区。
class SelectionMenuBar extends StatelessWidget {
  final String selectedText;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onNote;

  const SelectionMenuBar({
    super.key,
    required this.selectedText,
    required this.onCopy,
    required this.onShare,
    required this.onNote,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 4,
      shadowColor: Colors.black26,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SelectionButton(label: '复制', onTap: onCopy),
            _SelectionButton(label: '分享', onTap: onShare),
            _SelectionButton(label: '笔记', onTap: onNote),
            // 预留可扩展位置：后续功能（高亮、朗读等）直接注册到 Registry 即可
            for (final action in SelectionMenuRegistry.extraActions)
              _SelectionButton(
                label: action.label,
                onTap: () => action.onSelected(context, selectedText),
              ),
          ],
        ),
      ),
    );
  }
}

class _SelectionButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SelectionButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    );
  }
}

/// 笔记编辑弹窗：上方显示选中的原文，下方输入笔记内容；内容不能为空。
Future<String?> showNoteEditorDialog(
  BuildContext context,
  String selectedText, {
  String title = '添加笔记',
  String hintText = '写下你的想法…',
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _NoteEditorDialog(
      selectedText: selectedText,
      title: title,
      hintText: hintText,
    ),
  );
}

class _NoteEditorDialog extends StatefulWidget {
  final String selectedText;
  final String title;
  final String hintText;

  const _NoteEditorDialog({
    required this.selectedText,
    required this.title,
    required this.hintText,
  });

  @override
  State<_NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends State<_NoteEditorDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = '笔记内容不能为空');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quote = widget.selectedText.trim();
    final shownQuote = quote.length > 140 ? '${quote.substring(0, 140)}…' : quote;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                shownQuote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 500,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                hintText: widget.hintText,
                errorText: _error,
                counterText: '',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}
