import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:material_ui/material_ui.dart';

import 'android_glass.dart';

const _glass = MethodChannel('jide/glass');

/// The native host only advertises modes it registered on this engine.
enum GlassMode { classic, apple, android }

Future<GlassMode> glassMode() async {
  if (kIsWeb) return GlassMode.classic;
  final platform = defaultTargetPlatform;
  if (platform != TargetPlatform.iOS && platform != TargetPlatform.android) {
    return GlassMode.classic;
  }
  try {
    if (await _glass.invokeMethod<bool>('supported') == true) {
      return platform == TargetPlatform.iOS
          ? GlassMode.apple
          : GlassMode.android;
    }
  } on MissingPluginException {
    // Unit tests and old runners have no glass bridge.
  } on PlatformException {
    // The standard navigation bar is always usable.
  }
  return GlassMode.classic;
}

class GlassPane extends StatelessWidget {
  const GlassPane({super.key, required this.mode, required this.child});
  final GlassMode mode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (mode == GlassMode.android) return AndroidPane(child: child);
    if (mode != GlassMode.apple) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: UiKitView(
              key: ValueKey(dark),
              viewType: 'jide/glass/pane',
              hitTestBehavior: PlatformViewHitTestBehavior.transparent,
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: {'dark': dark},
            ),
          ),
        ),
        Material(type: MaterialType.transparency, child: child),
      ],
    );
  }
}

class AppleTabs extends StatefulWidget {
  const AppleTabs({super.key, required this.index, required this.select});
  final int index;
  final ValueChanged<int> select;

  @override
  State<AppleTabs> createState() => _AppleTabsState();
}

class _AppleTabsState extends State<AppleTabs> {
  static const events = MethodChannel('jide/glass/tabs/events');

  @override
  void initState() {
    super.initState();
    events.setMethodCallHandler((call) async {
      final target = call.arguments;
      if (mounted &&
          call.method == 'select' &&
          target is int &&
          target >= 0 &&
          target < 3 &&
          ModalRoute.isCurrentOf(context) == true) {
        widget.select(target);
      }
    });
  }

  @override
  void dispose() {
    events.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // UIKit manages selection and the transition. Pass the current tab again
    // when the keyboard closes or a brightness change replaces the view.
    return UiKitView(
      key: ValueKey(dark),
      viewType: 'jide/glass/tabs',
      creationParams: {'index': widget.index, 'dark': dark},
      creationParamsCodec: const StandardMessageCodec(),
    );
  }
}
