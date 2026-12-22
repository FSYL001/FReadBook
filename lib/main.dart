import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'services/app_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 开发/测试辅助：设置环境变量 FREAD_DATA_DIR（兼容旧名 FREADBOOK_DATA_DIR）可将数据目录指到别处，
  // 方便在不影响正式数据的情况下做回归验证。正常使用时无需设置。
  final override = (Platform.environment['FREAD_DATA_DIR'] ??
          Platform.environment['FREADBOOK_DATA_DIR'])
      ?.trim();
  final services = await AppServices.bootstrap(
    dataRoot: (override != null && override.isNotEmpty) ? override : null,
  );
  runApp(ReadingApp(services: services));
}
