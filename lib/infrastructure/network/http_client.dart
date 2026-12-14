import 'package:dio/dio.dart';

/// Shared HTTP client configuration.
Dio createHttpClient() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 15),
    sendTimeout: const Duration(seconds: 15),
    headers: {'User-Agent': 'ANTIC/0.1'},
  ),
);

