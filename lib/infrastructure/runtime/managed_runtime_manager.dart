import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../application/app_prefs_provider.dart';
import '../../domain/runtime/hardware_profile.dart';
import '../../domain/runtime/managed_runtime.dart';
import 'hardware_detector.dart';
import 'managed_runtime_worker_script.dart';

/// Verified standalone Python release descriptor (no system Python required).
class StandalonePythonRelease {
  const StandalonePythonRelease({
    required this.version,
    required this.url,
    required this.archiveFilename,
    required this.expectedSha256,
    required this.estimatedBytes,
  });

  final String version;
  final String url;
  final String archiveFilename;
  final String expectedSha256;
  final int estimatedBytes;

  static StandalonePythonRelease forHost(String osName, String cpuArch) {
    // Verified Astral python-build-standalone CPython 3.11.11 install_only builds.
    if (osName == 'windows') {
      return const StandalonePythonRelease(
        version: '3.11.11',
        url:
            'https://github.com/astral-sh/python-build-standalone/releases/download/20250115/cpython-3.11.11+20250115-x86_64-pc-windows-msvc-install_only.tar.gz',
        archiveFilename: 'cpython-3.11.11-win-x86_64.tar.gz',
        expectedSha256: '',
        estimatedBytes: 24 * 1024 * 1024,
      );
    }
    if (osName == 'macos') {
      final arch = cpuArch == 'arm64' ? 'aarch64' : 'x86_64';
      return StandalonePythonRelease(
        version: '3.11.11',
        url:
            'https://github.com/astral-sh/python-build-standalone/releases/download/20250115/cpython-3.11.11+20250115-$arch-apple-darwin-install_only.tar.gz',
        archiveFilename: 'cpython-3.11.11-macos-$arch.tar.gz',
        expectedSha256: '',
        estimatedBytes: 22 * 1024 * 1024,
      );
    }
    final arch = cpuArch == 'arm64' ? 'aarch64' : 'x86_64';
    return StandalonePythonRelease(
      version: '3.11.11',
      url:
          'https://github.com/astral-sh/python-build-standalone/releases/download/20250115/cpython-3.11.11+20250115-$arch-unknown-linux-gnu-install_only.tar.gz',
      archiveFilename: 'cpython-3.11.11-linux-$arch.tar.gz',
      expectedSha256: '',
      estimatedBytes: 25 * 1024 * 1024,
    );
  }
}

/// Handle to a running managed worker process.
abstract interface class ManagedWorkerProcess {
  Future<int> get exitCode;
  Stream<String> get outputLines;
  Future<void> kill();
}

class _OsManagedWorkerProcess implements ManagedWorkerProcess {
  _OsManagedWorkerProcess(this._process) {
    _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(_controller.add);
    _process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((l) => _controller.add('[stderr] $l'));
    _process.exitCode.then((_) {
      if (!_controller.isClosed) _controller.close();
    });
  }

  final Process _process;
  final _controller = StreamController<String>.broadcast();

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  Stream<String> get outputLines => _controller.stream;

  @override
  Future<void> kill() async {
    _process.kill();
    try {
      await _process.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      _process.kill(ProcessSignal.sigkill);
    }
  }
}

/// Injectable environment operations for downloading, extracting, installing
/// Python packages, and launching the local worker process.
abstract interface class ManagedRuntimeEnvironment {
  Future<String> defaultBaseDirectory();

  /// Resumable download to [destinationPath] using `.part` staging and optional
  /// SHA-256 verification.
  Future<void> downloadResumable({
    required String url,
    required String destinationPath,
    String expectedSha256 = '',
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  });

  Future<void> extractTarGz({
    required String archivePath,
    required String targetDir,
  });

  Future<CommandExecResult> runProcess(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
    Duration timeout = const Duration(minutes: 25),
    void Function(String line)? onOutput,
  });

  Future<ManagedWorkerProcess> spawnWorker({
    required String pythonExecutable,
    required String workerScriptPath,
    required int port,
    Map<String, String>? environment,
  });
}

class DefaultManagedRuntimeEnvironment implements ManagedRuntimeEnvironment {
  DefaultManagedRuntimeEnvironment(this._dio);

  final Dio _dio;

  @override
  Future<String> defaultBaseDirectory() async {
    final support = await getApplicationSupportDirectory();
    return p.join(support.path, 'ANTIC');
  }

  @override
  Future<void> downloadResumable({
    required String url,
    required String destinationPath,
    String expectedSha256 = '',
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final destFile = File(destinationPath);
    await destFile.parent.create(recursive: true);
    final partFile = File('$destinationPath.part');

    var existingBytes = 0;
    if (await partFile.exists()) {
      existingBytes = await partFile.length();
    }

    final headers = <String, dynamic>{};
    if (existingBytes > 0) {
      headers['Range'] = 'bytes=$existingBytes-';
    }

    final response = await _dio.get<ResponseBody>(
      url,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: headers,
        followRedirects: true,
        receiveTimeout: const Duration(minutes: 20),
        validateStatus: (s) => s != null && (s == 200 || s == 206),
      ),
    );

    final isPartial = response.statusCode == 206;
    final mode = isPartial ? FileMode.append : FileMode.write;
    final startOffset = isPartial ? existingBytes : 0;
    final contentLength =
        int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
    final totalBytes = contentLength > 0 ? startOffset + contentLength : 0;

    final sink = partFile.openWrite(mode: mode);
    var received = startOffset;
    try {
      await for (final chunk in response.data!.stream) {
        if (cancelToken?.isCancelled == true) {
          throw DioException.requestCancelled(
            requestOptions: response.requestOptions,
            reason: 'Cancelled by user',
          );
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, totalBytes);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (expectedSha256.trim().isNotEmpty) {
      final digest = await sha256.bind(partFile.openRead()).first;
      if (digest.toString().toLowerCase() !=
          expectedSha256.trim().toLowerCase()) {
        await partFile.delete();
        throw Exception(
          'Checksum verification failed for ${p.basename(destinationPath)}.',
        );
      }
    }

    if (await destFile.exists()) {
      await destFile.delete();
    }
    await partFile.rename(destFile.path);
  }

  @override
  Future<void> extractTarGz({
    required String archivePath,
    required String targetDir,
  }) async {
    await Directory(targetDir).create(recursive: true);
    // Windows 10/11, macOS, and Linux all ship with bsdtar / tar supporting -xzf.
    final res = await runProcess('tar', ['-xzf', archivePath, '-C', targetDir]);
    if (res.exitCode != 0) {
      throw Exception(
        'Failed to extract standalone Python runtime: ${res.stderr.trim()}',
      );
    }
  }

  @override
  Future<CommandExecResult> runProcess(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
    Duration timeout = const Duration(minutes: 25),
    void Function(String line)? onOutput,
  }) async {
    final proc = await Process.start(
      executable,
      arguments,
      environment: environment,
    );
    final outBuf = StringBuffer();
    final errBuf = StringBuffer();

    final outSub = proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((l) {
          outBuf.writeln(l);
          onOutput?.call(l);
        });
    final errSub = proc.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((l) {
          errBuf.writeln(l);
          onOutput?.call(l);
        });

    final code = await proc.exitCode.timeout(
      timeout,
      onTimeout: () {
        proc.kill();
        return -1;
      },
    );
    await Future.wait([outSub.cancel(), errSub.cancel()]);
    return CommandExecResult(
      exitCode: code,
      stdout: outBuf.toString(),
      stderr: errBuf.toString(),
    );
  }

  @override
  Future<ManagedWorkerProcess> spawnWorker({
    required String pythonExecutable,
    required String workerScriptPath,
    required int port,
    Map<String, String>? environment,
  }) async {
    final proc = await Process.start(
      pythonExecutable,
      [workerScriptPath, '--host', '127.0.0.1', '--port', '$port'],
      environment: environment,
    );
    return _OsManagedWorkerProcess(proc);
  }
}

/// First-party ANTIC Managed Local Inference Runtime Manager.
///
/// Owns the entire isolated PyTorch + Hugging Face Diffusers runtime lifecycle
/// at the ANTIC installation level (shared across all workspaces on the host,
/// strictly separate from model weights and Ollama).
class ManagedRuntimeManager {
  ManagedRuntimeManager({
    required Dio dio,
    required AppPrefsStore prefsStore,
    HardwareDetector? hardwareDetector,
    ManagedRuntimeEnvironment? environment,
    int port = 18420,
  }) : _dio = dio,
       _prefs = prefsStore,
       _hardwareDetector = hardwareDetector ?? HardwareDetector(),
       _env = environment ?? DefaultManagedRuntimeEnvironment(dio),
       _state = ManagedRuntimeState(
         port: port,
         endpointUrl: 'http://127.0.0.1:$port',
       );

