import 'dart:convert';
import 'dart:io';

import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_capabilities.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/infrastructure/media/comfyui_adapter.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_provider_gateway.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/playground/conversation_retrieval_service.dart';
import 'package:antic/infrastructure/playground/playground_tool_executor.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late AppDatabase db;
  late DriftModelRepository repo;
  late Directory tempWs;
  late ConversationRetrievalService retrieval;
  late PlaygroundToolExecutor executor;
  final gateway = ModelProviderGateway(Dio());

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftModelRepository(db);
    tempWs = await Directory.systemTemp.createTemp('antic_pg_test_');
    retrieval = ConversationRetrievalService(repo);
    executor = PlaygroundToolExecutor(
      workspaceId: 'ws-1',
      workspaceRootPath: tempWs.path,
      retrievalService: retrieval,
    );
  });

  tearDown(() async {
    executor.disposeAllProcesses();
    await db.close();
    if (await tempWs.exists()) {
      await tempWs.delete(recursive: true);
    }
  });

  group('ANTIC Agentic Model Playground & Multimodal Generation (10 Scenarios)', () {
    test('1. Raw conversation sends NO tools and preserves history', () async {
      Map<String, dynamic>? captured;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) async {
        final raw = await utf8.decoder.bind(req).join();
        captured = jsonDecode(raw) as Map<String, dynamic>;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Raw reply OK'},
                'finish_reason': 'stop',
              },
            ],
          }),
        );
        await req.response.close();
      });

      final provider = ProviderConnection(
        id: 'p-raw',
        workspaceId: 'ws-1',
        kind: ProviderKind.openaiCompatible,
        name: 'Local OpenAI',
        endpointUrl: 'http://127.0.0.1:${server.port}',
        requestTemplate: ProviderRequestTemplateKind.openaiChatCompletions,
      );

      final res = await gateway.executeInteraction(
        provider: provider,
        request: AnticInteractionRequest(
          modelIdentifier: 'gpt-4o-mini',
          messages: [
            AnticInteractionMessage.human('First turn'),
            AnticInteractionMessage.agent('First reply'),
            AnticInteractionMessage.human('Second turn'),
          ],
          stream: false,
        ),
      );

      expect(res.text, 'Raw reply OK');
      expect(captured?['tools'], isNull);
      expect((captured?['messages'] as List).length, 3);
    });

    test('2. Agentic Mode executes real OS terminal command and returns stdout + exitCode', () async {
      final rec = await executor.executeCall(
        call: const AnticToolCall(
          id: 'tc-term-1',
          name: 'run_command',
          arguments: {'command': 'echo ANTIC_TERMINAL_OK'},
        ),
        policy: const PlaygroundToolPermissionPolicy(),
      );

      expect(rec.status, ToolExecutionStatus.completed);
      expect(rec.exitCode, 0);
      expect(rec.output, contains('ANTIC_TERMINAL_OK'));
    });

    test('3. Workspace filesystem operations work and reject path traversal outside workspace', () async {
      const policy = PlaygroundToolPermissionPolicy();

      final w = await executor.executeCall(
        call: const AnticToolCall(
          id: 'fs-1',
          name: 'write_file',
          arguments: {'path': 'notes/hello.txt', 'content': 'alpha beta'},
        ),
        policy: policy,
      );
      expect(w.status, ToolExecutionStatus.completed);

      final r = await executor.executeCall(
        call: const AnticToolCall(
          id: 'fs-2',
          name: 'read_file',
          arguments: {'path': 'notes/hello.txt'},
        ),
        policy: policy,
      );
      expect(r.output, 'alpha beta');

      final e = await executor.executeCall(
        call: const AnticToolCall(
          id: 'fs-3',
          name: 'edit_file',
          arguments: {
            'path': 'notes/hello.txt',
            'target': 'beta',
            'replacement': 'gamma',
          },
        ),
        policy: policy,
      );
      expect(e.status, ToolExecutionStatus.completed);

      final s = await executor.executeCall(
        call: const AnticToolCall(
          id: 'fs-4',
          name: 'search_files',
          arguments: {'query': 'gamma'},
        ),
        policy: policy,
      );
      expect(s.output, contains('hello.txt'));

      final mv = await executor.executeCall(
        call: const AnticToolCall(
          id: 'fs-5',
          name: 'move_file',
          arguments: {'from': 'notes/hello.txt', 'to': 'notes/renamed.txt'},
        ),
        policy: policy,
      );
      expect(mv.status, ToolExecutionStatus.completed);
      expect(File(p.join(tempWs.path, 'notes', 'renamed.txt')).existsSync(), isTrue);

      // Path traversal outside workspace MUST be blocked
      final escape = await executor.executeCall(
        call: const AnticToolCall(
          id: 'fs-escape',
          name: 'read_file',
          arguments: {'path': '../../../etc/passwd'},
        ),
        policy: policy,
      );
      expect(
        escape.status,
        anyOf(ToolExecutionStatus.denied, ToolExecutionStatus.failed),
      );
      expect(escape.output, contains('outside the workspace'));
    });

    test('4. Tool approvals gate destructive commands & file deletes, and CancelToken cancels execution', () async {
      await File(p.join(tempWs.path, 'secret.txt')).writeAsString('keep');

      // Denied delete leaves file intact
      final denied = await executor.executeCall(
        call: const AnticToolCall(
          id: 'del-1',
          name: 'delete_file',
          arguments: {'path': 'secret.txt'},
        ),
        policy: const PlaygroundToolPermissionPolicy(),
        onApprovalRequired: (req) async {
          expect(req.riskLevel, ToolRiskLevel.destructive);
          return false;
        },
      );
      expect(denied.status, ToolExecutionStatus.denied);
      expect(File(p.join(tempWs.path, 'secret.txt')).existsSync(), isTrue);

      // Approved delete removes file
      final approved = await executor.executeCall(
        call: const AnticToolCall(
          id: 'del-2',
          name: 'delete_file',
          arguments: {'path': 'secret.txt'},
        ),
        policy: const PlaygroundToolPermissionPolicy(),
        onApprovalRequired: (_) async => true,
      );
      expect(approved.status, ToolExecutionStatus.completed);
      expect(File(p.join(tempWs.path, 'secret.txt')).existsSync(), isFalse);

      // Destructive shell command triggers approval
      var prompted = false;
      final blockedRm = await executor.executeCall(
        call: const AnticToolCall(
          id: 'rm-1',
          name: 'run_command',
          arguments: {'command': 'rm -rf some_dir'},
        ),
        policy: const PlaygroundToolPermissionPolicy(),
        onApprovalRequired: (req) async {
          prompted = true;
          return false;
        },
      );
      expect(prompted, isTrue);
      expect(blockedRm.status, ToolExecutionStatus.denied);

      // Pre-cancelled token aborts immediately
      final token = CancelToken()..cancel('user stop');
      final cancelled = await executor.executeCall(
        call: const AnticToolCall(
          id: 'cancel-1',
          name: 'run_command',
          arguments: {'command': 'echo nope'},
        ),
        policy: const PlaygroundToolPermissionPolicy(),
        cancelToken: token,
      );
      expect(cancelled.status, ToolExecutionStatus.cancelled);
    });

    test('5. Conversation retrieval exposes all 5 explicit recall tools', () async {
      await repo.savePlaygroundConversation(
        ModelPlaygroundConversation(
          id: 'conv-old',
          workspaceId: 'ws-1',
          modelId: 'm-1',
          title: 'Architecture Review',
          updatedAt: DateTime(2026, 1, 10),
        ),
      );
      await repo.addPlaygroundMessage(
        ModelPlaygroundMessage(
          id: 'msg-1',
          conversationId: 'conv-old',
          role: 'user',
          content: 'We decided to use ComfyUI for local video rendering.',
          createdAt: DateTime(2026, 1, 10, 12, 0),
        ),
      );

      final sConv = await retrieval.execute(
        workspaceId: 'ws-1',
        toolName: 'search_conversations',
        args: {'query': 'ComfyUI'},
      );
      expect(sConv, contains('Architecture Review'));

      final sMsg = await retrieval.execute(
        workspaceId: 'ws-1',
        toolName: 'search_messages',
        args: {'query': 'ComfyUI'},
      );
      expect(sMsg, contains('conv-old'));

      final getConv = await retrieval.execute(
        workspaceId: 'ws-1',
        toolName: 'get_conversation',
        args: {'conversation_id': 'conv-old'},
      );
      expect(getConv, contains('"messageCount":1'));

      final getMsgs = await retrieval.execute(
        workspaceId: 'ws-1',
        toolName: 'get_messages',
        args: {'conversation_id': 'conv-old'},
      );
      expect(getMsgs, contains('local video rendering'));

      final summary = await retrieval.execute(
        workspaceId: 'ws-1',
        toolName: 'get_conversation_summary',
        args: {'conversation_id': 'conv-old'},
      );
      expect(summary, contains('Architecture Review'));
    });

    test('6. PlaygroundAgenticRunner works with BOTH native tool calling AND non-native structured fallback', () async {
      await File(p.join(tempWs.path, 'fact.txt')).writeAsString('ANSWER=42');

      // A) Native tool calling model
      var nativeTurn = 0;
      final nativeServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(nativeServer.close);
      nativeServer.listen((req) async {
        nativeTurn++;
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        if (nativeTurn == 1) {
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': '',
                    'tool_calls': [
                      {
                        'id': 'call_1',
                        'type': 'function',
                        'function': {
                          'name': 'read_file',
                          'arguments': '{"path":"fact.txt"}',
                        },
                      },
                    ],
                  },
                  'finish_reason': 'tool_calls',
                },
              ],
            }),
          );
        } else {
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': 'The file says ANSWER=42.',
                  },
                  'finish_reason': 'stop',
                },
              ],
            }),
          );
        }
        await req.response.close();
      });

      final runner = PlaygroundAgenticRunner(
        gateway: gateway,
        executor: executor,
      );
      final nativeRes = await runner.run(
        provider: ProviderConnection(
          id: 'p-nat',
          workspaceId: 'ws-1',
          kind: ProviderKind.openaiCompatible,
          name: 'Native',
          endpointUrl: 'http://127.0.0.1:${nativeServer.port}',
          requestTemplate: ProviderRequestTemplateKind.openaiChatCompletions,
        ),
        baseRequest: AnticInteractionRequest(
          modelIdentifier: 'gpt-4o',
          messages: [AnticInteractionMessage.human('Read fact.txt')],
        ),
        supportsNativeTools: true,
        policy: const PlaygroundToolPermissionPolicy(),
        onTimelineUpdate: (_) {},
        onTextDelta: (_) {},
      );
      expect(nativeRes.usedStructuredFallback, isFalse);
      expect(nativeRes.toolRecords.length, 1);
      expect(nativeRes.toolRecords.first.output, 'ANSWER=42');
      expect(nativeRes.finalText, 'The file says ANSWER=42.');

      // B) Non-native model using explicit structured JSON fallback
      var fbTurn = 0;
      final fbServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(fbServer.close);
      fbServer.listen((req) async {
        fbTurn++;
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        if (fbTurn == 1) {
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content':
                        '{"tool_call":{"name":"read_file","arguments":{"path":"fact.txt"}}}',
                  },
                  'finish_reason': 'stop',
                },
              ],
            }),
          );
        } else {
          req.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': 'Fallback read: ANSWER=42.',
                  },
                  'finish_reason': 'stop',
                },
              ],
            }),
          );
        }
        await req.response.close();
      });

      final fbRes = await runner.run(
        provider: ProviderConnection(
          id: 'p-fb',
          workspaceId: 'ws-1',
          kind: ProviderKind.openaiCompatible,
          name: 'NoNativeTools',
          endpointUrl: 'http://127.0.0.1:${fbServer.port}',
          requestTemplate: ProviderRequestTemplateKind.openaiChatCompletions,
        ),
        baseRequest: AnticInteractionRequest(
          modelIdentifier: 'tinyllama',
          messages: [AnticInteractionMessage.human('Read fact.txt')],
        ),
        supportsNativeTools: false,
        policy: const PlaygroundToolPermissionPolicy(
          enableStructuredToolFallback: true,
        ),
        onTimelineUpdate: (_) {},
        onTextDelta: (_) {},
      );
      expect(fbRes.usedStructuredFallback, isTrue);
      expect(fbRes.toolRecords.length, 1);
      expect(fbRes.finalText, 'Fallback read: ANSWER=42.');
    });

    test('7. Ollama text & vision capabilities never advertise unsupported image/video generation', () {
      final ollamaText = WorkspaceModel(
        id: 'ol-1',
        workspaceId: 'ws-1',
        name: 'llama3.2:3b',
        modelIdentifier: 'llama3.2:3b',
        category: ModelCategory.endpointExposed,
        source: ModelAcquisitionSource.ollamaLibrary,
        format: ModelFormat.ollamaBlob,
        createdAt: DateTime(2026),
      );
      final ollamaVision = ollamaText.copyWith(
        name: 'llama3.2-vision:11b',
        modelIdentifier: 'llama3.2-vision:11b',
      );

      final textCaps = ModelCapabilitiesResolver.resolve(ollamaText);
      expect(textCaps.supports(ModelModalityCapability.textGeneration), isTrue);
      expect(textCaps.supportsVision, isFalse);
      expect(textCaps.supports(ModelModalityCapability.imageGeneration), isFalse);
      expect(textCaps.supports(ModelModalityCapability.textToVideo), isFalse);

      final visionCaps = ModelCapabilitiesResolver.resolve(ollamaVision);
      expect(visionCaps.supportsVision, isTrue);
      expect(visionCaps.supports(ModelModalityCapability.visionUnderstanding), isTrue);
      expect(visionCaps.supports(ModelModalityCapability.imageGeneration), isFalse);
      expect(visionCaps.supports(ModelModalityCapability.imageToVideo), isFalse);
    });

    test('8 & 9. ComfyUI adapter generates Image and Video assets and saves them into workspace storage', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? lastNode8Type;

      server.listen((req) async {
        if (req.uri.path == '/system_stats') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'system': {'os': 'windows'}}));
        } else if (req.uri.path == '/object_info/CheckpointLoaderSimple') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'CheckpointLoaderSimple': {
                'input': {
                  'required': {
                    'ckpt_name': [
                      ['sdxl_base.safetensors', 'wan2.1_video.safetensors'],
                    ],
                  },
                },
              },
            }),
          );
        } else if (req.uri.path == '/prompt') {
          final body = jsonDecode(await utf8.decoder.bind(req).join())
              as Map<String, dynamic>;
          final promptGraph = body['prompt'] as Map<String, dynamic>;
          lastNode8Type = (promptGraph['8'] as Map)['class_type']?.toString();
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'prompt_id': 'job-123'}));
        } else if (req.uri.path == '/history/job-123') {
          req.response.headers.contentType = ContentType.json;
          final isVideo = lastNode8Type == 'SaveAnimatedWEBP';
          req.response.write(
            jsonEncode({
              'job-123': {
                'status': {'status_str': 'success'},
                'outputs': {
                  '8': isVideo
                      ? {
                          'gifs': [
                            {'filename': 'clip.webp', 'subfolder': '', 'type': 'output'},
                          ],
                        }
                      : {
                          'images': [
                            {'filename': 'render.png', 'subfolder': '', 'type': 'output'},
                          ],
                        },
                },
              },
            }),
          );
        } else if (req.uri.path == '/view') {
          req.response.add([137, 80, 78, 71, 13, 10, 26, 10]);
        }
        await req.response.close();
      });

      final adapter = ComfyUiMediaAdapter(Dio());
      final endpoint = 'http://127.0.0.1:${server.port}';
      final health = await adapter.checkHealthAndCheckpoints(endpoint);
      expect(health.reachable, isTrue);
      expect(health.checkpoints, contains('sdxl_base.safetensors'));

      // 8. Image generation
      final imgItem = await adapter.generate(
        workspaceId: 'ws-1',
        workspaceRootPath: tempWs.path,
        modelId: 'sdxl_base.safetensors',
        request: MediaGenerationRequest(
          task: MediaGenerationTask.textToImage,
          endpointUrl: endpoint,
          checkpointName: 'sdxl_base.safetensors',
          prompt: 'Emerald geometric obsidian monolith',
          width: 512,
          height: 512,
        ),
      );
      expect(imgItem.isVideo, isFalse);
      expect(File(imgItem.filePath).existsSync(), isTrue);

      // 9. Video generation
      final vidItem = await adapter.generate(
        workspaceId: 'ws-1',
        workspaceRootPath: tempWs.path,
        modelId: 'wan2.1_video.safetensors',
        request: MediaGenerationRequest(
          task: MediaGenerationTask.textToVideo,
          endpointUrl: endpoint,
          checkpointName: 'wan2.1_video.safetensors',
          prompt: 'Camera panning over emerald temple',
          durationSeconds: 3,
          fps: 8,
        ),
      );
      expect(vidItem.isVideo, isTrue);
      expect(vidItem.durationSeconds, 3);
      expect(vidItem.fps, 8);
      expect(File(vidItem.filePath).existsSync(), isTrue);
    });

    test('10. Drift v12 persists conversation mode, tool events, model modalities, and generated media across reload', () async {
      await repo.saveModel(
        WorkspaceModel(
          id: 'm-comfy',
          workspaceId: 'ws-1',
          name: 'SDXL Base',
          modelIdentifier: 'sdxl_base.safetensors',
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.localImport,
          format: ModelFormat.safetensors,
          capabilitiesJson: ModelModalityCapability.encodeSet(const [
            ModelModalityCapability.imageGeneration,
            ModelModalityCapability.imageEditing,
          ]),
          createdAt: DateTime(2026),
        ),
      );
      await repo.savePlaygroundConversation(
        ModelPlaygroundConversation(
          id: 'c-ag',
          workspaceId: 'ws-1',
          modelId: 'm-comfy',
          title: 'Agentic Run',
          mode: PlaygroundMode.agentic,
          updatedAt: DateTime(2026),
        ),
      );
      await repo.addPlaygroundMessage(
        ModelPlaygroundMessage(
          id: 'pm-1',
          conversationId: 'c-ag',
          role: 'assistant',
          content: 'Ran command.',
          toolEvents: [
            PlaygroundToolExecutionRecord(
              id: 'tr-1',
              toolName: 'run_command',
              arguments: const {'command': 'echo hi'},
              output: 'hi',
              exitCode: 0,
              status: ToolExecutionStatus.completed,
              durationMs: 42,
              timestamp: DateTime(2026),
            ),
          ],
          createdAt: DateTime(2026),
        ),
      );
      await repo.saveGeneratedMedia(
        GeneratedMediaItem(
          id: 'med-1',
          workspaceId: 'ws-1',
          modelId: 'm-comfy',
          runtimeEndpoint: 'http://127.0.0.1:8188',
          task: MediaGenerationTask.textToImage,
          prompt: 'Test prompt',
          filePath: p.join(tempWs.path, 'media', 'out.png'),
          mimeType: 'image/png',
          width: 512,
          height: 512,
          createdAt: DateTime(2026),
        ),
      );

      final models = await repo.listModels('ws-1');
      expect(
        ModelModalityCapability.decodeSet(models.first.capabilitiesJson),
        contains(ModelModalityCapability.imageGeneration),
      );

      final convs = await repo.listPlaygroundConversations('ws-1');
      expect(convs.first.mode, PlaygroundMode.agentic);

      final msgs = await repo.listPlaygroundMessages('c-ag');
      expect(msgs.first.toolEvents.length, 1);
      expect(msgs.first.toolEvents.first.toolName, 'run_command');

      final media = await repo.listGeneratedMedia('ws-1');
      expect(media.length, 1);
      expect(media.first.task, MediaGenerationTask.textToImage);
    });
  });
}
