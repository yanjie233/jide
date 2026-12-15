import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

// Keep platform trust and hostname verification, with a bounded connection wait.
http.Client createNetworkClient() =>
    IOClient(HttpClient()..connectionTimeout = const Duration(seconds: 10));
