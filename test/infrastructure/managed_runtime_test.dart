import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/domain/media/media_generation.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/runtime/hardware_profile.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/domain/runtime/model_compatibility_registry.dart';
import 'package:antic/infrastructure/media/managed_diffusers_adapter.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/persistence/drift_app_prefs_store.dart';
import 'package:antic/infrastructure/runtime/hardware_detector.dart';
import 'package:antic/infrastructure/runtime/managed_runtime_manager.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeWorkerProcess implements ManagedWorkerProcess {
  final _exitCompleter = Completer<int>();
  final _logs = StreamController<String>.broadcast();

  @override
  Future<int> get exitCode => _exitCompleter.future;

  @override
  Stream<String> get outputLines => _logs.stream;

  @override
  Future<void> kill() async {
    if (!_exitCompleter.isCompleted) _exitCompleter.complete(0);
    await _logs.close();
  }
}

class _FakeRuntimeEnv implements ManagedRuntimeEnvironment {
  _FakeRuntimeEnv(this.baseDir, {this.failFirstDownload = false});

  final String baseDir;
  bool failFirstDownload;
  int downloadCalls = 0;
  int pipInstallCalls = 0;
  int spawnCalls = 0;
  bool resumedFromPart = false;

  @override
  Future<String> defaultBaseDirectory() async => baseDir;

  @override
  Future<void> downloadResumable({
    required String url,
    required String destinationPath,
    String expectedSha256 = '',
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    downloadCalls++;
    final partFile = File('$destinationPath.part');
    await partFile.parent.create(recursive: true);
    if (failFirstDownload) {
      failFirstDownload = false;
      await partFile.writeAsBytes(const [1, 2, 3, 4]);
      onProgress?.call(4, 100);
      throw Exception('Simulated network drop during download');
    }
    if (await partFile.exists()) {
      resumedFromPart = true;
    }
    await partFile.writeAsBytes(utf8.encode('fake-standalone-python-archive'));
    onProgress?.call(100, 100);
    final dest = File(destinationPath);
    if (await dest.exists()) await dest.delete();
    await partFile.rename(dest.path);
  }

  @override
  Future<void> extractTarGz({
    required String archivePath,
    required String targetDir,
  }) async {
    final pyDir = Directory(p.join(targetDir, 'python'));
    await pyDir.create(recursive: true);
    final exeName = Platform.isWindows ? 'python.exe' : 'bin/python3';
    final exeFile = File(p.join(pyDir.path, exeName));
    await exeFile.parent.create(recursive: true);
    await exeFile.writeAsString('stub-python');
  }

  @override
  Future<CommandExecResult> runProcess(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
    Duration timeout = const Duration(minutes: 25),
    void Function(String line)? onOutput,
  }) async {
    if (arguments.contains('pip')) {
      pipInstallCalls++;
      onOutput?.call('Successfully installed torch diffusers transformers');
      return const CommandExecResult(exitCode: 0, stdout: 'ok', stderr: '');
    }
    // Verification import check
    return const CommandExecResult(
      exitCode: 0,
      stdout: '{"torch":"2.5.1+cu124","diffusers":"0.32.2","cuda":true}',
      stderr: '',
    );
  }

  @override
  Future<ManagedWorkerProcess> spawnWorker({
    required String pythonExecutable,
    required String workerScriptPath,
    required int port,
    Map<String, String>? environment,
  }) async {
    spawnCalls++;
    return _FakeWorkerProcess();
  }
}