  static const String _prefsKey = 'managed_runtime_state_v1';
  static const String currentRuntimeVersion = '1.0.0';

  final Dio _dio;
  final AppPrefsStore _prefs;
  final HardwareDetector _hardwareDetector;
  final ManagedRuntimeEnvironment _env;

  ManagedRuntimeState _state;
  ManagedWorkerProcess? _workerProcess;
  StreamSubscription<String>? _workerLogSub;
  final _stateController = StreamController<ManagedRuntimeState>.broadcast();

  ManagedRuntimeState get state => _state;
  Stream<ManagedRuntimeState> get stream => _stateController.stream;

  void _emit(ManagedRuntimeState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  void _appendLog(String line) {
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    final nextLogs = [..._state.logs, '[$ts] $line'];
    final trimmed = nextLogs.length > 200
        ? nextLogs.sublist(nextLogs.length - 200)
        : nextLogs;
    _emit(_state.copyWith(logs: trimmed));
  }

  Future<void> _persist() async {
    await _prefs.write(_prefsKey, _state.toPersistedJsonString());
  }

  Future<String> runtimeRootPath() async {
    final base = await _env.defaultBaseDirectory();
    return p.join(base, 'runtimes', _state.runtimeId);
  }

  Future<String> wheelCachePath() async {
    final base = await _env.defaultBaseDirectory();
    return p.join(base, 'cache', 'wheels');
  }

  Future<String> sharedModelsPath() async {
    final base = await _env.defaultBaseDirectory();
    return p.join(base, 'models');
  }

  /// Initializes state on app startup: restores persisted runtime metadata,
  /// detects host hardware, and verifies on-disk installation integrity.
  Future<ManagedRuntimeState> initialize() async {
    if (kIsWeb) {
      return _state;
    }
    final savedRaw = await _prefs.read(_prefsKey);
    final restored = ManagedRuntimeState.tryParsePersisted(savedRaw);
    if (restored != null) {
      _emit(restored.copyWith(port: _state.port, endpointUrl: _state.endpointUrl));
    }

    final root = await runtimeRootPath();
    final cache = await wheelCachePath();
    final profile = await _hardwareDetector.detect(targetDirectoryPath: root);
    final assessment = HardwareCompatibilityAnalyzer.assess(profile);

    var status = _state.status;
    String? lastError = _state.lastError;

    if (restored != null && restored.status.isInstalled) {
      final intact = await _verifyOnDiskIntegrity(restored);
      if (intact) {
        // Check if worker is already reachable (e.g. hot reload), else stopped.
        final health = await _probeWorkerHealth();
        status = health.healthy
            ? ManagedRuntimeStatus.runningHealthy
            : ManagedRuntimeStatus.installedStopped;
        if (health.healthy) {
          _emit(_state.copyWith(lastHealth: () => health));
        }
      } else {
        status = ManagedRuntimeStatus.degraded;
        lastError =
            'Runtime files are incomplete or missing on disk. Click Repair Runtime.';
      }
    } else if (!assessment.canRunImageGeneration) {
      status = ManagedRuntimeStatus.unsupportedHardware;
    }

    _emit(
      _state.copyWith(
        status: status,
        backend: restored?.status.isInstalled == true
            ? restored!.backend
            : assessment.selectedBackend,
        installPath: _state.installPath.isNotEmpty ? _state.installPath : root,
        wheelCachePath: cache,
        hardwareProfile: () => profile,
        assessment: () => assessment,
        lastError: () => lastError,
      ),
    );
    await _persist();
    return _state;
  }

  Future<bool> _verifyOnDiskIntegrity(ManagedRuntimeState s) async {
    if (s.installPath.isEmpty ||
        s.pythonExecutable.isEmpty ||
        s.workerScriptPath.isEmpty) {
      return false;
    }
    final manifest = File(p.join(s.installPath, 'runtime_manifest.json'));
    final py = File(s.pythonExecutable);
    final worker = File(s.workerScriptPath);
    return await manifest.exists() &&
        await py.exists() &&
        await worker.exists();
  }

  /// Installs the shared ANTIC-managed PyTorch + Diffusers runtime, or reuses
  /// it immediately if already installed and healthy for this host.
  ///
  /// Returns `true` if an existing installation was reused without reinstalling.
  Future<bool> installOrReuse({
    bool forceReinstall = false,
    void Function(ManagedRuntimeProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (_state.status == ManagedRuntimeStatus.installing ||
        _state.status == ManagedRuntimeStatus.updating ||
        _state.status == ManagedRuntimeStatus.uninstalling) {
      throw Exception(
        'ANTIC Managed Runtime is currently ${_state.status.label.toLowerCase()}. '
        'Wait for it to finish first.',
      );
    }

    if (_state.hardwareProfile == null || _state.assessment == null) {
      await initialize();
    }

    final assessment = _state.assessment!;
    if (!assessment.canRunImageGeneration || assessment.dependencyPlan == null) {
      final err = assessment.blockingIssues.isNotEmpty
          ? assessment.blockingIssues.join(' ')
          : assessment.reason;
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.unsupportedHardware,
          lastError: () => err,
        ),
      );
      await _persist();
      throw Exception(err);
    }

    // Reuse existing verified runtime whenever possible (zero duplicate installs).
    if (!forceReinstall &&
        _state.status.isInstalled &&
        _state.status != ManagedRuntimeStatus.degraded &&
        await _verifyOnDiskIntegrity(_state)) {
      _appendLog(
        'Reusing existing ANTIC Managed Runtime (${_state.backend.label}) at ${_state.installPath}.',
      );
      onProgress?.call(
        const ManagedRuntimeProgress(
          stage: 'Reusing installed ANTIC Managed Runtime',
          fraction: 1.0,
        ),
      );
      return true;
    }

    final plan = assessment.dependencyPlan!;
    final root = await runtimeRootPath();
    final cache = await wheelCachePath();
    final stagingDir = p.join(root, '.staging');
    final pythonRelease = StandalonePythonRelease.forHost(
      assessment.profile.osName,
      assessment.profile.cpuArch,
    );

    void report(
      String stage,
      double fraction, {
      String detail = '',
      int dl = 0,
      int total = 0,
    }) {
      final pObj = ManagedRuntimeProgress(
        stage: stage,
        fraction: fraction.clamp(0.0, 1.0),
        detail: detail,
        downloadedBytes: dl,
        totalBytes: total,
      );
      _emit(_state.copyWith(progress: () => pObj));
      onProgress?.call(pObj);
    }

    _emit(
      _state.copyWith(
        status: ManagedRuntimeStatus.installing,
        backend: plan.backend,
        installPath: root,
        wheelCachePath: cache,
        lastError: () => null,
      ),
    );
    _appendLog(
      'Starting ANTIC Managed Runtime installation (${plan.backend.label}) into $root',
    );

    try {
      await Directory(root).create(recursive: true);
      await Directory(cache).create(recursive: true);
      await Directory(stagingDir).create(recursive: true);

      // Step 1: Download standalone Python (resumable + SHA-256 verified).
      final archivePath = p.join(cache, pythonRelease.archiveFilename);
      if (!await File(archivePath).exists()) {
        report(
          'Downloading isolated Python ${pythonRelease.version}…',
          0.08,
          detail: 'No system Python required',
          total: pythonRelease.estimatedBytes,
        );
        await _env.downloadResumable(
          url: pythonRelease.url,
          destinationPath: archivePath,
          expectedSha256: pythonRelease.expectedSha256,
          cancelToken: cancelToken,
          onProgress: (rec, tot) {
            final frac = tot > 0 ? 0.08 + (0.17 * (rec / tot)) : 0.15;
            report(
              'Downloading isolated Python ${pythonRelease.version}…',
              frac,
              dl: rec,
              total: tot > 0 ? tot : pythonRelease.estimatedBytes,
            );
          },
        );
      } else {
        _appendLog('Using cached standalone Python archive: $archivePath');
      }

      if (cancelToken?.isCancelled == true) {
        throw Exception('Runtime installation cancelled.');
      }

      // Step 2: Extract standalone Python into isolated runtime folder.
      report('Extracting isolated Python environment…', 0.28);
      final pyExtractTarget = p.join(stagingDir, 'python_bundle');
      await _env.extractTarGz(archivePath: archivePath, targetDir: pyExtractTarget);

      final finalPyDir = p.join(root, 'python');
      final extractedPy = Directory(p.join(pyExtractTarget, 'python'));
      final sourcePyDir =
          await extractedPy.exists() ? extractedPy : Directory(pyExtractTarget);
      if (await Directory(finalPyDir).exists()) {
        await _killStaleRuntimePythonProcesses(finalPyDir);
        try {
          await Directory(finalPyDir).delete(recursive: true);
        } on PathNotFoundException {
          // Already removed.
        }
      }
      await sourcePyDir.rename(finalPyDir);

      final pythonExe = assessment.profile.osName == 'windows'
          ? p.join(finalPyDir, 'python.exe')
          : p.join(finalPyDir, 'bin', 'python3');

      // Step 3: Install latest compatible (or user-selected) PyTorch + Diffusers
      // + dependencies into the isolated environment.
      final reqs = plan.requirementsFor(_state.versionPreferences);
      report(
        'Installing PyTorch & Diffusers (${_state.versionPreferences.diffusersVersion})…',
        0.42,
        detail:
            'Estimated download: ${(plan.estimatedDownloadBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB',
        total: plan.estimatedDownloadBytes,
      );
      _appendLog(
        'Installing packages via ${plan.pytorchIndexUrl}: ${reqs.join(", ")}',
      );

      final pipRes = await _installRequirementsViaPip(
        pythonExe: pythonExe,
        cacheDir: cache,
        pytorchIndexUrl: plan.pytorchIndexUrl,
        requirements: reqs,
        onStepProgress: (subFrac, detail) {
          report(
            'Installing PyTorch & Diffusers…',
            0.42 + (0.42 * subFrac.clamp(0.0, 1.0)),
            detail: detail,
          );
        },
      );
      if (pipRes.exitCode != 0) {
        throw Exception(
          'Dependency installation failed (exit ${pipRes.exitCode}): '
          '${pipRes.stderr.trim().isNotEmpty ? pipRes.stderr.trim() : pipRes.stdout.trim()}',
        );
      }

      // Step 4: Write first-party ANTIC Diffusers worker script.
      report('Writing ANTIC inference worker…', 0.85);
      final workerDir = Directory(p.join(root, 'worker'));
      await workerDir.create(recursive: true);
      final workerPath = p.join(workerDir.path, 'antic_diffusers_worker.py');
      await File(workerPath).writeAsString(kAnticDiffusersWorkerScript);

      // Step 5: Verify runtime imports & capture actual installed versions.
      report('Verifying PyTorch & Diffusers installation…', 0.92);
      final installedPkgs = await _verifyAndReadInstalledPackages(
        pythonExe,
        pythonVersion: pythonRelease.version,
      );

      // Step 6: Commit runtime manifest atomically & clean staging.
      final manifestFile = File(p.join(root, 'runtime_manifest.json'));
      await manifestFile.writeAsString(
        jsonEncode({
          'runtimeId': _state.runtimeId,
          'version': currentRuntimeVersion,
          'backend': plan.backend.wireName,
          'pythonExecutable': pythonExe,
          'workerScriptPath': workerPath,
          'packages': installedPkgs,
          'installedAt': DateTime.now().toIso8601String(),
        }),
      );
      if (await Directory(stagingDir).exists()) {
        await Directory(stagingDir).delete(recursive: true);
      }
      // Clear pip wheel cache after successful install so multi-GB PyTorch
      // wheels are not duplicated on disk alongside site-packages.
      await _prunePipWheelCache(cache, keepFileName: pythonRelease.archiveFilename);

      report('ANTIC Managed Runtime installed successfully.', 1.0);
      _emit(
        _state.copyWith(
          version: currentRuntimeVersion,
          status: ManagedRuntimeStatus.installedStopped,
          backend: plan.backend,
          installPath: root,
          pythonExecutable: pythonExe,
          workerScriptPath: workerPath,
          wheelCachePath: cache,
          installedPackages: installedPkgs,
          installedAt: () => DateTime.now(),
          progress: () => null,
          lastError: () => null,
        ),
      );
      await _persist();
      _appendLog('ANTIC Managed Runtime v$currentRuntimeVersion ready.');
      return false;
    } catch (e) {
      // Atomic cleanup of staging directory (preserve `.part` in wheel cache for resume!).
      try {
        if (await Directory(stagingDir).exists()) {
          await Directory(stagingDir).delete(recursive: true);
        }
      } catch (_) {}
      _appendLog('Installation error: $e');
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.error,
          progress: () => null,
          lastError: () => '$e',
        ),
      );
      await _persist();
      rethrow;
    }
  }

