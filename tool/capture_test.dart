import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/main.dart';
import 'package:jide/domain.dart';
import 'package:jide/live_preview.dart';
import 'package:jide/cloud_controller.dart';
import 'package:jide/connection_page.dart';

void main() {
  testWidgets('capture verified screens', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      final chinese = FontLoader('Roboto')
        ..addFont(
          File('/usr/share/fonts/truetype/wqy/wqy-microhei.ttc')
              .readAsBytes()
              .then((b) => ByteData.sublistView(b)),
        );
      await chinese.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          File(
            '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then((b) => ByteData.sublistView(b)),
        );
      await icons.load();
    });
    // Screenshot tooling uses the same isolated storage as the widget tests.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final store = TaskStore();
    await store.load();
    store.settings.swipeTutorialSeen = true;
    store.addQuick('明天下午3点去南门拿顺丰快递 紧急 #南门顺丰');
    store.addQuick('30分钟后整理本周项目资料 重要 #电脑旁');
    store.addQuick('今天18点买牛奶 一般');
    final cloud = CloudController(store);
    addTearDown(cloud.dispose);
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: JideApp(store: store, cloud: cloud),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('/root/projects/jide/artifacts/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('tasks');
    await tester.tap(find.byTooltip('详细录入'));
    await tester.pumpAndSettle();
    await capture('editor');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('复盘').last);
    await tester.pumpAndSettle();
    await capture('review');
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await capture('settings');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          home: ConnectionPage(store: store, cloud: cloud),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await capture('cloud-settings');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(home: LivePreview(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    await capture('live');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
