import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/runtime/hardware_profile.dart';
import 'package:antic/domain/runtime/host_runtime_suite.dart';
import 'package:antic/infrastructure/media/managed_diffusers_adapter.dart';
import 'package:antic/infrastructure/runtime/hardware_detector.dart';
import 'package:antic/infrastructure/runtime/host_runtime_provisioner.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:antic/server/antic_http_server.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeHostRuntimeEnv implements HostRuntimeExecEnv {
  _FakeHostRuntimeEnv({
    this.osName = 'windows',
    this.cpuArch = 'x86_64',
    Map<String, String>? env,
  }) : environment = env ?? <String, String>{};

  @override
  final String osName;
  @override
  final String cpuArch;
  @override
  final Map<String, String> environment;

  final List<String> downloadedUrls = [];
  final List<String> startedCommands = [];
  final Set<String> runningServices = {};

  @override
  Future<void> downloadResumable({
    required String url,
    required String destinationPath,
    void Function(int received, int total)? onProgress,
  }) async {
    downloadedUrls.add(url);
    final f = File(destinationPath);
    await f.parent.create(recursive: true);
    await f.writeAsString('archive-for:$url');
    onProgress?.call(100, 100);
  }

  @override
  Future<void> extractArchive({
    required String archivePath,
    required String targetDir,
  }) async {
    await Directory(targetDir).create(recursive: true);
    final name = p.basename(archivePath).toLowerCase();
    final exe = osName == 'windows' ? '.exe' : '';
    if (name.contains('ollama')) {
      await File(p.join(targetDir, 'ollama$exe')).writeAsString('bin');
    } else if (name.contains('cpython')) {
      final pyDir = Directory(p.join(targetDir, 'python'));
      await pyDir.create(recursive: true);
      final pyFile = osName == 'windows'
          ? File(p.join(pyDir.path, 'python.exe'))
          : File(p.join(pyDir.path, 'bin', 'python3'));
      await pyFile.parent.create(recursive: true);
      await pyFile.writeAsString('py');
    } else if (name.contains('comfyui')) {
      final repo = Directory(p.join(targetDir, 'ComfyUI-v0.50.0'));
      await repo.create(recursive: true);
      await File(p.join(repo.path, 'main.py')).writeAsString('# comfy');
      await File(p.join(repo.path, 'requirements.txt')).writeAsString('numpy\n');
    } else if (name.contains('ffmpeg')) {
      final bin = Directory(p.join(targetDir, 'ffmpeg-master', 'bin'));
      await bin.create(recursive: true);
      for (final b in ['ffmpeg', 'ffprobe', 'ffplay']) {
        await File(p.join(bin.path, '$b$exe')).writeAsString('bin');
      }
    } else if (name.contains('cloudflared')) {
      await File(p.join(targetDir, 'cloudflared')).writeAsString('bin');
    }
  }

  @override
  Future<String?> findOnPath(String commandName) async => null;

  @override
  Future<({String body, int statusCode})> httpGet(
    String url, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 6),
  }) async {
    if (url.contains('api.github.com/repos/ollama/ollama')) {
      return (
        statusCode: 200,
        body: jsonEncode({
          'tag_name': 'v0.40.26',
          'assets': [
            {
              'name': 'ollama-windows-amd64.zip',
              'browser_download_url':
                  'https://example.test/ollama-windows-amd64.zip',
            },
            {
              'name': 'ollama-linux-amd64.tar.zst',
              'browser_download_url':
                  'https://example.test/ollama-linux-amd64.tar.zst',
            },
            {
              'name': 'ollama-darwin.tgz',
              'browser_download_url': 'https://example.test/ollama-darwin.tgz',
            },
          ],
        }),
      );
    }
    if (url.contains('api.github.com/repos/Comfy-Org/ComfyUI')) {
      return (
        statusCode: 200,
        body: jsonEncode({
          'tag_name': 'v0.50.0',
          'zipball_url': 'https://example.test/comfyui-v0.50.0.zip',
        }),
      );
    }
    if (url.contains(':11434/api/version') &&
        runningServices.contains('ollama')) {
      return (statusCode: 200, body: '{"version":"0.40.26"}');
    }
    if (url.contains(':18420/health') &&
        runningServices.contains('diffusers')) {
      return (
        statusCode: 200,
        body:
            '{"ok":true,"torch_version":"2.6.0","diffusers_version":"0.33.0","device":"cpu"}',
      );
    }
    if (url.contains(':8188/system_stats') &&
        runningServices.contains('comfyui')) {
      return (
        statusCode: 200,
        body: '{"system":{"comfyui_version":"0.50.0"}}',
      );
    }
    if (url.contains(':18430/health') &&
        runningServices.contains('speech_stt')) {
      return (statusCode: 200, body: '{"ok":true,"engine":"faster-whisper"}');
    }
    if (url.contains(':18432/health') &&
        runningServices.contains('speech_tts')) {
      return (
        statusCode: 200,
        body: '{"ok":true,"engine":"voxcpm2","model":"openbmb/VoxCPM2"}',
      );
    }
    if (url.contains(':18433/health') &&
        runningServices.contains('speech_seamless')) {
      return (
        statusCode: 200,
        body:
            '{"ok":true,"engine":"seamless-m4t-v2","model":"facebook/seamless-m4t-v2-large"}',
      );
    }
    return (statusCode: 503, body: '');
  }

  @override
  Future<({String body, int statusCode})> httpPost(
    String url, {
    Map<String, String> headers = const {},
    String body = '',
    Duration timeout = const Duration(seconds: 6),
  }) async {
    if (url.contains(':18420/shutdown')) runningServices.remove('diffusers');
    if (url.contains(':18430/shutdown')) runningServices.remove('speech_stt');
    if (url.contains(':18432/shutdown')) runningServices.remove('speech_tts');
    if (url.contains(':18433/shutdown')) {
      runningServices.remove('speech_seamless');
    }
    return (statusCode: 200, body: '{"ok":true}');
  }

  @override
  Future<CommandExecResult> runCommand(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    Duration timeout = const Duration(minutes: 25),
    void Function(String line)? onOutput,
  }) async {
    startedCommands.add('$executable ${arguments.join(' ')}');
    if (arguments.length >= 3 &&
        arguments[0] == '-m' &&
        arguments[1] == 'venv') {
      final venvDir = arguments[2];
      final py = osName == 'windows'
          ? File(p.join(venvDir, 'Scripts', 'python.exe'))
          : File(p.join(venvDir, 'bin', 'python'));
      await py.parent.create(recursive: true);
      await py.writeAsString('venv-py');
    }
    if (arguments.contains('-version')) {
      return const CommandExecResult(
        exitCode: 0,
        stdout: 'ffmpeg version 7.1-master Copyright (c) FFmpeg',
        stderr: '',
      );
    }
    if (arguments.contains('--version')) {
      if (executable.toLowerCase().contains('cloudflared')) {
        return const CommandExecResult(
          exitCode: 0,
          stdout: 'cloudflared version 2026.12.2',
          stderr: '',
        );
      }
      return const CommandExecResult(
        exitCode: 0,
        stdout: 'ollama version is 0.40.26',
        stderr: '',
      );
    }
    if (executable.toLowerCase() == 'taskkill') {
      runningServices.remove('ollama');
    }
    return const CommandExecResult(exitCode: 0, stdout: 'ok', stderr: '');
  }

  @override
  Future<Process> startBackgroundProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    final cmdLine = '$executable ${arguments.join(' ')}';
    startedCommands.add('BG:$cmdLine');
    if (cmdLine.contains('serve')) runningServices.add('ollama');
    if (cmdLine.contains('antic_diffusers_worker.py')) {
      runningServices.add('diffusers');
    }
    if (cmdLine.contains('main.py')) runningServices.add('comfyui');
    if (cmdLine.contains('antic_whisper_worker.py')) {
      runningServices.add('speech_stt');
    }
    if (cmdLine.contains('antic_voxcpm_worker.py')) {
      runningServices.add('speech_tts');
    }
    if (cmdLine.contains('antic_seamless_worker.py')) {
      runningServices.add('speech_seamless');
    }
    return _FakeProcess(() {
      if (cmdLine.contains('serve')) runningServices.remove('ollama');
      if (cmdLine.contains('main.py')) runningServices.remove('comfyui');
      if (cmdLine.contains('antic_whisper_worker.py')) {
        runningServices.remove('speech_stt');
      }
      if (cmdLine.contains('antic_voxcpm_worker.py')) {
        runningServices.remove('speech_tts');
      }
      if (cmdLine.contains('antic_seamless_worker.py')) {
        runningServices.remove('speech_seamless');
      }
      if (cmdLine.contains('antic_diffusers_worker.py')) {
        runningServices.remove('diffusers');
      }
    });
  }
}

