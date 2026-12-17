import 'package:dio/dio.dart';

/// Shared HTTP client configuration.
Dio createHttpClient() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 30),
    sendTimeout: const Duration(seconds: 30),
    headers: {'User-Agent': 'ANTIC/0.1'},
  ),
);

