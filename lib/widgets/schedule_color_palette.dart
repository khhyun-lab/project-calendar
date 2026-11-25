import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ScheduleColorPalette extends StatefulWidget {
  const ScheduleColorPalette({super.key, required this.initialColor});
  final Color initialColor;

  static Future<Color?> show(BuildContext context, Color initialColor) =>
      showModalBottomSheet<Color>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: const Color(0xFFF5F5F7),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        clipBehavior: Clip.antiAlias,
        builder: (_) => ScheduleColorPalette(initialColor: initialColor),
      );

  @override
  State<ScheduleColorPalette> createState() => _ScheduleColorPaletteState();
}

class _ScheduleColorPaletteState extends State<ScheduleColorPalette> {
  late HSVColor _hsv;
  late final TextEditingController _hex;
  bool _invalid = false;
  Color get _color => _hsv.toColor().withValues(alpha: 1);
  String _description(HSVColor color) =>
      '채도 ${(color.saturation * 100).round()}%, 밝기 ${(color.value * 100).round()}%';
  String _code(Color color) =>
      color.toARGB32().toRadixString(16).substring(2).toUpperCase();

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor.withValues(alpha: 1));
    _hex = TextEditingController(text: _code(_color));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _change(HSVColor value) {
    setState(() {
      _hsv = value;
      _hex.text = _code(_color);
      _invalid = false;
    });
  }

  void _apply() {
    final code = _hex.text.trim();
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(code)) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, Color(0xFF000000 | int.parse(code, radix: 16)));
  }

  @override
  Widget build(BuildContext context) => AnimatedPadding(
    duration: const Duration(milliseconds: 180),
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 34,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD4D5DA),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Container(
                  key: const ValueKey('palette-preview'),
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _color,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x18000000)),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    '색상 팔레트',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '팔레트 닫기',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(CupertinoIcons.xmark, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 22),
            AspectRatio(
              aspectRatio: 1.55,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  void select(Offset position) => _change(
                    _hsv
                        .withSaturation(
                          (position.dx / constraints.maxWidth).clamp(0.0, 1.0),
                        )
                        .withValue(
                          (1 - position.dy / constraints.maxHeight).clamp(
                            0.0,
                            1.0,
                          ),
                        ),
                  );
                  return Semantics(
                    label: '채도와 밝기',
                    value: _description(_hsv),
                    increasedValue: _description(
                      _hsv.withValue((_hsv.value + 0.05).clamp(0.0, 1.0)),
                    ),
                    decreasedValue: _description(
                      _hsv.withValue((_hsv.value - 0.05).clamp(0.0, 1.0)),
                    ),
                    onIncrease: () => _change(
                      _hsv.withValue((_hsv.value + 0.05).clamp(0.0, 1.0)),
                    ),
                    onDecrease: () => _change(
                      _hsv.withValue((_hsv.value - 0.05).clamp(0.0, 1.0)),
                    ),
                    child: GestureDetector(
                      key: const ValueKey('palette-surface'),
                      behavior: HitTestBehavior.opaque,
                      onPanDown: (details) => select(details.localPosition),
                      onPanUpdate: (details) => select(details.localPosition),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white,
                                    HSVColor.fromAHSV(
                                      1,
                                      _hsv.hue,
                                      1,
                                      1,
                                    ).toColor(),
                                  ],
                                ),
                              ),
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Colors.black],
                                ),
                              ),
                            ),
                            Positioned(
                              left:
                                  (_hsv.saturation * constraints.maxWidth - 12)
                                      .clamp(2.0, constraints.maxWidth - 26),
                              top:
                                  ((1 - _hsv.value) * constraints.maxHeight -
                                          12)
                                      .clamp(2.0, constraints.maxHeight - 26),
                              child: IgnorePointer(
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _color,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x60000000),
                                        blurRadius: 3,
                                      ),
                                    ],
                                  ),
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
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: const LinearGradient(
                        colors: [
                          Colors.red,
                          Colors.yellow,
                          Color(0xFF00FF00),
                          Colors.cyan,
                          Colors.blue,
                          Color(0xFFFF00FF),
                          Colors.red,
                        ],
                      ),
                    ),
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 14,
                      activeTrackColor: Colors.transparent,
                      inactiveTrackColor: Colors.transparent,
                      thumbColor: Colors.white,
                      overlayColor: Colors.transparent,
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 12,
                      ),
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 11,
                      ),
                      trackShape: const RoundedRectSliderTrackShape(),
                    ),
                    child: Slider(
                      key: const ValueKey('palette-hue'),
                      value: _hsv.hue,
                      max: 360,
                      label: '색조',
                      semanticFormatterCallback: (value) => '${value.round()}도',
                      onChanged: (value) => _change(_hsv.withHue(value)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('palette-hex'),
              controller: _hex,
              maxLength: 6,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
              ],
              onChanged: (text) {
                final value = int.tryParse(text, radix: 16);
                setState(() {
                  _invalid = false;
                  if (text.length == 6 && value != null) {
                    _hsv = HSVColor.fromColor(Color(0xFF000000 | value));
                  }
                });
              },
              decoration: InputDecoration(
                labelText: '색상 코드',
                prefixText: '# ',
                counterText: '',
                errorText: _invalid ? '6자리 색상 코드를 입력해 주세요' : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (_) => _apply(),
            ),
            const SizedBox(height: 22),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _apply,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '이 색상 사용',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
