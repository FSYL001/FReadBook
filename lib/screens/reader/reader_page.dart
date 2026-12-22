import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/gestures.dart'
    show PointerScrollEvent, PointerSignalEvent, kPrimaryButton;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_config.dart';
import '../../core/epub/epub_cfi.dart';
import '../../core/reader/paginator.dart';
import '../../core/reader/reader_typography.dart';
import '../../core/utils/format.dart';
import '../../core/utils/image_dimensions.dart';
import '../../models/book.dart';
import '../../models/chapter.dart';
import '../../models/reading_settings.dart';
import '../../services/app_services.dart';
import '../../services/library_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/common.dart';
import 'bookmark_note_sheet.dart';
import 'catalog_sheet.dart';
import 'paragraph_comments_sheet.dart';
import 'reader_inline_box_text.dart';
import 'reader_settings_panel.dart';
import 'reader_widgets.dart';
import 'search_page.dart';

/// 阅读页。
///
/// 设计要点：
/// - 滚动模式用 ScrollablePositionedList（可精确跳到任意段落）；
/// - 无动画 / 平移模式用分页算法把章节切成页面（整行不裁断），PageView 负责翻页；
/// - 点屏幕中间切换上下菜单，菜单 5 秒无操作自动隐藏；分页模式左右区域点按翻页；
/// - 系统返回（Android 返回键 / Windows ESC）必须 2 秒内按 3 次才退出到书架；
/// - 长按选字弹出「复制 / 分享 / 笔记」圆角菜单，并预留扩展位置；
/// - 阅读进度、阅读时长自动累计并持久化。
class ReaderPage extends StatefulWidget {
  final String bookId;

  const ReaderPage({super.key, required this.bookId});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  /// 正文右侧固定预留的段评图标栏宽度（滚动与分页共用，分页测量也按它收窄）。
  static const double _commentRailWidth = 28;

  late final LibraryService _library;
  late final AppServices _services;

  BookContent? _content;
  bool _loading = true;
  String? _loadError;

  int _chapterIndex = 0;
  int _currentCharOffset = 0;
  double _currentChapterProgress = 0;
  final ValueNotifier<double> _progressNotifier = ValueNotifier<double>(0);

  // 滚动模式
  final ItemScrollController _scrollController = ItemScrollController();
  final ItemPositionsListener _positionsListener = ItemPositionsListener.create();
  int _scrollResetCounter = 0;
  int _scrollInitialIndex = 0;
  double _scrollInitialAlignment = 0;
  bool _scrollListenerAttached = false;
  bool _scrollAtBottom = false;
  bool _scrollAtTop = false;
  double _bottomOverscroll = 0;
  double _topOverscroll = 0;
  bool _autoAdvancingChapter = false;

  // 分页模式
  List<PagedPage> _pages = const [];
  String _paginationKey = '';
  PageController? _pageController;
  int _pageIndex = 0;
  final Map<String, ({int width, int height})> _imageSizes = {};
  int _imageDimVersion = 0;
  bool _loadingImageDims = false;
  PageTurnMode? _lastPageMode;
  int _pagedWheelAccum = 0;
  DateTime? _lastPagedWheelTurn;

  // 书内链接（EPUB 目录等）
  final Map<String, GlobalKey> _linkKeys = {};
  final Map<String, _LinkTextRef> _linkRefs = {};

  // 正文选区（SelectionArea 跨段选择）
  String _selectionText = '';

  // 段评图标
  final Map<String, ({GlobalKey key, int chapterIndex, int blockIndex})> _commentTargets = {};

  // 菜单
  bool _menuVisible = false;
  bool _settingsOpen = false;
  Timer? _menuTimer;

  // 返回防误触
  final List<DateTime> _backPresses = [];
  bool _allowPop = false;
  bool _exiting = false;

  // 计时 / 保存
  Timer? _saveTimer;
  Timer? _clockTimer;
  Timer? _readingTimer;
  int _pendingMs = 0;
  DateTime? _lastTick;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;
  final ValueNotifier<String> _statusText = ValueNotifier<String>('');
  bool _statusFetching = false;

