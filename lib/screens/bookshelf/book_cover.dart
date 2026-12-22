import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/book.dart';
import '../../services/app_services.dart';

/// 书籍封面：有自定义/EPUB 封面就显示图片，否则使用统一的默认封面。
class BookCover extends StatelessWidget {
  final Book book;

  const BookCover({super.key, required this.book});

  @override
  Widget build(BuildContext context) {
    final coverPath = book.coverPath;
    if (coverPath == null || coverPath.isEmpty) {
      return DefaultBookCover(book: book);
    }
    final services = context.read<AppServices>();
    final file = File(services.paths.abs(coverPath));
    if (coverPath.toLowerCase().endsWith('.svg')) {
      return SvgPicture.file(
        file,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => DefaultBookCover(book: book),
      );
    }
    return Image.file(
      file,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => DefaultBookCover(book: book),
    );
  }
}

/// 统一默认封面：不使用花哨图案，只放书名/作者/类型，风格克制。
class DefaultBookCover extends StatelessWidget {
  final Book book;

  const DefaultBookCover({super.key, required this.book});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.07),
      scheme.surfaceContainerLow,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 90;
        return Container(
          decoration: BoxDecoration(color: bg),
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.menu_book_outlined,
                size: compact ? 18 : 24,
                color: scheme.primary.withValues(alpha: 0.85),
              ),
              SizedBox(height: compact ? 4 : 8),
              Flexible(
                child: Text(
                  book.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    fontSize: compact ? 11 : 12,
                  ),
                ),
              ),
              if (!compact && book.author.isNotEmpty && book.author != '佚名') ...[
                const SizedBox(height: 4),
                Text(
                  book.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
