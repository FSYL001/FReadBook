import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/app_config.dart';
import 'core/design.dart';
import 'screens/home_shell.dart';
import 'services/app_services.dart';
import 'services/backup_service.dart';
import 'services/library_service.dart';
import 'services/settings_service.dart';

/// 应用根组件。
class ReadingApp extends StatefulWidget {
  final AppServices services;

  /// 测试时可注入 navigatorKey。
  final GlobalKey<NavigatorState>? navigatorKey;

  const ReadingApp({super.key, required this.services, this.navigatorKey});

  @override
  State<ReadingApp> createState() => _ReadingAppState();
}

class _ReadingAppState extends State<ReadingApp> {
  late final GlobalKey<NavigatorState> _navigatorKey =
      widget.navigatorKey ?? GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppServices>.value(value: widget.services),
        ChangeNotifierProvider<SettingsService>.value(value: widget.services.settings),
        ChangeNotifierProvider<LibraryService>.value(value: widget.services.library),
        Provider<BackupService>.value(value: widget.services.backup),
      ],
      child: Consumer<SettingsService>(
        builder: (context, settings, _) {
          return MaterialApp(
            title: AppConfig.displayName,
            debugShowCheckedModeBanner: false,
            navigatorKey: _navigatorKey,
            theme: AppTheme.light(settings.app.themeColor),
            darkTheme: AppTheme.dark(settings.app.themeColor),
            themeMode: AppTheme.toThemeMode(settings.app.themeMode),
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => _GlobalEscapeShortcuts(
              navigatorKey: _navigatorKey,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const HomeShell(),
          );
        },
      ),
    );
  }
}

/// 桌面端 ESC 返回：统一交给 Navigator.maybePop，阅读页的 PopScope 会接管并执行「2 秒内 3 次」规则。
class _GlobalEscapeShortcuts extends StatelessWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  const _GlobalEscapeShortcuts({required this.navigatorKey, required this.child});

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          final nav = navigatorKey.currentState;
          if (nav != null) {
            // 即使没有可关闭的页面也要走 maybePop，让书架多选等 PopScope 能收到返回事件。
            nav.maybePop();
          }
        },
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}
