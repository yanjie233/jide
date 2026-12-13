import 'package:flutter_test/flutter_test.dart';
import 'package:jide/domain.dart';

void main() {
  test('旧版默认的重要任务过滤升级为全待办汇总', () {
    final upgraded = Settings.fromJson({'islandRule': '仅紧急和重要'});
    expect(upgraded.islandRule, '所有待办');
    expect(upgraded.toJson()['islandSummaryVersion'], 1);
  });

  test('新安装默认汇总全部待办且默认给AI60秒，保留用户显式偏好', () {
    final defaults = Settings.fromJson({});
    expect(defaults.islandRule, '所有待办');
    expect(defaults.aiTimeoutSeconds, 60);
    final custom = Settings.fromJson({
      'islandRule': '仅紧急和重要',
      'aiTimeoutSeconds': 7,
      'islandSummaryVersion': 1,
    });
    expect(custom.islandRule, '仅紧急和重要');
    expect(custom.aiTimeoutSeconds, 7);
  });
}
