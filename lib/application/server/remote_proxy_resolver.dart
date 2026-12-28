import 'package:flutter/foundation.dart';

import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../app_prefs_provider.dart';

class ResolvedProxyEndpoint {
  const ResolvedProxyEndpoint({
    required this.endpointUrl,
    required this.headers,
    required this.proxied,
  });

  final String endpointUrl;
  final Map<String, String> headers;
  final bool proxied;
}

/// Transparently rewrites host-local inference endpoints (`127.0.0.1`,
/// `localhost`, `::1`, `0.0.0.0`) through the connected ANTIC server's
/// authenticated `/api/v1/proxy/{ollama,comfyui,diffusers}` endpoints whenever
/// running on Flutter Web or against a remote/self-hosted workspace.
///
/// Direct cloud APIs (OpenAI, Anthropic, Gemini, OpenRouter, custom remote
/// URLs) and local Desktop workspaces are returned untouched.
abstract final class RemoteProxyResolver {
  static const runtimeExecPrefPrefix = 'ws_runtime_exec_target_';
  static const customRemoteOriginPrefPrefix = 'ws_custom_remote_origin_';
  static const customRemoteTokenPrefPrefix = 'ws_custom_remote_token_';

  /// Returns true when [workspaceId] should run local model/media runtimes
  /// (Ollama, Managed Runtime, ComfyUI) directly on **This Device**.
  /// - Remote workspaces default to `false` (`Remote Host`).
  /// - Local workspaces default to `true` (`This Device`), returning `false`
  ///   when the user explicitly switched the workspace to `Remote Host`.
  /// - Always `false` on Flutter Web.
  static Future<bool> preferLocalDeviceRuntime({
    required AppPrefsStore prefsStore,
    required String workspaceId,
    bool isRemoteWorkspace = true,
    bool isWeb = kIsWeb,
  }) async {
    if (isWeb || workspaceId.trim().isEmpty) return false;
    final raw = (await prefsStore.read('$runtimeExecPrefPrefix$workspaceId'))
        ?.trim()
        .toLowerCase();
    if (raw == 'local_device') return true;
    if (raw == 'workspace_host') return false;
    return !isRemoteWorkspace;
  }

  /// Persists the Desktop execution target choice (`Remote Host` vs
  /// `This Device`) for a workspace's local model/media runtimes.
  static Future<void> setPreferLocalDeviceRuntime({
    required AppPrefsStore prefsStore,
    required String workspaceId,
    required bool preferLocalDevice,
  }) async {
    if (workspaceId.trim().isEmpty) return;
    await prefsStore.write(
      '$runtimeExecPrefPrefix$workspaceId',
      preferLocalDevice ? 'local_device' : 'workspace_host',
    );
  }

  /// Reads an optional custom Remote ANTIC Host configured on a Local
  /// workspace (when offloading runtimes or speech to a remote server).
  static Future<({String origin, String token})> readCustomRemoteHost({
    required AppPrefsStore prefsStore,
    required String workspaceId,
  }) async {
    if (workspaceId.trim().isEmpty) return (origin: '', token: '');
    final rawOrigin =
        (await prefsStore.read('$customRemoteOriginPrefPrefix$workspaceId'))
            ?.trim() ??
        '';
    final tok =
        (await prefsStore.read('$customRemoteTokenPrefPrefix$workspaceId'))
            ?.trim() ??
        '';
    if (rawOrigin.isEmpty) return (origin: '', token: tok);
    try {
      return (origin: parseServerAddress(rawOrigin).origin, token: tok);
    } catch (_) {
      return (origin: rawOrigin.replaceAll(RegExp(r'/+$'), ''), token: tok);
    }
  }

  /// Persists the optional Remote ANTIC Host URL & token for a Local workspace.
  static Future<void> saveCustomRemoteHost({
    required AppPrefsStore prefsStore,
    required String workspaceId,
    required String origin,
    String token = '',
  }) async {
    if (workspaceId.trim().isEmpty) return;
    final trimmed = origin.trim();
    var normalized = trimmed;
    if (trimmed.isNotEmpty) {
      try {
        normalized = parseServerAddress(trimmed).origin;
      } catch (_) {}
    }
    await prefsStore.write(
      '$customRemoteOriginPrefPrefix$workspaceId',
      normalized,
    );
    await prefsStore.write(
      '$customRemoteTokenPrefPrefix$workspaceId',
      token.trim(),
    );
  }

  static bool isLoopbackHost(String host) {
    final h = host.trim().toLowerCase();
    return h == '127.0.0.1' ||
        h == 'localhost' ||
        h == '::1' ||
        h == '[::1]' ||
        h == '0.0.0.0';
  }

  static Future<String> resolveAuthToken({
    required AppPrefsStore prefsStore,
    required Workspace? workspace,
    required String serverOrigin,
  }) async {
    if (workspace != null) {
      final wsToken =
          (await prefsStore.read('remote_token_ws_${workspace.id}'))?.trim() ??
              '';
      if (wsToken.isNotEmpty) return wsToken;
    }
    if (serverOrigin.isNotEmpty) {
      final originToken =
          (await prefsStore.read('remote_token_$serverOrigin'))?.trim() ?? '';
      if (originToken.isNotEmpty) return originToken;
    }
    return (await prefsStore.read('local_host_access_token_v1'))?.trim() ?? '';
  }

  static ResolvedProxyEndpoint resolveUrl(
    String rawEndpointUrl, {
    ProviderKind? kind,
    Workspace? workspace,
    String authToken = '',
    bool isWeb = kIsWeb,
    String? webBaseOrigin,
    bool preferLocalDevice = false,
    String customRemoteOrigin = '',
  }) {
    final trimmed = rawEndpointUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      return const ResolvedProxyEndpoint(
        endpointUrl: '',
        headers: {},
        proxied: false,
      );
    }

