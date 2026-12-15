// Capsule optics and selection geometry adapted from NEORUAA/Glasmio (Apache-2.0).
// Copyright 2026 NEORUAA. See assets/licenses/Glasmio.txt for the changes.
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Clip the sampled region tightly to the control. Flutter owns the backdrop,
/// so the shader sees the real scrolling content without a View screenshot.
class AndroidPane extends StatefulWidget {
  const AndroidPane({super.key, required this.child});
  final Widget child;

  @override
  State<AndroidPane> createState() => _AndroidPaneState();
}

class _AndroidPaneState extends State<AndroidPane> {
  static Future<ui.FragmentProgram?>? _program;
  ui.FragmentShader? _lens;

  static Future<ui.FragmentProgram?> _load() async {
    try {
      return await ui.FragmentProgram.fromAsset('shaders/glasmio_lens.frag');
    } catch (error) {
      debugPrint('Glass lens unavailable: $error');
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) {
      (_program ??= _load()).then((program) {
        if (mounted && program != null) {
          setState(() => _lens = program.fragmentShader());
        }
      });
    }
  }

  @override
  void dispose() {
    _lens?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final solid = MediaQuery.highContrastOf(context);
    final density = MediaQuery.devicePixelRatioOf(context);
    final blur = ui.ImageFilter.blur(
      sigmaX: 9,
      sigmaY: 9,
      tileMode: ui.TileMode.clamp,
    );
    final shader = _lens;
    final filter = shader == null || solid
        ? blur
        : ui.ImageFilter.compose(
            outer: ui.ImageFilter.shader(
              shader..setFloat(2, density),
              filterQuality: FilterQuality.low,
            ),
            inner: blur,
          );
    const radius = BorderRadius.all(Radius.circular(64));
    final surface = Theme.of(context).colorScheme.surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            blurRadius: 18,
            offset: const Offset(0, 5),
            color: Color(dark ? 0x42000000 : 0x18203964),
          ),
          BoxShadow(
            blurRadius: 3,
            offset: const Offset(0, 1),
            color: Color(dark ? 0x30000000 : 0x14203964),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          enabled: !solid,
          filter: filter,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: Color(dark ? 0x46e6f0ff : 0xf0ffffff),
                width: 1.1,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: solid
                    ? [surface, surface]
                    : dark
                    ? const [
                        Color(0xe52a374f),
                        Color(0xd01b2536),
                        Color(0xdb202d44),
                      ]
                    : const [
                        Color(0xf0ffffff),
                        Color(0xcaffffff),
                        Color(0xdceaf2ff),
                      ],
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class AndroidGlassTabs extends StatefulWidget {
  const AndroidGlassTabs({
    super.key,
    required this.index,
    required this.select,
  });
  final int index;
  final ValueChanged<int> select;

  @override
  State<AndroidGlassTabs> createState() => _AndroidGlassTabsState();
}

class _AndroidGlassTabsState extends State<AndroidGlassTabs> {
  static const entries = [
    (Icons.checklist_rounded, '待办'),
    (Icons.bar_chart_rounded, '复盘'),
    (Icons.tune_rounded, '设置'),
  ];
  double? _drag;
  int? _pressed;

  void _cancel() => setState(() {
    _pressed = null;
    _drag = null;
  });

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme.labelMedium!
        .copyWith(fontSize: 12, height: 1.2);
    final height =
        46 + MediaQuery.textScalerOf(context).scale(12).clamp(12.0, 24.0);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SizedBox(
        width: (width - 58).clamp(240.0, 394.0),
        child: AndroidPane(
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: SizedBox(
              height: height,
              child: LayoutBuilder(
                builder: (context, box) {
                  final slot = box.maxWidth / entries.length;
                  final at = _drag ?? widget.index.toDouble();
                  final dragging = _drag != null;
                  final target = _pressed ?? at.round();
                  final animated = !reduce && !dragging;
                  final duration = Duration(milliseconds: animated ? 270 : 0);
                  final press = reduce || (_pressed == null && !dragging)
                      ? 0.0
                      : 1.0;
                  // Glasmio navigationPressScale, constrained by the outer capsule.
                  final scale =
                      1 + 6 * press / slot.clamp(1.0, double.infinity);
                  void move(double x) => setState(() {
                    _pressed = null;
                    _drag = (x / slot - 0.5).clamp(0.0, 2.0);
                  });
                  return GestureDetector(
                    key: const Key('glassTabs'),
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (e) => move(e.localPosition.dx),
                    onHorizontalDragUpdate: (e) => move(e.localPosition.dx),
                    onHorizontalDragCancel: _cancel,
                    onHorizontalDragEnd: (_) {
                      final next = _drag?.round();
                      _cancel();
                      if (next != null) widget.select(next);
                    },
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AnimatedPositioned(
                          duration: duration,
                          curve: Curves.easeOutCubic,
                          top: -press * 2,
                          bottom: -press * 2,
                          left:
                              slot * (_pressed?.toDouble() ?? at) -
                              (scale - 1) * slot / 2,
                          width: slot * scale,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(55),
                              color: scheme.primary.withValues(
                                alpha: dark ? 0.21 : 0.115,
                              ),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.09),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < entries.length; i++)
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: widget.index == i,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(54),
                                    splashFactory: NoSplash.splashFactory,
                                    highlightColor: Colors.transparent,
                                    onTapDown: (_) =>
                                        setState(() => _pressed = i),
                                    onTapCancel: () =>
                                        setState(() => _pressed = null),
                                    onTap: () {
                                      _cancel();
                                      widget.select(i);
                                    },
                                    child: _label(
                                      i,
                                      at,
                                      target,
                                      scale,
                                      scheme,
                                      text,
                                      reduce,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(
    int i,
    double at,
    int target,
    double scale,
    ColorScheme scheme,
    TextStyle text,
    bool reduce,
  ) {
    // Glasmio's navigationTabPanelScale anchors the press to the live lens.
    final distance = (at - i).abs().clamp(0.0, 1.0);
    final follow = distance * distance * (3 - 2 * distance);
    final color = target == i ? scheme.primary : scheme.onSurface;
    return AnimatedScale(
      scale: 1 + (scale - 1) * (1 - follow),
      duration: Duration(milliseconds: reduce ? 0 : 100),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(entries[i].$1, size: 23, color: color),
          const SizedBox(height: 2),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                entries[i].$2,
                style: text.copyWith(
                  color: color,
                  fontWeight: target == i ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
