import 'package:material_ui/material_ui.dart';

/// 弹窗形式的取色盘：返回 ARGB int，取消返回 null。
Future<int?> showColorPickerDialog(
  BuildContext context, {
  required int initialColor,
  String title = '自定义颜色',
}) {
  return showDialog<int>(
    context: context,
    builder: (ctx) => _ColorPickerDialog(title: title, initialColor: initialColor),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  final String title;
  final int initialColor;

  const _ColorPickerDialog({required this.title, required this.initialColor});

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late int _color;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: ColorPickerPad(
            initialColor: _color,
            onChanged: (value) => _color = value,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_color),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

/// RGB / HSV 取色盘：上方饱和度-明度方块、中间色相条、下方 RGB 三个滑杆。
class ColorPickerPad extends StatefulWidget {
  final int initialColor;
  final ValueChanged<int> onChanged;

  const ColorPickerPad({
    super.key,
    required this.initialColor,
    required this.onChanged,
  });

  @override
  State<ColorPickerPad> createState() => _ColorPickerPadState();
}

class _ColorPickerPadState extends State<ColorPickerPad> {
  late HSVColor _hsv;
  late int _argb;


  @override
  void initState() {
    super.initState();
    final color = Color(widget.initialColor);
    _hsv = HSVColor.fromColor(color);
    _argb = color.toARGB32();
  }

  @override
  void didUpdateWidget(covariant ColorPickerPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialColor != widget.initialColor && widget.initialColor != _argb) {
      _applyColor(widget.initialColor, notify: false);
    }
  }

  void _applyColor(int argb, {bool notify = true}) {
    final color = Color(argb);
    _hsv = HSVColor.fromColor(color);
    _argb = color.toARGB32();
    if (notify) widget.onChanged(_argb);
  }

  void _applyHsv(HSVColor hsv, {bool notify = true}) {
    _hsv = hsv;
    _argb = hsv.toColor().toARGB32();
    setState(() {});
    if (notify) widget.onChanged(_argb);
  }

  int _r(int argb) => (argb >> 16) & 0xFF;
  int _g(int argb) => (argb >> 8) & 0xFF;
  int _b(int argb) => argb & 0xFF;

  void _setRgb({int? r, int? g, int? b}) {
    final nr = r ?? _r(_argb);
    final ng = g ?? _g(_argb);
    final nb = b ?? _b(_argb);

    _hsv = HSVColor.fromColor(Color.fromARGB(255, nr, ng, nb));
    _argb = (0xFF000000 | (nr << 16) | (ng << 8) | nb);

    setState(() {});
    widget.onChanged(_argb);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hueColor = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 饱和度-明度方块
        LayoutBuilder(
          builder: (context, constraints) {
            final side = constraints.maxWidth;
            const height = 160.0;
            void update(Offset local) {
              final s = (local.dx / side).clamp(0.0, 1.0);
              final v = (1 - local.dy / height).clamp(0.0, 1.0);
              _applyHsv(_hsv.withSaturation(s).withValue(v));
            }

            return GestureDetector(
              onPanDown: (d) => update(d.localPosition),
              onPanUpdate: (d) => update(d.localPosition),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: side,
                  height: height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(painter: _SvSquarePainter(_hsv.hue)),
                      ),
                      Positioned(
                        left: (_hsv.saturation * side) - 9,
                        top: ((1 - _hsv.value) * height) - 9,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _hsv.toColor(),
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: const [
                              BoxShadow(color: Color(0x33000000), blurRadius: 3),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        // 色相条
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            void update(Offset local) {
              final h = (local.dx / width).clamp(0.0, 1.0) * 360;
              _applyHsv(_hsv.withHue(h));
            }

            return GestureDetector(
              onPanDown: (d) => update(d.localPosition),
              onPanUpdate: (d) => update(d.localPosition),
              child: SizedBox(
                width: width,
                height: 22,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: const SizedBox(
                        height: 14,
                        width: double.infinity,
                        child: CustomPaint(painter: _HuePainter()),
                      ),
                    ),
                    Positioned(
                      left: (_hsv.hue / 360 * width - 9).clamp(0.0, width - 18),
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hueColor,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [
                            BoxShadow(color: Color(0x33000000), blurRadius: 3),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        // 预览 + 色值
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Color(_argb),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'R ${_r(_argb)}   G ${_g(_argb)}   B ${_b(_argb)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Text(
              '#${(_argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _RgbSlider(
          label: 'R',
          value: _r(_argb),
          color: const Color(0xFFE5483F),
          onChanged: (v) => _setRgb(r: v),
        ),
        _RgbSlider(
          label: 'G',
          value: _g(_argb),
          color: const Color(0xFF3F8F6B),
          onChanged: (v) => _setRgb(g: v),
        ),
        _RgbSlider(
          label: 'B',
          value: _b(_argb),
          color: const Color(0xFF3B6FB6),
          onChanged: (v) => _setRgb(b: v),
        ),
      ],
    );
  }
}

class _RgbSlider extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final ValueChanged<int> onChanged;

  const _RgbSlider({
    required this.label,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          SizedBox(
            width: 18,
            child: Text(label, style: theme.textTheme.labelMedium?.copyWith(color: color)),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: color,
                thumbColor: color,
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: value.toDouble(),
                min: 0,
                max: 255,
                onChanged: (v) => onChanged(v.round()),
              ),
            ),
          ),
          SizedBox(
            width: 30,
            child: Text(
              '$value',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SvSquarePainter extends CustomPainter {
  final double hue;

  const _SvSquarePainter(this.hue);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final hueColor = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    final horizontal = Paint()
      ..shader = LinearGradient(
        colors: [Colors.white, hueColor],
      ).createShader(rect);
    canvas.drawRect(rect, horizontal);
    final vertical = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black],
      ).createShader(rect);
    canvas.drawRect(rect, vertical);
  }

  @override
  bool shouldRepaint(covariant _SvSquarePainter oldDelegate) => oldDelegate.hue != hue;
}

class _HuePainter extends CustomPainter {
  const _HuePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = LinearGradient(
        colors: const [
          Color(0xFFFF0000),
          Color(0xFFFFFF00),
          Color(0xFF00FF00),
          Color(0xFF00FFFF),
          Color(0xFF0000FF),
          Color(0xFFFF00FF),
          Color(0xFFFF0000),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
