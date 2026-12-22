import 'package:material_ui/material_ui.dart';

import '../../core/reader/reader_typography.dart';

/// 带行内 CSS 背景/边框盒的富文本。
///
/// 文字本身仍然是普通 [Text] 文本，不拆成 WidgetSpan，因此选区、复制、
/// 分页测量都保持正常；背景与圆角边框由两层 [CustomPainter] 按文本行盒
/// 绘出（背景在文字下方，边框在文字上方）。
class ReaderInlineBoxText extends StatelessWidget {
  final TextSpan span;
  final List<ReaderInlineBox> boxes;
  final double fontSize;
  final TextAlign? textAlign;

  const ReaderInlineBoxText({
    super.key,
    required this.span,
    required this.boxes,
    required this.fontSize,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final child = Text.rich(
      span,
      textScaler: TextScaler.noScaling,
      textAlign: textAlign,
    );
    if (boxes.isEmpty) return child;
    final locale = Localizations.maybeLocaleOf(context);
    return CustomPaint(
      painter: _InlineBoxPainter(
        span: span,
        boxes: boxes,
        fontSize: fontSize,
        textAlign: textAlign,
        locale: locale,
        borderOnly: false,
      ),
      foregroundPainter: _InlineBoxPainter(
        span: span,
        boxes: boxes,
        fontSize: fontSize,
        textAlign: textAlign,
        locale: locale,
        borderOnly: true,
      ),
      child: child,
    );
  }
}

class _InlineBoxPainter extends CustomPainter {
  final TextSpan span;
  final List<ReaderInlineBox> boxes;
  final double fontSize;
  final TextAlign? textAlign;
  final Locale? locale;
  final bool borderOnly;

  const _InlineBoxPainter({
    required this.span,
    required this.boxes,
    required this.fontSize,
    required this.textAlign,
    required this.locale,
    required this.borderOnly,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (boxes.isEmpty || size.width <= 0) return;
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      textAlign: textAlign ?? TextAlign.start,
      locale: locale,
    )..layout(maxWidth: size.width);
    final total = painter.plainText.length;
    for (final box in boxes) {
      if (borderOnly && box.borderColor == null) continue;
      if (!borderOnly && box.backgroundColor == null) continue;
      final start = box.start.clamp(0, total);
      final end = box.end.clamp(start, total);
      if (end <= start) continue;
      final rects = painter.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
      );
      if (rects.isEmpty) continue;
      final padX = (box.paddingHorizontal * fontSize).clamp(0.0, 24.0);
      final padY = (box.paddingVertical * fontSize).clamp(0.0, 16.0);
      final radius = (box.borderRadius * fontSize).clamp(0.0, 20.0);
      final borderWidth = (box.borderWidth * fontSize).clamp(1.0, 6.0);
      final sides = box.borderSides == 0 ? 15 : box.borderSides;
      for (final r in rects) {
        var rect = Rect.fromLTRB(
          r.left - padX,
          r.top - padY,
          r.right + padX,
          r.bottom + padY,
        );
        rect = rect.intersect(Rect.fromLTWH(0, 0, size.width, size.height));
        if (rect.width <= 0 || rect.height <= 0) continue;
        final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
        if (!borderOnly) {
          canvas.drawRRect(
            rr,
            Paint()..color = Color(box.backgroundColor!),
          );
        } else {
          final paint = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = borderWidth
            ..color = Color(box.borderColor!);
          if (sides == 15) {
            canvas.drawRRect(rr, paint);
          } else {
            if ((sides & 1) != 0) {
              canvas.drawLine(rect.topLeft, rect.topRight, paint);
            }
            if ((sides & 2) != 0) {
              canvas.drawLine(rect.topRight, rect.bottomRight, paint);
            }
            if ((sides & 4) != 0) {
              canvas.drawLine(rect.bottomLeft, rect.bottomRight, paint);
            }
            if ((sides & 8) != 0) {
              canvas.drawLine(rect.topLeft, rect.bottomLeft, paint);
            }
          }
        }
      }
    }
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant _InlineBoxPainter oldDelegate) {
    return oldDelegate.borderOnly != borderOnly ||
        oldDelegate.fontSize != fontSize ||
        oldDelegate.textAlign != textAlign ||
        oldDelegate.locale != locale ||
        oldDelegate.span != span ||
        oldDelegate.boxes != boxes;
  }
}
