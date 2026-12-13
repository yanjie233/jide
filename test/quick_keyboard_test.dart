import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jide/domain.dart';
import 'package:jide/main.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('键盘弹出后快录文字和保存按钮可见且能提交', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final store = TaskStore();
    await store.load();
    store.settings.swipeTutorialSeen = true;
    await tester.pumpWidget(JideApp(store: store));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('quickInput'));
    await tester.tap(input);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.enterText(input, '明天9点买早餐\n带上购物袋');
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(input).dy, lessThanOrEqualTo(524));
    expect(
      tester.getBottomLeft(find.byKey(const Key('quickSave'))).dy,
      lessThanOrEqualTo(524),
    );
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('明天9点买早餐\n带上购物袋'), findsOneWidget);
    await tester.tap(find.byKey(const Key('quickSave')));
    await tester.pumpAndSettle();
    expect(store.pending, hasLength(1));
    expect(store.pending.single.title, contains('买早餐'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
