import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../domain/agent/agent.dart';

class McpDiscoveryResult {
  const McpDiscoveryResult({
    required this.connected,
    this.tools = const [],
    this.resources = const [],
    this.prompts = const [],
    this.error,
    this.logs = const [],
  });

  final bool connected;
  final List<Map<String, dynamic>> tools;
  final List<Map<String, dynamic>> resources;
  final List<Map<String, dynamic>> prompts;
  final String? error;
  final List<String> logs;
}

/// Real MCP (Model Context Protocol) JSON-RPC 2.0 client supporting:
/// - **Streamable HTTP** (`POST` JSON-RPC `initialize`, `tools/list`,
///   `resources/list`, `prompts/list`)
/// - **stdio** (spawns local server process, writes JSON-RPC lines to stdin,
///   reads JSON-RPC responses from stdout with strict timeout)
///
/// Never marks a server as connected unless `initialize` succeeds.
typedef McpHttpTargetResolver = Future<({String url, Map<String, String> headers})> Function(
  String rawUrl,
);

class McpClientService {
  McpClientService(this._dio, {this.targetResolver});

  final Dio _dio;
  final McpHttpTargetResolver? targetResolver;

  Future<(String url, Map<String, String> headers)> _prepareHttpTarget(
    AgentMcpServer server,
  ) async {
    var url = server.endpoint.trim();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json, text/event-stream',
      if (server.authHeader.trim().isNotEmpty)
        'Authorization': server.authHeader.trim().startsWith('Bearer ')
            ? server.authHeader.trim()
            : 'Bearer ${server.authHeader.trim()}',
    };
    if (targetResolver != null && url.isNotEmpty) {
      final resolved = await targetResolver!(url);
      url = resolved.url;
      headers.addAll(resolved.headers);
    }
    return (url, headers);
  }

  Future<String> callTool({
    required AgentMcpServer server,
    required String toolName,
    required Map<String, dynamic> arguments,
  }) async {
    if (server.transport == 'stdio') {
      if (kIsWeb) {
        throw Exception('stdio MCP transport is only available on desktop.');
      }
      final cmd = server.endpoint.trim();
      List<String> args = const [];
      Map<String, String> env = const {};
      try {
        final decodedArgs = jsonDecode(server.argsJson);
        if (decodedArgs is List) {
          args = decodedArgs.map((e) => e.toString()).toList(growable: false);
        }
        final decodedEnv = jsonDecode(server.envJson);
        if (decodedEnv is Map) {
          env = decodedEnv.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
      } catch (_) {}
      Process? proc;
      StreamSubscription<String>? sub;
      try {
        proc = await Process.start(cmd, args, environment: env);
        unawaited(proc.stderr.drain<void>());
        final pending = <int, Completer<Map<String, dynamic>>>{};
        sub = proc.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
              try {
                final map = jsonDecode(line) as Map<String, dynamic>;
                final id = (map['id'] as num?)?.toInt();
                if (id != null && pending.containsKey(id)) {
                  pending.remove(id)!.complete(map);
                }
              } catch (_) {}
            });
        var stdinChain = Future<void>.value();
        Future<Map<String, dynamic>> rpc(
          int id,
          String method,
          Map<String, dynamic> params,
        ) async {
          final c = Completer<Map<String, dynamic>>();
          pending[id] = c;
          final line = jsonEncode({
            'jsonrpc': '2.0',
            'id': id,
            'method': method,
            'params': params,
          });
          final writeOp = stdinChain.then((_) async {
            proc!.stdin.writeln(line);
            await proc.stdin.flush();
          });
          stdinChain = writeOp.catchError((_) {});
          await writeOp;
          final res = await c.future.timeout(const Duration(seconds: 20));
          if (res['error'] != null) {
            throw Exception('MCP $method error: ${res['error']}');
          }
          return (res['result'] as Map<String, dynamic>?) ?? const {};
        }

        await rpc(1, 'initialize', {
          'protocolVersion': '2024-11-05',
          'capabilities': {},
          'clientInfo': {'name': 'ANTIC', 'version': '1.0.0'},
        });
        final result = await rpc(2, 'tools/call', {
          'name': toolName,
          'arguments': arguments,
        });
        return jsonEncode(result);
      } finally {
        await sub?.cancel();
        proc?.kill();
      }
    }

    final (url, headers) = await _prepareHttpTarget(server);
    if (url.isEmpty) {
      throw Exception('MCP HTTP endpoint URL is empty.');
    }
    Future<Map<String, dynamic>> rpc(
      int id,
      String method,
      Map<String, dynamic> params,
    ) async {
      final res = await _dio.post<dynamic>(
        url,
        data: {'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params},
        options: Options(
          headers: headers,
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final sid = res.headers.value('mcp-session-id');
      if (sid != null && sid.isNotEmpty) {
        headers['Mcp-Session-Id'] = sid;
      }
      final data = res.data;
      if (data is Map<String, dynamic>) {
        if (data['error'] != null) {
          throw Exception('MCP $method error: ${data['error']}');
        }
        return (data['result'] as Map<String, dynamic>?) ?? const {};
      }
      if (data is String) {
        for (final line in data.split('\n')) {
          final t = line.trim();
          if (t.startsWith('data:')) {
            final payload = t.substring(5).trim();
            if (payload.isEmpty) continue;
            dynamic decoded;
            try {
              decoded = jsonDecode(payload);
            } catch (_) {
              continue;
            }
            if (decoded is Map<String, dynamic>) {
              if (decoded['error'] != null) {
                throw Exception('MCP $method error: ${decoded['error']}');
              }
              if (decoded['result'] is Map) {
                return Map<String, dynamic>.from(decoded['result'] as Map);
              }
            }
          }
        }
      }
      throw Exception('Unexpected MCP response for $method.');
    }

    await rpc(1, 'initialize', {
      'protocolVersion': '2024-11-05',
      'capabilities': {},
      'clientInfo': {'name': 'ANTIC', 'version': '1.0.0'},
    });
    final result = await rpc(2, 'tools/call', {
      'name': toolName,
      'arguments': arguments,
    });
    return jsonEncode(result);
  }

  Future<McpDiscoveryResult> connectAndDiscover(AgentMcpServer server) async {
    if (server.transport == 'stdio') {
      return _discoverStdio(server);
    }
    return _discoverStreamableHttp(server);
  }

  Future<McpDiscoveryResult> _discoverStreamableHttp(
    AgentMcpServer server,
  ) async {
    final (url, headers) = await _prepareHttpTarget(server);
    if (url.isEmpty) {
      return const McpDiscoveryResult(
        connected: false,
        error: 'Enter an MCP HTTP endpoint URL.',
      );
    }
    final logs = <String>[];

    Future<Map<String, dynamic>> rpc(
      int id,
      String method, [
      Map<String, dynamic> params = const {},
    ]) async {
      final res = await _dio.post<dynamic>(
        url,
        data: {'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params},
        options: Options(
          headers: headers,
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final sid = res.headers.value('mcp-session-id');
      if (sid != null && sid.isNotEmpty) {
        headers['Mcp-Session-Id'] = sid;
      }
      final data = res.data;
      if (data is Map<String, dynamic>) {
        if (data['error'] != null) {
          throw Exception('MCP $method error: ${data['error']}');
        }
        return (data['result'] as Map<String, dynamic>?) ?? const {};
      }
      if (data is String) {
        // Parse SSE-wrapped JSON-RPC response if server returns text/event-stream.
        for (final line in data.split('\n')) {
          final t = line.trim();
          if (t.startsWith('data:')) {
            final payload = t.substring(5).trim();
            if (payload.isEmpty) continue;
            dynamic decoded;
            try {
              decoded = jsonDecode(payload);
            } catch (_) {
              continue;
            }
            if (decoded is Map<String, dynamic>) {
              if (decoded['error'] != null) {
                throw Exception('MCP $method error: ${decoded['error']}');
              }
              if (decoded['result'] is Map) {
                return Map<String, dynamic>.from(decoded['result'] as Map);
              }
            }
          }
        }
      }
      throw Exception('Unexpected MCP response for $method.');
    }

    try {
      logs.add('POST $url → initialize');
      await rpc(1, 'initialize', {
        'protocolVersion': '2024-11-05',
        'capabilities': {},
        'clientInfo': {'name': 'ANTIC', 'version': '1.0.0'},
      });
      logs.add('initialize OK');

      final tools = <Map<String, dynamic>>[];
      try {
        final r = await rpc(2, 'tools/list');
        for (final t in (r['tools'] as List<dynamic>? ?? const [])) {
          if (t is Map<String, dynamic>) tools.add(t);
        }
        logs.add('tools/list → ${tools.length} tool(s)');
      } catch (e) {
        logs.add('tools/list unsupported or failed: $e');
      }

      final resources = <Map<String, dynamic>>[];
      try {
        final r = await rpc(3, 'resources/list');
        for (final res in (r['resources'] as List<dynamic>? ?? const [])) {
          if (res is Map<String, dynamic>) resources.add(res);
        }
        logs.add('resources/list → ${resources.length} resource(s)');
      } catch (e) {
        logs.add('resources/list unsupported: $e');
      }

      final prompts = <Map<String, dynamic>>[];
      try {
        final r = await rpc(4, 'prompts/list');
        for (final p in (r['prompts'] as List<dynamic>? ?? const [])) {
          if (p is Map<String, dynamic>) prompts.add(p);
        }
        logs.add('prompts/list → ${prompts.length} prompt(s)');
      } catch (e) {
        logs.add('prompts/list unsupported: $e');
      }

      return McpDiscoveryResult(
        connected: true,
        tools: tools,
        resources: resources,
        prompts: prompts,
        logs: logs,
      );
    } on DioException catch (e) {
      final msg = e.response?.statusCode != null
          ? 'HTTP ${e.response?.statusCode}: ${e.response?.statusMessage ?? e.message}'
          : 'Unable to reach MCP server at $url (${e.type.name}).';
      logs.add('ERROR: $msg');
      return McpDiscoveryResult(connected: false, error: msg, logs: logs);
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      logs.add('ERROR: $msg');
      return McpDiscoveryResult(connected: false, error: msg, logs: logs);
    }
  }

  Future<McpDiscoveryResult> _discoverStdio(AgentMcpServer server) async {
    if (kIsWeb) {
      return const McpDiscoveryResult(
        connected: false,
        error: 'stdio MCP transport is only available on desktop platforms.',
      );
    }
    final cmd = server.endpoint.trim();
    if (cmd.isEmpty) {
      return const McpDiscoveryResult(
        connected: false,
        error: 'Enter an executable command for stdio MCP transport.',
      );
    }
    final logs = <String>[];
    List<String> args = const [];
    Map<String, String> env = const {};
    try {
      final decodedArgs = jsonDecode(server.argsJson);
      if (decodedArgs is List) {
        args = decodedArgs.map((e) => e.toString()).toList(growable: false);
      }
      final decodedEnv = jsonDecode(server.envJson);
      if (decodedEnv is Map) {
        env = decodedEnv.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}

    Process? proc;
    StreamSubscription<String>? sub;
    try {
      logs.add('Spawning stdio MCP process: $cmd ${args.join(' ')}');
      proc = await Process.start(cmd, args, environment: env);
      unawaited(proc.stderr.drain<void>());
      final pending = <int, Completer<Map<String, dynamic>>>{};
      sub = proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
            try {
              final map = jsonDecode(line) as Map<String, dynamic>;
              final id = (map['id'] as num?)?.toInt();
              if (id != null && pending.containsKey(id)) {
                pending.remove(id)!.complete(map);
              }
            } catch (_) {}
          });

      var stdinChain = Future<void>.value();
      Future<Map<String, dynamic>> rpc(
        int id,
        String method, [
        Map<String, dynamic> params = const {},
      ]) async {
        final c = Completer<Map<String, dynamic>>();
        pending[id] = c;
        final line = jsonEncode({
          'jsonrpc': '2.0',
          'id': id,
          'method': method,
          'params': params,
        });
        final writeOp = stdinChain.then((_) async {
          proc!.stdin.writeln(line);
          await proc.stdin.flush();
        });
        stdinChain = writeOp.catchError((_) {});
        await writeOp;
        final res = await c.future.timeout(const Duration(seconds: 6));
        if (res['error'] != null) {
          throw Exception('MCP $method error: ${res['error']}');
        }
        return (res['result'] as Map<String, dynamic>?) ?? const {};
      }

      await rpc(1, 'initialize', {
        'protocolVersion': '2024-11-05',
        'capabilities': {},
        'clientInfo': {'name': 'ANTIC', 'version': '1.0.0'},
      });
      logs.add('stdio initialize OK');

      final tools = <Map<String, dynamic>>[];
      try {
        final r = await rpc(2, 'tools/list');
        for (final t in (r['tools'] as List<dynamic>? ?? const [])) {
          if (t is Map<String, dynamic>) tools.add(t);
        }
      } catch (_) {}

      final resources = <Map<String, dynamic>>[];
      try {
        final r = await rpc(3, 'resources/list');
        for (final res in (r['resources'] as List<dynamic>? ?? const [])) {
          if (res is Map<String, dynamic>) resources.add(res);
        }
      } catch (_) {}

      final prompts = <Map<String, dynamic>>[];
      try {
        final r = await rpc(4, 'prompts/list');
        for (final p in (r['prompts'] as List<dynamic>? ?? const [])) {
          if (p is Map<String, dynamic>) prompts.add(p);
        }
      } catch (_) {}

      return McpDiscoveryResult(
        connected: true,
        tools: tools,
        resources: resources,
        prompts: prompts,
        logs: logs,
      );
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      logs.add('ERROR: $msg');
      return McpDiscoveryResult(connected: false, error: msg, logs: logs);
    } finally {
      await sub?.cancel();
      proc?.kill();
    }
  }
}