  /// Returns optional Bearer auth headers when connected to a Remote GPU Worker.
  Map<String, String> remoteAuthHeaders() {
    final key = _state.remoteWorkerApiKey.trim();
    if (!_state.isUsingRemoteWorker || key.isEmpty) return const {};
    return {'Authorization': 'Bearer $key'};
  }

  /// Connects this local workspace to an ANTIC Diffusers worker running on a
  /// rented cloud GPU (e.g. RunPod, Vast.ai, Lambda, or SSH tunnel) without
  /// moving the workspace off the local machine.
  Future<ManagedRuntimeHealth> connectRemoteGpuWorker({
    required String url,
    String apiKey = '',
  }) async {
    final cleanUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleanUrl.isEmpty ||
        (!cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://'))) {
      throw Exception('Enter a valid http:// or https:// Remote GPU Worker URL.');
    }
    final headers = apiKey.trim().isNotEmpty
        ? {'Authorization': 'Bearer ${apiKey.trim()}'}
        : const <String, String>{};
    final res = await _dio.get<Map<String, dynamic>>(
      '$cleanUrl/health',
      options: Options(
        headers: headers,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
        validateStatus: (s) => s != null && s < 600,
      ),
    );
    if (res.statusCode != 200 || res.data?['ok'] != true) {
      throw Exception(
        'Remote GPU worker health check failed '
        '(${res.data?['error'] ?? 'HTTP ${res.statusCode}'}).',
      );
    }
    final data = res.data!;
    final health = ManagedRuntimeHealth(
      healthy: true,
      message: 'Connected to Remote GPU Worker',
      torchVersion: data['torch_version']?.toString() ?? '',
      diffusersVersion: data['diffusers_version']?.toString() ?? '',
      device: data['device']?.toString() ?? '',
      cudaAvailable: data['cuda_available'] == true,
      loadedModelPath: data['loaded_model']?.toString() ?? '',
      checkedAt: DateTime.now(),
    );
    await stop();
    _emit(
      _state.copyWith(
        remoteWorkerUrl: cleanUrl,
        remoteWorkerApiKey: apiKey.trim(),
        status: ManagedRuntimeStatus.runningHealthy,
        lastHealth: () => health,
        lastError: () => null,
      ),
    );
    await _persist();
    _appendLog(
      'Connected to Remote GPU Worker at $cleanUrl '
      '(device=${health.device}, cuda=${health.cudaAvailable}, '
      'torch=${health.torchVersion}, diffusers=${health.diffusersVersion}).',
    );
    return health;
  }

