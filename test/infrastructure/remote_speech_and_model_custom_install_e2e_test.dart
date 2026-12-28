import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:antic/application/agent/agent_trigger_engine.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/chat/antic_platform_tools.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/application/server/remote_proxy_resolver.dart';
import 'package:antic/application/server/workspace_sync_service.dart';
import 'package:antic/application/speech/workspace_speech_controller.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/platform/tts_service.dart';
import 'package:antic/domain/playground/playground_tools.dart';
import 'package:antic/domain/speech/speech_entities.dart';
import 'package:antic/domain/speech/speech_routing.dart';
import 'package:antic/domain/speech/speech_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/playground/conversation_retrieval_service.dart';
import 'package:antic/infrastructure/playground/playground_tool_executor.dart';
import 'package:antic/infrastructure/speech/audio_io_services.dart';
import 'package:antic/infrastructure/speech/drift_speech_repository.dart';
import 'package:antic/infrastructure/speech/speech_gateway.dart';
import 'package:antic/infrastructure/workspace/drift_workspace_repository.dart';
import 'package:antic/server/antic_http_server.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTtsService implements TtsService {
  @override
  bool get isSupported => true;
  @override
  TtsPlaybackState get state => const TtsPlaybackState();
  @override
  Stream<TtsPlaybackState> get stateStream => const Stream.empty();
  @override
  Future<List<TtsVoice>> listVoices() async => const [];
  @override
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  }) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}
  @override
  void dispose() {}
}

/// Builds a valid minimal 44-byte RIFF PCM WAV + 160 bytes of audio samples.
Uint8List _buildSampleWavBytes() {
  const dataLen = 160;
  final b = ByteData(44 + dataLen);
  // RIFF
  b.setUint32(0, 0x52494646, Endian.big);
  b.setUint32(4, 36 + dataLen, Endian.little);
  // WAVE
  b.setUint32(8, 0x57415645, Endian.big);
  // fmt
  b.setUint32(12, 0x666D7420, Endian.big);
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, 1, Endian.little); // mono
  b.setUint32(24, 16000, Endian.little); // 16kHz
  b.setUint32(28, 32000, Endian.little); // byte rate
  b.setUint16(32, 2, Endian.little); // block align
  b.setUint16(34, 16, Endian.little); // 16-bit
  // data
  b.setUint32(36, 0x64617461, Endian.big);
  b.setUint32(40, dataLen, Endian.little);
  return b.buffer.asUint8List();
}

class _InMemoryPrefsStore implements AppPrefsStore {
  final Map<String, String> _map = {};
  @override
  Future<String?> read(String key) async => _map[key];
  @override
  Future<void> write(String key, String value) async => _map[key] = value;
}

class _RecordingAudioPlayer extends SpeechAudioPlayer {
  final List<({Uint8List bytes, String format})> played = [];

  @override
  bool get isSupported => true;

  @override
  Future<void> playBytes({
    required Uint8List bytes,
    required String format,
    void Function()? onComplete,
    void Function(String)? onError,
  }) async {
    played.add((bytes: bytes, format: format));
    onComplete?.call();
  }

  @override
  Future<void> stop() async {}
}

class _FixedBytesMicRecorder extends MicrophoneRecorderService {
  _FixedBytesMicRecorder(this._wavBytes);
  final Uint8List _wavBytes;
  bool _rec = false;

  @override
  bool get isSupported => true;
  @override
  bool get isRecording => _rec;
  @override
  Future<List<AudioInputDevice>> listMicrophones() async => const [
    AudioInputDevice(id: '', name: 'Test Mic'),
  ];
  @override
  Future<void> startRecording({
    String deviceId = '',
    void Function(double)? onLevel,
    void Function(String)? onError,
  }) async {
    _rec = true;
    onLevel?.call(0.45);
  }
  @override
  Future<Uint8List> stopRecording() async {
    _rec = false;
    return _wavBytes;
  }
}

