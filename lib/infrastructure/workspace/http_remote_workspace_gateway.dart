import 'package:dio/dio.dart';

import '../../domain/workspace/remote_workspace_gateway.dart';
import '../../domain/workspace/server_address.dart';

/// HTTP implementation of the ANTIC Workspace API (v1).
///
/// Endpoints (relative to the server base URL):
/// * `GET  /api/v1/workspace`                    – describe / verify
/// * `POST /api/v1/workspaces`                   – provision
/// * `POST /api/v1/invitations/{code}/accept`    – join
///
/// Every success requires a well-formed ANTIC response; anything else is
/// reported as a failure. No connection is ever faked.
class HttpRemoteWorkspaceGateway implements RemoteWorkspaceGateway {
  HttpRemoteWorkspaceGateway(this._dio, {this.cloudEndpoint});

  final Dio _dio;

  /// Default ANTIC Cloud endpoint for bare invitation codes. `null` until a
  /// hosted service exists.
  final Uri? cloudEndpoint;

  static const int supportedApiVersion = 1;

  @override
  Future<RemoteWorkspaceInfo> verify(Uri endpoint, {String? accessToken}) =>
      _request(
        endpoint,
        () => _dio.getUri<Object?>(
          endpoint.resolve('${endpoint.path}/api/v1/workspace'),
          options: _options(accessToken),
        ),
      );

  @override
  Future<RemoteWorkspaceInfo> createWorkspace(
    Uri endpoint, {
    required String name,
    String? description,
    String? accessToken,
  }) => _request(
    endpoint,
    () => _dio.postUri<Object?>(
      endpoint.resolve('${endpoint.path}/api/v1/workspaces'),
      data: {'name': name, 'description': ?description},
      options: _options(accessToken),
    ),
  );

  @override
  Future<RemoteWorkspaceInfo> acceptInvitation(
    String invitation, {
    String? accessToken,
  }) {
    final parsed = parseInvitation(invitation, cloudEndpoint: cloudEndpoint);
    return _request(
      parsed.endpoint,
      () => _dio.postUri<Object?>(
        parsed.endpoint.resolve(
          '${parsed.endpoint.path}/api/v1/invitations/'
          '${Uri.encodeComponent(parsed.code)}/accept',
        ),
        options: _options(accessToken),
      ),
    );
  }

  Options _options(String? token) => Options(
    headers: {
      'Accept': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    },
    responseType: ResponseType.json,
  );

  Future<RemoteWorkspaceInfo> _request(
    Uri endpoint,
    Future<Response<Object?>> Function() send,
  ) async {
    try {
      final response = await send();
      return _parse(endpoint, response.data);
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  RemoteWorkspaceInfo _parse(Uri endpoint, Object? data) {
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
    final ws = data['workspace'];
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

  RemoteWorkspaceException _mapError(DioException e) {
    final status = e.response?.statusCode;
    if (status == 401 || status == 403) {
      return const RemoteWorkspaceException(
        RemoteFailureKind.unauthorized,
        'Authentication required. Provide a valid access token.',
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
      'Enter an invitation code or URL.',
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
      'Enter a valid invitation code or URL.',
    );
  }
  if (cloudEndpoint == null) {
    throw const RemoteWorkspaceException(
      RemoteFailureKind.unavailable,
      'ANTIC Cloud is not available yet. Paste the full invitation URL '
      'that includes the server address.',
    );
  }
  return ParsedInvitation(cloudEndpoint, raw);
}