  // 触摸手势
  int? _activePointer;
  Offset? _downPos;
  DateTime? _downTime;
  bool _multiTouch = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _library = context.read<LibraryService>();
    _services = context.read<AppServices>();
    _lastTick = DateTime.now();
    _readingTimer = Timer.periodic(const Duration(seconds: 1), (_) => _onReadingTick());
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) => _refreshStatus());
    _refreshStatus();
    unawaited(_loadBook());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _menuTimer?.cancel();
    _saveTimer?.cancel();
    _clockTimer?.cancel();
    _readingTimer?.cancel();
    if (_scrollListenerAttached) {
      _positionsListener.itemPositions.removeListener(_onScrollPositions);
    }
    if (_content != null) {
      // 不能在 dispose 期间直接 notifyListeners（此时界面树已锁定）。
      // 把最后一次进度与阅读时长的落库推迟到 microtask。
      final library = _library;
      final bookId = widget.bookId;
      final pendingMs = _pendingMs;
      final chapterIndex = _chapterIndex;
      final charOffset = _currentCharOffset;
      final chapterProgress = _currentChapterProgress;
      final cfi = _currentCfi();
      _pendingMs = 0;
      scheduleMicrotask(() {
        library.updateProgress(
          bookId,
          chapterIndex: chapterIndex,
          charOffset: charOffset,
          chapterProgress: chapterProgress,
          cfi: cfi,
          persistNow: true,
        );
        final seconds = pendingMs ~/ 1000;
        if (seconds > 0) library.addReadingTime(bookId, seconds);
        unawaited(library.flush());
      });
    }
    _pageController?.dispose();
    _progressNotifier.dispose();
    _statusText.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    if (state == AppLifecycleState.resumed) {
      _lastTick = DateTime.now();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _flushReadingTime();
      _saveProgress(persistNow: true);
      unawaited(_library.flush());
    }
  }

  // ---------------------------------------------------------------------------
  // 加载与进度
  // ---------------------------------------------------------------------------

  Future<void> _loadBook() async {
    final book = _library.byId(widget.bookId);
    if (book == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = '这本书已不在书库中，无法打开。';
        });
      }
      return;
    }
    try {
      final content = await _library.loadContent(book);
      if (!mounted) return;
      if (content.chapters.isEmpty) {
        setState(() {
          _loading = false;
          _loadError = '这本书没有可阅读的章节。';
        });
        return;
      }
      var ci = book.currentChapter.clamp(0, content.chapters.length - 1);
      var chapter = content.chapters[ci];
      var offset = book.currentOffset.clamp(0, chapter.plainText.length);
      // EPUB 优先用保存的 CFI 定位；旧书或 CFI 失效时回退到章节 + 偏移。
      if (book.type == BookType.epub &&
          book.currentCfi != null &&
          book.currentCfi!.isNotEmpty) {
        final located = EpubCfiLocator.locate(content, book.currentCfi!);
        if (located != null &&
            located.chapterIndex >= 0 &&
            located.chapterIndex < content.chapters.length) {
          ci = located.chapterIndex;
          chapter = content.chapters[ci];
          offset = located.charOffset.clamp(0, chapter.plainText.length);
        }
      }
      final blockIndex = chapter.blockIndexForOffset(offset);
      _content = content;
      _chapterIndex = ci;
      _currentCharOffset = offset;
      _currentChapterProgress = chapter.plainText.isEmpty ? 0 : offset / chapter.plainText.length;
      _scrollInitialIndex = blockIndex < 0 ? 0 : blockIndex;
      _scrollInitialAlignment = 0.0;
      _scrollResetCounter = 0;
      _bottomOverscroll = 0;
      _progressNotifier.value = content.progressOf(ci, offset);
      if (!_scrollListenerAttached) {
        _positionsListener.itemPositions.addListener(_onScrollPositions);
        _scrollListenerAttached = true;
      }
      setState(() => _loading = false);
      _lastTick = DateTime.now();
      unawaited(_ensureImageDims());
      // 更新最近阅读时间
      _library.updateProgress(
        widget.bookId,
        chapterIndex: ci,
        charOffset: offset,
        chapterProgress: _currentChapterProgress,
        cfi: EpubCfiLocator.cfiForPosition(content, ci, offset),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e is FormatException ? e.message : '加载书籍失败：$e';
      });
    }
  }

  void _onReadingTick() {
    if (!mounted) return;
    final now = DateTime.now();
    final route = ModalRoute.of(context);
    final active = _lifecycle == AppLifecycleState.resumed && (route?.isCurrent ?? false);
    if (active && _lastTick != null) {
      final delta = now.difference(_lastTick!).inMilliseconds;
      if (delta > 0 && delta < 10000) _pendingMs += delta;
      if (_pendingMs >= 15000) _flushReadingTime();
    }
    _lastTick = now;
  }

  void _flushReadingTime() {
    final seconds = _pendingMs ~/ 1000;
    if (seconds <= 0) return;
    _pendingMs -= seconds * 1000;
    _library.addReadingTime(widget.bookId, seconds);
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), () {
      _saveProgress();
    });
  }

  void _saveProgress({bool persistNow = false}) {
    if (_content == null) return;
    _library.updateProgress(
      widget.bookId,
      chapterIndex: _chapterIndex,
      charOffset: _currentCharOffset,
      chapterProgress: _currentChapterProgress,
      cfi: _currentCfi(),
      persistNow: persistNow,
    );
  }

  String? _currentCfi() {
    final content = _content;
    if (content == null) return null;
    return EpubCfiLocator.cfiForPosition(content, _chapterIndex, _currentCharOffset);
  }

  void _syncProgressNotifier() {
    final content = _content;
    if (content == null) return;
    final value = content.progressOf(_chapterIndex, _currentCharOffset);
    if ((_progressNotifier.value - value).abs() > 0.00001) {
      _progressNotifier.value = value.clamp(0.0, 1.0);
    }
  }

  // ---------------------------------------------------------------------------
  // 状态栏（时间 / 电量）
  // ---------------------------------------------------------------------------

  Future<void> _refreshStatus() async {
    if (_statusFetching) return;
    _statusFetching = true;
    try {
      final now = DateTime.now();
      final time = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      var text = time;
      if (Platform.isAndroid) {
        try {
          final level = await Battery().batteryLevel;
          text = '$level%  $time';
        } catch (_) {
          text = time;
        }
      }
      if (mounted) _statusText.value = text;
    } finally {
      _statusFetching = false;
    }
  }

  // ---------------------------------------------------------------------------
  // 菜单显示/隐藏
  // ---------------------------------------------------------------------------

  void _showMenu() {
    if (!mounted) return;
    setState(() {
      _menuVisible = true;
      _settingsOpen = false;
    });
    _restartMenuTimer();
  }

  void _hideMenu() {
    _menuTimer?.cancel();
    _menuTimer = null;
    if (_menuVisible || _settingsOpen) {
      setState(() {
        _menuVisible = false;
        _settingsOpen = false;
      });
    }
  }

  void _restartMenuTimer() {
    _menuTimer?.cancel();
    _menuTimer = null;
    if (!_menuVisible || _settingsOpen) return;
    _menuTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _menuVisible && !_settingsOpen) _hideMenu();
    });
  }

  void _toggleSettingsPanel() {
    setState(() => _settingsOpen = !_settingsOpen);
    if (_settingsOpen) {
      _menuTimer?.cancel();
      _menuTimer = null;
    } else {
      _restartMenuTimer();
    }
  }

  void _showReaderSnack(String text) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(text),
        duration: const Duration(milliseconds: 900),
      ));
  }

  // ---------------------------------------------------------------------------
  // 点击 / 滑动 / 翻页
  // ---------------------------------------------------------------------------

  void _onPointerDown(PointerDownEvent e) {
    // 只响应主按键：右键/中键留给文字选择、上下文菜单等，不当作翻页或呼出菜单。
    if ((e.buttons & kPrimaryButton) == 0) return;
    if (_activePointer == null) {
      _activePointer = e.pointer;
      _downPos = e.localPosition;
      _downTime = DateTime.now();
      _multiTouch = false;
    } else if (e.pointer != _activePointer) {
      _multiTouch = true;
    }
  }

  void _onPointerUp(PointerUpEvent e, double layoutWidth) {
    if (e.pointer != _activePointer) return;
    final pos = _downPos;
    final time = _downTime;
    _activePointer = null;
    _downPos = null;
    _downTime = null;
    if (pos == null || time == null || _multiTouch) return;
    final dx = e.localPosition.dx - pos.dx;
    final dy = e.localPosition.dy - pos.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    final elapsed = DateTime.now().difference(time).inMilliseconds;
    if (dist < 14 && elapsed < 450) {
      if (_tryTapCommentIcon(e.position)) return;
      if (_tryFollowLink(e.position)) return;
      _handleTap(e.localPosition, layoutWidth);
      return;
    }
    if (_content == null) return;
    final settings = context.read<SettingsService>().reader;
    if (settings.pageTurnMode != PageTurnMode.scroll &&
        elapsed < 600 &&
        _selectionText.trim().isEmpty) {
      var delta = 0;
      if (dx.abs() > 56 && dx.abs() > dy.abs() * 1.4) {
        delta = dx < 0 ? 1 : -1;
      } else if (dy.abs() > 56 && dy.abs() > dx.abs() * 1.4) {
        // 竖向滑动翻页：上滑下一张，下滑上一张。
        delta = dy < 0 ? 1 : -1;
      }
      if (delta == 0) return;
      _turnPage(delta);
      if (_menuVisible) _restartMenuTimer();
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    if (e.pointer == _activePointer) {
      _activePointer = null;
      _downPos = null;
      _downTime = null;
      _multiTouch = false;
    }
  }

  /// 鼠标滚轮 / 触控板滚轮在章节末尾继续下滑时，直接进入下一章。
  void _onPointerSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    if (_content == null) return;
    final settings = context.read<SettingsService>().reader;
    final dy = e.scrollDelta.dy;
    if (dy == 0) return;
    if (settings.pageTurnMode == PageTurnMode.scroll) {
      if (dy > 0) {
        _topOverscroll = 0;
        if (_scrollAtBottom || _isScrollFooterVisible()) {
          _bottomOverscroll += dy;
          if (_bottomOverscroll >= 36) {
            _bottomOverscroll = 0;
            _requestNextChapterFromScroll();
          }
        }
      } else {
        _bottomOverscroll = 0;
        if (_scrollAtTop || _isScrollTopVisible()) {
          _topOverscroll += -dy;
          if (_topOverscroll >= 36) {
            _topOverscroll = 0;
            _requestPrevChapterFromScroll();
          }
        }
      }
      return;
    }
    // 分页模式：滚轮向下翻下一页、向上翻上一页；节流，避免一次滚动翻多页。
    _pagedWheelAccum += dy.round();
    final now = DateTime.now();
    final last = _lastPagedWheelTurn;
    final canTurn = last == null || now.difference(last).inMilliseconds >= 180;
    if (_pagedWheelAccum.abs() >= 24 && canTurn) {
      final delta = _pagedWheelAccum > 0 ? 1 : -1;
      _pagedWheelAccum = 0;
      _lastPagedWheelTurn = now;
      _turnPage(delta);
      if (_menuVisible) _restartMenuTimer();
    }
  }

  bool _isScrollTopVisible() {
    for (final position in _positionsListener.itemPositions.value) {
      if (position.index == 0 &&
          position.itemLeadingEdge >= -0.01 &&
          position.itemLeadingEdge <= 0.16) {
        return true;
      }
    }
    return false;
  }

  /// 章节末尾的「继续下滑进入下一章」是否已经出现在视口中。
  bool _isScrollFooterVisible() {
    final content = _content;
    if (content == null || _chapterIndex >= content.chapters.length) return false;
    final chapter = content.chapters[_chapterIndex];
    final footerIndex = chapter.blocks.length;
    for (final position in _positionsListener.itemPositions.value) {
      if (position.index == footerIndex && position.itemLeadingEdge < 1.0) {
        return true;
      }
    }
    return false;
  }

  void _handleTap(Offset localPos, double layoutWidth) {
    if (_content == null) return;
    final settings = context.read<SettingsService>().reader;
    if (_menuVisible) {
      if (settings.pageTurnMode == PageTurnMode.scroll) {
        _hideMenu();
        return;
      }
      final ratio = layoutWidth <= 0 ? 0.5 : (localPos.dx / layoutWidth).clamp(0.0, 1.0);
      if (ratio < 0.3) {
        _turnPage(-1);
        _restartMenuTimer();
      } else if (ratio > 0.7) {
        _turnPage(1);
        _restartMenuTimer();
      } else {
        _hideMenu();
      }
      return;
    }
    if (settings.pageTurnMode == PageTurnMode.scroll) {
      _showMenu();
      return;
    }
    final ratio = layoutWidth <= 0 ? 0.5 : (localPos.dx / layoutWidth).clamp(0.0, 1.0);
    if (ratio < 0.3) {
      _turnPage(-1);
    } else if (ratio > 0.7) {
      _turnPage(1);
    } else {
      _showMenu();
    }
  }

  void _turnPage(int delta) {
    final content = _content;
    if (content == null || _pages.isEmpty) return;
    final settings = context.read<SettingsService>().reader;
    if (settings.pageTurnMode == PageTurnMode.scroll) return;
    final target = _pageIndex + delta;
    if (target < 0) {
      if (_chapterIndex > 0) {
        _goToChapter(_chapterIndex - 1, toEnd: true);
      } else {
        _showReaderSnack('已经是第一页了');
      }
      return;
    }
    if (target >= _pages.length) {
      if (_chapterIndex < content.chapters.length - 1) {
        _goToChapter(_chapterIndex + 1, offset: 0);
      } else {
        _showReaderSnack('已经是最后一页了');
      }
      return;
    }
    final controller = _pageController;
    if (controller == null || !controller.hasClients) {
      _applyPagedPosition(target);
      return;
    }
    _applyPagedPosition(target);
    if (settings.pageTurnMode == PageTurnMode.slide) {
      controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      controller.jumpToPage(target);
    }
  }

  void _applyPagedPosition(int index) {
    final content = _content;
    if (content == null || index < 0 || index >= _pages.length) return;
    final chapter = content.chapters[_chapterIndex];
    _pageIndex = index;
    final offset = _pages[index].startCharOffset.clamp(0, chapter.plainText.length);
    _currentCharOffset = offset;
    _currentChapterProgress = chapter.plainText.isEmpty
        ? 0
        : (offset / chapter.plainText.length).clamp(0.0, 1.0);
    _syncProgressNotifier();
  }

  void _onPageChanged(int index) {
    if (index < 0 || index >= _pages.length) return;
    _applyPagedPosition(index);
    _scheduleSave();
  }

  void _goToChapter(int index, {int offset = 0, bool toEnd = false}) {
    final content = _content;
    if (content == null || content.chapters.isEmpty) return;
    final target = index.clamp(0, content.chapters.length - 1);
    final chapter = content.chapters[target];
    final targetOffset = (toEnd ? chapter.plainText.length : offset).clamp(0, chapter.plainText.length);
    final blockIdx = chapter.blockIndexForOffset(targetOffset);
    _saveProgress();
    _scrollResetCounter++;
    _scrollInitialIndex = chapter.blocks.isEmpty ? 0 : blockIdx.clamp(0, chapter.blocks.length - 1);
    _scrollInitialAlignment = 0.0;
    _scrollAtBottom = false;
    _scrollAtTop = false;
    _bottomOverscroll = 0;
    _topOverscroll = 0;
    _paginationKey = '';
    _selectionText = '';
    _pagedWheelAccum = 0;
    _lastPagedWheelTurn = null;
    setState(() {
      _chapterIndex = target;
      _currentCharOffset = targetOffset;
      _currentChapterProgress = chapter.plainText.isEmpty ? 0 : targetOffset / chapter.plainText.length;
    });
    _syncProgressNotifier();
    _scheduleSave();
    unawaited(_ensureImageDims());
  }

  void _seekProgress(double value) {
    final content = _content;
    if (content == null) return;
    final loc = content.locateProgress(value.clamp(0.0, 1.0));
    _goToChapter(loc.chapterIndex, offset: loc.charOffset);
    if (_menuVisible) _restartMenuTimer();
  }

  void _jumpChapter(int delta) {
    final content = _content;
    if (content == null) return;
    final target = _chapterIndex + delta;
    if (target < 0) {
      _showReaderSnack('已经是第一章了');
      return;
    }
    if (target >= content.chapters.length) {
      _showReaderSnack('已经是最后一章了');
      return;
    }
    _goToChapter(target, offset: 0);
    if (_menuVisible) _restartMenuTimer();
  }

  // ---------------------------------------------------------------------------
  // 滚动模式位置监听
  // ---------------------------------------------------------------------------

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final atBottom = notification.metrics.extentAfter <= 0.5;
    final atTop = notification.metrics.extentBefore <= 0.5;
    if (atBottom != _scrollAtBottom) {
      _scrollAtBottom = atBottom;
      _onScrollPositions();
    }
    _scrollAtTop = atTop;
    if (notification is OverscrollNotification) {
      if (notification.overscroll > 0 && _scrollAtBottom) {
        _bottomOverscroll += notification.overscroll;
        if (_bottomOverscroll >= 48) {
          _bottomOverscroll = 0;
          _requestNextChapterFromScroll();
        }
      } else if (notification.overscroll < 0) {
        _bottomOverscroll = 0;
        if (_scrollAtTop) {
          _topOverscroll += -notification.overscroll;
          if (_topOverscroll >= 48) {
            _topOverscroll = 0;
            _requestPrevChapterFromScroll();
          }
        }
      }
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta < 0) _bottomOverscroll = 0;
      if (delta > 0) _topOverscroll = 0;
    }
    return false;
  }

  /// 章节末尾继续下滑：延迟到当前帧结束再切到下一章，避免在滚动通知中重建列表。
  void _requestNextChapterFromScroll() {
    if (_autoAdvancingChapter) return;
    final content = _content;
    if (content == null || _chapterIndex >= content.chapters.length - 1) return;
    _autoAdvancingChapter = true;
    // 用 microtask 在滚轮/滚动通知处理结束后再切章；不能只用 addPostFrameCallback，
    // 因为那不会主动请求一帧，空闲时回调可能一直不执行。
    Future<void>.microtask(() {
      _autoAdvancingChapter = false;
      if (!mounted) return;
      final c = _content;
      if (c == null || _chapterIndex >= c.chapters.length - 1) return;
      _hideMenu();
      _goToChapter(_chapterIndex + 1, offset: 0);
    });
  }

  /// 章节开头继续向上滚：进入上一章末尾，来回阅读不再需要手动点「上一章」。
  void _requestPrevChapterFromScroll() {
    if (_autoAdvancingChapter) return;
    final content = _content;
    if (content == null || _chapterIndex <= 0) return;
    _autoAdvancingChapter = true;
    Future<void>.microtask(() {
      _autoAdvancingChapter = false;
      if (!mounted) return;
      final c = _content;
      if (c == null || _chapterIndex <= 0) return;
      _hideMenu();
      _goToChapter(_chapterIndex - 1, toEnd: true);
    });
  }

  void _onScrollPositions() {
    final content = _content;
    if (content == null) return;
    if (_chapterIndex >= content.chapters.length) return;
    final chapter = content.chapters[_chapterIndex];
    if (chapter.blocks.isEmpty) return;
    if (_scrollAtBottom) {
      final endOffset = chapter.plainText.length;
      if (endOffset != _currentCharOffset) {
        _currentCharOffset = endOffset;
        _currentChapterProgress = 1;
        _syncProgressNotifier();
        _scheduleSave();
      }
      return;
    }
    final positions = _positionsListener.itemPositions.value;
    if (positions.isEmpty) return;
    ItemPosition? top;
    for (final p in positions) {
      if (p.itemTrailingEdge > 0.01 && p.itemLeadingEdge < 1.0) {
        if (top == null || p.index < top.index) top = p;
      }
    }
    if (top == null) return;
    final index = top.index.clamp(0, chapter.blocks.length - 1);
    final offset = chapter.offsetForBlock(index);
    if (offset != _currentCharOffset) {
      _currentCharOffset = offset;
      _currentChapterProgress = chapter.plainText.isEmpty
          ? 0
          : (offset / chapter.plainText.length).clamp(0.0, 1.0);
      _syncProgressNotifier();
      _scheduleSave();
    }
  }

  // ---------------------------------------------------------------------------
  // 图片尺寸（分页排版用）
  // ---------------------------------------------------------------------------

  Future<void> _ensureImageDims() async {
    if (_loadingImageDims) return;
    final content = _content;
    if (content == null || content.chapters.isEmpty) return;
    final chapter = content.chapters[_chapterIndex.clamp(0, content.chapters.length - 1)];
    final pending = <String>{};
    for (final block in chapter.blocks) {
      for (final run in block.runs) {
        if (run.isImage && run.image != null) {
          final hasDims = run.imageWidth != null &&
              run.imageHeight != null &&
              run.imageWidth! > 0 &&
              run.imageHeight! > 0;
          if (!hasDims && !_imageSizes.containsKey(run.image)) {
            pending.add(run.image!);
          }
        }
      }
    }
    if (pending.isEmpty) return;
    _loadingImageDims = true;
    try {
      for (final name in pending) {
        final bytes = await _services.store
            .readBytes('${_services.paths.bookImagesRel(widget.bookId)}/$name');
        var dims = bytes == null ? null : await decodeImageDimensions(bytes);
        dims ??= (width: 3, height: 4);
        _imageSizes[name] = dims;
      }
      if (mounted) setState(() => _imageDimVersion++);
    } finally {
      _loadingImageDims = false;
    }
  }

  // ---------------------------------------------------------------------------
  // 返回规则：2 秒内按 3 次才返回书架
  // ---------------------------------------------------------------------------

  void _onBackPressed() {
    final now = DateTime.now();
    _backPresses.removeWhere((t) => now.difference(t) > const Duration(seconds: 2));
    _backPresses.add(now);
    if (_backPresses.length >= 3) {
      _backPresses.clear();
      unawaited(_exitReader());
      return;
    }
    final left = 3 - _backPresses.length;
    _showReaderSnack('再按 $left 次返回书架（2 秒内按 3 次）');
  }

  Future<void> _exitReader() async {
    if (_exiting) return;
    _exiting = true;
    _flushReadingTime();
    _saveProgress(persistNow: true);
    try {
      // 不阻塞退出：磁盘写入最多等 800ms，剩余写入会在后台队列继续完成。
      await _library.flush().timeout(const Duration(milliseconds: 800));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  // ---------------------------------------------------------------------------
  // 目录 / 搜索 / 书签笔记 / 选字
  // ---------------------------------------------------------------------------

  String _chapterTitleLine(Chapter chapter) {
    final volume = chapter.volumeTitle?.trim() ?? '';
    return volume.isEmpty ? chapter.title : '$volume  ${chapter.title}';
  }

  String _snippetAround(String text, int offset, int radius) {
    if (text.isEmpty) return '';
    final start = math.max(0, offset - radius ~/ 3);
    final end = math.min(text.length, offset + radius);
    var s = text.substring(start, end).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (start > 0) s = '…$s';
    if (end < text.length) s = '$s…';
    if (s.length > 140) s = '${s.substring(0, 140)}…';
    return s;
  }

  Future<void> _openSearch() async {
    final content = _content;
    final bookTitle = _library.byId(widget.bookId)?.title;
    if (content == null || bookTitle == null) return;
    _hideMenu();
    final hit = await ReaderSearchPage.show(context, bookTitle: bookTitle, content: content);
    if (hit != null && mounted) {
      _goToChapter(hit.chapterIndex, offset: hit.charOffset);
    }
  }

  Future<void> _openCatalog() async {
    final content = _content;
    if (content == null) return;
    _hideMenu();
    final index = await showCatalogSheet(
      context,
      content: content,
      currentChapter: _chapterIndex,
    );
    if (index != null && mounted) {
      _goToChapter(index, offset: 0);
    }
  }

  Future<void> _openBookmarks() async {
    final content = _content;
    if (content == null) return;
    final chapter = content.chapters[_chapterIndex];
    final offset = _currentCharOffset.clamp(0, chapter.plainText.length);
    _hideMenu();
    await showBookmarkNoteSheet(
      context,
      bookId: widget.bookId,
      seed: BookmarkSeed(
        chapterIndex: _chapterIndex,
        charOffset: offset,
        chapterTitle: chapter.title,
        snippet: _snippetAround(chapter.plainText, offset, 48),
      ),
      onJump: (ci, co) async {
        if (!mounted) return;
        _goToChapter(ci, offset: co);
      },
    );
  }

  /// 让正文（滚动页/分页页）内部支持跨段连续选字，并统一使用我们的菜单。
  Widget _buildSelectionArea(Widget child) {
    return SelectionArea(
      contextMenuBuilder: _buildSelectionMenu,
      onSelectionChanged: (content) {
        _selectionText = content?.plainText ?? '';
      },
      child: child,
    );
  }

  /// 选区完全落在同一段时，返回该段；跨段选择返回 null。
  ({int blockIndex, ContentBlock block})? _singleBlockForSelection(String raw) {
    final content = _content;
    if (content == null || _chapterIndex >= content.chapters.length) return null;
    final text = raw.trim();
    if (text.isEmpty) return null;
    final chapter = content.chapters[_chapterIndex];
    for (var i = 0; i < chapter.blocks.length; i++) {
      final b = chapter.blocks[i];
      if (b.kind == BlockKind.image || b.kind == BlockKind.divider) continue;
      final visible = ReaderTypography.prefixFor(b, isBlockStart: true) + b.text;
      if (visible.contains(text) || b.text.contains(text)) {
        return (blockIndex: i, block: b);
      }
    }
    return null;
  }

  Widget _buildSelectionMenu(BuildContext menuContext, SelectableRegionState state) {
    final selected = _selectionText;
    final singleBlock = _singleBlockForSelection(selected);
    final buttons = <({String label, VoidCallback onTap})>[];
    void addButton(String label, VoidCallback onTap) {
      buttons.add((label: label, onTap: onTap));
    }

    addButton('复制', () {
      unawaited(Clipboard.setData(ClipboardData(text: selected)));
      _showReaderSnack('已复制');
    });
    addButton('分享', () => unawaited(_shareText(selected)));
    addButton('笔记', () => unawaited(_promptAddNote(selected, singleBlock)));
    // 段评只在选区完整位于同一段时出现；跨段选择不显示。
    if (singleBlock != null) {
      addButton(
        '段评',
        () => unawaited(_promptAddParagraphComment(_chapterIndex, singleBlock.blockIndex)),
      );
    }
    for (final action in SelectionMenuRegistry.extraActions) {
      addButton(action.label, () => action.onSelected(menuContext, selected));
    }
    final anchors = state.contextMenuAnchors;
    return TextSelectionToolbar(
      anchorAbove: anchors.primaryAnchor,
      anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
      children: [
        for (var i = 0; i < buttons.length; i++)
          TextSelectionToolbarTextButton(
            padding: TextSelectionToolbarTextButton.getPadding(i, buttons.length),
            onPressed: () {
              state.hideToolbar();
              if (selected.trim().isEmpty) return;
              buttons[i].onTap();
            },
            child: Text(buttons[i].label),
          ),
      ],
    );
  }

  Future<void> _shareText(String text) async {
    if (Platform.isAndroid) {
      try {
        await SharePlus.instance.share(ShareParams(text: text));
        return;
      } catch (_) {
        // 分享失败时退回复制到剪贴板
      }
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) _showReaderSnack('已复制到剪贴板');
  }

  Future<void> _promptAddNote(
    String selectedText,
    ({int blockIndex, ContentBlock block})? singleBlock,
  ) async {
    final content = _content;
    if (content == null || _chapterIndex >= content.chapters.length) return;
    final chapter = content.chapters[_chapterIndex];
    final text = selectedText.trim();
    if (text.isEmpty) return;
    final editorContent = await showNoteEditorDialog(context, text);
    if (editorContent == null || !mounted) return;
    var blockIndex = singleBlock?.blockIndex;
    var delta = 0;
    if (blockIndex == null) {
      // 跨段笔记：用选中文本开头定位到第一段中的位置。
      final probe = text.length > 8 ? text.substring(0, 8) : text;
      for (var i = 0; i < chapter.blocks.length; i++) {
        final b = chapter.blocks[i];
        if (b.kind == BlockKind.image || b.kind == BlockKind.divider) continue;
        final visible = ReaderTypography.prefixFor(b, isBlockStart: true) + b.text;
        final at = visible.indexOf(probe);
        if (at >= 0) {
          blockIndex = i;
          delta = at;
          break;
        }
      }
    } else {
      final b = singleBlock!.block;
      final visible = ReaderTypography.prefixFor(b, isBlockStart: true) + b.text;
      final at = visible.indexOf(text);
      if (at >= 0) delta = at;
    }
    final offset = (chapter.offsetForBlock(blockIndex ?? 0) + delta)
        .clamp(0, chapter.plainText.length);
    _library.addNote(
      widget.bookId,
      chapterIndex: _chapterIndex,
      charOffset: offset,
      chapterTitle: chapter.title,
      selectedText: text,
      content: editorContent,
    );
    _showReaderSnack('笔记已保存');
  }

  Future<void> _promptAddParagraphComment(int chapterIndex, int blockIndex) async {
    final content = _content;
    if (content == null || chapterIndex < 0 || chapterIndex >= content.chapters.length) return;
    final chapter = content.chapters[chapterIndex];
    if (blockIndex < 0 || blockIndex >= chapter.blocks.length) return;
    final block = chapter.blocks[blockIndex];
    final quote = block.text.trim();
    if (quote.isEmpty) return;
    final review = await showNoteEditorDialog(
      context,
      quote,
      title: '写段评',
      hintText: '写下你对这一段的评价或随想…',
    );
    if (review == null || !mounted) return;
    final offset = chapter.offsetForBlock(blockIndex).clamp(0, chapter.plainText.length);
    _library.addParagraphComment(
      widget.bookId,
      chapterIndex: chapterIndex,
      charOffset: offset,
      chapterTitle: chapter.title,
      paragraphText: quote,
      content: review,
    );
    _showReaderSnack('段评已保存');
  }

  Widget _buildSelectableText(
    int chapterIndex,
    int blockIndex,
    int sliceStart,
    int sliceEnd,
    bool isBlockStart,
    ContentBlock block,
    ReaderSettings settings,
    Color textColor,
    Color secondaryColor,
    {
    required String linkScope,
  }) {
    final linkColor = Theme.of(context).colorScheme.primary;
    final span = ReaderTypography.buildSpanForSlice(
      block,
      sliceStart,
      sliceEnd,
      settings,
      textColor: textColor,
      secondaryColor: secondaryColor,
      isBlockStart: isBlockStart,
      linkColor: linkColor,
      blockBackground: block.backgroundColor,
    );
    final boxes = ReaderTypography.inlineBoxesForSlice(
      block,
      sliceStart,
      sliceEnd,
      settings,
      isBlockStart: isBlockStart,
    );
    Widget child = ReaderInlineBoxText(
      span: span,
      boxes: boxes,
      fontSize: settings.fontSize,
      textAlign: ReaderTypography.textAlignFor(block),
    );
    if (block.hasLink) {
      final id = '$linkScope-$chapterIndex-$blockIndex-$sliceStart-$sliceEnd';
      final key = _linkKeys.putIfAbsent(id, () => GlobalKey());
      _linkRefs[id] = _LinkTextRef(
        key: key,
        chapterIndex: chapterIndex,
        blockIndex: blockIndex,
        sliceStart: sliceStart,
        sliceEnd: sliceEnd,
        isBlockStart: isBlockStart,
        block: block,
      );
      child = KeyedSubtree(key: key, child: child);
    }
    return child;
  }

  /// 应用块级 CSS 背景/边框/内边距（与分页测量的留白保持一致）。
  Widget _wrapBlockCss(
    ContentBlock block,
    ReaderSettings settings,
    Widget child,
  ) {
    final decoration = ReaderTypography.blockDecoration(block, settings);
    final padding = ReaderTypography.blockPadding(block, settings);
    final border = ReaderTypography.blockBorderInsets(block, settings);
    if (decoration == null &&
        padding.left == 0 &&
        padding.right == 0 &&
        padding.top == 0 &&
        padding.bottom == 0) {
      return child;
    }
    return Container(
      padding: EdgeInsets.fromLTRB(
        padding.left + border.left,
        padding.top + border.top,
        padding.right + border.right,
        padding.bottom + border.bottom,
      ),
      decoration: decoration,
      child: child,
    );
  }

  /// 当前段对应的段评（同时兼容旧数据按段落原文匹配）。
  List<ParagraphComment> _paragraphCommentsForBlock(Chapter chapter, int blockIndex) {
    final book = _library.byId(widget.bookId);
    if (book == null || book.paragraphComments.isEmpty) return const [];
    if (blockIndex < 0 || blockIndex >= chapter.blocks.length) return const [];
    final block = chapter.blocks[blockIndex];
    final quote = block.text.trim();
    final offset = chapter.offsetForBlock(blockIndex);
    final end = offset + block.text.length;
    return book.paragraphComments.where((c) {
      if (c.chapterIndex != _chapterIndex) return false;
      if (c.charOffset == offset) return true;
      if (block.text.isNotEmpty && c.charOffset > offset && c.charOffset < end) return true;
      return quote.isNotEmpty && c.paragraphText == quote;
    }).toList(growable: false);
  }

  /// 段落右侧的评论气泡：气泡内写段评数量，图标只有该段有段评时才显示。
  Widget _buildCommentRail(
    Chapter chapter,
    int blockIndex, {
    bool show = true,
  }) {
    if (!show) return const SizedBox.shrink();
    final comments = _paragraphCommentsForBlock(chapter, blockIndex);
    if (comments.isEmpty) return const SizedBox.shrink();
    final id = '$_chapterIndex-$blockIndex';
    final target = _commentTargets.putIfAbsent(
      id,
      () => (key: GlobalKey(), chapterIndex: _chapterIndex, blockIndex: blockIndex),
    );
    final count = comments.length;
    final label = count > 99 ? '99+' : '$count';
    final theme = Theme.of(context);
    final insideColor = Color(context.read<SettingsService>().reader.backgroundColor);
    return KeyedSubtree(
      key: target.key,
      child: Semantics(
        button: true,
        label: '段评 $count 条',
        child: SizedBox(
          width: _commentRailWidth,
          height: 30,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // 小尾巴让椭圆气泡仍像“评论气泡”。
                Positioned(
                  right: 3,
                  bottom: 4,
                  child: Transform.rotate(
                    angle: math.pi / 4,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                ),
                Container(
                  key: const ValueKey('reader-comment-bubble'),
                  height: 22,
                  constraints: const BoxConstraints(minWidth: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: ShapeDecoration(
                    color: theme.colorScheme.primary,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: count > 9 ? 8 : 9,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      color: insideColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 点击段落旁的段评图标时返回 true。
  bool _tryTapCommentIcon(Offset globalPosition) {
    if (_commentTargets.isEmpty) return false;
    for (final target in _commentTargets.values) {
      final ctx = target.key.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      final local = box.globalToLocal(globalPosition);
      if ((Offset.zero & box.size).contains(local)) {
        unawaited(_openParagraphComments(target.chapterIndex, target.blockIndex));
        return true;
      }
    }
    return false;
  }

  Future<void> _openParagraphComments(int chapterIndex, int blockIndex) async {
    final content = _content;
    if (content == null || chapterIndex < 0 || chapterIndex >= content.chapters.length) return;
    final chapter = content.chapters[chapterIndex];
    if (blockIndex < 0 || blockIndex >= chapter.blocks.length) return;
    final block = chapter.blocks[blockIndex];
    final quote = block.text.trim();
    if (quote.isEmpty) return;
    _hideMenu();
    FocusManager.instance.primaryFocus?.unfocus();
    await showParagraphCommentsSheet(
      context,
      bookId: widget.bookId,
      chapterIndex: chapterIndex,
      blockOffset: chapter.offsetForBlock(blockIndex),
      chapterTitle: chapter.title,
      quote: quote,
    );
  }

  /// 点击位置落在某段文字的可点击链接上时返回 true。
  bool _tryFollowLink(Offset globalPosition) {
    if (_linkRefs.isEmpty) return false;
    final settings = context.read<SettingsService>().reader;
    final textColor = Color(readerTextColor(settings.backgroundColor));
    final secondaryColor = Color(readerSecondaryTextColor(settings.backgroundColor));
    final linkColor = Theme.of(context).colorScheme.primary;
    for (final ref in _linkRefs.values) {
      final refContext = ref.key.currentContext;
      if (refContext == null) continue;
      final box = refContext.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      final local = box.globalToLocal(globalPosition);
      if (!(Offset.zero & box.size).contains(local)) continue;
      final block = ref.block;
      final span = ReaderTypography.buildSpanForSlice(
        block,
        ref.sliceStart,
        ref.sliceEnd,
        settings,
        textColor: textColor,
        secondaryColor: secondaryColor,
        isBlockStart: ref.isBlockStart,
        linkColor: linkColor,
      );
      final painter = TextPainter(
        text: span,
        textDirection: Directionality.of(context),
        textScaler: TextScaler.noScaling,
        textAlign: ReaderTypography.textAlignFor(block) ?? TextAlign.start,
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: box.size.width);
      final position = painter.getPositionForOffset(local);
      painter.dispose();
      final prefixLength = ReaderTypography.prefixFor(
        block,
        isBlockStart: ref.isBlockStart,
      ).length;
      var delta = position.offset - prefixLength;
      if (delta < 0) delta = 0;
      final maxDelta = ref.sliceEnd - ref.sliceStart;
      if (delta > maxDelta) delta = maxDelta;
      final blockOffset = ref.sliceStart + delta;
      final target = _linkAt(block, blockOffset);
      if (target != null) {
        if (target.href != null) {
          _openExternalLink(target.href!);
        } else if (target.chapterIndex != null) {
          _followParagraphLink(target.chapterIndex!, target.offset ?? 0);
        }
        return true;
      }
    }
    return false;
  }

  ({int? chapterIndex, int? offset, String? href})? _linkAt(
    ContentBlock block,
    int charOffset,
  ) {
    var pos = 0;
    ({int? chapterIndex, int? offset, String? href})? last;
    for (final run in block.runs) {
      if (run.isImage) continue;
      final text = run.text ?? '';
      final start = pos;
      final end = pos + text.length;
      pos = end;
      if (run.linkChapter == null && run.linkHref == null) continue;
      final target = (
        chapterIndex: run.linkChapter,
        offset: run.linkOffset,
        href: run.linkHref,
      );
      last = target;
      if (charOffset >= start && charOffset < end) return target;
    }
    if (last != null && charOffset >= pos) return last;
    return null;
  }

  Future<void> _openExternalLink(String href) async {
    _hideMenu();
    FocusManager.instance.primaryFocus?.unfocus();
    final uri = Uri.tryParse(href);
    if (uri == null) {
      _showReaderSnack('无法打开链接：$href');
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) _showReaderSnack('无法打开链接：$href');
    } catch (_) {
      if (mounted) _showReaderSnack('无法打开链接：$href');
    }
  }

  void _followParagraphLink(int chapterIndex, int offset) {
    final content = _content;
    if (content == null) return;
    if (chapterIndex < 0 || chapterIndex >= content.chapters.length) return;
    _hideMenu();
    FocusManager.instance.primaryFocus?.unfocus();
    _goToChapter(chapterIndex, offset: offset);
  }

  // ---------------------------------------------------------------------------
  // 排版渲染
  // ---------------------------------------------------------------------------

  Widget _buildScrollContent(
    String bookTitle,
    Chapter chapter,
    ReaderSettings settings,
    Color textColor,
    Color secondaryColor,
    double safeTop,
    double safeBottom,
  ) {
    if (chapter.blocks.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.only(top: safeTop, bottom: safeBottom),
          child: Text('本章暂无正文', style: TextStyle(color: secondaryColor, fontSize: 15)),
        ),
      );
    }
    final index = _scrollInitialIndex.clamp(0, chapter.blocks.length - 1);
    return Padding(
      padding: EdgeInsets.only(top: safeTop + 8, bottom: safeBottom),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppConfig.maxContentWidth),
          child: _ReaderScrollScope(
            chapterIndex: _chapterIndex,
            resetCounter: _scrollResetCounter,
            child: _buildSelectionArea(
              NotificationListener<ScrollNotification>(
                onNotification: _handleScrollNotification,
                child: ScrollablePositionedList.builder(
                  key: ValueKey('scroll-${_chapterIndex}-$_scrollResetCounter'),
                  itemScrollController: _scrollController,
                  itemPositionsListener: _positionsListener,
                  initialScrollIndex: index,
                  initialAlignment: _scrollInitialAlignment,
                  padding: EdgeInsets.fromLTRB(settings.margin, 8, settings.margin, 32),
                  itemCount: chapter.blocks.length + 1,
                  itemBuilder: (context, i) {
                    if (i >= chapter.blocks.length) {
                      return _buildScrollFooter(settings, secondaryColor);
                    }
                    return _buildScrollBlock(
                      bookTitle,
                      chapter,
                      i,
                      settings,
                      textColor,
                      secondaryColor,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 章节末尾：提示可继续下滑（或点击）直接进入下一章；滚轮/滑动到末尾后继续下滑会自动翻章。
  Widget _buildScrollFooter(ReaderSettings settings, Color secondaryColor) {
    final content = _content;
    final hasNext = content != null && _chapterIndex < content.chapters.length - 1;
    if (!hasNext) {
      return Padding(
        padding: EdgeInsets.fromLTRB(settings.margin, 16, settings.margin, 72),
        child: Center(
          child: Text(
            '—— 全书完 ——',
            style: TextStyle(
              color: secondaryColor,
              fontSize: settings.fontSize * 0.85,
              height: 1.6,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(settings.margin, 8, settings.margin, 88),
      child: Center(
        child: TextButton.icon(
          onPressed: () {
            _hideMenu();
            _goToChapter(_chapterIndex + 1, offset: 0);
          },
          icon: Icon(Icons.keyboard_arrow_down, size: 18, color: secondaryColor),
          label: Text(
            '继续下滑进入下一章',
            style: TextStyle(color: secondaryColor, fontSize: 13),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
        ),
      ),
    );
  }

  Widget _buildScrollBlock(
    String bookTitle,
    Chapter chapter,
    int index,
    ReaderSettings settings,
    Color textColor,
    Color secondaryColor,
  ) {
    final block = chapter.blocks[index];
    final spacing = ReaderTypography.spacingAfter(block, settings);
    final inset = ReaderTypography.horizontalInset(block, settings);
    if (block.kind == BlockKind.image) {
      String? imageName;
      for (final run in block.runs) {
        if (run.isImage && run.image != null) {
          imageName = run.image;
          break;
        }
      }
      if (imageName == null) return const SizedBox.shrink();
      final file = File(
        _services.paths.abs('${_services.paths.bookImagesRel(widget.bookId)}/$imageName'),
      );
      return Padding(
        padding: EdgeInsets.only(bottom: spacing, left: inset, right: inset),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.72),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: imageName.toLowerCase().endsWith('.svg')
                    ? SvgPicture.file(
                        file,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('图片无法显示', style: TextStyle(color: secondaryColor)),
                        ),
                      )
                    : Image.file(
                        file,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('图片无法显示', style: TextStyle(color: secondaryColor)),
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
    }
    if (block.kind == BlockKind.divider) {
      return Padding(
        padding: EdgeInsets.only(top: 8, bottom: spacing + 8, left: inset, right: inset),
        child: Divider(height: 1, color: secondaryColor.withValues(alpha: 0.3)),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: spacing, left: inset, right: inset),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _wrapBlockCss(
              block,
              settings,
              _buildSelectableText(
                _chapterIndex,
                index,
                0,
                block.text.length,
                true,
                block,
                settings,
                textColor,
                secondaryColor,
                linkScope: 'scroll',
              ),
            ),
          ),
          SizedBox(
            width: _commentRailWidth,
            child: Align(
              alignment: Alignment.topRight,
              child: _buildCommentRail(chapter, index),
            ),
          ),
        ],
      ),
    );
  }

  void _resetPageController(int initialPage) {
    final old = _pageController;
    _pageController = PageController(initialPage: initialPage);
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          old.dispose();
        } catch (_) {}
      });
    }
  }

  Widget _buildPagedContent(
    String bookTitle,
    Chapter chapter,
    ReaderSettings settings,
    Color textColor,
    Color secondaryColor,
    double safeTop,
    double safeBottom,
    BoxConstraints constraints,
  ) {
    final margin = settings.margin;
    final maxW = math.min(constraints.maxWidth, AppConfig.maxContentWidth);
    final pageWidth = math.max(120.0, maxW - margin * 2);
    final pageHeight = math.max(160.0, constraints.maxHeight - safeTop - safeBottom - 12);
    final key = '$_chapterIndex|${settings.fontSize}|${settings.chineseFontId}|${settings.englishFontId}|'
        '${settings.lineHeight}|${settings.paragraphSpacing}|${settings.margin}|'
        '${pageWidth.toStringAsFixed(1)}|${pageHeight.toStringAsFixed(1)}|$_imageDimVersion|'
        '${(pageWidth - _commentRailWidth).toStringAsFixed(1)}';
    if (key != _paginationKey || _pageController == null) {
      _pages = ReaderPaginator.paginate(
        chapter: chapter,
        settings: settings,
        // 右侧固定留出段评气泡栏，分页测量与渲染使用同一宽度。
        contentWidth: math.max(80.0, pageWidth - _commentRailWidth),
        pageHeight: pageHeight,
        imageSizes: _imageSizes,
      );
      _paginationKey = key;
      final offset = _currentCharOffset.clamp(0, chapter.plainText.length);
      final target = ReaderPaginator.pageIndexForOffset(_pages, offset);
      _resetPageController(target);
      _pageIndex = target;
      if (_pages.isNotEmpty) {
        final pageStart = _pages[target].startCharOffset.clamp(0, chapter.plainText.length);
        _currentCharOffset = pageStart;
        _currentChapterProgress = chapter.plainText.isEmpty
            ? 0
            : (pageStart / chapter.plainText.length).clamp(0.0, 1.0);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncProgressNotifier();
      });
    }
    return Padding(
      padding: EdgeInsets.only(top: safeTop + 6, bottom: safeBottom + 6),
      child: Center(
        child: SizedBox(
          width: pageWidth,
          height: pageHeight,
          child: PageView.builder(
            key: ValueKey('paged-$_paginationKey'),
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _pages.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, index) {
              if (index < 0 || index >= _pages.length) return const SizedBox.shrink();
              return _buildPageView(
                chapter,
                _pages[index],
                settings,
                textColor,
                secondaryColor,
                pageWidth,
                pageHeight,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildPageView(
    Chapter chapter,
    PagedPage page,
    ReaderSettings settings,
    Color textColor,
    Color secondaryColor,
    double pageWidth,
    double pageHeight,
  ) {
    if (page.units.isEmpty) {
      return Center(
        child: Text('本章暂无正文', style: TextStyle(color: secondaryColor, fontSize: 15)),
      );
    }
    return _buildSelectionArea(
      ClipRect(
        child: SizedBox(
          width: pageWidth,
          height: pageHeight,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: pageWidth,
            maxWidth: pageWidth,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final unit in page.units)
                  _buildPageUnit(chapter, unit, settings, textColor, secondaryColor),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageUnit(
    Chapter chapter,
    PageUnit unit,
    ReaderSettings settings,
    Color textColor,
    Color secondaryColor,
  ) {
    final block = chapter.blocks[unit.blockIndex];
    final inset = ReaderTypography.horizontalInset(block, settings);
    if (unit.isDivider) {
      return Padding(
        padding: EdgeInsets.only(bottom: unit.spacingAfter),
        child: SizedBox(
          height: 17,
          child: Center(
            child: Container(height: 1, color: secondaryColor.withValues(alpha: 0.25)),
          ),
        ),
      );
    }
    if (unit.isImage) {
      final file = File(
        _services.paths.abs('${_services.paths.bookImagesRel(widget.bookId)}/${unit.imageName ?? ''}'),
      );
      return Padding(
        padding: EdgeInsets.only(bottom: unit.spacingAfter),
        child: Center(
          child: SizedBox(
            width: unit.imageDisplayWidth,
            height: unit.imageDisplayHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: (unit.imageName ?? '').toLowerCase().endsWith('.svg')
                  ? SvgPicture.file(
                      file,
                      fit: BoxFit.contain,
                      width: unit.imageDisplayWidth,
                      height: unit.imageDisplayHeight,
                      errorBuilder: (_, __, ___) => Center(
                        child: Text('图片无法显示', style: TextStyle(color: secondaryColor, fontSize: 13)),
                      ),
                    )
                  : Image.file(
                      file,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Center(
                        child: Text('图片无法显示', style: TextStyle(color: secondaryColor, fontSize: 13)),
                      ),
                    ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(left: inset, right: inset, bottom: unit.spacingAfter),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _wrapBlockCss(
              block,
              settings,
              _buildSelectableText(
                _chapterIndex,
                unit.blockIndex,
                unit.startChar,
                unit.endChar,
                unit.isBlockStart,
                block,
                settings,
                textColor,
                secondaryColor,
                linkScope: 'page',
              ),
            ),
          ),
          SizedBox(
            width: _commentRailWidth,
            child: Align(
              alignment: Alignment.topRight,
              child: _buildCommentRail(chapter, unit.blockIndex, show: unit.isBlockStart),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 菜单浮层
  // ---------------------------------------------------------------------------

  List<Widget> _buildMenuOverlays(String bookTitle, Chapter chapter, ReaderSettings settings) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    return [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Material(
          color: surface,
          elevation: 0,
          child: SafeArea(
            bottom: false,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _hideMenu,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: '返回书架',
                          onPressed: _exitReader,
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Expanded(
                          child: Text(
                            bookTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: '搜索本书',
                          onPressed: _openSearch,
                          icon: const Icon(Icons.search),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 14, right: 12, bottom: 2),
                      child: Text(
                        _chapterTitleLine(chapter),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Material(
          color: surface,
          elevation: 0,
          child: SafeArea(
            top: false,
            child: _settingsOpen ? _buildSettingsOverlay() : _buildBottomMenu(settings),
          ),
        ),
      ),
    ];
  }

  Widget _buildBottomMenu(ReaderSettings settings) {
    final theme = Theme.of(context);
    final dark = isDarkBackground(settings.backgroundColor);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              TextButton(
                onPressed: () => _jumpChapter(-1),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('上一章'),
              ),
              Expanded(
                child: _ProgressSlider(
                  progress: _progressNotifier,
                  onInteraction: _restartMenuTimer,
                  onChangeEnd: _seekProgress,
                ),
              ),
              TextButton(
                onPressed: () => _jumpChapter(1),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('下一章'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              _MenuToolButton(icon: Icons.list, label: '目录', onTap: _openCatalog),
              _MenuToolButton(icon: Icons.bookmark_border, label: '书签', onTap: _openBookmarks),
              _MenuToolButton(
                icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                label: dark ? '浅色' : '深色',
                onTap: () {
                  context.read<SettingsService>().toggleReaderDark();
                  _restartMenuTimer();
                },
              ),
              _MenuToolButton(
                icon: Icons.settings_outlined,
                label: '设置',
                onTap: _toggleSettingsPanel,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              ValueListenableBuilder<double>(
                valueListenable: _progressNotifier,
                builder: (_, value, __) => Text(
                  formatPercent(value),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Spacer(),
              ValueListenableBuilder<String>(
                valueListenable: _statusText,
                builder: (_, value, __) => Text(
                  value,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsOverlay() {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.64;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: const SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: ReaderSettingsPanel(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 根布局
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsService>().reader;
    final shelfInfo = context.select<LibraryService, ({String? title, int commentCount})>((l) {
      final b = l.byId(widget.bookId);
      return (title: b?.title, commentCount: b?.paragraphComments.length ?? 0);
    });
    final bookTitle = shelfInfo.title;
    if (_loading) {
      return Scaffold(
        backgroundColor: Color(settings.backgroundColor),
        body: Center(
          child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary),
        ),
      );
    }
    if (_loadError != null || _content == null || bookTitle == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('阅读')),
        body: EmptyState(
          icon: Icons.error_outline,
          title: '无法打开这本书',
          message: _loadError ?? '书籍已不存在。',
          action: FilledButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('返回书架'),
          ),
        ),
      );
    }
    final content = _content!;
    if (_chapterIndex >= content.chapters.length) {
      _chapterIndex = content.chapters.length - 1;
    }
    final chapter = content.chapters[_chapterIndex];
    final darkBg = isDarkBackground(settings.backgroundColor);
    final bg = Color(settings.backgroundColor);
    final textColor = Color(readerTextColor(settings.backgroundColor));
    final secondaryColor = Color(readerSecondaryTextColor(settings.backgroundColor));
    final padding = MediaQuery.paddingOf(context);
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: darkBg ? Brightness.light : Brightness.dark,
      statusBarBrightness: darkBg ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: bg,
      systemNavigationBarIconBrightness: darkBg ? Brightness.light : Brightness.dark,
    );
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _onBackPressed();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: Scaffold(
          backgroundColor: bg,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final mode = settings.pageTurnMode;
              if (_lastPageMode != mode) {
                _lastPageMode = mode;
                _paginationKey = '';
                _scrollResetCounter++;
                if (chapter.blocks.isEmpty) {
                  _scrollInitialIndex = 0;
                } else {
                  final blockIndex = chapter.blockIndexForOffset(_currentCharOffset);
                  _scrollInitialIndex = blockIndex.clamp(0, chapter.blocks.length - 1);
                }
                _scrollInitialAlignment = 0.0;
                _scrollAtBottom = false;
                _scrollAtTop = false;
                _selectionText = '';
                _commentTargets.clear();
              }
              final layoutWidth = constraints.maxWidth;
              final contentWidget = mode == PageTurnMode.scroll
                  ? _buildScrollContent(
                      bookTitle,
                      chapter,
                      settings,
                      textColor,
                      secondaryColor,
                      padding.top,
                      padding.bottom,
                    )
                  : _buildPagedContent(
                      bookTitle,
                      chapter,
                      settings,
                      textColor,
                      secondaryColor,
                      padding.top,
                      padding.bottom,
                      constraints,
                    );
              return Stack(
                children: [
                  Positioned.fill(
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: _onPointerDown,
                      onPointerUp: (e) => _onPointerUp(e, layoutWidth),
                      onPointerCancel: _onPointerCancel,
                      onPointerSignal: _onPointerSignal,
                      child: contentWidget,
                    ),
                  ),
                  if (_menuVisible) ..._buildMenuOverlays(bookTitle, chapter, settings),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 一个含链接的文本块引用：用于点击命中去点。
class _LinkTextRef {
  final GlobalKey key;
  final int chapterIndex;
  final int blockIndex;
  final int sliceStart;
  final int sliceEnd;
  final bool isBlockStart;
  final ContentBlock block;

  const _LinkTextRef({
    required this.key,
    required this.chapterIndex,
    required this.blockIndex,
    required this.sliceStart,
    required this.sliceEnd,
    required this.isBlockStart,
    required this.block,
  });
}

/// 为每次章节跳转（chapterIndex + resetCounter）提供独立的 PageStorage 作用域。
///
/// scrollable_positioned_list 会通过 PageStorage 恢复上一次的滚动位置；如果不隔离，
/// 切换章节时新列表会读到上一章遗留的位移，导致章节顶部被裁掉或位置错误。
class _ReaderScrollScope extends StatefulWidget {
  final int chapterIndex;
  final int resetCounter;
  final Widget child;

  const _ReaderScrollScope({
    required this.chapterIndex,
    required this.resetCounter,
    required this.child,
  });

  @override
  State<_ReaderScrollScope> createState() => _ReaderScrollScopeState();
}

class _ReaderScrollScopeState extends State<_ReaderScrollScope> {
  final PageStorageBucket _bucket = PageStorageBucket();

  @override
  Widget build(BuildContext context) {
    return PageStorage(
      key: PageStorageKey<String>(
        'reader-scroll-${widget.chapterIndex}-${widget.resetCounter}',
      ),
      bucket: _bucket,
      child: widget.child,
    );
  }
}

class _ProgressSlider extends StatefulWidget {
  final ValueListenable<double> progress;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback onInteraction;

  const _ProgressSlider({
    required this.progress,
    required this.onChangeEnd,
    required this.onInteraction,
  });

  @override
  State<_ProgressSlider> createState() => _ProgressSliderState();
}

class _ProgressSliderState extends State<_ProgressSlider> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: widget.progress,
      builder: (context, value, _) {
        final display = (_dragValue ?? value).clamp(0.0, 1.0);
        return SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            value: display,
            min: 0,
            max: 1,
            onChanged: (v) => setState(() => _dragValue = v),
            onChangeStart: (_) => widget.onInteraction(),
            onChangeEnd: (v) {
              setState(() => _dragValue = null);
              widget.onInteraction();
              widget.onChangeEnd(v);
            },
          ),
        );
      },
    );
  }
}

class _MenuToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MenuToolButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: theme.colorScheme.onSurface),
              const SizedBox(height: 3),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
