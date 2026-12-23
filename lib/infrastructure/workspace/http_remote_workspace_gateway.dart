import 'package:dio/dio.dart';

import '../../domain/workspace/remote_workspace_gateway.dart';
import '../../domain/workspace/server_address.dart';

/// HTTP implementation of the ANTIC Workspace API (v1).
///
/// Endpoints (relative to the server base URL):
/// * `GET  /api/v1/workspaces`                    – list accessible workspaces
/// * `GET  /api/v1/provisioning/status`           – verify provisioning auth
/// * `POST /api/v1/workspaces`                    – create new workspace
/// * `POST /api/v1/invitations/{code}/resolve`    – authorize via invitation
///
/// Every success requires a well-formed ANTIC response; nothing is ever faked.
class HttpRemoteWorkspaceGateway implements RemoteWorkspaceGateway {
  HttpRemoteWorkspaceGateway(this._dio, {this.cloudEndpoint});

  final Dio _dio;

  /// Managed ANTIC Cloud endpoint, `null` until ANTIC Cloud hosting is live.
  final Uri? cloudEndpoint;

  static const int supportedApiVersion = 1;

  static Uri _apiUri(Uri endpoint, String apiPath) {
    final cleanPrefix = endpoint.path.replaceAll(RegExp(r'/+$'), '');
    return Uri(
      scheme: endpoint.scheme,
      userInfo: endpoint.userInfo,
      host: endpoint.host,
      port: endpoint.hasPort ? endpoint.port : null,
      path: '$cleanPrefix$apiPath',
    );
  }

