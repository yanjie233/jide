import 'package:flutter_test/flutter_test.dart';
import 'package:jide/cloud_defaults.dart';

void main() {
  test('公开发行版不预设云端服务', () {
    expect(defaultCloudServer, isEmpty);
    expect(resolveCloudServer(''), isEmpty);
  });

  test('保留用户配置的 HTTPS 站点，不自动改写目标', () {
    for (final address in [
      'https://cloud.example.com',
      'https://cloud.example.com:44111',
      'https://[2001:db8::1]:44111',
    ]) {
      expect(resolveCloudServer(address), address);
    }
  });
}