HardwareDetector _detectorForProfile(HardwareProfile profile) {
  return HardwareDetector(
    commandRunner: (exe, args, {timeout = const Duration(seconds: 8)}) async {
      if (exe == 'nvidia-smi') {
        final nv = profile.gpus.where((g) => g.vendor == GpuVendor.nvidia);
        if (nv.isEmpty) {
          return const CommandExecResult(exitCode: 1, stdout: '', stderr: 'no');
        }
        if (args.isEmpty) {
          return CommandExecResult(
            exitCode: 0,
            stdout: 'CUDA Version: ${nv.first.maxCudaVersion}',
            stderr: '',
          );
        }
        return CommandExecResult(
          exitCode: 0,
          stdout: nv
              .map((g) => '${g.name}, ${g.vramMb}, ${g.driverVersion}')
              .join('\n'),
          stderr: '',
        );
      }
      if (exe == 'powershell.exe') {
        return CommandExecResult(
          exitCode: 0,
          stdout: jsonEncode({
            'totalRamKb': profile.totalRamMb * 1024,
            'freeRamKb': profile.availableRamMb * 1024,
            'freeDiskBytes': profile.availableDiskBytes,
            'gpus': [
              for (final g in profile.gpus)
                {
                  'name': g.name,
                  'vramBytes': g.vramMb * 1024 * 1024,
                  'driver': g.driverVersion,
                },
            ],
          }),
          stderr: '',
        );
      }
      return const CommandExecResult(exitCode: 1, stdout: '', stderr: '');
    },
  );
}