void main() {
  test(
    '1. Model installs & starts a real Custom Local speech server via terminal + links Custom Local & Custom Cloud via ANTIC tools and runs live STT/TTS',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final speechRepo = DriftSpeechRepository(db);
      final wsRepo = DriftWorkspaceRepository(db);
      final prefs = _InMemoryPrefsStore();
      final triggerStore = AgentTriggerStore(agentRepo);
      final tmpDir = await Directory.systemTemp.createTemp('antic_custom_sp_');
      addTearDown(() async {
        try {
          await tmpDir.delete(recursive: true);
        } catch (_) {}
      });

      await wsRepo.save(
        Workspace(
          id: 'ws-speech-tool',
          name: 'Speech Tool WS',
          deployment: DeploymentType.local,
          location: tmpDir.path,
          status: ConnectionStatus.ready,
          createdAt: DateTime.now(),
          lastUsedAt: DateTime.now(),
        ),
      );

      // A) Model writes a real local speech server script & starts it via `run_command`!
      // Pick an available ephemeral port cleanly.
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final customPort = probe.port;
      await probe.close();

      final serverScriptPath = '${tmpDir.path}${Platform.pathSeparator}custom_speech_srv.dart';
      final serverCode = '''
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, $customPort);
  stdout.writeln('CUSTOM_SPEECH_READY:$customPort');
  await for (final req in srv) {
    if (req.uri.path == '/health') {
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({'ok': true, 'engine': 'model-installed-local'}));
      await req.response.close();
      continue;
    }
    if (req.uri.path == '/v1/audio/transcriptions') {
      final bodyBytes = await req.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({
        'text': 'Transcribed by model-installed custom local STT (\${bodyBytes.length}B)',
        'language': 'en',
      }));
      await req.response.close();
      continue;
    }
    if (req.uri.path == '/v1/audio/speech') {
      final raw = await utf8.decoder.bind(req).join();
      final j = jsonDecode(raw) as Map<String, dynamic>;
      req.response.headers.set('content-type', 'audio/wav');
      req.response.headers.set('x-spoken-input', j['input']?.toString() ?? '');
      // Minimal valid RIFF header + payload
      req.response.add('RIFF____WAVEfmt '.codeUnits);
      await req.response.close();
      continue;
    }
    req.response.statusCode = 404;
    await req.response.close();
  }
}
''';

      final executor = PlaygroundToolExecutor(
        workspaceId: 'ws-speech-tool',
        workspaceRootPath: tmpDir.path,
        retrievalService: ConversationRetrievalService(modelRepo),
      );
      const policy = PlaygroundToolPermissionPolicy(
        allowFilesystemRead: true,
        allowFilesystemWrite: true,
        allowTerminal: true,
        requireApprovalForDestructive: false,
        requireApprovalForInstallOrPrivileged: false,
      );

      final writeRec = await executor.executeCall(
        call: AnticToolCall(
          id: 'tc-write',
          name: 'write_file',
          arguments: {'path': serverScriptPath, 'content': serverCode},
        ),
        policy: policy,
      );
      expect(writeRec.status, ToolExecutionStatus.completed);

      final startRec = await executor.executeCall(
        call: AnticToolCall(
          id: 'tc-start',
          name: 'run_command',
          arguments: {
            'command': 'dart run "$serverScriptPath"',
            'background': true,
          },
        ),
        policy: policy,
      );
      expect(startRec.status, ToolExecutionStatus.completed);
      final procId = RegExp(r'proc-[a-zA-Z0-9_-]+')
          .firstMatch(startRec.output)
          ?.group(0);
      addTearDown(() async {
        if (procId != null) {
          await executor.executeCall(
            call: AnticToolCall(
              id: 'tc-stop',
              name: 'stop_process',
              arguments: {'process_id': procId},
            ),
            policy: policy,
          );
        }
      });

      // Wait until the model-started custom speech server answers /health
      final dio = Dio();
      var ready = false;
      for (var i = 0; i < 40; i++) {
        try {
          final r = await dio.get<dynamic>('http://127.0.0.1:$customPort/health');
          if (r.statusCode == 200) {
            ready = true;
            break;
          }
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect(ready, isTrue, reason: 'Model-started custom speech server must become reachable');

      // Also spin up a mock "Custom Cloud" HTTP speech server to test linking Custom Cloud too!
      final cloudSrv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => cloudSrv.close(force: true));
      var cloudAuthSeen = '';
      cloudSrv.listen((req) async {
        cloudAuthSeen = req.headers.value('x-api-key') ?? '';
        if (req.uri.path == '/cloud-health') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'ok': true}));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/cloud-tts') {
          await req.drain<void>();
          req.response.headers.set('content-type', 'audio/wav');
          req.response.add('RIFF____WAVEcloud'.codeUnits);
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      // B) Model links BOTH Custom Local & Custom Cloud to ANTIC via `antic_manage_settings(scope: "speech")`!
      final player = _RecordingAudioPlayer();
      final sampleWav = _buildSampleWavBytes();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(wsRepo),
          agentRepositoryProvider.overrideWithValue(agentRepo),
          modelRepositoryProvider.overrideWithValue(modelRepo),
          speechRepositoryProvider.overrideWithValue(speechRepo),
          appPrefsStoreProvider.overrideWithValue(prefs),
          ttsServiceProvider.overrideWithValue(_FakeTtsService()),
          workspaceSpeechGatewayProvider.overrideWithValue(
            WorkspaceSpeechGateway(dio, _FakeTtsService()),
          ),
          speechAudioPlayerProvider.overrideWithValue(player),
          microphoneRecorderProvider.overrideWithValue(
            _FixedBytesMicRecorder(sampleWav),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Load controller cleanly
      container.read(workspaceSpeechControllerProvider('ws-speech-tool'));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final spCtrl = container.read(
        workspaceSpeechControllerProvider('ws-speech-tool').notifier,
      );

      final bridge = AnticPlatformToolBridge(
        workspaceId: 'ws-speech-tool',
        agentRepo: agentRepo,
        modelRepo: modelRepo,
        speechRepo: speechRepo,
        workspaceRepo: wsRepo,
        prefsStore: prefs,
        triggerStore: triggerStore,
        speechController: spCtrl,
      );

      // Link Custom Local
      final localSaveOut = await bridge.execute(
        AnticToolCall(
          id: 'tc-link-local',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'speech',
            'action': 'save_connection',
            'data': {
              'name': 'Model-Installed Local Speech',
              'kind': 'custom_local',
              'endpointUrl': 'http://127.0.0.1:$customPort',
              'extraConfigJson': jsonEncode({
                'healthPath': '/health',
                'ttsPath': '/v1/audio/speech',
                'sttPath': '/v1/audio/transcriptions',
              }),
              'enabled': true,
            },
          },
        ),
      );
      final localSaved = jsonDecode(localSaveOut) as Map<String, dynamic>;
      expect(localSaved['saved'], isTrue);
      final localConnId = localSaved['id'].toString();

      // Link Custom Cloud
      final cloudSaveOut = await bridge.execute(
        AnticToolCall(
          id: 'tc-link-cloud',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'speech',
            'action': 'save_connection',
            'data': {
              'name': 'Custom Cloud Speech API',
              'kind': 'custom_http',
              'endpointUrl': 'http://127.0.0.1:${cloudSrv.port}',
              'apiKey': 'sk-cloud-test-99',
              'extraConfigJson': jsonEncode({
                'authHeader': 'x-api-key',
                'authPrefix': '',
                'healthPath': '/cloud-health',
                'ttsPath': '/cloud-tts',
              }),
              'enabled': true,
            },
          },
        ),
      );
      final cloudSaved = jsonDecode(cloudSaveOut) as Map<String, dynamic>;
      expect(cloudSaved['saved'], isTrue);
      final cloudConnId = cloudSaved['id'].toString();

      // Test both connections via ANTIC tool
      final testLocalOut = await bridge.execute(
        AnticToolCall(
          id: 'tc-test-local',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'speech',
            'action': 'test_connection',
            'target_id': localConnId,
          },
        ),
      );
      expect((jsonDecode(testLocalOut) as Map)['ok'], isTrue);

      final testCloudOut = await bridge.execute(
        AnticToolCall(
          id: 'tc-test-cloud',
          name: 'antic_manage_settings',
          arguments: {
            'scope': 'speech',
            'action': 'test_connection',
            'target_id': cloudConnId,
          },
        ),
      );
      expect((jsonDecode(testCloudOut) as Map)['ok'], isTrue);
      expect(cloudAuthSeen, 'sk-cloud-test-99');

      // Pin Custom Local as default STT + TTS and execute LIVE transcription & playback!
      await spCtrl.setVoiceEnabled(true);
      await spCtrl.updateSettings(
        (s) => s.copyWith(
          defaultSttConnectionId: () => localConnId,
          defaultTtsConnectionId: () => localConnId,
        ),
      );
      await spCtrl.updateRoutingConfig(
        (r) => r.copyWith(
          manualSttOverride: true,
          manualTtsOverride: true,
          enablePostTranscriptionAiCorrection: false,
        ),
      );

      await spCtrl.startRecording();
      final transcript = await spCtrl.stopAndTranscribe();
      expect(
        transcript,
        contains('Transcribed by model-installed custom local STT'),
      );

      await spCtrl.speakMessage(
        messageId: 'msg-custom-local',
        text: 'Hello from custom local TTS',
      );
      expect(player.played, isNotEmpty);
      expect(
        String.fromCharCodes(player.played.last.bytes.take(4)),
        'RIFF',
      );

      // Pin Custom Cloud as TTS and verify live synthesis through Custom Cloud!
      await spCtrl.updateSettings(
        (s) => s.copyWith(defaultTtsConnectionId: () => cloudConnId),
      );
      await spCtrl.speakMessage(
        messageId: 'msg-custom-cloud',
        text: 'Hello from custom cloud TTS',
      );
      expect(player.played.length, 2);
      expect(
        String.fromCharCodes(player.played.last.bytes),
        contains('WAVEcloud'),
      );

      // Verify zero per-workspace duplication: both Custom Local & Custom Cloud
      // live once in kGlobalSpeechScopeId and are immediately visible in a
      // second local workspace without creating duplicate DB rows!
      expect(localSaved['sharedGlobal'], isTrue);
      expect(cloudSaved['sharedGlobal'], isTrue);
      await wsRepo.save(
        Workspace(
          id: 'ws-local-second',
          name: 'Second Local WS',
          deployment: DeploymentType.local,
          location: tmpDir.path,
          status: ConnectionStatus.ready,
          createdAt: DateTime.now(),
          lastUsedAt: DateTime.now(),
        ),
      );
      container.read(workspaceSpeechControllerProvider('ws-local-second'));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final secondState = container.read(
        workspaceSpeechControllerProvider('ws-local-second'),
      );
      expect(
        secondState.connections.any((c) => c.id == localConnId),
        isTrue,
        reason: 'Second local workspace must share Custom Local engine',
      );
      expect(
        secondState.connections.any((c) => c.id == cloudConnId),
        isTrue,
        reason: 'Second local workspace must share Custom Cloud engine',
      );
      expect(
        (await speechRepo.listConnections('ws-local-second'))
            .where((c) => c.id == localConnId || c.id == cloudConnId),
        isEmpty,
        reason: 'Shared global engines must never be duplicated in ws-local-second',
      );
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );

  test(
    '2. Point #5 LIVE E2E: Remote workspace routes local speech (127.0.0.1:<port>) binary WAV STT + TTS through authenticated AnticServer /api/v1/proxy/local/<port>',
    () async {
      // 1. Start a REAL local speech service on loopback (simulating Whisper/VoxCPM2 on the remote host)
      final sampleWav = _buildSampleWavBytes();
      final speechHostSrv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => speechHostSrv.close(force: true));
      final speechPort = speechHostSrv.port;
      final seenRequests = <String>[];
      var uploadedWavBytes = 0;

      speechHostSrv.listen((req) async {
        seenRequests.add('${req.method} ${req.uri.path}');
        if (req.uri.path == '/v1/models') {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'data': [{'id': 'whisper-large-v3'}]}));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/v1/audio/transcriptions') {
          final body = await req.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
          uploadedWavBytes = body.length;
          final ctype = req.headers.contentType?.mimeType ?? '';
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({
            'text': 'Remote proxied speech ok ($ctype, ${body.length}B)',
            'language': 'en',
          }));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/v1/audio/speech' || req.uri.path == '/audio/speech') {
          await req.drain<void>();
          req.response.headers.set('content-type', 'audio/wav');
          req.response.add(sampleWav);
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      // 2. Start a REAL authenticated AnticServer (requiring X-Antic-Token / Bearer!)
      final tmpData = await Directory.systemTemp.createTemp('antic_remote_sp_');
      addTearDown(() async {
        try {
          await tmpData.delete(recursive: true);
        } catch (_) {}
      });
      const hostToken = 'remote-speech-secret-tok-123';
      final anticSrv = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: tmpData,
        webDir: tmpData,
        allowUnauthenticated: false,
        accessToken: hostToken,
      );
      await anticSrv.start();
      addTearDown(() => anticSrv.stop());
      final remoteServerOrigin = 'http://127.0.0.1:${anticSrv.boundPort}';

      // 3. Client DB has a REMOTE workspace pointing to `remoteServerOrigin`,
      // while its speech connection stores the host's loopback `http://127.0.0.1:$speechPort/v1`!
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wsRepo = DriftWorkspaceRepository(db);
      final speechRepo = DriftSpeechRepository(db);
      final agentRepo = DriftAgentRepository(db);
      final prefs = _InMemoryPrefsStore();
      await prefs.write('remote_token_ws_ws-remote-sp', hostToken);

      await wsRepo.save(
        Workspace(
          id: 'ws-remote-sp',
          name: 'Remote VPS Workspace',
          deployment: DeploymentType.custom,
          location: remoteServerOrigin,
          status: ConnectionStatus.ready,
          createdAt: DateTime.now(),
          lastUsedAt: DateTime.now(),
        ),
      );

      final sttConn = SpeechProviderConnection(
        id: 'remote-whisper',
        workspaceId: 'ws-remote-sp',
        kind: SpeechProviderKind.fasterWhisper,
        name: 'Whisper Large V3',
        endpointUrl: 'http://127.0.0.1:$speechPort/v1',
        enabled: true,
      );
      final ttsConn = SpeechProviderConnection(
        id: 'remote-voxcpm',
        workspaceId: 'ws-remote-sp',
        kind: SpeechProviderKind.voxcpm2,
        name: 'VoxCPM2',
        endpointUrl: 'http://127.0.0.1:$speechPort',
        enabled: true,
      );
      await speechRepo.saveConnection(sttConn);
      await speechRepo.saveConnection(ttsConn);
      await speechRepo.saveSettings(
        const WorkspaceSpeechSettings(
          workspaceId: 'ws-remote-sp',
          defaultSttConnectionId: 'remote-whisper',
          defaultTtsConnectionId: 'remote-voxcpm',
        ),
      );

      final player = _RecordingAudioPlayer();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(wsRepo),
          agentRepositoryProvider.overrideWithValue(agentRepo),
          speechRepositoryProvider.overrideWithValue(speechRepo),
          appPrefsStoreProvider.overrideWithValue(prefs),
          ttsServiceProvider.overrideWithValue(_FakeTtsService()),
          workspaceSpeechGatewayProvider.overrideWithValue(
            WorkspaceSpeechGateway(Dio(), _FakeTtsService()),
          ),
          speechAudioPlayerProvider.overrideWithValue(player),
          microphoneRecorderProvider.overrideWithValue(
            _FixedBytesMicRecorder(sampleWav),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceSpeechControllerProvider('ws-remote-sp'));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final ctrl = container.read(
        workspaceSpeechControllerProvider('ws-remote-sp').notifier,
      );
      await ctrl.setVoiceEnabled(true);
      await ctrl.updateRoutingConfig(
        (r) => r.copyWith(
          manualSttOverride: true,
          manualTtsOverride: true,
          enablePostTranscriptionAiCorrection: false,
        ),
      );

      // A) Discovery routed through authenticated AnticServer `/api/v1/proxy/local/<port>/v1/models`
      final disc = await ctrl.testAndDiscoverConnection(sttConn);
      expect(disc, isNotNull);
      expect(seenRequests, contains('GET /v1/models'));

      // B) Live STT binary WAV multipart upload through `/api/v1/proxy/local/<port>/v1/audio/transcriptions`
      await ctrl.startRecording();
      final text = await ctrl.stopAndTranscribe();
      expect(text, contains('Remote proxied speech ok'));
      expect(text, contains('multipart/form-data'));
      expect(uploadedWavBytes, greaterThan(sampleWav.length));

      // C) Live TTS binary RIFF WAV response through `/api/v1/proxy/local/<port>/v1/audio/speech`
      await ctrl.speakMessage(
        messageId: 'remote-tts-1',
        text: 'Streaming TTS from remote host server',
      );
      expect(player.played, hasLength(1));
      expect(player.played.first.bytes.length, sampleWav.length);
      expect(
        String.fromCharCodes(player.played.first.bytes.take(4)),
        'RIFF',
      );

      // D) Verify unauthenticated direct access to AnticServer proxy is rejected (401)
      final unauthRes = await Dio(
        BaseOptions(validateStatus: (_) => true),
      ).get<dynamic>('$remoteServerOrigin/api/v1/proxy/local/$speechPort/v1/models');
      expect(unauthRes.statusCode, HttpStatus.unauthorized);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    '3. Remote Execution Targets (Remote Host | This Device) for Runtimes & Speech + Global Snapshot Zero-Duplication',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final wsRepo = DriftWorkspaceRepository(db);
      final agentRepo = DriftAgentRepository(db);
      final modelRepo = DriftModelRepository(db);
      final speechRepo = DriftSpeechRepository(db);
      final prefs = _InMemoryPrefsStore();

      // Spin up TWO distinct real HTTP speech servers:
      //  - remoteSpeechSrv simulates the Remote Host's engine
      //  - localDeviceSpeechSrv simulates This Device's globally installed engine
      final remoteSpeechSrv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => remoteSpeechSrv.close(force: true));
      remoteSpeechSrv.listen((req) async {
        await req.drain<void>();
        req.response.headers.set('content-type', 'audio/wav');
        req.response.add('RIFF____WAVEremote'.codeUnits);
        await req.response.close();
      });

      final localDeviceSpeechSrv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => localDeviceSpeechSrv.close(force: true));
      var localDeviceHits = 0;
      localDeviceSpeechSrv.listen((req) async {
        localDeviceHits++;
        await req.drain<void>();
        req.response.headers.set('content-type', 'audio/wav');
        req.response.add('RIFF____WAVEdevice'.codeUnits);
        await req.response.close();
      });

      // Real authenticated AnticServer acting as the Remote Host
      final tmpData = await Directory.systemTemp.createTemp('antic_exec_tgt_');
      addTearDown(() async {
        try {
          await tmpData.delete(recursive: true);
        } catch (_) {}
      });
      const tok = 'exec-target-tok-42';
      final anticSrv = AnticServer(
        host: '127.0.0.1',
        port: 0,
        dataDir: tmpData,
        webDir: tmpData,
        allowUnauthenticated: false,
        accessToken: tok,
      );
      await anticSrv.start();
      addTearDown(() => anticSrv.stop());
      final remoteOrigin = 'http://127.0.0.1:${anticSrv.boundPort}';

      final remoteWs = Workspace(
        id: 'ws-remote-exec',
        name: 'Remote Exec WS',
        deployment: DeploymentType.custom,
        location: remoteOrigin,
        status: ConnectionStatus.ready,
        createdAt: DateTime.now(),
        lastUsedAt: DateTime.now(),
      );
      await wsRepo.save(remoteWs);
      await prefs.write('remote_token_ws_ws-remote-exec', tok);

      // A) Runtime Execution Target switch: Remote Host vs This Device vs Web
      final ollamaConn = const ProviderConnection(
        id: 'prov-ollama',
        workspaceId: 'ws-remote-exec',
        kind: ProviderKind.ollama,
        name: 'Ollama',
        endpointUrl: 'http://127.0.0.1:11434',
      );
      final diffusersConn = const ProviderConnection(
        id: 'prov-diffusers',
        workspaceId: 'ws-remote-exec',
        kind: ProviderKind.anticManagedRuntime,
        name: 'Managed Runtime',
        endpointUrl: 'http://127.0.0.1:18420',
      );
      final comfyConn = const ProviderConnection(
        id: 'prov-comfy',
        workspaceId: 'ws-remote-exec',
        kind: ProviderKind.comfyUi,
        name: 'ComfyUI',
        endpointUrl: 'http://127.0.0.1:8188',
      );

      // Default -> Remote Host (proxied through authenticated remote server)
      expect(
        await RemoteProxyResolver.preferLocalDeviceRuntime(
          prefsStore: prefs,
          workspaceId: remoteWs.id,
          isWeb: false,
        ),
        isFalse,
      );
      final rOllamaHost = RemoteProxyResolver.resolveProvider(
        ollamaConn,
        workspace: remoteWs,
        authToken: tok,
        isWeb: false,
        preferLocalDevice: false,
      );
      expect(rOllamaHost.proxied, isTrue);
      expect(rOllamaHost.provider.endpointUrl, '$remoteOrigin/api/v1/proxy/ollama');
      expect(rOllamaHost.extraHeaders['X-Antic-Token'], tok);

      final rDiffHost = RemoteProxyResolver.resolveProvider(
        diffusersConn,
        workspace: remoteWs,
        authToken: tok,
        isWeb: false,
        preferLocalDevice: false,
      );
      expect(rDiffHost.provider.endpointUrl, '$remoteOrigin/api/v1/proxy/diffusers');

      final rComfyHost = RemoteProxyResolver.resolveProvider(
        comfyConn,
        workspace: remoteWs,
        authToken: tok,
        isWeb: false,
        preferLocalDevice: false,
      );
      expect(rComfyHost.provider.endpointUrl, '$remoteOrigin/api/v1/proxy/comfyui');

      // Switch to This Device on Desktop -> direct loopback, ZERO proxy!
      await RemoteProxyResolver.setPreferLocalDeviceRuntime(
        prefsStore: prefs,
        workspaceId: remoteWs.id,
        preferLocalDevice: true,
      );
      final prefNow = await RemoteProxyResolver.preferLocalDeviceRuntime(
        prefsStore: prefs,
        workspaceId: remoteWs.id,
        isWeb: false,
      );
      expect(prefNow, isTrue);
      final rOllamaLocal = RemoteProxyResolver.resolveProvider(
        ollamaConn,
        workspace: remoteWs,
        authToken: tok,
        isWeb: false,
        preferLocalDevice: prefNow,
      );
      expect(rOllamaLocal.proxied, isFalse);
      expect(rOllamaLocal.provider.endpointUrl, 'http://127.0.0.1:11434');
      expect(rOllamaLocal.extraHeaders, isEmpty);

      // On Flutter Web -> ALWAYS false / ALWAYS proxied to Remote Host!
      expect(
        await RemoteProxyResolver.preferLocalDeviceRuntime(
          prefsStore: prefs,
          workspaceId: remoteWs.id,
          isWeb: true,
        ),
        isFalse,
      );
      final rOllamaWeb = RemoteProxyResolver.resolveProvider(
        ollamaConn,
        workspace: remoteWs,
        authToken: tok,
        isWeb: true,
        webBaseOrigin: remoteOrigin,
        preferLocalDevice: true,
      );
      expect(rOllamaWeb.proxied, isTrue);
      expect(rOllamaWeb.provider.endpointUrl, '$remoteOrigin/api/v1/proxy/ollama');

      // B) Speech Execution Target switch: Remote Host vs This Device (LIVE HTTP!)
      await speechRepo.saveConnection(
        SpeechProviderConnection(
          id: 'remote-host-tts',
          workspaceId: remoteWs.id,
          kind: SpeechProviderKind.voxcpm2,
          name: 'Remote Host VoxCPM2',
          endpointUrl: 'http://127.0.0.1:${remoteSpeechSrv.port}',
          enabled: true,
        ),
      );
      await speechRepo.saveConnection(
        SpeechProviderConnection(
          id: 'device-global-tts',
          workspaceId: kGlobalSpeechScopeId,
          kind: SpeechProviderKind.voxcpm2,
          name: 'This Device VoxCPM2',
          endpointUrl: 'http://127.0.0.1:${localDeviceSpeechSrv.port}',
          enabled: true,
        ),
      );

      final player = _RecordingAudioPlayer();
      final container = ProviderContainer(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(wsRepo),
          agentRepositoryProvider.overrideWithValue(agentRepo),
          speechRepositoryProvider.overrideWithValue(speechRepo),
          appPrefsStoreProvider.overrideWithValue(prefs),
          ttsServiceProvider.overrideWithValue(_FakeTtsService()),
          workspaceSpeechGatewayProvider.overrideWithValue(
            WorkspaceSpeechGateway(Dio(), _FakeTtsService()),
          ),
          speechAudioPlayerProvider.overrideWithValue(player),
          microphoneRecorderProvider.overrideWithValue(
            _FixedBytesMicRecorder(_buildSampleWavBytes()),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(workspaceSpeechControllerProvider(remoteWs.id));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final spCtrl = container.read(
        workspaceSpeechControllerProvider(remoteWs.id).notifier,
      );
      await spCtrl.setVoiceEnabled(true);

      // Default = Remote Host -> uses remote-host-tts via authenticated AnticServer proxy
      await spCtrl.speakMessage(messageId: 'm-remote', text: 'Hi remote');
      expect(player.played, hasLength(1));
      expect(String.fromCharCodes(player.played.last.bytes), contains('WAVEremote'));
      expect(localDeviceHits, 0);

      // Switch Speech Execution to This Device -> swaps to __global__ engines & runs directly!
      await spCtrl.updateRoutingConfig(
        (c) => c.copyWith(executionTarget: SpeechExecutionTarget.localDevice),
      );
      await spCtrl.refresh();
      final stLocal = container.read(workspaceSpeechControllerProvider(remoteWs.id));
      expect(stLocal.connections.map((c) => c.id), ['device-global-tts']);

      await spCtrl.speakMessage(messageId: 'm-device', text: 'Hi device');
      expect(player.played, hasLength(2));
      expect(String.fromCharCodes(player.played.last.bytes), contains('WAVEdevice'));
      expect(localDeviceHits, 1);

      // C) Host Snapshot Sync exports global engines and never duplicates back into local workspace
      final localHostWs = Workspace(
        id: 'ws-host-local',
        name: 'Host Local WS',
        deployment: DeploymentType.local,
        location: tmpData.path,
        status: ConnectionStatus.ready,
        createdAt: DateTime.now(),
        lastUsedAt: DateTime.now(),
      );
      await wsRepo.save(localHostWs);
      final syncSvc = WorkspaceSyncService(
        agentRepo: agentRepo,
        modelRepo: modelRepo,
        prefsStore: prefs,
        speechRepo: speechRepo,
        workspaceRepo: wsRepo,
      );
      final snap = await syncSvc.exportSnapshot(localHostWs.id);
      final exportedSpeech = (snap['speechConnections'] as List).cast<Map>();
      expect(
        exportedSpeech.any(
          (e) => e['id'] == 'device-global-tts' && e['sharedGlobal'] == true,
        ),
        isTrue,
      );
      await syncSvc.importSnapshot(localHostWs.id, snap);
      expect(
        (await speechRepo.listConnections(localHostWs.id))
            .where((c) => c.id == 'device-global-tts'),
        isEmpty,
        reason: 'Round-trip sync on local host must never duplicate __global__ rows into workspace',
      );

      // D) Local Workspace offloading to a custom Remote ANTIC Host (both Runtimes AND Speech!)
      expect(
        await RemoteProxyResolver.preferLocalDeviceRuntime(
          prefsStore: prefs,
          workspaceId: localHostWs.id,
          isRemoteWorkspace: false,
          isWeb: false,
        ),
        isTrue,
        reason: 'Local workspace defaults to This Device',
      );
      await RemoteProxyResolver.setPreferLocalDeviceRuntime(
        prefsStore: prefs,
        workspaceId: localHostWs.id,
        preferLocalDevice: false,
      );
      await RemoteProxyResolver.saveCustomRemoteHost(
        prefsStore: prefs,
        workspaceId: localHostWs.id,
        origin: remoteOrigin,
        token: tok,
      );
      final localOffloadPref = await RemoteProxyResolver.preferLocalDeviceRuntime(
        prefsStore: prefs,
        workspaceId: localHostWs.id,
        isRemoteWorkspace: false,
        isWeb: false,
      );
      final localCustomHost = await RemoteProxyResolver.readCustomRemoteHost(
        prefsStore: prefs,
        workspaceId: localHostWs.id,
      );
      expect(localOffloadPref, isFalse);
      final localOllamaConn = ProviderConnection(
        id: 'prov-ollama-local-offload',
        workspaceId: localHostWs.id,
        kind: ProviderKind.ollama,
        name: 'Ollama',
        endpointUrl: 'http://127.0.0.1:11434',
      );
      final offloadedOllama = RemoteProxyResolver.resolveProvider(
        localOllamaConn,
        workspace: localHostWs,
        authToken: localCustomHost.token,
        isWeb: false,
        preferLocalDevice: localOffloadPref,
        customRemoteOrigin: localCustomHost.origin,
      );
      expect(offloadedOllama.proxied, isTrue);
      expect(
        offloadedOllama.provider.endpointUrl,
        '$remoteOrigin/api/v1/proxy/ollama',
      );
      expect(offloadedOllama.extraHeaders['X-Antic-Token'], tok);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
