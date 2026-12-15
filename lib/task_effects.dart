import 'package:material_ui/material_ui.dart';

class CancellationEffect extends StatefulWidget {
  final bool active;
  final Widget child;
  final VoidCallback? onFinished;
  const CancellationEffect({
    super.key,
    required this.active,
    required this.child,
    this.onFinished,
  });
  @override
  State<CancellationEffect> createState() => _CancellationEffectState();
}

class _CancellationEffectState extends State<CancellationEffect>
    with SingleTickerProviderStateMixin {
  late final controller =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 850),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onFinished?.call();
      });
  @override
  void didUpdateWidget(CancellationEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) controller.forward();
    if (!widget.active && oldWidget.active) controller.reset();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final strike = (controller.value / .55).clamp(0.0, 1.0);
      final disappear = Curves.easeInOut.transform(
        ((controller.value - .55) / .45).clamp(0.0, 1.0),
      );
      return ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1 - disappear,
          child: Opacity(
            opacity: 1 - disappear,
            child: IgnorePointer(
              ignoring: widget.active,
              child: Stack(
                children: [
                  widget.child,
                  if (widget.active)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _StrikePainter(
                            strike,
                            Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _StrikePainter extends CustomPainter {
  final double progress;
  final Color color;
  _StrikePainter(this.progress, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(28, size.height / 2),
      Offset(28 + (size.width - 56) * progress, size.height / 2),
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.progress != progress || old.color != color;
}

Future<bool?> showSwipeTutorial(BuildContext context) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (ctx) => AlertDialog(
    scrollable: true,
    icon: Container(
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Theme.of(ctx).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        Icons.swipe_right_alt_rounded,
        size: 44,
        color: Theme.of(ctx).colorScheme.primary,
      ),
    ),
    title: const Text('向右滑到底，完成一件事'),
    content: const Text('也可以点开任务，在详情里选择完成。误操作时，3 秒内点「撤销」就能恢复。'),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(ctx, true),
        child: const Text('知道了'),
      ),
    ],
  ),
);
