import 'package:material_ui/material_ui.dart';

import 'bookshelf/bookshelf_page.dart';
import 'booksource/book_source_page.dart';
import 'settings/settings_page.dart';

/// 主框架：底部固定三项（书架 / 书源 / 设定），启动即书架。
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          BookshelfPage(),
          BookSourcePage(),
          SettingsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) {
          if (value == 1) return; // 书源暂不可用
          setState(() => _index = value);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: '书架',
          ),
          NavigationDestination(
            icon: Icon(Icons.source_outlined),
            label: '书源',
            enabled: false,
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '设定',
          ),
        ],
      ),
    );
  }
}
