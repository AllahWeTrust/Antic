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
    if (!isWeb && !isRemoteWorkspace) {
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

    final String? proxySegment;
    if (kind == ProviderKind.comfyUi || uri.port == 8188) {
      proxySegment = '/api/v1/proxy/comfyui';
    } else if (kind == ProviderKind.anticManagedRuntime || uri.port == 18420) {
      proxySegment = '/api/v1/proxy/diffusers';
    } else if (kind == ProviderKind.ollama || uri.port == 11434) {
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
    if (isRemoteWorkspace && workspace.location.trim().isNotEmpty) {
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
  }) {
    final resolved = resolveUrl(
      provider.endpointUrl,
      kind: provider.kind,
      workspace: workspace,
      authToken: authToken,
      isWeb: isWeb,
      webBaseOrigin: webBaseOrigin,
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
