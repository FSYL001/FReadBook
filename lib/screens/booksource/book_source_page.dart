import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';

/// 书源页：本期不做，仅保留占位。
class BookSourcePage extends StatelessWidget {
  const BookSourcePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('书源')),
      body: const EmptyState(
        icon: Icons.source_outlined,
        title: '书源功能暂未开放',
        message: '当前版本支持导入本地 TXT / EPUB 文件阅读。\n书源功能将在后续版本提供。',
      ),
    );
  }
}
