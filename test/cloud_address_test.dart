import 'package:flutter_test/flutter_test.dart';
import 'package:jide/cloud_defaults.dart';

void main() {
  test('内置服务地址跟随本次IPv6变化且不改自定义站点', () {
    expect(
      defaultCloudServer,
      'https://[2409:8a55:860:4f11:3e15:c2ff:fec2:ba]:44111',
    );
    expect(
      resolveCloudServer(
        'https://[2409:8a55:867:1671:3e15:c2ff:fec2:ba]:44111',
      ),
      defaultCloudServer,
    );
    expect(
      resolveCloudServer('https://custom.example:44111'),
      'https://custom.example:44111',
    );
  });

  test('only the known bootstrap service address follows its IPv6 change', () {
    expect(
      resolveCloudServer(
        'https://[2409:8a55:864:d9d1:3e15:c2ff:fec2:ba]:44111',
      ),
      defaultCloudServer,
    );
    expect(
      resolveCloudServer('https://custom.example:44111'),
      'https://custom.example:44111',
    );
    expect(
      resolveCloudServer(
        'https://[2409:8a55:864:d9d1:3e15:c2ff:fec2:ba]:44112',
      ),
      'https://[2409:8a55:864:d9d1:3e15:c2ff:fec2:ba]:44112',
    );
  });
}
