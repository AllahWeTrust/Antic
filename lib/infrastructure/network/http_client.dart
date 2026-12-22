import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Shared HTTP client configuration.
Dio createHttpClient() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
    sendTimeout: kIsWeb ? null : const Duration(seconds: 30),
    headers: kIsWeb ? null : const {'User-Agent': 'ANTIC/0.1'},
  ),
);

