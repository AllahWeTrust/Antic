import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../app_prefs_provider.dart';
import 'remote_proxy_resolver.dart';

/// Client helper used on Flutter Web / remote ANTIC clients to discover
/// whether the connected Host Server supports Host-side turn execution
/// (`hostExecution: true` in `/api/v1/server/info`) and submit/cancel turns
/// directly on the Host so browser network drops never interrupt local
/// Desktop inference or pollute the shared DB with client network errors.
class HostExecutionClient {
  HostExecutionClient._();

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  static final Map<String, ({DateTime at, bool supported})> _capabilityCache =
      {};

  static String resolveHostOrigin(Workspace? workspace) {
    final isRemote =
        workspace != null &&
        (workspace.deployment == DeploymentType.custom ||
            workspace.deployment == DeploymentType.cloud);
    String webOrigin = '';
    if (kIsWeb && (Uri.base.scheme == 'http' || Uri.base.scheme == 'https')) {
      webOrigin = Uri.base.origin.replaceAll(RegExp(r'/+$'), '');
    }
    if (isRemote && workspace.location.trim().isNotEmpty) {
      try {
        final parsed = parseServerAddress(workspace.location);
        final isHttpLoopbackFromHttps =
            kIsWeb &&
            webOrigin.startsWith('https://') &&
            parsed.scheme == 'http' &&
            RemoteProxyResolver.isLoopbackHost(parsed.host);
        if (!isHttpLoopbackFromHttps) {
          return parsed.origin.replaceAll(RegExp(r'/+$'), '');
        }
      } catch (_) {}
    }
    return webOrigin;
  }

  static Future<({String origin, Map<String, String> headers})?>
  resolveConnection({
    required AppPrefsStore prefsStore,
    required Workspace? workspace,
  }) async {
    final origin = resolveHostOrigin(workspace);
    if (origin.isEmpty) return null;
    final token = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: prefsStore,
      workspace: workspace,
      serverOrigin: origin,
    );
    return (
      origin: origin,
      headers: {if (token.isNotEmpty) 'X-Antic-Token': token},
    );
  }

  static Future<bool> supportsHostExecution({
    required AppPrefsStore prefsStore,
    required Workspace? workspace,
  }) async {
    if (!kIsWeb) return false;
    final conn = await resolveConnection(
      prefsStore: prefsStore,
      workspace: workspace,
    );
    if (conn == null) return false;
    final cached = _capabilityCache[conn.origin];
    if (cached != null &&
        DateTime.now().difference(cached.at).inSeconds < 30) {
      return cached.supported;
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '${conn.origin}/api/v1/server/info',
        options: Options(headers: conn.headers),
      );
      final supported = res.data?['hostExecution'] == true;
      _capabilityCache[conn.origin] = (at: DateTime.now(), supported: supported);
      return supported;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> submitPlaygroundTurn({
    required AppPrefsStore prefsStore,
    required Workspace? workspace,
    required String workspaceId,
    required Map<String, dynamic> payload,
  }) async {
    final conn = await resolveConnection(
      prefsStore: prefsStore,
      workspace: workspace,
    );
    if (conn == null) {
      throw Exception('Host origin unavailable for remote execution.');
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '${conn.origin}/api/v1/workspaces/${Uri.encodeComponent(workspaceId)}/execute-playground',
      data: payload,
      options: Options(headers: conn.headers),
    );
    return res.data ?? const <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> submitAgentTurn({
    required AppPrefsStore prefsStore,
    required Workspace? workspace,
    required String workspaceId,
    required Map<String, dynamic> payload,
  }) async {
    final conn = await resolveConnection(
      prefsStore: prefsStore,
      workspace: workspace,
    );
    if (conn == null) {
      throw Exception('Host origin unavailable for remote execution.');
    }
    final res = await _dio.post<Map<String, dynamic>>(
      '${conn.origin}/api/v1/workspaces/${Uri.encodeComponent(workspaceId)}/execute-agent',
      data: payload,
      options: Options(headers: conn.headers),
    );
    return res.data ?? const <String, dynamic>{};
  }

  static Future<void> cancelExecution({
    required AppPrefsStore prefsStore,
    required Workspace? workspace,
    required String workspaceId,
    required String kind, // 'playground' | 'agent'
    required String conversationId,
  }) async {
    final conn = await resolveConnection(
      prefsStore: prefsStore,
      workspace: workspace,
    );
    if (conn == null) return;
    try {
      await _dio.post<dynamic>(
        '${conn.origin}/api/v1/workspaces/${Uri.encodeComponent(workspaceId)}/execute-cancel',
        data: {'kind': kind, 'conversationId': conversationId},
        options: Options(headers: conn.headers),
      );
    } catch (_) {}
  }
}