void main() {
  late Directory tempRoot;
  late AppDatabase db;
  late AppPrefsStore prefs;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('antic_managed_rt_test_');
    db = AppDatabase(NativeDatabase.memory());
    prefs = DriftAppPrefsStore(db);
  });

  tearDown(() async {
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  final nvidiaWinProfile = HardwareProfile(
    osName: 'windows',
    osVersion: 'Windows 11',
    cpuArch: 'x86_64',
    cpuCores: 16,
    totalRamMb: 32768,
    availableRamMb: 24000,
    availableDiskBytes: 120 * 1024 * 1024 * 1024,
    gpus: const [
      GpuDeviceInfo(
        name: 'NVIDIA GeForce RTX 4070',
        vendor: GpuVendor.nvidia,
        vramMb: 12288,
        driverVersion: '566.36',
        maxCudaVersion: '12.7',
      ),
    ],
    detectedAt: DateTime(2026),
  );

  test('1 & 5: Fresh install without system Python installs isolated ANTIC runtime', () async {
    final env = _FakeRuntimeEnv(tempRoot.path);
    final mgr = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );

    await mgr.initialize();
    expect(mgr.state.status, ManagedRuntimeStatus.notInstalled);

    final reused = await mgr.installOrReuse();
    expect(reused, isFalse);
    expect(mgr.state.status, ManagedRuntimeStatus.installedStopped);
    expect(mgr.state.backend, ExecutionBackendKind.cuda124);
    expect(File(mgr.state.pythonExecutable).existsSync(), isTrue);
    expect(File(mgr.state.workerScriptPath).existsSync(), isTrue);
    expect(
      File(mgr.state.workerScriptPath).readAsStringSync(),
      contains('trust_remote_code=False'),
    );
    expect(env.downloadCalls, 1);
    expect(env.pipInstallCalls, 2); // 1 for CUDA torch (--index-url) + 1 for HF packages
  });

  test('2: NVIDIA Windows with compatible drivers selects verified PyTorch cu124', () {
    final assessment = HardwareCompatibilityAnalyzer.assess(nvidiaWinProfile);
    expect(assessment.canRunImageGeneration, isTrue);
    expect(assessment.canRunGpuAccelerated, isTrue);
    expect(assessment.selectedBackend, ExecutionBackendKind.cuda124);
    expect(assessment.dependencyPlan!.torchVersion, 'latest');
    expect(assessment.dependencyPlan!.pytorchIndexUrl, contains('cu124'));
    expect(assessment.dependencyPlan!.pinnedRequirements, contains('torch'));
    expect(assessment.dependencyPlan!.pinnedRequirements, contains('diffusers'));
  });

  test('3: Unsupported GPU / low RAM explains limitation and never installs CUDA', () {
    final outdatedNvLowRam = HardwareProfile(
      osName: 'windows',
      osVersion: 'Windows 10',
      cpuArch: 'x86_64',
      cpuCores: 4,
      totalRamMb: 8192,
      availableRamMb: 4000,
      availableDiskBytes: 50 * 1024 * 1024 * 1024,
      gpus: const [
        GpuDeviceInfo(
          name: 'NVIDIA GeForce GTX 950',
          vendor: GpuVendor.nvidia,
          vramMb: 2048,
          driverVersion: '450.00',
          maxCudaVersion: '11.0',
        ),
      ],
      detectedAt: DateTime(2026),
    );
    final a1 = HardwareCompatibilityAnalyzer.assess(outdatedNvLowRam);
    expect(a1.canRunImageGeneration, isFalse);
    expect(a1.selectedBackend, ExecutionBackendKind.unsupported);
    expect(a1.selectedBackend.isCuda, isFalse);
    expect(a1.blockingIssues, isNotEmpty);

    // AMD Windows with sufficient RAM does NOT blindly install CUDA
    final amdWin = HardwareProfile(
      osName: 'windows',
      osVersion: 'Windows 11',
      cpuArch: 'x86_64',
      cpuCores: 8,
      totalRamMb: 32768,
      availableRamMb: 20000,
      availableDiskBytes: 80 * 1024 * 1024 * 1024,
      gpus: const [
        GpuDeviceInfo(
          name: 'AMD Radeon RX 7800 XT',
          vendor: GpuVendor.amd,
          vramMb: 16384,
          driverVersion: '24.10.1',
        ),
      ],
      detectedAt: DateTime(2026),
    );
    final a2 = HardwareCompatibilityAnalyzer.assess(amdWin);
    expect(a2.selectedBackend.isCuda, isFalse);
    expect(a2.selectedBackend, ExecutionBackendKind.cpu);
    expect(a2.warnings.join(' '), contains('AMD'));
  });

  test('4: CPU-only system with >=12GB RAM selects CPU fallback with honest speed warning', () {
    final cpuOnly = HardwareProfile(
      osName: 'windows',
      osVersion: 'Windows 11',
      cpuArch: 'x86_64',
      cpuCores: 8,
      totalRamMb: 16384,
      availableRamMb: 12000,
      availableDiskBytes: 60 * 1024 * 1024 * 1024,
      gpus: const [],
      detectedAt: DateTime(2026),
    );
    final assessment = HardwareCompatibilityAnalyzer.assess(cpuOnly);
    expect(assessment.canRunImageGeneration, isTrue);
    expect(assessment.canRunGpuAccelerated, isFalse);
    expect(assessment.selectedBackend, ExecutionBackendKind.cpu);
    expect(assessment.dependencyPlan!.torchVersion, 'latest');
    expect(assessment.dependencyPlan!.pytorchIndexUrl, contains('/cpu'));
    expect(assessment.warnings.join(' '), contains('CPU-only'));
  });

  test('6: Second compatible model reuses installed runtime without duplicating install', () async {
    final env = _FakeRuntimeEnv(tempRoot.path);
    final mgr = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    await mgr.initialize();
    final firstReused = await mgr.installOrReuse();
    expect(firstReused, isFalse);
    expect(env.downloadCalls, 1);
    expect(env.pipInstallCalls, 2);

    final secondReused = await mgr.installOrReuse();
    expect(secondReused, isTrue);
    expect(env.downloadCalls, 1);
    expect(env.pipInstallCalls, 2);
  });

  test('7 & 8: Two workspaces share downloaded model; removing one ref or uninstalling runtime preserves weights', () async {
    final repo = DriftModelRepository(db);
    final sharedWeightFile = File(p.join(tempRoot.path, 'models', 'z-image-turbo', 'model.safetensors'));
    await sharedWeightFile.parent.create(recursive: true);
    await sharedWeightFile.writeAsString('weights-bytes');

    final m1 = WorkspaceModel(
      id: 'm-ws1',
      workspaceId: 'ws-1',
      name: 'Z-Image Turbo',
      modelIdentifier: 'Tongyi-MAI/Z-Image-Turbo',
      category: ModelCategory.localArtifact,
      source: ModelAcquisitionSource.huggingFace,
      sourceRepo: 'Tongyi-MAI/Z-Image-Turbo',
      format: ModelFormat.safetensors,
      localPath: sharedWeightFile.parent.path,
      checksumSha256: 'abc123',
      capabilitiesJson: ModelModalityCapability.encodeSet(const {
        ModelModalityCapability.imageGeneration,
      }),
      createdAt: DateTime(2026),
    );
    await repo.saveModel(m1);

    // Workspace 2 discovers & reuses the exact same shared model on host
    final reusable = await repo.findReusableModelOnHost(
      hostWorkspaceIds: const ['ws-1', 'ws-2'],
      sourceRepo: 'Tongyi-MAI/Z-Image-Turbo',
      modelIdentifier: 'Tongyi-MAI/Z-Image-Turbo',
    );
    expect(reusable, isNotNull);
    expect(reusable!.localPath, sharedWeightFile.parent.path);

    final m2 = WorkspaceModel(
      id: 'm-ws2',
      workspaceId: 'ws-2',
      name: m1.name,
      modelIdentifier: m1.modelIdentifier,
      category: m1.category,
      source: m1.source,
      sourceRepo: m1.sourceRepo,
      format: m1.format,
      localPath: m1.localPath,
      checksumSha256: m1.checksumSha256,
      capabilitiesJson: m1.capabilitiesJson,
      createdAt: m1.createdAt,
    );
    await repo.saveModel(m2);

    // Removing ws-1 reference leaves refCount == 1 so weights stay intact
    final otherRefs = await repo.countReferencesToLocalPath(
      m1.localPath,
      excludeModelId: m1.id,
    );
    expect(otherRefs, 1);
    await repo.deleteModel(m1.id);
    expect(sharedWeightFile.existsSync(), isTrue);

    // Uninstalling ANTIC Managed Runtime also NEVER deletes model weights
    final env = _FakeRuntimeEnv(tempRoot.path);
    final mgr = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    await mgr.initialize();
    await mgr.installOrReuse();
    await mgr.uninstall();
    expect(mgr.state.status, ManagedRuntimeStatus.notInstalled);
    expect(sharedWeightFile.existsSync(), isTrue);
  });

  test('9: Interrupted dependency download cleans staging and recovers via .part resume', () async {
    final env = _FakeRuntimeEnv(tempRoot.path, failFirstDownload: true);
    final mgr = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    await mgr.initialize();

    await expectLater(mgr.installOrReuse(), throwsException);
    expect(mgr.state.status, ManagedRuntimeStatus.error);
    expect(Directory(p.join(mgr.state.installPath, '.staging')).existsSync(), isFalse);

    // Retry recovers seamlessly using preserved .part file
    final reused = await mgr.installOrReuse();
    expect(reused, isFalse);
    expect(env.resumedFromPart, isTrue);
    expect(mgr.state.status, ManagedRuntimeStatus.installedStopped);
  });

  test('10: Runtime failure/corruption is detected and repaired without deleting weights', () async {
    final env = _FakeRuntimeEnv(tempRoot.path);
    final mgr = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    await mgr.initialize();
    await mgr.installOrReuse();

    // Corrupt worker script on disk
    await File(mgr.state.workerScriptPath).delete();
    final health = await mgr.checkHealth();
    expect(health.healthy, isFalse);
    expect(mgr.state.status, ManagedRuntimeStatus.degraded);

    // Repair restores runtime cleanly
    await mgr.repair();
    expect(mgr.state.status, ManagedRuntimeStatus.installedStopped);
    expect(File(mgr.state.workerScriptPath).existsSync(), isTrue);
  });

  test('11: Actual image generation saves PNG output into workspace/media/', () async {
    final workspaceDir = await Directory(p.join(tempRoot.path, 'ws_aurora')).create(recursive: true);

    // Spin up a real local HTTP server implementing the exact worker protocol
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    final jobs = <String, Map<String, dynamic>>{};
    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      if (req.method == 'GET' && path == '/health') {
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'ok': true,
            'status': 'healthy',
            'torch_version': '2.5.1+cu124',
            'diffusers_version': '0.32.2',
            'device': 'cuda',
            'cuda_available': true,
          }));
        await req.response.close();
        return;
      }
      if (req.method == 'POST' && path == '/generate') {
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        final outDir = body['output_dir'] as String;
        final batch = (body['batch_size'] as num?)?.toInt() ?? 1;
        final saved = <String>[];
        for (var i = 0; i < batch; i++) {
          final f = File(p.join(outDir, 'test_gen_$i.png'));
          await f.parent.create(recursive: true);
          // Minimal valid PNG header bytes
          await f.writeAsBytes(const [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 0]);
          saved.add(f.path);
        }
        const jobId = 'job-42';
        jobs[jobId] = {
          'job_id': jobId,
          'status': 'completed',
          'stage': 'Completed',
          'progress': 1.0,
          'output_paths': saved,
        };
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': true, 'job_id': jobId}));
        await req.response.close();
        return;
      }
      if (req.method == 'GET' && path.startsWith('/jobs/')) {
        final id = path.substring('/jobs/'.length);
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(jobs[id] ?? {'status': 'failed'}));
        await req.response.close();
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    });

    final env = _FakeRuntimeEnv(tempRoot.path);
    final dio = Dio();
    final mgr = ManagedRuntimeManager(
      dio: dio,
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
      port: server.port,
    );
    await mgr.initialize();
    await mgr.installOrReuse();

    final adapter = ManagedDiffusersMediaAdapter(dio, mgr);
    final outputs = await adapter.generate(
      workspaceId: 'ws-aurora',
      workspaceRootPath: workspaceDir.path,
      modelId: 'Tongyi-MAI/Z-Image-Turbo',
      request: MediaGenerationRequest(
        task: MediaGenerationTask.textToImage,
        backend: MediaGenerationBackendKind.anticManagedDiffusers,
        endpointUrl: mgr.state.endpointUrl,
        checkpointName: 'Tongyi-MAI/Z-Image-Turbo',
        prompt: 'Emerald geometric skyline at dusk',
        width: 1024,
        height: 1024,
        steps: 8,
        cfgScale: 0.0,
        seed: 42,
        batchSize: 2,
      ),
    );

    expect(outputs.length, 2);
    for (final item in outputs) {
      expect(item.filePath, startsWith(p.join(workspaceDir.path, 'media')));
      expect(File(item.filePath).existsSync(), isTrue);
      expect(item.mimeType, 'image/png');
    }
  });

  test('12: Restarting ANTIC preserves runtime installation state from persistent store', () async {
    final env = _FakeRuntimeEnv(tempRoot.path);
    final mgr1 = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    await mgr1.initialize();
    await mgr1.installOrReuse();
    final installedPath = mgr1.state.installPath;

    // Simulate ANTIC restart with a fresh ManagedRuntimeManager sharing Drift prefs
    final mgr2 = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    final restored = await mgr2.initialize();
    expect(
      restored.status,
      anyOf(
        ManagedRuntimeStatus.installedStopped,
        ManagedRuntimeStatus.runningHealthy,
      ),
    );
    expect(restored.installPath, installedPath);
    expect(restored.backend, ExecutionBackendKind.cuda124);
    expect(await mgr2.installOrReuse(), isTrue);
  });

  test('13: Incompatible Hugging Face repository is rejected BEFORE large downloads', () {
    final hw = HardwareCompatibilityAnalyzer.assess(nvidiaWinProfile);
    final eval = ModelCompatibilityRegistry.evaluateForManagedRuntime(
      repoId: 'random-org/non-diffusers-gguf-llm',
      hardware: hw,
      repoFiles: const ['README.md', 'model-q4.gguf'],
    );
    expect(eval.compatible, isFalse);
    expect(eval.executableNow, isFalse);
    expect(eval.blockingIssues.join(' '), contains('model_index.json'));
  });

  test('14: Video models (Wan 2.2 & LTX-Video) report compatibility without falsely claiming operational', () async {
    final hw = HardwareCompatibilityAnalyzer.assess(nvidiaWinProfile);
    for (final repo in const [
      'Wan-AI/Wan2.2-T2V-A14B-Diffusers',
      'Lightricks/LTX-Video',
    ]) {
      final eval = ModelCompatibilityRegistry.evaluateForManagedRuntime(
        repoId: repo,
        hardware: hw,
      );
      expect(eval.compatible, isTrue);
      expect(eval.executableNow, isFalse);
      expect(
        eval.spec?.supportStatus,
        ModelSupportStatus.compatiblePendingValidation,
      );
      expect(eval.blockingIssues.join(' '), contains('NOT yet operational'));
    }

    // Video generation is wired through ManagedDiffusersMediaAdapter and
    // requires an installed managed runtime before running.
    final env = _FakeRuntimeEnv(tempRoot.path);
    final mgr = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    final adapter = ManagedDiffusersMediaAdapter(Dio(), mgr);
    await expectLater(
      adapter.generate(
        workspaceId: 'ws-1',
        workspaceRootPath: tempRoot.path,
        modelId: 'Wan-AI/Wan2.2-T2V-A14B-Diffusers',
        request: const MediaGenerationRequest(
          task: MediaGenerationTask.textToVideo,
          backend: MediaGenerationBackendKind.anticManagedDiffusers,
          endpointUrl: 'http://127.0.0.1:18420',
          checkpointName: 'Wan-AI/Wan2.2-T2V-A14B-Diffusers',
          prompt: 'Ocean waves',
        ),
      ),
      throwsA(
        predicate<Object>(
          (e) => e.toString().contains('ANTIC Managed Runtime is not installed'),
        ),
      ),
    );
  });

  test('15: Version preferences pin user-selected versions and upgradePackages runs in-place', () async {
    final env = _FakeRuntimeEnv(tempRoot.path);
    final mgr = ManagedRuntimeManager(
      dio: Dio(),
      prefsStore: prefs,
      hardwareDetector: _detectorForProfile(nvidiaWinProfile),
      environment: env,
    );
    await mgr.initialize();
    await mgr.installOrReuse();
    expect(env.downloadCalls, 1);
    expect(env.pipInstallCalls, 2);

    final hw = HardwareCompatibilityAnalyzer.assess(nvidiaWinProfile);
    final pinned = hw.dependencyPlan!.requirementsFor(
      const RuntimeVersionPreferences(
        diffusersVersion: '0.43.0',
        transformersVersion: '4.51.0',
        torchVersion: 'latest',
      ),
    );
    expect(pinned, contains('diffusers==0.43.0'));
    expect(pinned, contains('transformers==4.51.0'));
    expect(pinned, contains('torch'));

    // In-place upgrade does NOT re-download standalone Python
    await mgr.upgradePackages(
      preferences: const RuntimeVersionPreferences(
        autoUpdate: true,
        diffusersVersion: '0.43.0',
      ),
    );
    expect(env.downloadCalls, 1);
    expect(env.pipInstallCalls, 4);
    expect(mgr.state.versionPreferences.diffusersVersion, '0.43.0');
    expect(mgr.state.status, ManagedRuntimeStatus.installedStopped);
  });

  test('16: HardwareMemoryFitEvaluator gates oversized models and honors HardwareScaleConfig', () {
    final laptop16Gb = HardwareProfile(
      osName: 'windows',
      osVersion: 'Windows 11',
      cpuArch: 'x86_64',
      cpuCores: 16,
      totalRamMb: 16000,
      availableRamMb: 8000,
      availableDiskBytes: 50 * 1024 * 1024 * 1024,
      gpus: const [
        GpuDeviceInfo(
          name: 'NVIDIA GeForce RTX 3050 Laptop GPU',
          vendor: GpuVendor.nvidia,
          vramMb: 4096,
          driverVersion: '610.78',
          maxCudaVersion: '13.3',
        ),
      ],
      detectedAt: DateTime(2026),
    );

    // 15 GB model exceeds 85% usable budget of 16 GB RAM -> gated
    final oversized = HardwareMemoryFitEvaluator.evaluate(
      modelBytes: 15 * 1024 * 1024 * 1024,
      hardware: laptop16Gb,
    );
    expect(oversized.level, HardwareFitLevel.exceedsHardware);
    expect(oversized.shouldGateDownload, isTrue);

    // 3 GB model fits comfortably in 4 GB VRAM -> allowed
    final small = HardwareMemoryFitEvaluator.evaluate(
      modelBytes: 3 * 1024 * 1024 * 1024,
      hardware: laptop16Gb,
    );
    expect(small.level, HardwareFitLevel.comfortable);
    expect(small.shouldGateDownload, isFalse);

    // User adds +16 GB Hardware Scale (swap/pagefile/RAM upgrade) -> now allowed
    final scaled = HardwareMemoryFitEvaluator.evaluate(
      modelBytes: 15 * 1024 * 1024 * 1024,
      hardware: laptop16Gb,
      scale: const HardwareScaleConfig(extraMemoryGb: 16),
    );
    expect(scaled.shouldGateDownload, isFalse);
  });
}
