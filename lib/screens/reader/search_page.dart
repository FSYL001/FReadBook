import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/reader/book_search.dart';
import '../../models/chapter.dart';
import '../../widgets/common.dart';

/// 本书内搜索页：结果按章节分组，关键词淡红色高亮，点击结果返回 [SearchHit]。
class ReaderSearchPage extends StatefulWidget {
  final String bookTitle;
  final BookContent content;

  const ReaderSearchPage({
    super.key,
    required this.bookTitle,
    required this.content,
  });

  static Future<SearchHit?> show(
    BuildContext context, {
    required String bookTitle,
    required BookContent content,
  }) {
    return Navigator.of(context).push<SearchHit>(
      MaterialPageRoute<SearchHit>(
        builder: (_) => ReaderSearchPage(bookTitle: bookTitle, content: content),
      ),
    );
  }

  @override
  State<ReaderSearchPage> createState() => _ReaderSearchPageState();
}

class _ReaderSearchPageState extends State<ReaderSearchPage> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;
  List<Object> _rows = [];
  int _hitCount = 0;
  bool _searched = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => _runSearch(value));
  }

  void _runSearch(String rawQuery) {
    if (!mounted) return;
    final query = rawQuery.trim();
    if (query.isEmpty) {
      setState(() {
        _query = '';
        _rows = [];
        _hitCount = 0;
        _searched = false;
      });
      return;
    }
    final hits = searchBookContent(widget.content, query);
    final rows = <Object>[];
    int? lastChapter;
    for (final hit in hits) {
      if (lastChapter != hit.chapterIndex) {
        rows.add(hit.titleLine);
        lastChapter = hit.chapterIndex;
      }
      rows.add(hit);
    }
    setState(() {
      _query = query;
      _rows = rows;
      _hitCount = hits.length;
      _searched = true;
    });
  }

  void _clear() {
    _controller.clear();
    _onQueryChanged('');
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          focusNode: _focusNode,
          textInputAction: TextInputAction.search,
          onChanged: _onQueryChanged,
          onSubmitted: (value) {
            _debounce?.cancel();
            _runSearch(value);
          },
          decoration: InputDecoration(
            hintText: '搜索本书内容',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '清空',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: _clear,
                  ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: () {
                _debounce?.cancel();
                _runSearch(_controller.text);
              },
              child: const Text('搜索'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: _buildBody(context, theme, scheme),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ThemeData theme, ColorScheme scheme) {
    if (_query.isEmpty) {
      return EmptyState(
        icon: Icons.search,
        title: '搜索《${widget.bookTitle}》',
        message: '输入关键词，查找这本书里的相关内容。',
      );
    }
    if (!_searched) return const SizedBox.shrink();
    if (_hitCount == 0) {
      return EmptyState(
        icon: Icons.search_off,
        title: '没有找到相关内容',
        message: '没有找到「$_query」，换一个关键词试试。',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Text(
            _hitCount >= 500 ? '找到很多结果，仅显示前 500 处' : '共找到 $_hitCount 处结果',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: _rows.length,
            itemBuilder: (context, index) {
              final row = _rows[index];
              if (row is String) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Text(
                    row,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                );
              }
              final hit = row as SearchHit;
              return _SearchHitTile(
                key: ValueKey<String>('search-hit-${hit.chapterIndex}-${hit.charOffset}'),
                hit: hit,
                onTap: () => Navigator.of(context).pop(hit),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SearchHitTile extends StatelessWidget {
  final SearchHit hit;
  final VoidCallback onTap;

  const _SearchHitTile({super.key, required this.hit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final highlightBg = scheme.brightness == Brightness.dark
        ? const Color(0x40E5483F)
        : const Color(0x2EE5483F);
    final highlightText = scheme.brightness == Brightness.dark
        ? const Color(0xFFFFB4AC)
        : const Color(0xFFB3352D);
    final snippet = hit.snippet;
    final start = hit.snippetMatchStart.clamp(0, snippet.length);
    final end = (hit.snippetMatchStart + hit.snippetMatchLength).clamp(start, snippet.length);
    final before = snippet.substring(0, start);
    final match = snippet.substring(start, end);
    final after = snippet.substring(end);
    final baseStyle = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      height: 1.55,
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Text.rich(
          TextSpan(
            style: baseStyle,
            children: [
              TextSpan(text: before),
              TextSpan(
                text: match,
                style: baseStyle?.copyWith(
                  color: highlightText,
                  backgroundColor: highlightBg,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(text: after),
            ],
          ),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
