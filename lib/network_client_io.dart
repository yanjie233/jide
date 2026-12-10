import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'cloud_defaults.dart';

http.Client createNetworkClient() {
  final context = SecurityContext(withTrustedRoots: true);
  context.setTrustedCertificatesBytes(utf8.encode(bootstrapCertificate));
  final client = HttpClient(context: context)
    ..connectionTimeout = const Duration(seconds: 10);
  return IOClient(client);
}
