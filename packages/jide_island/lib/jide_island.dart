import 'package:flutter/services.dart';

/// Native plugin registered on both foreground and WorkManager engines.
class JideIsland {
  static const channel = MethodChannel('jide/island');
  static Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? arguments,
  ]) async => Map<String, dynamic>.from(
    await channel.invokeMapMethod<String, dynamic>(method, arguments) ?? {},
  );
}
