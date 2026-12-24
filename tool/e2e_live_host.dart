import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:antic/application/server/workspace_bundle_service.dart';
import 'package:antic/server/antic_http_server.dart';

/// Pure-Dart live E2E Host + Cross-Origin Remote Web harness for Playwright.
///
/// Spins up:
/// 1. Mock streaming Ollama server (strictly rejects requests that leak
///    `Origin`, `X-Antic-Token`, or `Authorization` so proxy stripping is proven).
/// 2. Real [AnticServer] serving freshly built `dist/web` on `hostPort` with
///    pre-seeded admin credentials, 2 workspaces ("Alpha Host WS", "Beta Host WS"),
///    live snapshot store, WebSocket broadcasts, and a real PNG on disk for
///    `/api/v1/fs/file`.
/// 3. Second static HTTP server serving `dist/web` on `remoteWebPort`
///    (different origin — simulates https://antic-three.vercel.app talking
///    cross-origin to the Windows Host server).
/// 4. Local control API on `controlPort` so Playwright can trigger live
///    Host-side mutations and inspect Host state for real-time bidirectional sync.
Future<void> main(List<String> args) async {
  final webDir = Directory('dist/web');
  if (!await webDir.exists()) {
    stderr.writeln('ERROR: dist/web does not exist. Build web first.');
    exit(2);
  }

  final tempDir = await Directory.systemTemp.createTemp('antic_pw_e2e_');
  final samplePng = File('${tempDir.path}${Platform.pathSeparator}sample_gen.png');
  final pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  );
  await samplePng.writeAsBytes(pngBytes);

  const wsAlphaId = 'ws-alpha-e2e';
  const wsBetaId = 'ws-beta-e2e';
  const token = 'antic_pw_e2e_token_999';
  final nowIso = DateTime.now().toUtc().toIso8601String();

  final snapshots = <String, Map<String, dynamic>>{
    wsAlphaId: {
      'workspaceId': wsAlphaId,
      'agents': [
        {
          'id': 'ag-abdullah',
          'workspaceId': wsAlphaId,
          'parentId': null,
          'name': 'Abdullah',
          'description': 'Root Orchestrator',
          'iconKey': 'sparkles',
          'type': 'rootOrchestrator',
          'status': 'idle',
          'posX': null,
          'posY': null,
          'isSample': false,
          'createdAt': nowIso,
          'updatedAt': nowIso,
        },
      ],
      'relationships': <Map<String, dynamic>>[],
      'agentResources': {
        'ag-abdullah': {
          'soul': {
            'agentId': 'ag-abdullah',
            'purpose': 'Orchestrate ANTIC workspaces cleanly',
            'personality': 'Direct and reliable',
            'systemInstructions': '',
            'behavioralPrinciples': '',
            'constraints': '',
            'identityNotes': '',
          },
          'brain': {
            'agentId': 'ag-abdullah',
            'provider': 'Ollama (127.0.0.1)',
            'modelName': 'qwen3.5:4b',
            'fallbackModel': '',
            'primaryModelId': 'mod-qwen',
            'fallbackModelId': null,
            'reasoningMode': 'Medium',
            'planningBehavior': 'Adaptive',
            'taskDecomposition': 'Automatic',
            'contextManagement': 'Adaptive',
            'decisionStrategy': 'Adaptive',
            'responseStyle': 'Match Soul',
            'errorHandling': 'Retry + Fallback',
            'delegationStrategy': 'Ask before delegating',
            'temperature': 0.4,
            'topP': 1.0,
            'maxTokens': 4096,
            'toolCallingEnabled': true,
            'memoryRetrievalMode': 'Recent + Relevant',
            'memoryRetentionPolicy': 'Unlimited',
            'scheduleMode': 'Manual',
            'scheduleExpression': '',
            'isLocalModel': false,
            'apiCredentialRef': '',
          },
          'permissions': {
            'agentId': 'ag-abdullah',
            'canDelegate': true,
            'canCommunicate': true,
            'readWorkspaceFiles': true,
            'writeWorkspaceFiles': false,
            'executeTools': true,
            'invokeMcp': true,
            'accessNetwork': false,
            'allowManualExecution': true,
            'allowScheduledExecution': false,
            'allowEventExecution': false,
            'allowInboundInvocation': true,
            'allowToolWrite': false,
            'allowToolDelete': false,
            'allowToolShell': false,
            'allowToolWeb': false,
            'requireConfirmationForHighRisk': true,
          },
          'memories': [
            {
              'id': 'mem-1',
              'agentId': 'ag-abdullah',
              'title': 'Owner',
              'content': 'Youssef',
              'category': 'identity',
              'tier': 'longTerm',
              'source': 'Explicit',
              'createdAt': nowIso,
            },
          ],
          'conversations': [
            {
              'id': 'conv-alpha-1',
              'agentId': 'ag-abdullah',
              'title': 'Alpha Live Chat',
              'channel': 'human',
              'peerAgentId': null,
              'updatedAt': nowIso,
              'messages': [
                {
                  'id': 'msg-alpha-1',
                  'conversationId': 'conv-alpha-1',
                  'role': 'user',
                  'content': 'Initial host prompt',
                  'createdAt': nowIso,
                },
                {
                  'id': 'msg-alpha-2',
                  'conversationId': 'conv-alpha-1',
                  'role': 'assistant',
                  'content': 'Initial host reply',
                  'createdAt': nowIso,
                },
              ],
            },
          ],
          'skills': [
            {
              'id': 'sk-1',
              'agentId': 'ag-abdullah',
              'name': 'System Audit',
              'description': 'Audits all subsystems',
              'enabled': true,
            },
          ],
          'tools': [
            {
              'id': 'tl-1',
              'agentId': 'ag-abdullah',
              'name': 'read_file',
              'description': 'Reads workspace files',
              'enabled': true,
              'permissionLevel': 'read',
            },
          ],
          'mcpServers': [
            {
              'id': 'mcp-1',
              'agentId': 'ag-abdullah',
              'name': 'Local MCP',
              'endpoint': 'http://127.0.0.1:9000',
              'status': 'connected',
              'toolsSummary': '3 tools',
            },
          ],
          'knowledgeFiles': [
            {
              'id': 'kf-1',
              'agentId': 'ag-abdullah',
              'name': 'architecture.md',
              'sourceType': 'markdown',
              'sizeLabel': '12 KB',
              'indexed': true,
              'filePath': '',
              'contentExcerpt': '',
            },
          ],
          'executionLogs': <Map<String, dynamic>>[],
        },
      },
      'providers': [
        {
          'id': 'prov-ollama',
          'workspaceId': wsAlphaId,
          'kind': 'ollama',
          'name': 'Ollama (127.0.0.1)',
          'endpointUrl': 'http://127.0.0.1:11434',
          'apiKey': '',
          'isConnected': true,
        },
      ],
      'models': [
        {
          'id': 'mod-qwen',
          'workspaceId': wsAlphaId,
          'name': 'qwen3.5:4b',
          'modelIdentifier': 'qwen3.5:4b',
          'category': 'endpointExposed',
          'source': 'ollamaLibrary',
          'format': 'gguf',
          'providerConnectionId': 'prov-ollama',
          'inferenceStatus': 'ready',
          'createdAt': nowIso,
        },
      ],
      'playgroundConversations': [
        {
          'id': 'pg-alpha-1',
          'workspaceId': wsAlphaId,
          'modelId': 'mod-qwen',
          'title': 'Image Gallery Check',
          'updatedAt': nowIso,
          'messages': [
            {
              'id': 'pgm-alpha-1',
              'conversationId': 'pg-alpha-1',
              'role': 'user',
              'content': 'Generate emerald tile',
              'attachments': <Map<String, dynamic>>[],
              'createdAt': nowIso,
            },
            {
              'id': 'pgm-alpha-2',
              'conversationId': 'pg-alpha-1',
              'role': 'assistant',
              'content': 'Here is your generated image.',
              'attachments': [
                {
                  'id': 'att-1',
                  'name': 'sample_gen.png',
                  'path': samplePng.path,
                  'kind': 'image',
                  'mimeType': 'image/png',
                  'sizeBytes': pngBytes.length,
                },
              ],
              'createdAt': nowIso,
            },
          ],
        },
      ],
      'generatedMedia': <Map<String, dynamic>>[],
      'studioPrefs': {
        'sidebar_dock': 'right',
        'agent_triggers_ag-abdullah': jsonEncode([
          {
            'id': 'trig-1',
            'agentId': 'ag-abdullah',
            'name': 'Webhook Ping',
            'kind': 'webhook',
            'enabled': true,
            'config': {'path': '/hook/ping'},
            'createdAt': nowIso,
          },
        ]),
      },
      'speechConnections': <Map<String, dynamic>>[],
    },
    wsBetaId: {
      'workspaceId': wsBetaId,
      'agents': [
        {
          'id': 'ag-beta',
          'workspaceId': wsBetaId,
          'parentId': null,
          'name': 'Beta Agent',
          'description': 'Second workspace orchestrator',
          'iconKey': 'cpu',
          'type': 'rootOrchestrator',
          'status': 'idle',
          'isSample': false,
          'createdAt': nowIso,
          'updatedAt': nowIso,
        },
      ],
      'relationships': <Map<String, dynamic>>[],
      'agentResources': <String, dynamic>{},
      'providers': <Map<String, dynamic>>[],
      'models': <Map<String, dynamic>>[],
      'playgroundConversations': <Map<String, dynamic>>[],
      'generatedMedia': <Map<String, dynamic>>[],
      'studioPrefs': <String, dynamic>{},
      'speechConnections': <Map<String, dynamic>>[],
    },
  };

  // 1. Mock Ollama server (strictly enforces stripped Origin & auth headers!)
  var ollamaCalls = 0;
  final mockOllama = await HttpServer.bind('127.0.0.1', 0);
  unawaited(() async {
    await for (final req in mockOllama) {
      if (req.headers.value('origin') != null ||
          req.headers.value('x-antic-token') != null ||
          req.headers.value('authorization') != null) {
        req.response.statusCode = HttpStatus.forbidden;
        req.response.write('Forbidden leaked header');
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/api/tags') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'models': [
            {'name': 'qwen3.5:4b', 'size': 2500000000},
          ],
        }));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/api/version') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'version': '0.6.0-mock'}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/api/chat') {
        ollamaCalls++;
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType =
            ContentType('application', 'x-ndjson', charset: 'utf-8');
        req.response.write(
          '${jsonEncode({'message': {'role': 'assistant', 'content': 'All good, Sahbi! '}, 'done': false})}\n',
        );
        await req.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        req.response.write(
          '${jsonEncode({'message': {'role': 'assistant', 'content': 'Proxy verified (#$ollamaCalls).'}, 'done': true})}\n',
        );
        await req.response.close();
        continue;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    }
  }());

  // 2. Real Host AnticServer (owner synced identically to Desktop Local Server)
  const adminSalt = 'e2e_test_salt_1234';
  final hostWorkspaces = <Map<String, dynamic>>[
    {
      'id': wsAlphaId,
      'name': 'Alpha Host WS',
      'description': 'Primary host workspace',
      'deployment': 'local',
      'location': tempDir.path,
      'createdAt': nowIso,
    },
    {
      'id': wsBetaId,
      'name': 'Beta Host WS',
      'description': 'Secondary host workspace',
      'deployment': 'local',
      'location': tempDir.path,
      'createdAt': nowIso,
    },
  ];
  final hostPrefs = <String, String>{
    'profile_name': 'Youssef',
    'theme_mode': 'dark',
  };
  var hostRuntimeStatus = 'installed_stopped';
  var hostRuntimeAutoUpdate = true;
  var hostRuntimeExtraMemGb = 0.0;
  Map<String, dynamic> runtimePayload() => {
    'runtimeId': 'antic-diffusers-v1',
    'version': '1.0.0',
    'status': hostRuntimeStatus,
    'statusLabel': hostRuntimeStatus == 'running_healthy'
        ? 'Running (Healthy)'
        : 'Installed (Stopped)',
    'backend': 'cuda124',
    'installPath': 'C:\\ANTIC\\runtime',
    'endpointUrl': 'http://127.0.0.1:18420',
    'activeEndpointUrl': hostRuntimeStatus == 'running_healthy'
        ? 'http://127.0.0.1:18420'
        : 'http://127.0.0.1:18420',
    'remoteWorkerUrl': '',
    'installedPackages': {
      'diffusers': '0.43.0',
      'transformers': '5.27.1',
      'torch': '2.6.0+cu124',
      'accelerate': '1.16.0',
    },
    'versionPreferences': {
      'diffusersVersion': 'latest',
      'transformersVersion': 'latest',
      'torchVersion': 'latest',
      'autoUpdate': hostRuntimeAutoUpdate,
    },
    'hardwareScale': {
      'extraMemoryGb': hostRuntimeExtraMemGb,
      'vramOverrideGb': 0.0,
      'ramBudgetPercent': 85,
    },
    'hardwareProfile': {
      'osName': 'windows',
      'osVersion': 'Windows 11',
      'cpuArch': 'x86_64',
      'cpuCores': 16,
      'totalRamMb': 32768,
      'availableRamMb': 16384,
      'availableDiskBytes': 120 * 1024 * 1024 * 1024,
      'gpus': [
        {
          'name': 'NVIDIA RTX 4070',
          'vendor': 'nvidia',
          'vramMb': 12288,
          'driverVersion': '566.14',
          'maxCudaVersion': '12.6',
        },
      ],
      'detectedAt': nowIso,
      'notes': <String>[],
    },
    'logs': ['[host] Managed runtime initialized'],
    'canManage': true,
  };
  late final AnticServer hostServer;
  hostServer = AnticServer(
    host: '127.0.0.1',
    port: 0,
    dataDir: tempDir,
    webDir: webDir,
    accessToken: token,
    syncedOwnerRecord: {
      'name': 'Youssef',
      'email': 'youssef@antic.local',
      'salt': adminSalt,
      'passwordHash': AnticServer.hashPassword('AnticPassword123!', adminSalt),
    },
    ollamaHost: 'http://127.0.0.1:${mockOllama.port}',
    onGetRuntimeStatus: () async => runtimePayload(),
    onRunRuntimeAction: (action, params) async {
      if (action == 'start' || action == 'install') {
        hostRuntimeStatus = 'running_healthy';
      } else if (action == 'stop') {
        hostRuntimeStatus = 'installed_stopped';
      } else if (action == 'set_version_prefs') {
        final p = params['preferences'];
        if (p is Map && p.containsKey('autoUpdate')) {
          hostRuntimeAutoUpdate = p['autoUpdate'] == true;
        }
      } else if (action == 'set_hardware_scale') {
        final s = params['hardwareScale'];
        if (s is Map && s['extraMemoryGb'] is num) {
          hostRuntimeExtraMemGb = (s['extraMemoryGb'] as num).toDouble();
        }
      }
      hostServer.broadcastRuntimeChanged();
      return runtimePayload();
    },
    onListWorkspaces: () async => [
      for (final w in hostWorkspaces) Map<String, dynamic>.from(w),
    ],
    onCreateWorkspace: ({required String name, String? description}) async {
      final newId = 'ws-web-${DateTime.now().millisecondsSinceEpoch}';
      final created = {
        'id': newId,
        'name': name,
        'description': description,
        'deployment': 'local',
        'location': '${tempDir.path}${Platform.pathSeparator}$newId',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      };
      hostWorkspaces.insert(0, created);
      snapshots[created['id'] as String] = {
        'workspaceId': created['id'],
        'agents': <Map<String, dynamic>>[],
        'relationships': <Map<String, dynamic>>[],
        'agentResources': <String, dynamic>{},
        'providers': <Map<String, dynamic>>[],
        'models': <Map<String, dynamic>>[],
        'playgroundConversations': <Map<String, dynamic>>[],
        'generatedMedia': <Map<String, dynamic>>[],
        'studioPrefs': <String, dynamic>{},
        'speechConnections': <Map<String, dynamic>>[],
      };
      return created;
    },
    onOpenWorkspaceFolder: (folderPath) async {
      String norm(String raw) =>
          raw.trim().replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '').toLowerCase();
      final target = norm(folderPath);
      for (final w in hostWorkspaces) {
        if (norm(w['location']?.toString() ?? '') == target) {
          return Map<String, dynamic>.from(w);
        }
      }
      final created = {
        'id': 'ws-folder-${DateTime.now().millisecondsSinceEpoch}',
        'name': folderPath.split(RegExp(r'[/\\]')).last,
        'deployment': 'local',
        'location': folderPath,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      };
      hostWorkspaces.insert(0, created);
      return created;
    },
    onImportWorkspaceBundle: ({
      required String name,
      String? description,
      required Map<String, dynamic> snapshot,
      Map<String, String> filesBase64 = const {},
    }) async {
      final id = 'ws-imported-${DateTime.now().millisecondsSinceEpoch}';
      final created = {
        'id': id,
        'name': name,
        'description': description,
        'deployment': 'local',
        'location': tempDir.path,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      };
      hostWorkspaces.insert(0, created);
      snapshots[id] = WorkspaceBundleHelper.rewriteSnapshotWorkspaceId(
        snapshot,
        id,
        newWorkspaceName: name,
        newWorkspaceDescription: description,
      );
      return created;
    },
    onUpdateWorkspace: (id, {required String name, String? description}) async {
      final idx = hostWorkspaces.indexWhere((w) => w['id'] == id);
      if (idx < 0) return null;
      hostWorkspaces[idx]['name'] = name;
      hostWorkspaces[idx]['description'] = description;
      return Map<String, dynamic>.from(hostWorkspaces[idx]);
    },
    onDeleteWorkspace: (id, {bool deleteLocalFiles = false}) async {
      final before = hostWorkspaces.length;
      hostWorkspaces.removeWhere((w) => w['id'] == id);
      return hostWorkspaces.length != before;
    },
    onGetHostPrefs: () async => Map<String, String>.from(hostPrefs),
    onSaveHostPrefs: (incoming) async {
      hostPrefs.addAll(incoming);
      return Map<String, String>.from(hostPrefs);
    },
    onExportWorkspaceSync: (id) async =>
        jsonDecode(jsonEncode(snapshots[id] ?? {'workspaceId': id}))
            as Map<String, dynamic>,
    onImportWorkspaceSync: (id, snap) async {
      snapshots[id] =
          jsonDecode(jsonEncode(snap)) as Map<String, dynamic>;
    },
  );
  await hostServer.start();

  // 3. Cross-Origin Static Web server (simulates https://antic-three.vercel.app)
  final remoteWeb = await HttpServer.bind('127.0.0.1', 0);
  unawaited(() async {
    await for (final req in remoteWeb) {
      unawaited(() async {
        try {
          final rel = req.uri.path.replaceFirst(RegExp(r'^/+'), '');
          var f = File(
            '${webDir.path}${Platform.pathSeparator}${rel.isEmpty ? 'index.html' : rel.replaceAll('/', Platform.pathSeparator)}',
          );
          if (!await f.exists() || await FileSystemEntity.isDirectory(f.path)) {
            f = File('${webDir.path}${Platform.pathSeparator}index.html');
          }
          final lower = f.path.toLowerCase();
          if (lower.endsWith('.html')) {
            req.response.headers.contentType = ContentType.html;
          } else if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
            req.response.headers.contentType =
                ContentType('application', 'javascript', charset: 'utf-8');
          } else if (lower.endsWith('.wasm')) {
            req.response.headers.contentType = ContentType('application', 'wasm');
          } else if (lower.endsWith('.json')) {
            req.response.headers.contentType = ContentType.json;
          } else if (lower.endsWith('.png')) {
            req.response.headers.contentType = ContentType('image', 'png');
          } else if (lower.endsWith('.css')) {
            req.response.headers.contentType =
                ContentType('text', 'css', charset: 'utf-8');
          }
          req.response.headers.contentLength = await f.length();
          await f.openRead().pipe(req.response);
        } catch (_) {
          try {
            await req.response.close();
          } catch (_) {}
        }
      }());
    }
  }());

  // 4. Control API so Playwright can trigger live Host mutations & inspect Host state
  final ctrlServer = await HttpServer.bind('127.0.0.1', 0);
  unawaited(() async {
    await for (final req in ctrlServer) {
      final alpha = snapshots[wsAlphaId]!;
      final resMap = (alpha['agentResources'] as Map)['ag-abdullah'] as Map;
      final convs = (resMap['conversations'] as List).cast<Map>();
      final msgs = (convs.first['messages'] as List);
      final prefs = alpha['studioPrefs'] as Map;
      final agents = (alpha['agents'] as List).cast<Map>();

      if (req.uri.path == '/host/start-chat' && req.method == 'POST') {
        msgs.add({
          'id': 'msg-host-live-user',
          'conversationId': 'conv-alpha-1',
          'role': 'user',
          'content': 'Live prompt sent from Windows Desktop!',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        prefs['agent_active_conv_ag-abdullah'] = 'conv-alpha-1|$nowMs';
        agents.first['status'] = 'active';
        hostServer.broadcastWorkspaceChanged(wsAlphaId, reason: 'host_chat_start');
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true, 'startedAtMs': nowMs}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/stream-thinking' && req.method == 'POST') {
        hostServer.broadcastWorkspaceStreamDelta(wsAlphaId, {
          'workspaceId': wsAlphaId,
          'agentId': 'ag-abdullah',
          'conversationId': 'conv-alpha-1',
          'reasoning': 'Live thinking trace streamed from Host',
          'text': '',
          'startedAtMs': DateTime.now().millisecondsSinceEpoch - 4000,
          'done': false,
        });
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/stream-delta' && req.method == 'POST') {
        hostServer.broadcastWorkspaceStreamDelta(wsAlphaId, {
          'workspaceId': wsAlphaId,
          'agentId': 'ag-abdullah',
          'conversationId': 'conv-alpha-1',
          'reasoning': 'Live thinking trace streamed from Host',
          'text': 'Streaming live tokens...',
          'startedAtMs': DateTime.now().millisecondsSinceEpoch - 5000,
          'done': false,
        });
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/finish-chat' && req.method == 'POST') {
        hostServer.broadcastWorkspaceStreamDelta(wsAlphaId, {
          'workspaceId': wsAlphaId,
          'agentId': 'ag-abdullah',
          'conversationId': 'conv-alpha-1',
          'reasoning': '',
          'text': '',
          'startedAtMs': DateTime.now().millisecondsSinceEpoch,
          'done': true,
        });
        msgs.add({
          'id': 'msg-host-live-reply',
          'conversationId': 'conv-alpha-1',
          'role': 'assistant',
          'content':
              '<think>PRIVATE_THOUGHT_DO_NOT_COPY</think>\nLive reply synced from Windows Desktop!',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        prefs['agent_active_conv_ag-abdullah'] = '';
        agents.first['status'] = 'idle';
        hostServer.broadcastWorkspaceChanged(wsAlphaId, reason: 'host_chat_done');
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/update-soul' && req.method == 'POST') {
        final soul = resMap['soul'] as Map;
        soul['purpose'] = 'LIVE_SYNCED_SOUL_PURPOSE_999';
        hostServer.broadcastWorkspaceChanged(wsAlphaId, reason: 'host_soul_update');
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/seed-long-chat' && req.method == 'POST') {
        msgs.insert(0, {
          'id': 'msg-scroll-top',
          'conversationId': 'conv-alpha-1',
          'role': 'user',
          'content': 'SCROLL_TOP_ANCHOR_MARKER',
          'createdAt': DateTime(2026, 1, 1).toUtc().toIso8601String(),
        });
        for (var i = 0; i < 14; i++) {
          msgs.add({
            'id': 'msg-scroll-pad-$i',
            'conversationId': 'conv-alpha-1',
            'role': i.isEven ? 'user' : 'assistant',
            'content':
                'Long filler paragraph $i.\n\nLine A of message $i.\n\nLine B of message $i.\n\nLine C of message $i.',
            'createdAt': DateTime.now().toUtc().toIso8601String(),
          });
        }
        msgs.add({
          'id': 'msg-scroll-bottom',
          'conversationId': 'conv-alpha-1',
          'role': 'assistant',
          'content': 'SCROLL_BOTTOM_ANCHOR_MARKER',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        hostServer.broadcastWorkspaceChanged(wsAlphaId, reason: 'host_long_chat');
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/update-speech' && req.method == 'POST') {
        final rawBody = await utf8.decoder.bind(req).join();
        final body = rawBody.trim().isEmpty
            ? <String, dynamic>{}
            : (jsonDecode(rawBody) as Map<String, dynamic>);
        final nextSpeed = (body['ttsSpeed'] as num?)?.toDouble() ?? 1.5;
        snapshots[wsAlphaId]!['speechSettings'] = {
          'workspaceId': wsAlphaId,
          'defaultTtsConnectionId': 'os-native-$wsAlphaId',
          'defaultSttConnectionId': 'os-native-$wsAlphaId',
          'ttsVoiceId': 'Microsoft Zira Desktop',
          'ttsLanguage': 'en-US',
          'ttsSpeed': nextSpeed,
          'ttsPitch': 1.0,
          'ttsVolume': 1.0,
          'sttLanguage': 'en',
          'sttAutoDetect': true,
          'sttMicrophoneId': '',
          'autoSpeakResponses': false,
          'continuousVoiceMode': false,
        };
        hostServer.broadcastWorkspaceChanged(wsAlphaId, reason: 'host_speech_update');
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/update-prefs' && req.method == 'POST') {
        final rawBody = await utf8.decoder.bind(req).join();
        final body = rawBody.trim().isEmpty
            ? <String, dynamic>{}
            : (jsonDecode(rawBody) as Map<String, dynamic>);
        for (final e in body.entries) {
          hostPrefs[e.key] = e.value.toString();
        }
        hostServer.broadcastHostPrefsChanged(Map<String, String>.from(hostPrefs));
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true, 'prefs': hostPrefs}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/add-workspace' && req.method == 'POST') {
        hostWorkspaces.insert(0, {
          'id': 'ws-gamma-host',
          'name': 'Gamma Host WS',
          'description': 'Added live from Desktop Host',
          'deployment': 'local',
          'location': tempDir.path,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        hostServer.broadcastHostWorkspacesChanged();
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/delete-gamma' && req.method == 'POST') {
        hostWorkspaces.removeWhere((w) => w['id'] == 'ws-gamma-host');
        hostServer.broadcastHostWorkspacesChanged();
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/update-runtime' && req.method == 'POST') {
        final rawBody = await utf8.decoder.bind(req).join();
        final body = rawBody.trim().isEmpty
            ? <String, dynamic>{}
            : (jsonDecode(rawBody) as Map<String, dynamic>);
        if (body['status'] is String) {
          hostRuntimeStatus = body['status'] as String;
        }
        if (body['autoUpdate'] is bool) {
          hostRuntimeAutoUpdate = body['autoUpdate'] as bool;
        }
        hostServer.broadcastRuntimeChanged();
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true, 'runtime': runtimePayload()}));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/host/state' && req.method == 'GET') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'ollamaCalls': ollamaCalls,
          'messages': msgs,
          'playgroundConversations': snapshots[wsAlphaId]!['playgroundConversations'],
          'speechSettings': snapshots[wsAlphaId]!['speechSettings'],
          'hostPrefs': hostPrefs,
          'workspaces': hostWorkspaces,
          'runtime': runtimePayload(),
        }));
        await req.response.close();
        continue;
      }
      if (req.uri.path == '/shutdown' && req.method == 'POST') {
        req.response.write('bye');
        await req.response.close();
        await hostServer.stop();
        await mockOllama.close(force: true);
        await remoteWeb.close(force: true);
        await ctrlServer.close(force: true);
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
        exit(0);
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    }
  }());

  stdout.writeln(jsonEncode({
    'ready': true,
    'hostUrl': 'http://127.0.0.1:${hostServer.boundPort}',
    'remoteWebUrl': 'http://127.0.0.1:${remoteWeb.port}',
    'controlUrl': 'http://127.0.0.1:${ctrlServer.port}',
    'accessToken': token,
    'adminEmail': 'youssef@antic.local',
    'adminPassword': 'AnticPassword123!',
    'wsAlphaId': wsAlphaId,
    'wsBetaId': wsBetaId,
    'samplePngPath': samplePng.path,
  }));
}