  @override
  Future<List<RemoteWorkspaceInfo>> listAccessibleWorkspaces(
    Uri endpoint, {
    String? credential,
  }) async {
    try {
      final response = await _dio.getUri<Object?>(
        _apiUri(endpoint, '/api/v1/workspaces'),
        options: _options(credential),
      );
      return _parseWorkspaceList(endpoint, response.data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<RemoteWorkspaceInfo>> resolveInvitation(
    String invitation, {
    String? accessToken,
  }) async {
    final parsed = parseInvitation(invitation, cloudEndpoint: cloudEndpoint);
    try {
      final response = await _dio.postUri<Object?>(
        _apiUri(
          parsed.endpoint,
          '/api/v1/invitations/${Uri.encodeComponent(parsed.code)}/resolve',
        ),
        options: _options(accessToken),
      );
      return _parseWorkspaceList(parsed.endpoint, response.data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<RemoteWorkspaceInfo> createWorkspace(
    Uri endpoint, {
    required String name,
    String? description,
    required String apiKey,
    String? region,
  }) async {
    try {
      // 1. Authenticate and verify workspace provisioning is authorized.
      final authCheck = await _dio.getUri<Object?>(
        _apiUri(endpoint, '/api/v1/provisioning/status'),
        options: _options(apiKey),
      );
      _verifyProvisioningAuthorized(authCheck.data);

      // 2. Submit workspace creation request inside the existing server.
      final created = await _dio.postUri<Object?>(
        _apiUri(endpoint, '/api/v1/workspaces'),
        data: {
          'name': name,
          'description': ?description,
          'region': ?region,
        },
        options: _options(apiKey),
      );
      return _parseSingleWorkspace(endpoint, created.data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  Options _options(String? token) => Options(
    headers: {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    },
    responseType: ResponseType.json,
  );

  void _verifyProvisioningAuthorized(Object? data) {
    if (data is! Map || data['service'] != 'antic') {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.incompatible,
        'The server responded, but it is not an ANTIC server.',
      );
    }
    if (data['provisioningAuthorized'] != true) {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.forbidden,
        'This credential is not authorized to create workspaces on this server.',
      );
    }
  }

  RemoteWorkspaceInfo _parseSingleWorkspace(Uri endpoint, Object? data) {
    final version = _validateEnvelope(data);
    final ws = (data as Map)['workspace'];
    if (ws is! Map || ws['id'] is! String || ws['name'] is! String) {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.incompatible,
        'The server returned an invalid workspace description.',
      );
    }
    return RemoteWorkspaceInfo(
      id: ws['id'] as String,
      name: ws['name'] as String,
      description: ws['description'] as String?,
      endpoint: endpoint,
      apiVersion: version,
    );
  }

  List<RemoteWorkspaceInfo> _parseWorkspaceList(Uri endpoint, Object? data) {
    final version = _validateEnvelope(data);
    final map = data as Map;
    final rawList = map['workspaces'];
    if (rawList is List) {
      return rawList
          .whereType<Map>()
          .where((w) => w['id'] is String && w['name'] is String)
          .map(
            (w) => RemoteWorkspaceInfo(
              id: w['id'] as String,
              name: w['name'] as String,
              description: w['description'] as String?,
              endpoint: endpoint,
              apiVersion: version,
            ),
          )
          .toList(growable: false);
    }
    if (map['workspace'] is Map) {
      return [_parseSingleWorkspace(endpoint, data)];
    }
    throw const RemoteWorkspaceException(
      RemoteFailureKind.incompatible,
      'The server returned an invalid workspace list.',
    );
  }

  int _validateEnvelope(Object? data) {
    if (data is! Map || data['service'] != 'antic') {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.incompatible,
        'The server responded, but it is not an ANTIC workspace server.',
      );
    }
    final version = data['apiVersion'];
    if (version is! int || version > supportedApiVersion) {
      throw RemoteWorkspaceException(
        RemoteFailureKind.incompatible,
        'Unsupported ANTIC API version: $version.',
      );
    }
    return version;
  }

  RemoteWorkspaceException _mapError(DioException e) {
    final status = e.response?.statusCode;
    if (status == 401) {
      return const RemoteWorkspaceException(
        RemoteFailureKind.unauthorized,
        'Authentication failed. Check your API token or credential.',
      );
    }
    if (status == 403) {
      return const RemoteWorkspaceException(
        RemoteFailureKind.forbidden,
        'Permission denied for this operation.',
      );
    }
    if (status == 404) {
      return const RemoteWorkspaceException(
        RemoteFailureKind.notFound,
        'No ANTIC workspace API found at this address.',
      );
    }
    if (status != null) {
      return RemoteWorkspaceException(
        RemoteFailureKind.unreachable,
        'The server returned an error ($status).',
      );
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => const RemoteWorkspaceException(
        RemoteFailureKind.unreachable,
        'The server did not respond in time.',
      ),
      DioExceptionType.badCertificate => const RemoteWorkspaceException(
        RemoteFailureKind.unreachable,
        'The server certificate is not trusted.',
      ),
      _ => const RemoteWorkspaceException(
        RemoteFailureKind.unreachable,
        'Could not reach the server. Check the address and your network.',
      ),
    };
  }
}

/// A parsed workspace invitation.
class ParsedInvitation {
  const ParsedInvitation(this.endpoint, this.code);

  final Uri endpoint;
  final String code;
}

/// Accepts `https://host/invite/<code>`, `https://host/join/<code>`,
/// `antic://join?server=<url>&code=<code>`, or a bare code (requires
/// [cloudEndpoint]).
ParsedInvitation parseInvitation(String input, {Uri? cloudEndpoint}) {
  final raw = input.trim();
  if (raw.isEmpty) {
    throw const RemoteWorkspaceException(
      RemoteFailureKind.invalidAddress,
      'Enter an invitation URL or code.',
    );
  }
  final uri = Uri.tryParse(raw);
  if (uri != null && uri.scheme == 'antic') {
    final server = uri.queryParameters['server'];
    final code = uri.queryParameters['code'];
    if (server == null || code == null || code.isEmpty) {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.invalidAddress,
        'This invitation link is incomplete.',
      );
    }
    return ParsedInvitation(parseServerAddress(server), code);
  }
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final idx = segments.indexWhere((s) => s == 'invite' || s == 'join');
    if (idx < 0 || idx + 1 >= segments.length) {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.invalidAddress,
        'Unrecognized invitation URL. Expected …/invite/<code>.',
      );
    }
    final base = Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: segments.take(idx).map((s) => '/$s').join(),
    );
    return ParsedInvitation(base, segments[idx + 1]);
  }
  if (!RegExp(r'^[A-Za-z0-9_-]{4,128}$').hasMatch(raw)) {
    throw const RemoteWorkspaceException(
      RemoteFailureKind.invalidAddress,
      'Enter a valid invitation URL or code.',
    );
  }
  if (cloudEndpoint == null) {
    throw const RemoteWorkspaceException(
      RemoteFailureKind.unavailable,
      'ANTIC Cloud is not available yet. Include the server URL in your '
      'invitation link.',
    );
  }
  return ParsedInvitation(cloudEndpoint, raw);
}

/// Returns true if [input] looks like an invitation link rather than a plain
/// server base URL.
bool looksLikeInvitationUrl(String input) {
  final raw = input.trim();
  if (raw.startsWith('antic://')) return true;
  final uri = Uri.tryParse(raw);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
    return false;
  }
  return uri.pathSegments.any((s) => s == 'invite' || s == 'join');
}
