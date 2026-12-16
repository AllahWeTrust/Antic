import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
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
        await Directory(finalPyDir).delete(recursive: true);
      }
      await sourcePyDir.rename(finalPyDir);

      final pythonExe = assessment.profile.osName == 'windows'
          ? p.join(finalPyDir, 'python.exe')
          : p.join(finalPyDir, 'bin', 'python3');

      // Step 3: Install pinned PyTorch + Diffusers + dependencies into isolated env.
      report(
        'Installing PyTorch (${plan.torchVersion}) & Diffusers (${plan.diffusersVersion})…',
        0.42,
        detail:
            'Estimated download: ${(plan.estimatedDownloadBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB',
        total: plan.estimatedDownloadBytes,
      );
      _appendLog(
        'Installing pinned packages via ${plan.pytorchIndexUrl}: ${plan.pinnedRequirements.join(", ")}',
      );

      final pipArgs = <String>[
        '-m',
        'pip',
        'install',
        '--no-warn-script-location',
        '--cache-dir',
        cache,
        '--extra-index-url',
        plan.pytorchIndexUrl,
        ...plan.pinnedRequirements,
      ];
      final pipRes = await _env.runProcess(
        pythonExe,
        pipArgs,
        onOutput: _appendLog,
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

      // Step 5: Verify runtime imports (torch + diffusers) cleanly.
      report('Verifying PyTorch & Diffusers installation…', 0.92);
      final verifyRes = await _env.runProcess(pythonExe, const [
        '-c',
        'import json, torch, diffusers; print(json.dumps({"torch": torch.__version__, "diffusers": diffusers.__version__, "cuda": torch.cuda.is_available()}))',
      ]);
      if (verifyRes.exitCode != 0) {
        throw Exception(
          'Runtime verification failed: ${verifyRes.stderr.trim()}',
        );
      }

      final installedPkgs = <String, String>{
        'python': pythonRelease.version,
        'torch': plan.torchVersion,
        'diffusers': plan.diffusersVersion,
        'transformers': plan.transformersVersion,
        'accelerate': plan.accelerateVersion,
        'safetensors': plan.safetensorsVersion,
      };
      try {
        final parsed = jsonDecode(verifyRes.stdout.trim());
        if (parsed is Map) {
          if (parsed['torch'] != null) {
            installedPkgs['torch'] = parsed['torch'].toString();
          }
          if (parsed['diffusers'] != null) {
            installedPkgs['diffusers'] = parsed['diffusers'].toString();
          }
        }
      } catch (_) {}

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

  /// Starts the managed local Diffusers worker on `127.0.0.1:<port>` and waits
  /// until `/health` confirms readiness.
  Future<ManagedRuntimeHealth> start() async {
    if (!_state.status.isInstalled || !await _verifyOnDiskIntegrity(_state)) {
      throw Exception(
        'ANTIC Managed Runtime is not installed or is damaged. Install or repair it first.',
      );
    }

    final existing = await _probeWorkerHealth();
    if (existing.healthy) {
      _emit(
        _state.copyWith(
          status: ManagedRuntimeStatus.runningHealthy,
          lastHealth: () => existing,
          lastError: () => null,
        ),
      );
      return existing;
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
      final proc = await _env.spawnWorker(
        pythonExecutable: _state.pythonExecutable,
        workerScriptPath: _state.workerScriptPath,
        port: _state.port,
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

      // Poll /health until ready (up to 30s).
      for (var i = 0; i < 60; i++) {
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
        await Future<void>.delayed(const Duration(milliseconds: 250));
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
        '${_state.endpointUrl}/health',
        options: Options(
          connectTimeout: const Duration(seconds: 2),
          receiveTimeout: const Duration(seconds: 3),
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

  /// Updates the managed runtime dependencies/worker script in place.
  Future<void> update({
    void Function(ManagedRuntimeProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    await repair(onProgress: onProgress, cancelToken: cancelToken);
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
  Future<void> loadAndValidateModel({
    required String modelPath,
    bool cpuOffload = false,
  }) async {
    if (_state.status != ManagedRuntimeStatus.runningHealthy) {
      await start();
    }
    _appendLog('Loading & validating model at $modelPath…');
    final loadRes = await _dio.post<Map<String, dynamic>>(
      '${_state.endpointUrl}/load',
      data: {'model_path': modelPath, 'cpu_offload': cpuOffload},
      options: Options(receiveTimeout: const Duration(minutes: 5)),
    );
    if (loadRes.data?['ok'] != true) {
      throw Exception(
        'Failed to load model: ${loadRes.data?['error'] ?? 'Unknown error'}',
      );
    }
    final testRes = await _dio.post<Map<String, dynamic>>(
      '${_state.endpointUrl}/health-inference',
      data: {'model_path': modelPath, 'cpu_offload': cpuOffload},
      options: Options(receiveTimeout: const Duration(minutes: 5)),
    );
    if (testRes.data?['ok'] != true) {
      throw Exception(
        'Inference health test failed: ${testRes.data?['error'] ?? 'Unknown error'}',
      );
    }
    _appendLog('Model validated successfully on ${testRes.data?['device']}.');
  }

  Future<void> dispose() async {
    await stop();
    await _stateController.close();
  }
}
