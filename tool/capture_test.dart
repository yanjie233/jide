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
import 'package:jide/island_page.dart';

void main() {
  testWidgets('capture verified screens', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      final font = await File('/usr/share/fonts/truetype/wqy/wqy-microhei.ttc')
          .readAsBytes();
      // Use the normal Android text family for the test renderer, which has no
      // system font fallback. The actual app uses the phone's own font stack.
      final chinese = FontLoader('Roboto')
        ..addFont(Future.value(ByteData.sublistView(font)));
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
        final out = Directory(
          Platform.environment['JIDE_CAPTURE_DIR'] ?? 'artifacts',
        );
        await out.create(recursive: true);
        await File('${out.path}/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    // Let transient startup messages expire before comparing light and dark UI.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await capture('tasks');
    await tester.tap(find.byType(Dismissible).first);
    await tester.pumpAndSettle();
    await capture('details');
    await tester.tap(find.byTooltip('关闭详情'));
    await tester.pumpAndSettle();
    store.settings.theme = '深色';
    await store.persist();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await capture('night');
    store.settings.theme = '浅色';
    await store.persist();
    await tester.pumpAndSettle();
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
          debugShowCheckedModeBanner: false,
          theme: makeTheme(Brightness.light),
          home: ConnectionPage(store: store, cloud: cloud),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await capture('cloud-settings');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: makeTheme(Brightness.light),
          home: LivePreview(store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await capture('live');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: makeTheme(Brightness.light),
          home: IslandPage(store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await capture('island');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
