import 'remote_workspace_gateway.dart';

/// Normalizes user-entered server addresses.
///
/// Accepts `https://host`, `http://10.0.0.5:8080`, or bare `host[:port]`.
/// Bare private/loopback hosts default to `http`, everything else to `https`.
Uri parseServerAddress(String input) {
  var raw = input.trim();
  if (raw.isEmpty) {
    throw const RemoteWorkspaceException(
      RemoteFailureKind.invalidAddress,
      'Enter a server address.',
    );
  }
  if (!raw.contains('://')) {
    final host = raw.split(RegExp('[:/]')).first;
    raw = '${_isPrivateHost(host) ? 'http' : 'https'}://$raw';
  }
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.host.isEmpty ||
      !(uri.scheme == 'http' || uri.scheme == 'https')) {
    throw const RemoteWorkspaceException(
      RemoteFailureKind.invalidAddress,
      'Enter a valid http(s) server address.',
    );
  }
  // Drop trailing slashes, query and fragment.
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}

/// Display form of a server address (no scheme for https).
String displayServerAddress(Uri uri) {
  final hostPort = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  final base = '$hostPort${uri.path}';
  return uri.scheme == 'https' ? base : '${uri.scheme}://$base';
}

bool _isPrivateHost(String host) {
  if (host == 'localhost') return true;
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((e) => e == null)) return false;
  final a = parts[0]!, b = parts[1]!;
  return a == 10 ||
      a == 127 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31);
}

