// Simulator-only entry point. The release build uses lib/main.dart.
import 'package:jide/domain.dart';
import 'package:jide/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({
    'jide.notifications.permission.asked.v1': true,
  });
  final store = TaskStore();
  await store.load();
  store.settings.swipeTutorialSeen = true;
  for (final task in [
    '明天9点取快递 #南门',
    '周五下午3点项目复盘 重要',
    '今晚8点散步',
    '明天买牛奶',
    '交还图书',
    '带伞',
    '整理照片',
    '换电池',
  ]) {
    store.addQuick(task);
  }
  runApp(JideApp(store: store));
}