class _FakeProcess implements Process {
  _FakeProcess(this._onKill);

  final void Function() _onKill;
  final _exitCompleter = Completer<int>();

  @override
  Future<int> get exitCode => _exitCompleter.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    _onKill();
    if (!_exitCompleter.isCompleted) _exitCompleter.complete(0);
    return true;
  }

  @override
  int get pid => 99999;

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  @override
  IOSink get stdin => throw UnimplementedError();

  @override
  Stream<List<int>> get stdout => const Stream.empty();
}

class _InMemoryPrefs implements AppPrefsStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

void main() {
  group('HostRuntimeProvisioner — zero-external-setup suite', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('antic_rt_suite_test_');
    });

    tearDown(() async {
      if (await tmpDir.exists()) {
        await tmpDir.delete(recursive: true);
      }
    });

    test(
      'installs, starts, stops, and cleanly uninstalls all 7 runtimes (preserving user models)',
      () async {
        final fakeEnv = _FakeHostRuntimeEnv(osName: 'windows');
        final fakeHw = HardwareDetector(
          commandRunner: (_, _, {timeout = const Duration(seconds: 8)}) async =>
              const CommandExecResult(exitCode: 1, stdout: '', stderr: ''),
        );
        final prov = HostRuntimeProvisioner(
          resolveBaseDirectory: () async => tmpDir.path,
          execEnv: fakeEnv,
          hardwareDetector: fakeHw,
        );

        // Create a dummy user Ollama model directory outside ANTIC runtime dir
        // to prove uninstall never touches user model blobs.
        final userModelsDir = Directory(p.join(tmpDir.path, 'user_ollama_models'));
        await userModelsDir.create(recursive: true);
        final userBlob = File(p.join(userModelsDir.path, 'qwen3.5.blob'));
        await userBlob.writeAsString('precious-weights');

        final initial = await prov.refreshAll();
        for (final k in HostRuntimeKind.values) {
          expect(initial.component(k).status, HostRuntimeStatus.notInstalled);
        }

        // 1. Ollama: install -> auto-start -> stop -> uninstall
        final ol = await prov.install(HostRuntimeKind.ollama);
        expect(ol.status, HostRuntimeStatus.running);
        expect(ol.managedByAntic, isTrue);
        expect(ol.version, '0.40.26');
        final olStopped = await prov.stop(HostRuntimeKind.ollama);
        expect(olStopped.status, HostRuntimeStatus.installedStopped);
        final olRemoved = await prov.uninstall(HostRuntimeKind.ollama);
        expect(olRemoved.status, HostRuntimeStatus.notInstalled);
        expect(await userBlob.exists(), isTrue);

        // 2. ComfyUI: self-install using standalone Python (zero git) -> running -> uninstall
        final comfy = await prov.install(HostRuntimeKind.comfyui);
        expect(comfy.status, HostRuntimeStatus.running);
        expect(comfy.managedByAntic, isTrue);
        expect(comfy.version, '0.50.0');
        final comfyRemoved = await prov.uninstall(HostRuntimeKind.comfyui);
        expect(comfyRemoved.status, HostRuntimeStatus.notInstalled);

        // 3. Local Whisper STT (faster-whisper)
        final stt = await prov.install(HostRuntimeKind.speechStt);
        expect(stt.status, HostRuntimeStatus.running);
        expect(stt.endpointUrl, 'http://127.0.0.1:18430/v1');
        expect(
          await File(
            p.join(tmpDir.path, 'runtimes', 'speech-stt', 'antic_whisper_worker.py'),
          ).exists(),
          isTrue,
        );
        await prov.stop(HostRuntimeKind.speechStt);
        await prov.uninstall(HostRuntimeKind.speechStt);

        // 4. VoxCPM2 Neural TTS
        final tts = await prov.install(HostRuntimeKind.speechTts);
        expect(tts.status, HostRuntimeStatus.running);
        expect(tts.endpointUrl, 'http://127.0.0.1:18432');
        expect(
          await File(
            p.join(
              tmpDir.path,
              'runtimes',
              'speech-voxcpm2',
              'antic_voxcpm_worker.py',
            ),
          ).exists(),
          isTrue,
        );
        await prov.uninstall(HostRuntimeKind.speechTts);

        // 4b. SeamlessM4T v2 Unified STT + TTS (incl. Moroccan Darija ary)
        final seamless = await prov.install(HostRuntimeKind.speechSeamless);
        expect(seamless.status, HostRuntimeStatus.running);
        expect(seamless.endpointUrl, 'http://127.0.0.1:18433');
        expect(
          await File(
            p.join(
              tmpDir.path,
              'runtimes',
              'speech-seamless',
              'antic_seamless_worker.py',
            ),
          ).exists(),
          isTrue,
        );
        await prov.uninstall(HostRuntimeKind.speechSeamless);

        // 5. FFmpeg portable binaries
        final ff = await prov.install(HostRuntimeKind.ffmpeg);
        expect(ff.status, HostRuntimeStatus.ready);
        expect(ff.managedByAntic, isTrue);
        expect(ff.version, contains('7.1'));
        expect(await prov.resolvedFfplayPath(), isNotNull);
        final ffRemoved = await prov.uninstall(HostRuntimeKind.ffmpeg);
        expect(ffRemoved.status, HostRuntimeStatus.notInstalled);

        // 6. Cloudflared portable binary
        final cf = await prov.install(HostRuntimeKind.cloudflared);
        expect(cf.status, HostRuntimeStatus.ready);
        expect(cf.version, '2026.12.2');
        await prov.uninstall(HostRuntimeKind.cloudflared);

        await prov.dispose();
      },
    );

    test(
      'DefaultHostRuntimeExecEnv.downloadResumable flushes partial bytes and auto-resumes via HTTP Range after mid-stream drop',
      () async {
        final prevOverrides = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = prevOverrides);

        final payload = List<int>.generate(120000, (i) => i % 251);
        var requestCount = 0;
        final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async => srv.close(force: true));

        srv.listen((req) async {
          requestCount++;
          final range = req.headers.value(HttpHeaders.rangeHeader);
          if (requestCount == 1) {
            // First attempt: claim full Content-Length, send only half, then drop TCP socket!
            final sock = await req.response.detachSocket(writeHeaders: false);
            sock.write(
              'HTTP/1.1 200 OK\r\n'
              'Content-Length: ${payload.length}\r\n'
              'Connection: close\r\n\r\n',
            );
            sock.add(payload.sublist(0, 50000));
            await sock.flush();
            sock.destroy();
          } else {
            // Second attempt: must send Range: bytes=50000- and finish cleanly!
            var offset = 0;
            final m = RegExp(r'bytes=(\d+)-').firstMatch(range ?? '');
            if (m != null) offset = int.parse(m.group(1)!);
            final rem = payload.sublist(offset);
            req.response.statusCode = offset > 0
                ? HttpStatus.partialContent
                : HttpStatus.ok;
            req.response.headers.set(
              HttpHeaders.contentLengthHeader,
              rem.length.toString(),
            );
            req.response.add(rem);
            await req.response.close();
          }
        });

        final env = DefaultHostRuntimeExecEnv();
        final dest = p.join(tmpDir.path, 'resumed.bin');
        await env.downloadResumable(
          url: 'http://127.0.0.1:${srv.port}/artifact.bin',
          destinationPath: dest,
          chunkTimeout: const Duration(seconds: 5),
          maxRetries: 3,
        );

        expect(requestCount, 2);
        final outBytes = await File(dest).readAsBytes();
        expect(outBytes, orderedEquals(payload));
        expect(await File('$dest.part').exists(), isFalse);
      },
    );

    test(
      'macOS cloudflared & Linux Ollama resolve official self-contained archives (no Homebrew/sudo)',
      () async {
        final macEnv = _FakeHostRuntimeEnv(osName: 'macos', cpuArch: 'arm64');
        final macProv = HostRuntimeProvisioner(
          resolveBaseDirectory: () async => p.join(tmpDir.path, 'mac'),
          execEnv: macEnv,
        );
        final cf = await macProv.install(HostRuntimeKind.cloudflared);
        expect(cf.status, HostRuntimeStatus.ready);
        expect(
          macEnv.downloadedUrls.any((u) => u.contains('cloudflared-darwin-arm64.tgz')),
          isTrue,
        );
        await macProv.dispose();

        final linuxEnv = _FakeHostRuntimeEnv(osName: 'linux', cpuArch: 'x86_64');
        final linuxProv = HostRuntimeProvisioner(
          resolveBaseDirectory: () async => p.join(tmpDir.path, 'linux'),
          execEnv: linuxEnv,
        );
        final ol = await linuxProv.install(HostRuntimeKind.ollama);
        expect(ol.status, HostRuntimeStatus.running);
        expect(
          linuxEnv.downloadedUrls.any((u) => u.contains('ollama-linux-amd64.tar.zst')),
          isTrue,
        );
        await linuxProv.dispose();
      },
    );

    test(
      'RuntimeDependencyPlan includes imageio + imageio-ffmpeg and ManagedDiffusersMediaAdapter executes text_to_video',
      () async {
        const plan = RuntimeDependencyPlan(
          backend: ExecutionBackendKind.cpu,
          pytorchIndexUrl: 'https://pypi.org/simple',
          estimatedDownloadBytes: 1000,
          estimatedDiskBytes: 2000,
        );
        final reqs = plan.requirementsFor();
        expect(reqs, contains('imageio'));
        expect(reqs, contains('imageio-ffmpeg'));

        // Spin up a real local loopback mock Diffusers worker returning MP4 output.
        HttpOverrides.global = null;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async => server.close(force: true));
        final outMp4 = File(p.join(tmpDir.path, 'media', 'antic_vid_0.mp4'));
        await outMp4.parent.create(recursive: true);
        await outMp4.writeAsBytes(const [0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70]);

        Map<String, dynamic>? capturedBody;
        server.listen((req) async {
          if (req.uri.path == '/generate') {
            final raw = await utf8.decoder.bind(req).join();
            capturedBody = jsonDecode(raw) as Map<String, dynamic>;
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({'ok': true, 'job_id': 'vid-job-1'}));
            await req.response.close();
          } else if (req.uri.path == '/jobs/vid-job-1') {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'job_id': 'vid-job-1',
                  'status': 'completed',
                  'stage': 'Completed',
                  'progress': 1.0,
                  'output_paths': [outMp4.path],
                }),
              );
            await req.response.close();
          } else {
            req.response.statusCode = 404;
            await req.response.close();
          }
        });

        final dio = Dio();
        final mgr = ManagedRuntimeManager(
          dio: dio,
          prefsStore: _InMemoryPrefs(),
        );
        final adapter = ManagedDiffusersMediaAdapter(dio, mgr);
        final items = await adapter.generate(
          workspaceId: 'ws-1',
          workspaceRootPath: tmpDir.path,
          modelId: 'm-vid',
          request: MediaGenerationRequest(
            endpointUrl: 'http://127.0.0.1:${server.port}',
            task: MediaGenerationTask.textToVideo,
            prompt: 'A golden falcon soaring over emerald dunes',
            checkpointName: '/models/wan2.1-t2v',
            width: 512,
            height: 320,
            steps: 10,
            durationSeconds: 3,
            fps: 8,
          ),
          remoteProxyBaseUrl: 'http://127.0.0.1:${server.port}',
          remoteOutputDir: outMp4.parent.path,
        );

        expect(items, hasLength(1));
        expect(items.first.mimeType, 'video/mp4');
        expect(items.first.durationSeconds, 3);
        expect(items.first.fps, 8);
        expect(capturedBody?['task'], 'text_to_video');
        expect(capturedBody?['fps'], 8);
        expect(capturedBody?['num_frames'], 24);
      },
    );

    test(
      'Headless AnticServer serves /api/v1/runtimes/status and /api/v1/runtime/status with real hardware detection',
      () async {
        HttpOverrides.global = null;
        final dataDir = Directory(p.join(tmpDir.path, 'srv_data'));
        final webDir = Directory(p.join(tmpDir.path, 'srv_web'));
        await dataDir.create(recursive: true);
        await webDir.create(recursive: true);

        final srv = AnticServer(
          host: '127.0.0.1',
          port: 0,
          dataDir: dataDir,
          webDir: webDir,
          allowUnauthenticated: true,
        );
        await srv.start();
        addTearDown(() async => srv.stop());

        final dio = Dio();
        final suiteRes = await dio.get<Map<String, dynamic>>(
          'http://127.0.0.1:${srv.boundPort}/api/v1/runtimes/status',
        );
        expect(suiteRes.statusCode, 200);
        expect(suiteRes.data?['ok'], isTrue);
        final comps = suiteRes.data?['components'] as Map?;
        expect(comps, isNotNull);
        expect(
          comps!.keys,
          containsAll([
            'ollama',
            'diffusers',
            'comfyui',
            'speech_stt',
            'speech_tts',
            'ffmpeg',
            'cloudflared',
          ]),
        );

        final rtRes = await dio.get<Map<String, dynamic>>(
          'http://127.0.0.1:${srv.boundPort}/api/v1/runtime/status',
        );
        expect(rtRes.statusCode, 200);
        final hw = rtRes.data?['hardwareProfile'] as Map?;
        expect(hw, isNotNull);
        expect((hw!['cpuCores'] as num).toInt(), greaterThan(0));
      },
    );
  });
}