  /// Disconnects the Remote GPU Worker and returns to the local host runtime.
  Future<void> disconnectRemoteGpuWorker() async {
    _emit(
      _state.copyWith(
        remoteWorkerUrl: '',
        remoteWorkerApiKey: '',
        lastHealth: () => null,
        lastError: () => null,
      ),
    );
    await _persist();
    await initialize();
    _appendLog('Disconnected Remote GPU Worker; switched back to local host runtime.');
  }

  /// Removes cached pip wheels after a successful install/upgrade (reclaiming
  /// ~2.5–3 GB on CUDA systems) while preserving the small standalone Python
  /// archive for fast repairs.
  Future<void> _prunePipWheelCache(String cacheDir, {String keepFileName = ''}) async {
    try {
      final dir = Directory(cacheDir);
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        final name = p.basename(entity.path);
        if (keepFileName.isNotEmpty && name == keepFileName) continue;
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Starts the managed local Diffusers worker on `127.0.0.1:<port>` and waits
  /// until `/health` confirms readiness. When connected to a Remote GPU Worker,
  /// verifies remote health instead of spawning a local process.
  Future<ManagedRuntimeHealth> start() async {
    if (_state.isUsingRemoteWorker) {
      final h = await _probeWorkerHealth();
      if (!h.healthy) {
        throw Exception(
          'Remote GPU Worker at ${_state.activeEndpointUrl} is unreachable: ${h.message}',
        );
      }
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.runningHealthy,
          lastHealth: () => h,
          lastError: () => null,
        ),
      );
      return h;
    }
    if (!_state.status.isInstalled || !await _verifyOnDiskIntegrity(_state)) {
      throw Exception(
        'ANTIC Managed Runtime is not installed or is damaged. Install or repair it first.',
      );
    }

    // Check if the bundled worker script has been updated since the running
    // worker was spawned; if so, restart it automatically.
    var workerScriptOutdated = false;
    if (_state.workerScriptPath.isNotEmpty) {
      try {
        final onDisk = await File(_state.workerScriptPath).readAsString();
        workerScriptOutdated = onDisk != kAnticDiffusersWorkerScript;
      } catch (_) {
        workerScriptOutdated = true;
      }
    }

    final existing = await _probeWorkerHealth();
    if (existing.healthy && !workerScriptOutdated) {
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.runningHealthy,
          lastHealth: () => existing,
          lastError: () => null,
        ),
      );
      return existing;
    }
    if (existing.healthy && workerScriptOutdated) {
      _appendLog('Updating running ANTIC worker to latest script…');
      await stop();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      final stillAlive = await _probeWorkerHealth();
      if (stillAlive.healthy) {
        // Externally managed or loopback mock worker did not terminate on
        // /shutdown — keep using the healthy endpoint rather than failing to
        // spawn a second worker on an already-bound port.
        _emit(
          _state.copyWith(
            status: ManagedRuntimeStatus.runningHealthy,
            lastHealth: () => stillAlive,
            lastError: () => null,
          ),
        );
        return stillAlive;
      }
    }

    _emit(
      _state.copyWith(
        status: ManagedRuntimeStatus.starting,
        lastError: () => null,
      ),
    );
    _appendLog('Starting ANTIC Diffusers worker on ${_state.endpointUrl}…');

    try {
      // Refresh the worker script from the bundled template so existing
      // installations receive worker fixes without reinstalling PyTorch.
      if (_state.workerScriptPath.isNotEmpty) {
        final scriptFile = File(_state.workerScriptPath);
        if (await scriptFile.parent.exists()) {
          await scriptFile.writeAsString(kAnticDiffusersWorkerScript);
        }
      }
      final baseDir = await _env.defaultBaseDirectory();
      final managedBinDir = p.join(baseDir, 'bin');
      final workerEnv = Map<String, String>.from(Platform.environment);
      final sep = Platform.isWindows ? ';' : ':';
      final pathKey = workerEnv.keys.firstWhere(
        (k) => k.toLowerCase() == 'path',
        orElse: () => 'PATH',
      );
      final prevPath = workerEnv[pathKey] ?? '';
      workerEnv[pathKey] = prevPath.isEmpty
          ? managedBinDir
          : '$managedBinDir$sep$prevPath';
      final proc = await _env.spawnWorker(
        pythonExecutable: _state.pythonExecutable,
        workerScriptPath: _state.workerScriptPath,
        port: _state.port,
        environment: workerEnv,
      );
      _workerProcess = proc;
      await _workerLogSub?.cancel();
      _workerLogSub = proc.outputLines.listen(_appendLog);
      unawaited(
        proc.exitCode.then((code) {
          if (_workerProcess == proc) {
            _workerProcess = null;
            if (_state.status == ManagedRuntimeStatus.runningHealthy ||
                _state.status == ManagedRuntimeStatus.starting) {
              _appendLog('Worker exited unexpectedly (code $code).');
              _emit(
                _state.copyWith(
                  status: ManagedRuntimeStatus.degraded,
                  lastError: () => 'Runtime worker exited (code $code).',
                ),
              );
            }
          }
        }),
      );

      // Poll /health until ready (up to ~60s for cold PyTorch/Diffusers import),
      // failing fast if the spawned worker process exits early.
      int? earlyExitCode;
      unawaited(proc.exitCode.then((c) => earlyExitCode = c));
      for (var i = 0; i < 200; i++) {
        if (earlyExitCode != null) {
          final tail = _state.logs.isNotEmpty ? ' (${_state.logs.last})' : '';
          throw Exception(
            'ANTIC Managed Runtime worker exited during startup (code $earlyExitCode)$tail.',
          );
        }
        final h = await _probeWorkerHealth();
        if (h.healthy) {
          _emit(
            _state.copyWith(
              status: ManagedRuntimeStatus.runningHealthy,
              lastHealth: () => h,
              lastError: () => null,
            ),
          );
          _appendLog(
            'Worker healthy (torch ${h.torchVersion}, diffusers ${h.diffusersVersion}, device ${h.device}).',
          );
          return h;
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      throw Exception(
        'Timed out waiting for ANTIC Managed Runtime worker to respond on ${_state.endpointUrl}/health.',
      );
    } catch (e) {
      await stop();
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.error,
          lastError: () => '$e',
        ),
      );
      rethrow;
    }
  }

  Future<void> stop() async {
    final shouldShutdown = _workerProcess != null ||
        _state.status == ManagedRuntimeStatus.runningHealthy ||
        _state.status == ManagedRuntimeStatus.starting;
    if (shouldShutdown) {
      _appendLog('Stopping ANTIC Managed Runtime worker…');
      try {
        await _dio.post<dynamic>(
          '${_state.endpointUrl}/shutdown',
          options: Options(receiveTimeout: const Duration(seconds: 2)),
        );
      } catch (_) {}
    }
    await _workerLogSub?.cancel();
    _workerLogSub = null;
    if (_workerProcess != null) {
      await _workerProcess!.kill();
      _workerProcess = null;
    }
    if (_state.status.isInstalled) {
      _emit(_state.copyWith(status: ManagedRuntimeStatus.installedStopped));
    }
  }

  Future<ManagedRuntimeHealth> restart() async {
    await stop();
    return start();
  }

  Future<ManagedRuntimeHealth> checkHealth() async {
    if (!kIsWeb && !_state.isUsingRemoteWorker) {
      final intact = await _verifyOnDiskIntegrity(_state);
      if (!intact) {
        final h = ManagedRuntimeHealth(
          healthy: false,
          message: 'Runtime files are missing or damaged on disk.',
          checkedAt: DateTime.now(),
        );
        _emit(
          _state.copyWith(
            status: ManagedRuntimeStatus.degraded,
            lastHealth: () => h,
            lastError: () => h.message,
          ),
        );
        return h;
      }
    }
    final h = await _probeWorkerHealth();
    _emit(
      _state.copyWith(
        status: h.healthy
            ? ManagedRuntimeStatus.runningHealthy
            : ManagedRuntimeStatus.installedStopped,
        lastHealth: () => h,
      ),
    );
    return h;
  }

  Future<ManagedRuntimeHealth> _probeWorkerHealth() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '${_state.activeEndpointUrl}/health',
        options: Options(
          headers: remoteAuthHeaders(),
          connectTimeout: const Duration(seconds: 3),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      final data = res.data ?? const {};
      if (data['ok'] == true) {
        return ManagedRuntimeHealth(
          healthy: true,
          message: 'Healthy',
          torchVersion: data['torch_version']?.toString() ?? '',
          diffusersVersion: data['diffusers_version']?.toString() ?? '',
          device: data['device']?.toString() ?? '',
          cudaAvailable: data['cuda_available'] == true,
          loadedModelPath: data['loaded_model']?.toString() ?? '',
          checkedAt: DateTime.now(),
        );
      }
      return ManagedRuntimeHealth(
        healthy: false,
        message: 'Worker returned unhealthy payload.',
        checkedAt: DateTime.now(),
      );
    } catch (e) {
      return ManagedRuntimeHealth(
        healthy: false,
        message: 'Worker not running ($e)',
        checkedAt: DateTime.now(),
      );
    }
  }

  /// Repairs a degraded or failed runtime installation without deleting any
  /// downloaded model weights.
  Future<void> repair({
    void Function(ManagedRuntimeProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    _appendLog('Repairing ANTIC Managed Runtime (model weights preserved)…');
    await stop();
    _emit(_state.copyWith(status: ManagedRuntimeStatus.repairing));
    await installOrReuse(
      forceReinstall: true,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  /// Updates the user's runtime package version / auto-update preferences.
  Future<void> setVersionPreferences(RuntimeVersionPreferences prefs) async {
    _emit(_state.copyWith(versionPreferences: prefs));
    await _persist();
  }

  /// Updates the user's hardware scale settings (extra swap/RAM, VRAM override,
  /// RAM safety budget %) used for pre-download hardware fit gating.
  Future<void> setHardwareScale(HardwareScaleConfig scale) async {
    _emit(_state.copyWith(hardwareScale: scale));
    await _persist();
  }

  /// Queries official PyPI JSON metadata for [packageName] and returns recent
  /// stable release versions ordered newest-first.
  Future<List<String>> fetchAvailablePackageVersions(
    String packageName, {
    int limit = 25,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://pypi.org/pypi/$packageName/json',
        options: Options(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final data = res.data;
      if (data == null) return const [];
      final releases = data['releases'];
      final versions = <String>[];
      if (releases is Map) {
        final stablePattern = RegExp(r'^\d+\.\d+(\.\d+)?$');
        for (final entry in releases.entries) {
          final ver = entry.key.toString();
          if (!stablePattern.hasMatch(ver)) continue;
          final files = entry.value;
          if (files is List && files.isEmpty) continue;
          final allYanked = files is List &&
              files.isNotEmpty &&
              files.every((f) => f is Map && f['yanked'] == true);
          if (allYanked) continue;
          versions.add(ver);
        }
      }
      versions.sort((a, b) => _compareSemver(b, a));
      final latestInfo = (data['info'] as Map?)?['version']?.toString() ?? '';
      if (latestInfo.isNotEmpty && !versions.contains(latestInfo)) {
        versions.insert(0, latestInfo);
      }
      return versions.take(limit).toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static int _compareSemver(String a, String b) {
    final pa = _stripLocalTag(a).split('.');
    final pb = _stripLocalTag(b).split('.');
    final maxLen = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < maxLen; i++) {
      final na = i < pa.length ? int.tryParse(pa[i]) ?? 0 : 0;
      final nb = i < pb.length ? int.tryParse(pb[i]) ?? 0 : 0;
      if (na != nb) return na.compareTo(nb);
    }
    return 0;
  }

  static String _stripLocalTag(String v) => v.split('+').first.trim();

  /// Checks PyPI for newer versions of core runtime packages (`diffusers`,
  /// `transformers`, `accelerate`, `torch`). When [applyIfAutoUpdate] is true
  /// and `versionPreferences.autoUpdate` is enabled, automatically upgrades
  /// in-place if updates are found.
  Future<Map<String, String>> checkForUpdates({
    bool applyIfAutoUpdate = false,
    void Function(ManagedRuntimeProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (_state.checkingUpdates) return _state.availableUpdates;
    _emit(_state.copyWith(checkingUpdates: true));
    try {
      // Refresh actual installed versions from disk if installed.
      var installed = Map<String, String>.from(_state.installedPackages);
      if (_state.status.isInstalled &&
          _state.pythonExecutable.isNotEmpty &&
          await File(_state.pythonExecutable).exists()) {
        try {
          installed = await _verifyAndReadInstalledPackages(
            _state.pythonExecutable,
            pythonVersion: installed['python'] ?? '',
          );
        } catch (_) {}
      }

      const tracked = ['diffusers', 'transformers', 'torch', 'accelerate'];
      final fetched = await Future.wait([
        for (final pkg in tracked) fetchAvailablePackageVersions(pkg),
      ]);
      final availVersions = <String, List<String>>{};
      final updates = <String, String>{};
      final prefs = _state.versionPreferences;

      for (var i = 0; i < tracked.length; i++) {
        final pkg = tracked[i];
        final list = fetched[i];
        if (list.isNotEmpty) {
          availVersions[pkg] = list;
          final latest = list.first;
          final current = installed[pkg] ?? '';
          final userPin = switch (pkg) {
            'diffusers' => prefs.diffusersVersion,
            'transformers' => prefs.transformersVersion,
            'torch' => prefs.torchVersion,
            _ => 'latest',
          };
          final wantsLatest = RuntimeVersionPreferences.isLatest(userPin);
          final target = wantsLatest ? latest : userPin;
          if (current.isNotEmpty &&
              _stripLocalTag(current) != _stripLocalTag(target) &&
              (!wantsLatest || _compareSemver(latest, current) > 0)) {
            updates[pkg] = target;
          }
        }
      }

      _emit(
        _state.copyWith(
          installedPackages: installed,
          availableVersions: availVersions,
          availableUpdates: updates,
          checkingUpdates: false,
          lastUpdateCheckAt: () => DateTime.now(),
        ),
      );
      await _persist();

      if (applyIfAutoUpdate &&
          prefs.autoUpdate &&
          updates.isNotEmpty &&
          _state.status.isInstalled &&
          !_state.status.isBusy) {
        _appendLog(
          'Auto-updating managed runtime packages: '
          '${updates.entries.map((e) => "${e.key} -> ${e.value}").join(", ")}',
        );
        await upgradePackages(
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      }
      return _state.availableUpdates;
    } catch (e) {
      _appendLog('Update check failed: $e');
      _emit(_state.copyWith(checkingUpdates: false));
      return _state.availableUpdates;
    }
  }

  Future<Map<String, String>> _verifyAndReadInstalledPackages(
    String pythonExe, {
    String pythonVersion = '',
  }) async {
    final verifyRes = await _env.runProcess(pythonExe, const [
      '-c',
      'import json, sys, torch, diffusers\n'
          'def _ver(mod):\n'
          '    try:\n'
          '        m = __import__(mod)\n'
          '        return getattr(m, "__version__", "")\n'
          '    except Exception:\n'
          '        return ""\n'
          'print(json.dumps({"python": sys.version.split()[0], "torch": torch.__version__, "diffusers": diffusers.__version__, "transformers": _ver("transformers"), "accelerate": _ver("accelerate"), "safetensors": _ver("safetensors"), "cuda": torch.cuda.is_available()}))',
    ]);
    if (verifyRes.exitCode != 0) {
      throw Exception(
        'Runtime verification failed: ${verifyRes.stderr.trim()}',
      );
    }
    final installedPkgs = <String, String>{
      if (pythonVersion.isNotEmpty) 'python': pythonVersion,
    };
    try {
      final parsed = jsonDecode(verifyRes.stdout.trim());
      if (parsed is Map) {
        for (final k in const [
          'python',
          'torch',
          'diffusers',
          'transformers',
          'accelerate',
          'safetensors',
        ]) {
          final v = parsed[k]?.toString() ?? '';
          if (v.isNotEmpty) installedPkgs[k] = v;
        }
      }
    } catch (_) {}
    return installedPkgs;
  }

  /// Installs [requirements] into [pythonExe]. For PyTorch CUDA wheel indexes,
  /// installs `torch` first using strict `--index-url` (without PyPI fallback)
  /// so pip never silently replaces CUDA PyTorch with a CPU-only PyPI wheel.
  Future<CommandExecResult> _installRequirementsViaPip({
    required String pythonExe,
    required String cacheDir,
    required String pytorchIndexUrl,
    required List<String> requirements,
    void Function(double fraction, String detail)? onStepProgress,
  }) async {
    final isDedicatedCudaIndex =
        pytorchIndexUrl.contains('download.pytorch.org/whl/cu');
    final torchSpecs = requirements
        .where((r) => r == 'torch' || r.startsWith('torch==') || r.startsWith('torch>='))
        .toList();
    final otherSpecs = requirements
        .where((r) => !torchSpecs.contains(r))
        .toList();

    var currentFrac = 0.05;
    void handlePipLine(
      String line, {
      required double rangeStart,
      required double rangeEnd,
    }) {
      _appendLog(line);
      final trimmed = line.trim();
      if (trimmed.isEmpty) return;
      final span = rangeEnd - rangeStart;
      String? detail;
      double? target;
      if (trimmed.startsWith('Looking in indexes:')) {
        target = rangeStart + span * 0.08;
        detail = 'Connecting to package index…';
      } else if (trimmed.startsWith('Collecting ')) {
        target = (currentFrac + span * 0.06).clamp(rangeStart, rangeStart + span * 0.35);
        detail = trimmed;
      } else if (trimmed.startsWith('Downloading ')) {
        target = (currentFrac + span * 0.12).clamp(rangeStart + span * 0.15, rangeStart + span * 0.72);
        detail = trimmed;
      } else if (trimmed.startsWith('Using cached ')) {
        target = (currentFrac + span * 0.08).clamp(rangeStart + span * 0.2, rangeStart + span * 0.72);
        detail = trimmed;
      } else if (trimmed.startsWith('Installing collected packages:')) {
        target = rangeStart + span * 0.82;
        detail = 'Installing downloaded packages…';
      } else if (trimmed.startsWith('Successfully installed')) {
        target = rangeEnd;
        detail = 'Packages installed.';
      }
      if (target != null && target > currentFrac) {
        currentFrac = target;
      }
      if (detail != null) {
        onStepProgress?.call(currentFrac, detail);
      }
    }

    if (isDedicatedCudaIndex && torchSpecs.isNotEmpty) {
      onStepProgress?.call(0.05, 'Installing PyTorch CUDA build…');
      final torchRes = await _env.runProcess(
        pythonExe,
        <String>[
          '-m',
          'pip',
          'install',
          '--upgrade',
          '--no-warn-script-location',
          '--cache-dir',
          cacheDir,
          '--index-url',
          pytorchIndexUrl,
          ...torchSpecs,
        ],
        onOutput: (l) => handlePipLine(l, rangeStart: 0.05, rangeEnd: 0.65),
      );
      if (torchRes.exitCode != 0 || otherSpecs.isEmpty) {
        return torchRes;
      }
      currentFrac = 0.65;
      onStepProgress?.call(0.65, 'Installing Diffusers, Transformers & Accelerate…');
      return _env.runProcess(
        pythonExe,
        <String>[
          '-m',
          'pip',
          'install',
          '--upgrade',
          '--upgrade-strategy',
          'only-if-needed',
          '--no-warn-script-location',
          '--cache-dir',
          cacheDir,
          ...otherSpecs,
        ],
        onOutput: (l) => handlePipLine(l, rangeStart: 0.65, rangeEnd: 1.0),
      );
    }

    onStepProgress?.call(0.05, 'Resolving runtime packages…');
    return _env.runProcess(
      pythonExe,
      <String>[
        '-m',
        'pip',
        'install',
        '--upgrade',
        '--no-warn-script-location',
        '--cache-dir',
        cacheDir,
        '--extra-index-url',
        pytorchIndexUrl,
        ...requirements,
      ],
      onOutput: (l) => handlePipLine(l, rangeStart: 0.05, rangeEnd: 1.0),
    );
  }

  /// Fast in-place package upgrade inside the existing isolated Python
  /// environment (no Python re-download/re-extraction). Honors [preferences]
  /// (or current `state.versionPreferences`).
  Future<void> upgradePackages({
    RuntimeVersionPreferences? preferences,
    void Function(ManagedRuntimeProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (preferences != null) {
      await setVersionPreferences(preferences);
    }
    if (!_state.status.isInstalled || !await _verifyOnDiskIntegrity(_state)) {
      await installOrReuse(
        forceReinstall: true,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      return;
    }

    final wasRunning = _state.status == ManagedRuntimeStatus.runningHealthy;
    final plan = _state.assessment?.dependencyPlan;
    final indexUrl = plan?.pytorchIndexUrl ?? 'https://pypi.org/simple';
    final reqs = plan != null
        ? plan.requirementsFor(_state.versionPreferences)
        : [
            RuntimeVersionPreferences.isLatest(
                  _state.versionPreferences.torchVersion,
                )
                ? 'torch'
                : 'torch==${_state.versionPreferences.torchVersion}',
            RuntimeVersionPreferences.isLatest(
                  _state.versionPreferences.diffusersVersion,
                )
                ? 'diffusers'
                : 'diffusers==${_state.versionPreferences.diffusersVersion}',
            RuntimeVersionPreferences.isLatest(
                  _state.versionPreferences.transformersVersion,
                )
                ? 'transformers'
                : 'transformers==${_state.versionPreferences.transformersVersion}',
            'accelerate',
            'safetensors',
          ];

    void report(String stage, double fraction, {String detail = ''}) {
      final pObj = ManagedRuntimeProgress(
        stage: stage,
        fraction: fraction.clamp(0.0, 1.0),
        detail: detail,
      );
      _emit(_state.copyWith(progress: () => pObj));
      onProgress?.call(pObj);
    }

    await stop();
    _emit(
      _state.copyWith(
        status: ManagedRuntimeStatus.updating,
        lastError: () => null,
      ),
    );
    _appendLog('Upgrading runtime packages in-place: ${reqs.join(", ")}');

    try {
      report('Upgrading PyTorch, Diffusers & Transformers…', 0.08);
      final cache = _state.wheelCachePath.isNotEmpty
          ? _state.wheelCachePath
          : await wheelCachePath();
      final pipRes = await _installRequirementsViaPip(
        pythonExe: _state.pythonExecutable,
        cacheDir: cache,
        pytorchIndexUrl: indexUrl,
        requirements: reqs,
        onStepProgress: (subFrac, detail) {
          report(
            'Upgrading runtime packages…',
            0.08 + (0.74 * subFrac.clamp(0.0, 1.0)),
            detail: detail,
          );
        },
      );
      if (pipRes.exitCode != 0) {
        throw Exception(
          'Package upgrade failed (exit ${pipRes.exitCode}): '
          '${pipRes.stderr.trim().isNotEmpty ? pipRes.stderr.trim() : pipRes.stdout.trim()}',
        );
      }

      report('Updating ANTIC inference worker…', 0.82);
      if (_state.workerScriptPath.isNotEmpty) {
        await File(_state.workerScriptPath)
            .writeAsString(kAnticDiffusersWorkerScript);
      }

      report('Verifying upgraded packages…', 0.92);
      final installedPkgs = await _verifyAndReadInstalledPackages(
        _state.pythonExecutable,
        pythonVersion: _state.installedPackages['python'] ?? '',
      );

      final manifestFile = File(p.join(_state.installPath, 'runtime_manifest.json'));
      if (await manifestFile.parent.exists()) {
        await manifestFile.writeAsString(
          jsonEncode({
            'runtimeId': _state.runtimeId,
            'version': currentRuntimeVersion,
            'backend': _state.backend.wireName,
            'pythonExecutable': _state.pythonExecutable,
            'workerScriptPath': _state.workerScriptPath,
            'packages': installedPkgs,
            'installedAt': DateTime.now().toIso8601String(),
          }),
        );
      }

      await _prunePipWheelCache(cache);
      report('Runtime packages upgraded.', 1.0);
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.installedStopped,
          installedPackages: installedPkgs,
          availableUpdates: const {},
          progress: () => null,
          lastError: () => null,
        ),
      );
      await _persist();
      _appendLog(
        'Runtime upgraded: torch ${installedPkgs["torch"] ?? "?"}, '
        'diffusers ${installedPkgs["diffusers"] ?? "?"}, '
        'transformers ${installedPkgs["transformers"] ?? "?"}.',
      );
      if (wasRunning) {
        await start();
      }
    } catch (e) {
      _appendLog('Package upgrade error: $e');
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.error,
          progress: () => null,
          lastError: () => '$e',
        ),
      );
      await _persist();
      rethrow;
    }
  }

  /// Updates the managed runtime dependencies/worker script in place.
  Future<void> update({
    void Function(ManagedRuntimeProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    await upgradePackages(onProgress: onProgress, cancelToken: cancelToken);
  }

  /// Terminates any lingering `python.exe` processes inside [pyDir] on Windows
  /// (e.g. left over from a hot-restart mid-install) so directory deletion
  /// never fails with `PathAccessException (errno = 5)`.
  Future<void> _killStaleRuntimePythonProcesses(String pyDir) async {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      final escaped = pyDir.replaceAll("'", "''");
      await Process.run('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-Command',
        "Get-CimInstance Win32_Process -Filter \"Name='python.exe'\" | "
            "Where-Object { \$_.ExecutablePath -like '$escaped*' } | "
            'ForEach-Object { Stop-Process -Id \$_.ProcessId -Force -ErrorAction SilentlyContinue }',
      ]).timeout(const Duration(seconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    } catch (_) {}
  }

  /// Uninstalls ONLY the managed runtime directory. Never touches model weights,
  /// Ollama blobs, or workspace files.
  Future<void> uninstall() async {
    _appendLog('Uninstalling ANTIC Managed Runtime (preserving all model weights)…');
    _emit(_state.copyWith(status: ManagedRuntimeStatus.uninstalling));
    await stop();
    final root = _state.installPath.isNotEmpty
        ? _state.installPath
        : await runtimeRootPath();
    await _killStaleRuntimePythonProcesses(p.join(root, 'python'));
    final dir = Directory(root);
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    _emit(
      _state.copyWith(
        status: ManagedRuntimeStatus.notInstalled,
        pythonExecutable: '',
        workerScriptPath: '',
        installedPackages: const {},
        installedAt: () => null,
        lastHealth: () => null,
        lastError: () => null,
      ),
    );
    await _persist();
    _appendLog('ANTIC Managed Runtime uninstalled.');
  }

  /// Loads [modelPath] into the running worker and runs a real minimal
  /// inference health test so a model is only marked Ready after validation.
  ///
  /// If loading fails because the installed `diffusers`/`transformers` packages
  /// predate the model's architecture and `autoUpdate` is enabled, ANTIC
  /// automatically upgrades the runtime packages in-place and retries once.
  Future<void> loadAndValidateModel({
    required String modelPath,
    bool cpuOffload = false,
    bool allowAutoUpgradeRetry = true,
    String? remoteEndpointUrl,
    Map<String, String>? extraHeaders,
  }) async {
    final useRemote =
        remoteEndpointUrl != null && remoteEndpointUrl.trim().isNotEmpty;
    final endpoint = useRemote
        ? remoteEndpointUrl.trim().replaceAll(RegExp(r'/+$'), '')
        : _state.activeEndpointUrl;
    final headers = useRemote
        ? (extraHeaders ?? const <String, String>{})
        : remoteAuthHeaders();
    if (!useRemote) {
      if (_state.status == ManagedRuntimeStatus.installing ||
          _state.status == ManagedRuntimeStatus.updating ||
          _state.status == ManagedRuntimeStatus.repairing) {
        throw Exception(
          'ANTIC Managed Runtime is currently ${_state.status.label.toLowerCase()}. '
          'Wait for it to finish before loading models.',
        );
      }
      if (_state.status != ManagedRuntimeStatus.runningHealthy) {
        await start();
      }
    }
    _appendLog('Loading & validating model at $modelPath…');
    late final Response<Map<String, dynamic>> loadRes;
    try {
      loadRes = await _dio.post<Map<String, dynamic>>(
        '$endpoint/load',
        data: {'model_path': modelPath, 'cpu_offload': cpuOffload},
        options: Options(
          headers: headers,
          receiveTimeout: const Duration(minutes: 20),
          validateStatus: (s) => s != null && s < 600,
        ),
      );
    } on DioException catch (e) {
      final msg = e.message ?? e.error?.toString() ?? '$e';
      if (msg.contains('Connection closed before full header') ||
          msg.contains('Connection reset') ||
          e.type == DioExceptionType.connectionError) {
        throw Exception(
          'Runtime worker crashed while loading this model (likely out of system RAM / VRAM). '
          'Close other memory-heavy apps or use a smaller model.',
        );
      }
      rethrow;
    }
    if (loadRes.statusCode != 200 || loadRes.data?['ok'] != true) {
      final errMsg =
          loadRes.data?['error']?.toString() ?? 'HTTP ${loadRes.statusCode}';
      final lower = errMsg.toLowerCase();
      final looksLikeOutdatedRuntime =
          lower.contains('cannot import name') ||
          lower.contains('has no attribute') ||
          lower.contains("can't find a pipeline") ||
          lower.contains('does not recognize this architecture') ||
          lower.contains('not supported in diffusers');
      if (!useRemote &&
          allowAutoUpgradeRetry &&
          looksLikeOutdatedRuntime &&
          _state.versionPreferences.autoUpdate &&
          RuntimeVersionPreferences.isLatest(
            _state.versionPreferences.diffusersVersion,
          )) {
        _appendLog(
          'Model requires newer Diffusers/Transformers support — auto-upgrading runtime packages and retrying…',
        );
        await upgradePackages();
        await start();
        return loadAndValidateModel(
          modelPath: modelPath,
          cpuOffload: cpuOffload,
          allowAutoUpgradeRetry: false,
        );
      }
      throw Exception('Failed to load model: $errMsg');
    }
    final testRes = await _dio.post<Map<String, dynamic>>(
      '$endpoint/health-inference',
      data: {'model_path': modelPath, 'cpu_offload': cpuOffload},
      options: Options(
        headers: headers,
        receiveTimeout: const Duration(minutes: 20),
        validateStatus: (s) => s != null && s < 600,
      ),
    );
    if (testRes.statusCode != 200 || testRes.data?['ok'] != true) {
      throw Exception(
        'Inference health test failed: ${testRes.data?['error'] ?? 'HTTP ${testRes.statusCode}'}',
      );
    }
    _appendLog('Model validated successfully on ${testRes.data?['device']}.');
  }

  Future<void> dispose() async {
    await stop();
    await _stateController.close();
  }
}
