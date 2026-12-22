import 'package:material_ui/material_ui.dart';

import '../../widgets/common.dart';

/// 云同步：仅保留入口，不实现功能。
class CloudSyncPage extends StatelessWidget {
  const CloudSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ContentPageScaffold(
      title: '云同步',
      maxWidth: 620,
      body: EmptyState(
        icon: Icons.cloud_off_outlined,
        title: '云同步暂未开放',
        message: '当前版本的所有数据只保存在本机，不联网、不上传。\n\n需要跨设备迁移时，可以在「数据管理」里导出 JSON 备份文件，再到另一台设备导入。',
      ),
    );
  }
}
