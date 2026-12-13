import 'package:flutter_test/flutter_test.dart';
import 'package:jide/cloud_defaults.dart';

void main() {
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