    final isRemoteWorkspace =
        workspace != null &&
        (workspace.deployment == DeploymentType.custom ||
            workspace.deployment == DeploymentType.cloud);
    final hasCustomRemote =
        !isRemoteWorkspace &&
        !preferLocalDevice &&
        customRemoteOrigin.trim().isNotEmpty;
    if (!isWeb && ((!isRemoteWorkspace && !hasCustomRemote) || preferLocalDevice)) {
      return ResolvedProxyEndpoint(
        endpointUrl: trimmed,
        headers: const {},
        proxied: false,
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || !isLoopbackHost(uri.host)) {
      return ResolvedProxyEndpoint(
        endpointUrl: trimmed,
        headers: const {},
        proxied: false,
      );
    }

    // Never double-proxy a URL that is already routed through an ANTIC server
    // `/api/v1/proxy/...` endpoint (e.g. `http://127.0.0.1:8499/api/v1/proxy/ollama`).
    if (uri.path.startsWith('/api/v1/proxy/')) {
      final cleanToken = authToken.trim();
      return ResolvedProxyEndpoint(
        endpointUrl: trimmed,
        headers: {
          if (cleanToken.isNotEmpty) 'X-Antic-Token': cleanToken,
        },
        proxied: true,
      );
    }

    final String? proxySegment;
    if ((kind == ProviderKind.comfyUi && (!uri.hasPort || uri.port == 8188)) ||
        uri.port == 8188) {
      proxySegment = '/api/v1/proxy/comfyui';
    } else if ((kind == ProviderKind.anticManagedRuntime &&
            (!uri.hasPort || uri.port == 18420)) ||
        uri.port == 18420) {
      proxySegment = '/api/v1/proxy/diffusers';
    } else if ((kind == ProviderKind.ollama &&
            (!uri.hasPort || uri.port == 11434)) ||
        uri.port == 11434) {
      proxySegment = '/api/v1/proxy/ollama';
    } else if (uri.hasPort && uri.port >= 1024 && uri.port <= 65535) {
      // Any other host-local service (LM Studio :1234, llama.cpp :8080,
      // vLLM :8000, Piper/Whisper/Kokoro, local MCP, custom local endpoints)
      // routes through the connected Host server's authenticated loopback proxy.
      proxySegment = '/api/v1/proxy/local/${uri.port}';
    } else {
      proxySegment = null;
    }
    if (proxySegment == null) {
      return ResolvedProxyEndpoint(
        endpointUrl: trimmed,
        headers: const {},
        proxied: false,
      );
    }

    String serverOrigin = '';
    String rawWebOrigin = '';
    if (isWeb) {
      if (webBaseOrigin != null && webBaseOrigin.trim().isNotEmpty) {
        rawWebOrigin = webBaseOrigin.trim();
      } else if (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') {
        rawWebOrigin = Uri.base.origin;
      }
    }
    final webOrigin = rawWebOrigin.replaceAll(RegExp(r'/+$'), '');
    if (hasCustomRemote) {
      try {
        serverOrigin = parseServerAddress(customRemoteOrigin).origin;
      } catch (_) {}
    } else if (isRemoteWorkspace && workspace.location.trim().isNotEmpty) {
      try {
        final parsed = parseServerAddress(workspace.location);
        // If the browser page is served over HTTPS, never downgrade to an HTTP
        // loopback address; use the current HTTPS origin hosting the proxy.
        final isHttpLoopbackFromHttps =
            isWeb &&
            webOrigin.startsWith('https://') &&
            parsed.scheme == 'http' &&
            isLoopbackHost(parsed.host);
        if (!isHttpLoopbackFromHttps) {
          serverOrigin = parsed.origin;
        }
      } catch (_) {}
    }
    if (serverOrigin.isEmpty && isWeb) {
      if (webOrigin.startsWith('http://') || webOrigin.startsWith('https://')) {
        serverOrigin = webOrigin;
      }
    }
    if (serverOrigin.isEmpty) {
      return ResolvedProxyEndpoint(
        endpointUrl: trimmed,
        headers: const {},
        proxied: false,
      );
    }

    final suffixPath = uri.path.replaceAll(RegExp(r'/+$'), '');
    final proxiedUrl = '$serverOrigin$proxySegment$suffixPath';
    final cleanToken = authToken.trim();
    return ResolvedProxyEndpoint(
      endpointUrl: proxiedUrl,
      headers: {
        if (cleanToken.isNotEmpty) 'X-Antic-Token': cleanToken,
      },
      proxied: true,
    );
  }

  static ({
    ProviderConnection provider,
    Map<String, String> extraHeaders,
    bool proxied,
  }) resolveProvider(
    ProviderConnection provider, {
    Workspace? workspace,
    String authToken = '',
    bool isWeb = kIsWeb,
    String? webBaseOrigin,
    bool preferLocalDevice = false,
    String customRemoteOrigin = '',
  }) {
    final resolved = resolveUrl(
      provider.endpointUrl,
      kind: provider.kind,
      workspace: workspace,
      authToken: authToken,
      isWeb: isWeb,
      webBaseOrigin: webBaseOrigin,
      preferLocalDevice: preferLocalDevice,
      customRemoteOrigin: customRemoteOrigin,
    );
    if (!resolved.proxied) {
      return (provider: provider, extraHeaders: const {}, proxied: false);
    }
    return (
      provider: provider.copyWith(endpointUrl: resolved.endpointUrl),
      extraHeaders: resolved.headers,
      proxied: true,
    );
  }
}
