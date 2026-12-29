import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/runtime/hardware_profile.dart';
import '../../domain/runtime/host_runtime_suite.dart';
import 'hardware_detector.dart';
import 'managed_runtime_worker_script.dart';
import 'speech_worker_scripts.dart';

const bool _kIsWeb = bool.fromEnvironment('dart.library.js_util');

/// Injectable process + HTTP + archive environment for [HostRuntimeProvisioner]
/// so every lifecycle path is 100% pure-Dart and deterministically testable.
abstract interface class HostRuntimeExecEnv {
  String get osName;
  String get cpuArch;
  Map<String, String> get environment;

  Future<CommandExecResult> runCommand(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    Duration timeout = const Duration(minutes: 25),
    void Function(String line)? onOutput,
  });

  Future<Process> startBackgroundProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  });

  Future<String?> findOnPath(String commandName);

  Future<({int statusCode, String body})> httpGet(
    String url, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 6),
  });

  Future<({int statusCode, String body})> httpPost(
    String url, {
    Map<String, String> headers = const {},
    String body = '',
    Duration timeout = const Duration(seconds: 6),
  });

  Future<void> downloadResumable({
    required String url,
    required String destinationPath,
    void Function(int received, int total)? onProgress,
  });

  Future<void> extractArchive({
    required String archivePath,
    required String targetDir,
  });
}

class DefaultHostRuntimeExecEnv implements HostRuntimeExecEnv {
  DefaultHostRuntimeExecEnv();

  @override
  String get osName {
    if (_kIsWeb) return 'web';
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
    return Platform.operatingSystem;
  }

  @override
  String get cpuArch {
    if (_kIsWeb) return 'wasm';
    final env = Platform.environment;
    final raw = (env['PROCESSOR_ARCHITECTURE'] ?? env['HOSTTYPE'] ?? '')
        .toLowerCase();
    if (raw.contains('arm64') || raw.contains('aarch64')) return 'arm64';
    if (raw.contains('64') || raw.contains('amd64') || raw.contains('x86_64')) {
      return 'x86_64';
    }
    return Platform.version.toLowerCase().contains('arm64') ? 'arm64' : 'x86_64';
  }

  @override
  Map<String, String> get environment => _kIsWeb ? const {} : Platform.environment;

  @override
  Future<CommandExecResult> runCommand(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    Duration timeout = const Duration(minutes: 25),
    void Function(String line)? onOutput,
  }) async {
    try {
      final proc = await Process.start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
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
    } catch (e) {
      return CommandExecResult(exitCode: -1, stdout: '', stderr: '$e');
    }
  }

  @override
  Future<Process> startBackgroundProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) {
    return Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
    );
  }

  @override
  Future<String?> findOnPath(String commandName) async {
    if (_kIsWeb) return null;
    final finder = Platform.isWindows ? 'where' : 'which';
    final res = await runCommand(
      finder,
      [commandName],
      timeout: const Duration(seconds: 5),
    );
    if (res.exitCode != 0) return null;
    for (final line in res.stdout.split(RegExp(r'\r?\n'))) {
      final t = line.trim();
      if (t.isNotEmpty && await File(t).exists()) {
        return t;
      }
    }
    return null;
  }

  @override
  Future<({int statusCode, String body})> httpGet(
    String url, {
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(timeout);
      req.headers.set(HttpHeaders.userAgentHeader, 'ANTIC-Runtime/1.0');
      headers.forEach(req.headers.set);
      final res = await req.close().timeout(timeout);
      final body = await res
          .transform(const Utf8Decoder(allowMalformed: true))
          .join()
          .timeout(timeout);
      return (statusCode: res.statusCode, body: body);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<({int statusCode, String body})> httpPost(
    String url, {
    Map<String, String> headers = const {},
    String body = '',
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.postUrl(Uri.parse(url)).timeout(timeout);
      req.headers.set(HttpHeaders.userAgentHeader, 'ANTIC-Runtime/1.0');
      headers.forEach(req.headers.set);
      if (body.isNotEmpty) {
        req.write(body);
      }
      final res = await req.close().timeout(timeout);
      final respBody = await res
          .transform(const Utf8Decoder(allowMalformed: true))
          .join()
          .timeout(timeout);
      return (statusCode: res.statusCode, body: respBody);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> downloadResumable({
    required String url,
    required String destinationPath,
    void Function(int received, int total)? onProgress,
    Duration chunkTimeout = const Duration(seconds: 45),
    int maxRetries = 6,
  }) async {
    final destFile = File(destinationPath);
    await destFile.parent.create(recursive: true);
    final partFile = File('$destinationPath.part');
    Object? lastError;

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      var existingBytes = 0;
      if (await partFile.exists()) {
        existingBytes = await partFile.length();
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 25)
        ..idleTimeout = const Duration(seconds: 60);
      try {
        var currentUri = Uri.parse(url);
        HttpClientResponse? res;
        for (var redirects = 0; redirects < 10; redirects++) {
          final req = await client
              .getUrl(currentUri)
              .timeout(const Duration(seconds: 25));
          req.followRedirects = false;
          req.headers.set(HttpHeaders.userAgentHeader, 'ANTIC-Runtime/1.0');
          req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
          if (existingBytes > 0) {
            req.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
          }
          final candidate = await req.close().timeout(
            const Duration(seconds: 30),
          );
          if (candidate.isRedirect &&
              candidate.headers.value(HttpHeaders.locationHeader) != null) {
            await candidate.drain<void>();
            final loc = candidate.headers.value(HttpHeaders.locationHeader)!;
            currentUri = currentUri.resolve(loc);
            continue;
          }
          res = candidate;
          break;
        }
        if (res == null) {
          throw Exception('Too many redirects downloading $url');
        }
        if (res.statusCode == 416 && existingBytes > 0) {
          // Server rejected range (already complete or size changed) — restart clean.
          await res.drain<void>();
          try {
            await partFile.delete();
          } catch (_) {}
          continue;
        }
        if (res.statusCode != 200 && res.statusCode != 206) {
          await res.drain<void>();
          throw Exception('HTTP ${res.statusCode} downloading $url');
        }

        final isPartial = res.statusCode == 206;
        final startOffset = isPartial ? existingBytes : 0;
        final contentLen = res.contentLength > 0 ? res.contentLength : 0;
        final totalBytes = contentLen > 0 ? startOffset + contentLen : 0;
        final sink = partFile.openWrite(
          mode: isPartial ? FileMode.append : FileMode.write,
        );
        var received = startOffset;
        var bytesSinceFlush = 0;
        var lastReportMs = 0;
        try {
          await for (final chunk in res.timeout(chunkTimeout)) {
            sink.add(chunk);
            received += chunk.length;
            bytesSinceFlush += chunk.length;
            if (bytesSinceFlush >= 4 * 1024 * 1024) {
              await sink.flush();
              bytesSinceFlush = 0;
            }
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (nowMs - lastReportMs >= 200 ||
                (totalBytes > 0 && received >= totalBytes)) {
              lastReportMs = nowMs;
              onProgress?.call(received, totalBytes);
            }
          }
          await sink.flush();
        } finally {
          await sink.close();
        }

        if (totalBytes > 0 && received < totalBytes) {
          throw HttpException(
            'Incomplete download: received $received / $totalBytes bytes',
          );
        }

        if (await destFile.exists()) {
          await destFile.delete();
        }
        await partFile.rename(destFile.path);
        onProgress?.call(received, totalBytes > 0 ? totalBytes : received);
        return;
      } catch (e) {
        lastError = e;
        if (attempt >= maxRetries) {
          rethrow;
        }
        await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
      } finally {
        client.close(force: true);
      }
    }
    throw Exception('Download failed for $url: $lastError');
  }

  @override
  Future<void> extractArchive({
    required String archivePath,
    required String targetDir,
  }) async {
    await Directory(targetDir).create(recursive: true);
    final lower = archivePath.toLowerCase();
    CommandExecResult res;
    if (lower.endsWith('.zip')) {
      // Windows 10/11, macOS, and modern Linux ship bsdtar supporting .zip.
      res = await runCommand('tar', ['-xf', archivePath, '-C', targetDir]);
      if (res.exitCode != 0 && osName == 'windows') {
        final safeSrc = archivePath.replaceAll("'", "''");
        final safeDst = targetDir.replaceAll("'", "''");
        res = await runCommand('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          "Expand-Archive -LiteralPath '$safeSrc' -DestinationPath '$safeDst' -Force",
        ]);
      } else if (res.exitCode != 0) {
        res = await runCommand('unzip', ['-o', '-q', archivePath, '-d', targetDir]);
      }
    } else if (lower.endsWith('.tar.zst')) {
      res = await runCommand(
        'tar',
        ['--zstd', '-xf', archivePath, '-C', targetDir],
      );
      if (res.exitCode != 0) {
        res = await runCommand('sh', [
          '-c',
          'zstd -dc "\$1" | tar -xf - -C "\$2"',
          'sh',
          archivePath,
          targetDir,
        ]);
      }
    } else if (lower.endsWith('.tar.xz')) {
      res = await runCommand('tar', ['-xJf', archivePath, '-C', targetDir]);
    } else {
      res = await runCommand('tar', ['-xzf', archivePath, '-C', targetDir]);
    }
    if (res.exitCode != 0) {
      throw Exception(
        'Failed to extract ${p.basename(archivePath)}: '
        '${res.stderr.trim().isNotEmpty ? res.stderr.trim() : res.stdout.trim()}',
      );
    }
  }
}

/// Unified Pure-Dart Host Runtime Provisioner shared across ANTIC Desktop
/// AND Headless Server (`bin/antic_server.dart`).
///
/// Manages self-installation, startup, health probing, repair, and clean
/// uninstall of ALL 7 ANTIC runtimes & binaries with ZERO external manual setup:
/// - **Ollama** (`127.0.0.1:11434`) — LLM & VLM
/// - **ANTIC Diffusers** (`127.0.0.1:18420`) — Image & Video (standalone Python + PyTorch + Diffusers + imageio-ffmpeg)
/// - **ComfyUI** (`127.0.0.1:8188`) — Node-based Image & Video workflows
/// - **Local Whisper STT** (`127.0.0.1:18430`) — Offline 99-language STT (`faster-whisper`)
/// - **Local Piper TTS** (`127.0.0.1:18431`) — Offline neural TTS (`piper-tts` + ONNX voice)
/// - **FFmpeg** (`<base>/bin/ffmpeg`) — Video rendering & audio playback
/// - **Cloudflared** (`<base>/bin/cloudflared`) — Secure HTTPS public tunnel
class HostRuntimeProvisioner {
  HostRuntimeProvisioner({
    required Future<String> Function() resolveBaseDirectory,
    HostRuntimeExecEnv? execEnv,
    HardwareDetector? hardwareDetector,
    this.onChanged,
  }) : _resolveBaseDir = resolveBaseDirectory,
       _env = execEnv ?? DefaultHostRuntimeExecEnv(),
       _hardwareDetector = hardwareDetector ?? HardwareDetector() {
    for (final k in HostRuntimeKind.values) {
      _states[k] = HostRuntimeComponentState(
        kind: k,
        endpointUrl: k.defaultEndpoint,
      );
    }
  }

  final Future<String> Function() _resolveBaseDir;
  final HostRuntimeExecEnv _env;
  final HardwareDetector _hardwareDetector;
  final void Function(HostRuntimeSuiteSnapshot snapshot)? onChanged;

  final Map<HostRuntimeKind, HostRuntimeComponentState> _states = {};
  final Map<HostRuntimeKind, Process> _managedProcesses = {};
  final _controller = StreamController<HostRuntimeSuiteSnapshot>.broadcast();
  String _cachedBaseDir = '';
  HardwareProfile? _cachedHardware;

  Stream<HostRuntimeSuiteSnapshot> get stream => _controller.stream;

  HostRuntimeSuiteSnapshot get snapshot => HostRuntimeSuiteSnapshot(
    components: Map.unmodifiable(_states),
    osName: _env.osName,
    cpuArch: _env.cpuArch,
    baseDirectory: _cachedBaseDir,
    canManage: !_kIsWeb,
  );

  Future<String> _baseDir() async {
    if (_cachedBaseDir.isNotEmpty) return _cachedBaseDir;
    _cachedBaseDir = await _resolveBaseDir();
    return _cachedBaseDir;
  }

  Future<HardwareProfile> _hardware() async {
    final cached = _cachedHardware;
    if (cached != null) return cached;
    final base = await _baseDir();
    final detected = await _hardwareDetector.detect(targetDirectoryPath: base);
    _cachedHardware = detected;
    return detected;
  }

  void _emit(HostRuntimeKind kind, HostRuntimeComponentState next) {
    _states[kind] = next;
    final snap = snapshot;
    if (!_controller.isClosed) _controller.add(snap);
    onChanged?.call(snap);
  }

  void _log(HostRuntimeKind kind, String message) {
    final cur = _states[kind] ?? HostRuntimeComponentState(kind: kind);
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    final nextLogs = [...cur.logs, '[$ts] $message'];
    final trimmed = nextLogs.length > 100
        ? nextLogs.sublist(nextLogs.length - 100)
        : nextLogs;
    _emit(kind, cur.copyWith(logs: trimmed));
  }

  void _progress(
    HostRuntimeKind kind,
    String stage,
    double fraction, {
    HostRuntimeStatus? status,
  }) {
    final cur = _states[kind] ?? HostRuntimeComponentState(kind: kind);
    _emit(
      kind,
      cur.copyWith(
        status: status ?? cur.status,
        progressStage: stage,
        progressFraction: fraction.clamp(0.0, 1.0),
      ),
    );
  }

  Future<Map<String, String>> _augmentedProcessEnv() async {
    final base = await _baseDir();
    final binDir = p.join(base, 'bin');
    final out = Map<String, String>.from(_env.environment);
    final sep = _env.osName == 'windows' ? ';' : ':';
    final pathKey = out.keys.firstWhere(
      (k) => k.toLowerCase() == 'path',
      orElse: () => 'PATH',
    );
    final existing = out[pathKey] ?? '';
    out[pathKey] = existing.isEmpty ? binDir : '$binDir$sep$existing';
    return out;
  }

  // ── Path helpers ──────────────────────────────────────────────────────────

  String _exeName(String base) => _env.osName == 'windows' ? '$base.exe' : base;

  Future<String> _binDir() async => p.join(await _baseDir(), 'bin');
  Future<String> _cacheDir() async =>
      p.join(await _baseDir(), 'cache', 'runtimes');
  Future<String> _runtimeDir(String name) async =>
      p.join(await _baseDir(), 'runtimes', name);

  Future<String?> resolvedBinaryPath(HostRuntimeKind kind) async {
    final cur = _states[kind];
    if (cur != null && cur.binaryPath.isNotEmpty) {
      if (await File(cur.binaryPath).exists()) return cur.binaryPath;
    }
    await refresh(kind);
    final updated = _states[kind]?.binaryPath ?? '';
    return updated.isEmpty ? null : updated;
  }

  /// Resolves a usable `ffplay` binary if ANTIC installed FFmpeg or system has it.
  Future<String?> resolvedFfplayPath() async {
    final managed = File(p.join(await _binDir(), _exeName('ffplay')));
    if (await managed.exists()) return managed.path;
    return _env.findOnPath('ffplay');
  }

  /// Ensures ANTIC's portable standalone Python 3.11 is available (reusing any
  /// existing Diffusers standalone Python if already installed).
  Future<String> ensureStandalonePython(HostRuntimeKind callerKind) async {
    final base = await _baseDir();
    final pyExeRel = _env.osName == 'windows'
        ? 'python.exe'
        : p.join('bin', 'python3');

    final candidates = [
      p.join(base, 'runtimes', 'python', pyExeRel),
      p.join(base, 'runtimes', 'antic-diffusers-v1', 'python', pyExeRel),
    ];
    for (final c in candidates) {
      if (await File(c).exists()) return c;
    }

    final url = switch (_env.osName) {
      'windows' =>
        'https://github.com/astral-sh/python-build-standalone/releases/download/20250115/cpython-3.11.11+20250115-x86_64-pc-windows-msvc-install_only.tar.gz',
      'macos' =>
        'https://github.com/astral-sh/python-build-standalone/releases/download/20250115/cpython-3.11.11+20250115-${_env.cpuArch == 'arm64' ? 'aarch64' : 'x86_64'}-apple-darwin-install_only.tar.gz',
      _ =>
        'https://github.com/astral-sh/python-build-standalone/releases/download/20250115/cpython-3.11.11+20250115-${_env.cpuArch == 'arm64' ? 'aarch64' : 'x86_64'}-unknown-linux-gnu-install_only.tar.gz',
    };
    final archive = p.join(
      await _cacheDir(),
      'cpython-3.11.11-${_env.osName}-${_env.cpuArch}.tar.gz',
    );
    if (!await File(archive).exists()) {
      _progress(callerKind, 'Downloading standalone Python 3.11…', 0.10);
      _log(callerKind, 'Downloading standalone Python 3.11 (no system Python required)…');
      await _env.downloadResumable(
        url: url,
        destinationPath: archive,
        onProgress: (rec, tot) {
          final f = tot > 0 ? 0.10 + 0.12 * (rec / tot) : 0.16;
          _progress(callerKind, 'Downloading standalone Python 3.11…', f);
        },
      );
    }
    _progress(callerKind, 'Extracting standalone Python 3.11…', 0.24);
    final pyRoot = await _runtimeDir('python');
    final stageDir = p.join(pyRoot, '.stage');
    await _env.extractArchive(archivePath: archive, targetDir: stageDir);
    final inner = Directory(p.join(stageDir, 'python'));
    final srcDir = await inner.exists() ? inner : Directory(stageDir);
    // Copy/move extracted contents into pyRoot.
    await for (final entity in srcDir.list()) {
      final dest = p.join(pyRoot, p.basename(entity.path));
      if (await File(dest).exists()) await File(dest).delete();
      if (await Directory(dest).exists()) {
        await Directory(dest).delete(recursive: true);
      }
      await entity.rename(dest);
    }
    try {
      await Directory(stageDir).delete(recursive: true);
    } catch (_) {}

    final finalExe = p.join(pyRoot, pyExeRel);
    if (!await File(finalExe).exists()) {
      throw Exception('Standalone Python extraction succeeded but $finalExe was not found.');
    }
    return finalExe;
  }

  Future<String> _ensureVenv(
    HostRuntimeKind kind,
    String basePythonExe,
    String venvDir,
  ) async {
    final venvPy = _env.osName == 'windows'
        ? p.join(venvDir, 'Scripts', 'python.exe')
        : p.join(venvDir, 'bin', 'python');
    if (await File(venvPy).exists()) return venvPy;
    _progress(kind, 'Creating isolated Python environment…', 0.28);
    await Directory(venvDir).parent.create(recursive: true);
    final res = await _env.runCommand(basePythonExe, ['-m', 'venv', venvDir]);
    if (res.exitCode != 0) {
      throw Exception('Failed to create Python venv: ${res.stderr.trim()}');
    }
    return venvPy;
  }

  // ── Refresh / Detection ───────────────────────────────────────────────────

  Future<HostRuntimeSuiteSnapshot> refreshAll() async {
    if (_kIsWeb) return snapshot;
    await Future.wait([
      for (final kind in HostRuntimeKind.values) refresh(kind),
    ]);
    return snapshot;
  }

  Future<HostRuntimeComponentState> refresh(HostRuntimeKind kind) async {
    if (_kIsWeb) return _states[kind]!;
    final cur = _states[kind]!;
    if (cur.status.isBusy) return cur;

    switch (kind) {
      case HostRuntimeKind.ollama:
        return _refreshOllama();
      case HostRuntimeKind.diffusers:
        return _refreshDiffusers();
      case HostRuntimeKind.comfyui:
        return _refreshComfyUi();
      case HostRuntimeKind.speechStt:
        return _refreshSpeechStt();
      case HostRuntimeKind.speechTts:
        return _refreshSpeechTts();
      case HostRuntimeKind.speechSeamless:
        return _refreshSpeechSeamless();
      case HostRuntimeKind.ffmpeg:
        return _refreshFfmpeg();
      case HostRuntimeKind.cloudflared:
        return _refreshCloudflared();
    }
  }

  Future<String?> _locateOllamaBinary({bool managedOnly = false}) async {
    final dir = await _runtimeDir('ollama');
    final managedCandidates = [
      p.join(dir, _exeName('ollama')),
      p.join(dir, 'bin', _exeName('ollama')),
    ];
    for (final c in managedCandidates) {
      if (await File(c).exists()) return c;
    }
    if (managedOnly) return null;

    final onPath = await _env.findOnPath('ollama');
    if (onPath != null) return onPath;

    final env = _env.environment;
    final systemCandidates = <String>[
      if (_env.osName == 'windows' && (env['LOCALAPPDATA'] ?? '').isNotEmpty)
        p.join(env['LOCALAPPDATA']!, 'Programs', 'Ollama', 'ollama.exe'),
      if (_env.osName == 'windows' && (env['PROGRAMFILES'] ?? '').isNotEmpty)
        p.join(env['PROGRAMFILES']!, 'Ollama', 'ollama.exe'),
      if (_env.osName != 'windows') '/usr/local/bin/ollama',
      if (_env.osName == 'macos') '/opt/homebrew/bin/ollama',
      if (_env.osName == 'macos')
        '/Applications/Ollama.app/Contents/Resources/ollama',
    ];
    for (final c in systemCandidates) {
      if (await File(c).exists()) return c;
    }
    return null;
  }

  Future<HostRuntimeComponentState> _refreshOllama() async {
    const kind = HostRuntimeKind.ollama;
    final managedDir = await _runtimeDir('ollama');
    final managedBin = await _locateOllamaBinary(managedOnly: true);
    final anyBin = managedBin ?? await _locateOllamaBinary();
    final isManaged = managedBin != null;

    var running = false;
    var version = '';
    try {
      final res = await _env.httpGet(
        '${kind.defaultEndpoint}/api/version',
        timeout: const Duration(seconds: 3),
      );
      if (res.statusCode == 200) {
        running = true;
        try {
          final map = jsonDecode(res.body);
          if (map is Map && map['version'] != null) {
            version = map['version'].toString();
          }
        } catch (_) {}
      }
    } catch (_) {}

    if (version.isEmpty && anyBin != null) {
      final vRes = await _env.runCommand(
        anyBin,
        const ['--version'],
        timeout: const Duration(seconds: 4),
      );
      final m = RegExp(r'(\d+\.\d+\.\d+)').firstMatch(vRes.stdout + vRes.stderr);
      if (m != null) version = m.group(1)!;
    }

    final status = running
        ? HostRuntimeStatus.running
        : (anyBin != null
              ? HostRuntimeStatus.installedStopped
              : HostRuntimeStatus.notInstalled);

    final next = _states[kind]!.copyWith(
      status: status,
      managedByAntic: isManaged,
      version: version,
      binaryPath: anyBin ?? '',
      installPath: isManaged ? managedDir : (anyBin != null ? p.dirname(anyBin) : ''),
      endpointUrl: kind.defaultEndpoint,
      detail: running
          ? (isManaged
                ? 'Running (ANTIC-managed)'
                : 'Running (system install detected)')
          : (anyBin != null
                ? (isManaged ? 'Installed by ANTIC (stopped)' : 'System install (stopped)')
                : 'Not installed — click Install to set up automatically'),
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  Future<HostRuntimeComponentState> _refreshDiffusers() async {
    const kind = HostRuntimeKind.diffusers;
    final root = await _runtimeDir('antic-diffusers-v1');
    final manifest = File(p.join(root, 'runtime_manifest.json'));
    final worker = File(p.join(root, 'worker', 'antic_diffusers_worker.py'));
    final pyExe = _env.osName == 'windows'
        ? p.join(root, 'python', 'python.exe')
        : p.join(root, 'python', 'bin', 'python3');
    final installed =
        await manifest.exists() && await worker.exists() && await File(pyExe).exists();

    var running = false;
    var version = '';
    var detail = '';
    try {
      final res = await _env.httpGet(
        '${kind.defaultEndpoint}/health',
        timeout: const Duration(seconds: 3),
      );
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body);
        if (j is Map && j['ok'] == true) {
          running = true;
          version = j['diffusers_version']?.toString() ?? '';
          final dev = j['device']?.toString() ?? '';
          detail = 'Running on $dev (torch ${j['torch_version'] ?? ''})';
        }
      }
    } catch (_) {}

    final status = running
        ? HostRuntimeStatus.running
        : (installed
              ? HostRuntimeStatus.installedStopped
              : HostRuntimeStatus.notInstalled);

    final next = _states[kind]!.copyWith(
      status: status,
      managedByAntic: installed,
      version: version,
      binaryPath: installed ? pyExe : '',
      installPath: installed ? root : '',
      endpointUrl: kind.defaultEndpoint,
      detail: detail.isNotEmpty
          ? detail
          : (installed
                ? 'Installed (Image + Video Diffusers worker)'
                : 'Not installed — downloads isolated Python + PyTorch + Diffusers'),
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  Future<HostRuntimeComponentState> _refreshComfyUi() async {
    const kind = HostRuntimeKind.comfyui;
    final root = await _runtimeDir('comfyui');
    final mainPy = File(p.join(root, 'ComfyUI', 'main.py'));
    final venvPy = _env.osName == 'windows'
        ? p.join(root, 'venv', 'Scripts', 'python.exe')
        : p.join(root, 'venv', 'bin', 'python');
    final managed = await mainPy.exists() && await File(venvPy).exists();

    var running = false;
    var version = '';
    try {
      final res = await _env.httpGet(
        '${kind.defaultEndpoint}/system_stats',
        timeout: const Duration(seconds: 3),
      );
      if (res.statusCode == 200) {
        running = true;
        try {
          final j = jsonDecode(res.body);
          if (j is Map && j['system'] is Map) {
            version = (j['system'] as Map)['comfyui_version']?.toString() ?? '';
          }
        } catch (_) {}
      }
    } catch (_) {}

    final status = running
        ? HostRuntimeStatus.running
        : (managed
              ? HostRuntimeStatus.installedStopped
              : HostRuntimeStatus.notInstalled);

    final next = _states[kind]!.copyWith(
      status: status,
      managedByAntic: managed,
      version: version,
      binaryPath: managed ? venvPy : '',
      installPath: managed ? root : '',
      endpointUrl: kind.defaultEndpoint,
      detail: running
          ? (managed ? 'Running (ANTIC-managed)' : 'Running (external ComfyUI)')
          : (managed
                ? 'Installed by ANTIC (stopped)'
                : 'Not installed — click Install for 1-click ComfyUI setup'),
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  Future<HostRuntimeComponentState> _refreshSpeechStt() async {
    const kind = HostRuntimeKind.speechStt;
    final root = await _runtimeDir('speech-stt');
    final worker = File(p.join(root, 'antic_whisper_worker.py'));
    final venvPy = _env.osName == 'windows'
        ? p.join(root, 'venv', 'Scripts', 'python.exe')
        : p.join(root, 'venv', 'bin', 'python');
    final installed = await worker.exists() && await File(venvPy).exists();

    var running = false;
    var detail = '';
    try {
      final res = await _env.httpGet(
        '${kind.defaultEndpoint}/health',
        timeout: const Duration(seconds: 3),
      );
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body);
        if (j is Map && j['ok'] == true) {
          running = true;
          final weightsReady = j['weights_ready'] != false;
          final dlMb = (j['downloaded_mb'] as num?)?.toDouble() ?? 0.0;
          final totMb = (j['total_mb'] as num?)?.toDouble() ?? 3094.0;
          final st = j['status']?.toString() ?? '';
          if (!weightsReady && st == 'downloading') {
            detail =
                'Downloading model weights (${dlMb.toStringAsFixed(0)} / ${totMb.toStringAsFixed(0)} MB)…';
          } else if (!weightsReady && (j['error']?.toString().isNotEmpty == true)) {
            detail = 'Download error: ${j['error']}';
          } else {
            detail = 'Running (${j['engine'] ?? 'faster-whisper'})';
          }
        }
      }
    } catch (_) {}

    final status = running
        ? HostRuntimeStatus.running
        : (installed
              ? HostRuntimeStatus.installedStopped
              : HostRuntimeStatus.notInstalled);

    final next = _states[kind]!.copyWith(
      status: status,
      managedByAntic: installed,
      version: installed ? 'large-v3' : '',
      binaryPath: installed ? venvPy : '',
      installPath: installed ? root : '',
      endpointUrl: '${kind.defaultEndpoint}/v1',
      detail: detail.isNotEmpty
          ? detail
          : (installed
                ? 'Installed (Whisper Large V3 · MIT)'
                : 'Not installed — local neural STT (faster-whisper, MIT)'),
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  Future<HostRuntimeComponentState> _refreshSpeechTts() async {
    const kind = HostRuntimeKind.speechTts;
    final root = await _runtimeDir('speech-voxcpm2');
    final worker = File(p.join(root, 'antic_voxcpm_worker.py'));
    final venvPy = _env.osName == 'windows'
        ? p.join(root, 'venv', 'Scripts', 'python.exe')
        : p.join(root, 'venv', 'bin', 'python');
    final installed = await worker.exists() && await File(venvPy).exists();

    var running = false;
    var detail = '';
    try {
      final res = await _env.httpGet(
        '${kind.defaultEndpoint}/health',
        timeout: const Duration(seconds: 3),
      );
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body);
        if (j is Map && j['ok'] == true) {
          running = true;
          final weightsReady = j['weights_ready'] != false;
          final dlMb = (j['downloaded_mb'] as num?)?.toDouble() ?? 0.0;
          final totMb = (j['total_mb'] as num?)?.toDouble() ?? 4731.0;
          final st = j['status']?.toString() ?? '';
          if (!weightsReady && st == 'downloading') {
            detail =
                'Downloading model weights (${dlMb.toStringAsFixed(0)} / ${totMb.toStringAsFixed(0)} MB)…';
          } else if (!weightsReady && (j['error']?.toString().isNotEmpty == true)) {
            detail = 'Download error: ${j['error']}';
          } else {
            detail = 'Running (${j['model'] ?? 'openbmb/VoxCPM2'})';
          }
        }
      }
    } catch (_) {}

    final status = running
        ? HostRuntimeStatus.running
        : (installed
              ? HostRuntimeStatus.installedStopped
              : HostRuntimeStatus.notInstalled);

    final next = _states[kind]!.copyWith(
      status: status,
      managedByAntic: installed,
      version: installed ? 'VoxCPM2' : '',
      binaryPath: installed ? venvPy : '',
      installPath: installed ? root : '',
      endpointUrl: kind.defaultEndpoint,
      detail: detail.isNotEmpty
          ? detail
          : (installed
                ? 'Installed (VoxCPM2 expressive neural TTS · Apache 2.0)'
                : 'Not installed — expressive multilingual neural TTS + voice cloning (Apache 2.0)'),
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  Future<HostRuntimeComponentState> _refreshSpeechSeamless() async {
    const kind = HostRuntimeKind.speechSeamless;
    final root = await _runtimeDir('speech-seamless');
    final worker = File(p.join(root, 'antic_seamless_worker.py'));
    final venvPy = _env.osName == 'windows'
        ? p.join(root, 'venv', 'Scripts', 'python.exe')
        : p.join(root, 'venv', 'bin', 'python');
    final installed = await worker.exists() && await File(venvPy).exists();

    var running = false;
    var detail = '';
    try {
      final res = await _env.httpGet(
        '${kind.defaultEndpoint}/health',
        timeout: const Duration(seconds: 3),
      );
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body);
        if (j is Map && j['ok'] == true) {
          running = true;
          final weightsReady = j['weights_ready'] != false;
          final dlMb = (j['downloaded_mb'] as num?)?.toDouble() ?? 0.0;
          final totMb = (j['total_mb'] as num?)?.toDouble() ?? 9200.0;
          final st = j['status']?.toString() ?? '';
          if (!weightsReady && st == 'downloading') {
            detail =
                'Downloading model weights (${dlMb.toStringAsFixed(0)} / ${totMb.toStringAsFixed(0)} MB)…';
          } else if (!weightsReady && (j['error']?.toString().isNotEmpty == true)) {
            detail = 'Download error: ${j['error']}';
          } else {
            detail = 'Running (${j['model'] ?? 'facebook/seamless-m4t-v2-large'})';
          }
        }
      }
    } catch (_) {}

    final status = running
        ? HostRuntimeStatus.running
        : (installed
              ? HostRuntimeStatus.installedStopped
              : HostRuntimeStatus.notInstalled);

    final next = _states[kind]!.copyWith(
      status: status,
      managedByAntic: installed,
      version: installed ? 'v2-large' : '',
      binaryPath: installed ? venvPy : '',
      installPath: installed ? root : '',
      endpointUrl: kind.defaultEndpoint,
      detail: detail.isNotEmpty
          ? detail
          : (installed
                ? 'Installed (SeamlessM4T v2 · CC-BY-NC-4.0)'
                : 'Not installed — unified local STT & TTS (CC-BY-NC-4.0)'),
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  Future<HostRuntimeComponentState> _refreshFfmpeg() async {
    const kind = HostRuntimeKind.ffmpeg;
    final binDir = await _binDir();
    final managed = File(p.join(binDir, _exeName('ffmpeg')));
    final isManaged = await managed.exists();
    final binPath = isManaged ? managed.path : (await _env.findOnPath('ffmpeg') ?? '');

    var version = '';
    if (binPath.isNotEmpty) {
      final res = await _env.runCommand(
        binPath,
        const ['-version'],
        timeout: const Duration(seconds: 5),
      );
      final firstLine = res.stdout.split(RegExp(r'\r?\n')).first.trim();
      final m = RegExp(r'ffmpeg version\s+(\S+)').firstMatch(firstLine);
      version = m != null ? m.group(1)! : (res.exitCode == 0 ? 'installed' : '');
    }

    final installed = binPath.isNotEmpty && version.isNotEmpty;
    final next = _states[kind]!.copyWith(
      status: installed
          ? HostRuntimeStatus.ready
          : HostRuntimeStatus.notInstalled,
      managedByAntic: isManaged,
      version: version,
      binaryPath: binPath,
      installPath: isManaged ? binDir : (binPath.isNotEmpty ? p.dirname(binPath) : ''),
      detail: installed
          ? (isManaged ? 'Managed portable FFmpeg ready' : 'System FFmpeg detected')
          : 'Not installed — needed for local video export & audio transcoding',
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  Future<HostRuntimeComponentState> _refreshCloudflared() async {
    const kind = HostRuntimeKind.cloudflared;
    final binDir = await _binDir();
    final managed = File(p.join(binDir, _exeName('cloudflared')));
    final isManaged = await managed.exists();
    final binPath =
        isManaged ? managed.path : (await _env.findOnPath('cloudflared') ?? '');

    var version = '';
    if (binPath.isNotEmpty) {
      final res = await _env.runCommand(
        binPath,
        const ['--version'],
        timeout: const Duration(seconds: 5),
      );
      final m = RegExp(r'(\d{4}\.\d+\.\d+)').firstMatch(res.stdout + res.stderr);
      version = m != null ? m.group(1)! : (res.exitCode == 0 ? 'installed' : '');
    }

    final installed = binPath.isNotEmpty && version.isNotEmpty;
    final next = _states[kind]!.copyWith(
      status: installed
          ? HostRuntimeStatus.ready
          : HostRuntimeStatus.notInstalled,
      managedByAntic: isManaged,
      version: version,
      binaryPath: binPath,
      installPath: isManaged ? binDir : (binPath.isNotEmpty ? p.dirname(binPath) : ''),
      detail: installed
          ? (isManaged ? 'Managed cloudflared ready' : 'System cloudflared detected')
          : 'Not installed — downloads automatically to expose ANTIC online',
      checkedAt: () => DateTime.now(),
    );
    _emit(kind, next);
    return next;
  }

  // ── Installers ────────────────────────────────────────────────────────────

  Future<HostRuntimeComponentState> install(
    HostRuntimeKind kind, {
    bool autoStart = true,
    bool forceReinstall = false,
  }) async {
    if (_kIsWeb) {
      throw Exception('Runtime installation must run on the host machine or server.');
    }
    final cur = _states[kind]!;
    if (cur.status.isBusy) {
      throw Exception('${kind.label} is currently ${cur.status.label}.');
    }

    // Never reinstall if already installed anywhere on this host — reuse the
    // shared host installation immediately across all workspaces!
    if (!forceReinstall) {
      final latest = await refresh(kind);
      if (latest.status.isInstalled) {
        _log(
          kind,
          'Reusing existing shared ${kind.label} installation (${latest.installPath}).',
        );
        if (kind.isService && autoStart && latest.status != HostRuntimeStatus.running) {
          return start(kind);
        }
        return latest;
      }
    }

    _emit(
      kind,
      cur.copyWith(
        status: HostRuntimeStatus.installing,
        progressFraction: 0.02,
        progressStage: 'Preparing ${kind.label} installation…',
        lastError: () => null,
      ),
    );

    try {
      switch (kind) {
        case HostRuntimeKind.ollama:
          await _installOllama();
          break;
        case HostRuntimeKind.diffusers:
          await _installDiffusers();
          break;
        case HostRuntimeKind.comfyui:
          await _installComfyUi();
          break;
        case HostRuntimeKind.speechStt:
          await _installSpeechStt();
          break;
        case HostRuntimeKind.speechTts:
          await _installSpeechTts();
          break;
        case HostRuntimeKind.speechSeamless:
          await _installSpeechSeamless();
          break;
        case HostRuntimeKind.ffmpeg:
          await _installFfmpeg();
          break;
        case HostRuntimeKind.cloudflared:
          await _installCloudflared();
          break;
      }

      _emit(
        kind,
        _states[kind]!.copyWith(
          status: kind.isService
              ? HostRuntimeStatus.installedStopped
              : HostRuntimeStatus.ready,
          progressFraction: 1.0,
          progressStage: '${kind.label} installed.',
          lastError: () => null,
        ),
      );
      if (kind.isService && autoStart) {
        await start(kind);
      }
      return await refresh(kind);
    } catch (e) {
      _log(kind, 'Install error: $e');
      _emit(
        kind,
        _states[kind]!.copyWith(
          status: HostRuntimeStatus.error,
          progressFraction: 0.0,
          progressStage: '',
          lastError: () => e.toString().replaceFirst('Exception: ', ''),
        ),
      );
      rethrow;
    }
  }

  Future<({String url, String filename, String tag})>
  _resolveOllamaReleaseAsset() async {
    final desiredPattern = switch (_env.osName) {
      'windows' => 'ollama-windows-amd64.zip',
      'macos' => 'ollama-darwin.tgz',
      _ => _env.cpuArch == 'arm64'
          ? 'ollama-linux-arm64.tar.zst'
          : 'ollama-linux-amd64.tar.zst',
    };
    final fallbackUrl =
        'https://github.com/ollama/ollama/releases/latest/download/$desiredPattern';

    try {
      final res = await _env.httpGet(
        'https://api.github.com/repos/ollama/ollama/releases/latest',
        headers: const {'Accept': 'application/vnd.github+json'},
        timeout: const Duration(seconds: 12),
      );
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body);
        if (j is Map) {
          final tag = j['tag_name']?.toString() ?? 'latest';
          final assets = j['assets'];
          if (assets is List) {
            for (final a in assets) {
              if (a is Map && a['name']?.toString() == desiredPattern) {
                final dl = a['browser_download_url']?.toString() ?? '';
                if (dl.isNotEmpty) {
                  return (url: dl, filename: desiredPattern, tag: tag);
                }
              }
            }
            // Linux fallback: older releases shipped .tgz instead of .tar.zst
            if (_env.osName == 'linux') {
              final tgzName = _env.cpuArch == 'arm64'
                  ? 'ollama-linux-arm64.tgz'
                  : 'ollama-linux-amd64.tgz';
              for (final a in assets) {
                if (a is Map && a['name']?.toString() == tgzName) {
                  final dl = a['browser_download_url']?.toString() ?? '';
                  if (dl.isNotEmpty) {
                    return (url: dl, filename: tgzName, tag: tag);
                  }
                }
              }
            }
          }
        }
      }
    } catch (_) {}
    return (url: fallbackUrl, filename: desiredPattern, tag: 'latest');
  }

  Future<void> _installOllama() async {
    const kind = HostRuntimeKind.ollama;
    await stop(kind);
    final asset = await _resolveOllamaReleaseAsset();
    final cacheFile = p.join(await _cacheDir(), asset.filename);
    final installDir = await _runtimeDir('ollama');

    _log(kind, 'Downloading Ollama ${asset.tag} (${asset.filename})…');
    _progress(kind, 'Downloading Ollama ${asset.tag}…', 0.06);
    await _env.downloadResumable(
      url: asset.url,
      destinationPath: cacheFile,
      onProgress: (rec, tot) {
        final mb = (rec / (1024 * 1024)).toStringAsFixed(0);
        final totMb = tot > 0 ? ' / ${(tot / (1024 * 1024)).toStringAsFixed(0)} MB' : ' MB';
        final frac = tot > 0 ? 0.06 + 0.68 * (rec / tot) : 0.40;
        _progress(kind, 'Downloading Ollama ($mb$totMb)…', frac);
      },
    );

    _progress(kind, 'Extracting Ollama runtime…', 0.78);
    if (await Directory(installDir).exists()) {
      await Directory(installDir).delete(recursive: true);
    }
    await Directory(installDir).create(recursive: true);
    await _env.extractArchive(archivePath: cacheFile, targetDir: installDir);

    final bin = await _locateOllamaBinary(managedOnly: true);
    if (bin == null) {
      throw Exception('Ollama archive extracted, but ${_exeName('ollama')} was not found in $installDir.');
    }
    if (_env.osName != 'windows') {
      await _env.runCommand('chmod', ['+x', bin]);
    }
    await File(p.join(installDir, 'manifest.json')).writeAsString(
      jsonEncode({
        'runtime': 'ollama',
        'tag': asset.tag,
        'binaryPath': bin,
        'installedAt': DateTime.now().toIso8601String(),
      }),
    );
    // Prune large archive after extraction to avoid duplicating ~1.8 GB on disk.
    try {
      await File(cacheFile).delete();
    } catch (_) {}
    _log(kind, 'Ollama ${asset.tag} installed at $bin');
  }

  Future<void> _installDiffusers() async {
    const kind = HostRuntimeKind.diffusers;
    final hw = await _hardware();
    final assess = HardwareCompatibilityAnalyzer.assess(hw);
    if (!assess.canRunImageGeneration || assess.dependencyPlan == null) {
      throw Exception(
        assess.blockingIssues.isNotEmpty
            ? assess.blockingIssues.join(' ')
            : assess.reason,
      );
    }
    final plan = assess.dependencyPlan!;
    final root = await _runtimeDir('antic-diffusers-v1');
    final pyDir = p.join(root, 'python');
    final pyExeRel = _env.osName == 'windows'
        ? 'python.exe'
        : p.join('bin', 'python3');
    var pyExe = p.join(pyDir, pyExeRel);
    if (!await File(pyExe).exists()) {
      final sharedPy = await ensureStandalonePython(kind);
      // Create an isolated venv inside antic-diffusers-v1/python OR reuse standalone python cleanly.
      final res = await _env.runCommand(sharedPy, ['-m', 'venv', pyDir]);
      if (res.exitCode == 0) {
        pyExe = _env.osName == 'windows'
            ? p.join(pyDir, 'Scripts', 'python.exe')
            : p.join(pyDir, 'bin', 'python');
      } else {
        pyExe = sharedPy;
      }
    }

    final reqs = plan.requirementsFor();
    final isCuda = plan.pytorchIndexUrl.contains('download.pytorch.org/whl/cu');
    final torchReqs = reqs.where((r) => r == 'torch' || r.startsWith('torch==')).toList();
    final otherReqs = reqs.where((r) => !torchReqs.contains(r)).toList();

    _progress(kind, 'Installing PyTorch (${plan.backend.label})…', 0.35);
    if (isCuda && torchReqs.isNotEmpty) {
      final r1 = await _env.runCommand(
        pyExe,
        ['-m', 'pip', 'install', '--upgrade', '--index-url', plan.pytorchIndexUrl, ...torchReqs],
        onOutput: (l) => _log(kind, l),
      );
      if (r1.exitCode != 0) {
        throw Exception('PyTorch install failed: ${r1.stderr.trim()}');
      }
      _progress(kind, 'Installing Diffusers, Transformers & Video codecs…', 0.65);
      final r2 = await _env.runCommand(
        pyExe,
        ['-m', 'pip', 'install', '--upgrade', '--upgrade-strategy', 'only-if-needed', ...otherReqs],
        onOutput: (l) => _log(kind, l),
      );
      if (r2.exitCode != 0) {
        throw Exception('Diffusers install failed: ${r2.stderr.trim()}');
      }
    } else {
      final r = await _env.runCommand(
        pyExe,
        ['-m', 'pip', 'install', '--upgrade', '--extra-index-url', plan.pytorchIndexUrl, ...reqs],
        onOutput: (l) => _log(kind, l),
      );
      if (r.exitCode != 0) {
        throw Exception('Diffusers packages install failed: ${r.stderr.trim()}');
      }
    }

    _progress(kind, 'Writing ANTIC Image & Video Diffusers worker…', 0.90);
    final workerDir = Directory(p.join(root, 'worker'));
    await workerDir.create(recursive: true);
    final workerPath = p.join(workerDir.path, 'antic_diffusers_worker.py');
    await File(workerPath).writeAsString(kAnticDiffusersWorkerScript);
    await File(p.join(root, 'runtime_manifest.json')).writeAsString(
      jsonEncode({
        'runtimeId': 'antic-diffusers-v1',
        'version': '1.0.0',
        'backend': plan.backend.wireName,
        'pythonExecutable': pyExe,
        'workerScriptPath': workerPath,
        'installedAt': DateTime.now().toIso8601String(),
      }),
    );
    _log(kind, 'ANTIC Diffusers runtime installed at $root');
  }

  Future<void> _installComfyUi() async {
    const kind = HostRuntimeKind.comfyui;
    final hw = await _hardware();
    final assess = HardwareCompatibilityAnalyzer.assess(hw);
    final basePy = await ensureStandalonePython(kind);
    final root = await _runtimeDir('comfyui');
    final venvPy = await _ensureVenv(kind, basePy, p.join(root, 'venv'));

    // Download latest ComfyUI release zipball (zero Git required).
    var zipUrl = 'https://github.com/Comfy-Org/ComfyUI/archive/refs/heads/master.zip';
    var tag = 'master';
    try {
      final rel = await _env.httpGet(
        'https://api.github.com/repos/Comfy-Org/ComfyUI/releases/latest',
        headers: const {'Accept': 'application/vnd.github+json'},
        timeout: const Duration(seconds: 12),
      );
      if (rel.statusCode == 200) {
        final j = jsonDecode(rel.body);
        if (j is Map) {
          final zb = j['zipball_url']?.toString() ?? '';
          if (zb.isNotEmpty) zipUrl = zb;
          tag = j['tag_name']?.toString() ?? tag;
        }
      }
    } catch (_) {}

    final archive = p.join(await _cacheDir(), 'comfyui-$tag.zip');
    _progress(kind, 'Downloading ComfyUI ($tag)…', 0.34);
    await _env.downloadResumable(
      url: zipUrl,
      destinationPath: archive,
      onProgress: (rec, tot) {
        final f = tot > 0 ? 0.34 + 0.14 * (rec / tot) : 0.42;
        _progress(kind, 'Downloading ComfyUI ($tag)…', f);
      },
    );

    _progress(kind, 'Extracting ComfyUI…', 0.50);
    final stage = p.join(root, '.stage');
    if (await Directory(stage).exists()) {
      await Directory(stage).delete(recursive: true);
    }
    await _env.extractArchive(archivePath: archive, targetDir: stage);
    final entries = await Directory(stage).list().toList();
    final extractedRoot = entries.whereType<Directory>().firstOrNull ?? Directory(stage);
    final comfyDir = p.join(root, 'ComfyUI');
    if (await Directory(comfyDir).exists()) {
      await Directory(comfyDir).delete(recursive: true);
    }
    await extractedRoot.rename(comfyDir);
    try {
      await Directory(stage).delete(recursive: true);
      await File(archive).delete();
    } catch (_) {}

    // Install hardware-matched PyTorch + ComfyUI requirements.
    final indexUrl = assess.dependencyPlan?.pytorchIndexUrl ?? 'https://pypi.org/simple';
    final isCuda = indexUrl.contains('download.pytorch.org/whl/cu');
    _progress(kind, 'Installing PyTorch for ComfyUI…', 0.60);
    final torchRes = await _env.runCommand(
      venvPy,
      [
        '-m',
        'pip',
        'install',
        '--upgrade',
        if (isCuda) ...['--index-url', indexUrl],
        'torch',
        'torchvision',
        'torchaudio',
      ],
      onOutput: (l) => _log(kind, l),
    );
    if (torchRes.exitCode != 0) {
      throw Exception('ComfyUI PyTorch install failed: ${torchRes.stderr.trim()}');
    }

    final reqFile = File(p.join(comfyDir, 'requirements.txt'));
    if (await reqFile.exists()) {
      _progress(kind, 'Installing ComfyUI Python dependencies…', 0.78);
      final pipRes = await _env.runCommand(
        venvPy,
        ['-m', 'pip', 'install', '--upgrade', '-r', reqFile.path],
        onOutput: (l) => _log(kind, l),
      );
      if (pipRes.exitCode != 0) {
        throw Exception('ComfyUI requirements install failed: ${pipRes.stderr.trim()}');
      }
    }
    _log(kind, 'ComfyUI $tag installed at $comfyDir');
  }

  Future<void> _installSpeechStt() async {
    const kind = HostRuntimeKind.speechStt;
    final basePy = await ensureStandalonePython(kind);
    final root = await _runtimeDir('speech-stt');
    final venvPy = await _ensureVenv(kind, basePy, p.join(root, 'venv'));

    _progress(kind, 'Installing faster-whisper (offline 99-language STT)…', 0.45);
    final res = await _env.runCommand(
      venvPy,
      ['-m', 'pip', 'install', '--upgrade', 'faster-whisper'],
      onOutput: (l) => _log(kind, l),
    );
    if (res.exitCode != 0) {
      throw Exception('faster-whisper install failed: ${res.stderr.trim()}');
    }

    _progress(kind, 'Writing ANTIC Whisper STT server…', 0.90);
    await Directory(root).create(recursive: true);
    await File(p.join(root, 'antic_whisper_worker.py'))
        .writeAsString(kAnticWhisperWorkerScript);
    _log(kind, 'Local Whisper STT installed at $root');
  }

  Future<void> _installSpeechTts() async {
    const kind = HostRuntimeKind.speechTts;
    final hw = await _hardware();
    final assess = HardwareCompatibilityAnalyzer.assess(hw);
    final basePy = await ensureStandalonePython(kind);
    final root = await _runtimeDir('speech-voxcpm2');
    final venvPy = await _ensureVenv(kind, basePy, p.join(root, 'venv'));

    final indexUrl = assess.dependencyPlan?.pytorchIndexUrl ?? 'https://pypi.org/simple';
    final isCuda = indexUrl.contains('download.pytorch.org/whl/cu');
    _progress(kind, 'Installing PyTorch for VoxCPM2…', 0.35);
    final torchRes = await _env.runCommand(
      venvPy,
      [
        '-m',
        'pip',
        'install',
        '--upgrade',
        if (isCuda) ...['--index-url', indexUrl],
        'torch',
        'torchaudio',
      ],
      onOutput: (l) => _log(kind, l),
    );
    if (torchRes.exitCode != 0) {
      throw Exception('VoxCPM2 PyTorch install failed: ${torchRes.stderr.trim()}');
    }

    _progress(kind, 'Installing VoxCPM2 neural TTS engine…', 0.65);
    final res = await _env.runCommand(
      venvPy,
      ['-m', 'pip', 'install', '--upgrade', 'voxcpm', 'soundfile', 'piper-tts', 'onnxruntime'],
      onOutput: (l) => _log(kind, l),
    );
    if (res.exitCode != 0) {
      throw Exception('VoxCPM2 install failed: ${res.stderr.trim()}');
    }

    _progress(kind, 'Writing ANTIC VoxCPM2 TTS worker…', 0.92);
    await Directory(root).create(recursive: true);
    await File(p.join(root, 'antic_voxcpm_worker.py'))
        .writeAsString(kAnticVoxCpm2WorkerScript);
    _log(kind, 'VoxCPM2 neural TTS installed at $root');
  }

  Future<void> _installSpeechSeamless() async {
    const kind = HostRuntimeKind.speechSeamless;
    final hw = await _hardware();
    final assess = HardwareCompatibilityAnalyzer.assess(hw);
    final basePy = await ensureStandalonePython(kind);
    final root = await _runtimeDir('speech-seamless');
    final venvPy = await _ensureVenv(kind, basePy, p.join(root, 'venv'));

    final indexUrl = assess.dependencyPlan?.pytorchIndexUrl ?? 'https://pypi.org/simple';
    final isCuda = indexUrl.contains('download.pytorch.org/whl/cu');
    _progress(kind, 'Installing PyTorch for SeamlessM4T v2…', 0.34);
    final torchRes = await _env.runCommand(
      venvPy,
      [
        '-m',
        'pip',
        'install',
        '--upgrade',
        if (isCuda) ...['--index-url', indexUrl],
        'torch',
        'torchaudio',
      ],
      onOutput: (l) => _log(kind, l),
    );
    if (torchRes.exitCode != 0) {
      throw Exception('SeamlessM4T v2 PyTorch install failed: ${torchRes.stderr.trim()}');
    }

    _progress(kind, 'Installing SeamlessM4T v2 (Transformers, SentencePiece, SoundFile)…', 0.65);
    final res = await _env.runCommand(
      venvPy,
      [
        '-m',
        'pip',
        'install',
        '--upgrade',
        'transformers',
        'sentencepiece',
        'protobuf',
        'soundfile',
        'scipy',
      ],
      onOutput: (l) => _log(kind, l),
    );
    if (res.exitCode != 0) {
      throw Exception('SeamlessM4T v2 install failed: ${res.stderr.trim()}');
    }

    _progress(kind, 'Writing ANTIC SeamlessM4T v2 worker…', 0.92);
    await Directory(root).create(recursive: true);
    await File(p.join(root, 'antic_seamless_worker.py'))
        .writeAsString(kAnticSeamlessM4tWorkerScript);
    _log(kind, 'SeamlessM4T v2 STT + TTS installed at $root');
  }

  Future<void> _installFfmpeg() async {
    const kind = HostRuntimeKind.ffmpeg;
    final url = switch (_env.osName) {
      'windows' =>
        'https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip',
      'macos' => 'https://evermeet.cx/ffmpeg/getrelease/zip',
      _ => _env.cpuArch == 'arm64'
          ? 'https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linuxarm64-gpl.tar.xz'
          : 'https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-linux64-gpl.tar.xz',
    };
    final ext = url.endsWith('.tar.xz') ? '.tar.xz' : '.zip';
    final archive = p.join(await _cacheDir(), 'ffmpeg-${_env.osName}$ext');
    _progress(kind, 'Downloading portable FFmpeg…', 0.08);
    await _env.downloadResumable(
      url: url,
      destinationPath: archive,
      onProgress: (rec, tot) {
        final f = tot > 0 ? 0.08 + 0.68 * (rec / tot) : 0.42;
        _progress(kind, 'Downloading portable FFmpeg…', f);
      },
    );

    _progress(kind, 'Extracting FFmpeg binaries…', 0.80);
    final stage = p.join(await _cacheDir(), 'ffmpeg_stage');
    if (await Directory(stage).exists()) {
      await Directory(stage).delete(recursive: true);
    }
    await _env.extractArchive(archivePath: archive, targetDir: stage);

    final binDir = Directory(await _binDir());
    await binDir.create(recursive: true);
    final wanted = {_exeName('ffmpeg'), _exeName('ffprobe'), _exeName('ffplay')};
    var copied = 0;
    await for (final entity in Directory(stage).list(recursive: true)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!wanted.contains(name)) continue;
      final dest = p.join(binDir.path, name);
      if (await File(dest).exists()) await File(dest).delete();
      await entity.copy(dest);
      if (_env.osName != 'windows') {
        await _env.runCommand('chmod', ['+x', dest]);
      }
      copied++;
    }
    try {
      await Directory(stage).delete(recursive: true);
      await File(archive).delete();
    } catch (_) {}

    if (copied == 0) {
      throw Exception('FFmpeg archive extracted, but no ffmpeg executable was found.');
    }
    _log(kind, 'FFmpeg installed ($copied binary/binaries) into ${binDir.path}');
  }

  Future<void> _installCloudflared() async {
    const kind = HostRuntimeKind.cloudflared;
    final binDir = Directory(await _binDir());
    await binDir.create(recursive: true);
    final targetBin = p.join(binDir.path, _exeName('cloudflared'));

    if (_env.osName == 'macos') {
      final arch = _env.cpuArch == 'arm64' ? 'arm64' : 'amd64';
      final tgzUrl =
          'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-darwin-$arch.tgz';
      final archive = p.join(await _cacheDir(), 'cloudflared-darwin-$arch.tgz');
      _progress(kind, 'Downloading cloudflared (macOS $arch)…', 0.15);
      await _env.downloadResumable(
        url: tgzUrl,
        destinationPath: archive,
        onProgress: (rec, tot) {
          final f = tot > 0 ? 0.15 + 0.65 * (rec / tot) : 0.50;
          _progress(kind, 'Downloading cloudflared…', f);
        },
      );
      _progress(kind, 'Extracting cloudflared…', 0.85);
      await _env.extractArchive(archivePath: archive, targetDir: binDir.path);
      await _env.runCommand('chmod', ['+x', targetBin]);
      try {
        await File(archive).delete();
      } catch (_) {}
      _log(kind, 'cloudflared installed at $targetBin');
      return;
    }

    final url = _env.osName == 'windows'
        ? 'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe'
        : (_env.cpuArch == 'arm64'
              ? 'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm64'
              : 'https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64');
    _progress(kind, 'Downloading cloudflared…', 0.15);
    await _env.downloadResumable(
      url: url,
      destinationPath: targetBin,
      onProgress: (rec, tot) {
        final f = tot > 0 ? 0.15 + 0.78 * (rec / tot) : 0.55;
        _progress(kind, 'Downloading cloudflared…', f);
      },
    );
    if (_env.osName != 'windows') {
      await _env.runCommand('chmod', ['+x', targetBin]);
    }
    _log(kind, 'cloudflared installed at $targetBin');
  }

  // ── Start / Stop / Uninstall ──────────────────────────────────────────────

  Future<HostRuntimeComponentState> start(HostRuntimeKind kind) async {
    if (_kIsWeb || !kind.isService) return refresh(kind);
    final current = await refresh(kind);
    if (current.status == HostRuntimeStatus.running) return current;
    if (!current.status.isInstalled) {
      throw Exception('${kind.label} is not installed yet. Install it first.');
    }

    _emit(
      kind,
      current.copyWith(
        status: HostRuntimeStatus.starting,
        progressStage: 'Starting ${kind.label}…',
        lastError: () => null,
      ),
    );
    final env = await _augmentedProcessEnv();

    try {
      late final Process proc;
      late final String healthUrl;
      switch (kind) {
        case HostRuntimeKind.ollama:
          env['OLLAMA_HOST'] = '127.0.0.1:${kind.defaultPort}';
          proc = await _env.startBackgroundProcess(
            current.binaryPath,
            const ['serve'],
            environment: env,
          );
          healthUrl = '${kind.defaultEndpoint}/api/version';
          break;
        case HostRuntimeKind.diffusers:
          final root = await _runtimeDir('antic-diffusers-v1');
          final worker = p.join(root, 'worker', 'antic_diffusers_worker.py');
          await File(worker).writeAsString(kAnticDiffusersWorkerScript);
          proc = await _env.startBackgroundProcess(
            current.binaryPath,
            [worker, '--host', '127.0.0.1', '--port', '${kind.defaultPort}'],
            environment: env,
          );
          healthUrl = '${kind.defaultEndpoint}/health';
          break;
        case HostRuntimeKind.comfyui:
          final hw = await _hardware();
          final assess = HardwareCompatibilityAnalyzer.assess(hw);
          final root = await _runtimeDir('comfyui');
          final comfyDir = p.join(root, 'ComfyUI');
          final args = [
            p.join(comfyDir, 'main.py'),
            '--listen',
            '127.0.0.1',
            '--port',
            '${kind.defaultPort}',
            if (!assess.canRunGpuAccelerated) '--cpu',
          ];
          proc = await _env.startBackgroundProcess(
            current.binaryPath,
            args,
            workingDirectory: comfyDir,
            environment: env,
          );
          healthUrl = '${kind.defaultEndpoint}/system_stats';
          break;
        case HostRuntimeKind.speechStt:
          final root = await _runtimeDir('speech-stt');
          final worker = p.join(root, 'antic_whisper_worker.py');
          await File(worker).writeAsString(kAnticWhisperWorkerScript);
          proc = await _env.startBackgroundProcess(
            current.binaryPath,
            [
              worker,
              '--host',
              '127.0.0.1',
              '--port',
              '${kind.defaultPort}',
              '--model',
              'large-v3',
            ],
            environment: env,
          );
          healthUrl = '${kind.defaultEndpoint}/health';
          break;
        case HostRuntimeKind.speechTts:
          final root = await _runtimeDir('speech-voxcpm2');
          final worker = p.join(root, 'antic_voxcpm_worker.py');
          await File(worker).writeAsString(kAnticVoxCpm2WorkerScript);
          proc = await _env.startBackgroundProcess(
            current.binaryPath,
            [
              worker,
              '--host',
              '127.0.0.1',
              '--port',
              '${kind.defaultPort}',
              '--model',
              'openbmb/VoxCPM2',
            ],
            environment: env,
          );
          healthUrl = '${kind.defaultEndpoint}/health';
          break;
        case HostRuntimeKind.speechSeamless:
          final root = await _runtimeDir('speech-seamless');
          final worker = p.join(root, 'antic_seamless_worker.py');
          await File(worker).writeAsString(kAnticSeamlessM4tWorkerScript);
          proc = await _env.startBackgroundProcess(
            current.binaryPath,
            [
              worker,
              '--host',
              '127.0.0.1',
              '--port',
              '${kind.defaultPort}',
              '--model',
              'facebook/seamless-m4t-v2-large',
            ],
            environment: env,
          );
          healthUrl = '${kind.defaultEndpoint}/health';
          break;
        case HostRuntimeKind.ffmpeg:
        case HostRuntimeKind.cloudflared:
          return await refresh(kind);
      }

      _managedProcesses[kind] = proc;
      proc.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((l) => _log(kind, l));
      proc.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((l) => _log(kind, l));

      int? earlyExit;
      unawaited(
        proc.exitCode.then((code) {
          earlyExit = code;
          if (_managedProcesses[kind] == proc) {
            _managedProcesses.remove(kind);
          }
        }),
      );

      for (var i = 0; i < 120; i++) {
        if (earlyExit != null) {
          throw Exception('${kind.label} exited during startup (code $earlyExit).');
        }
        try {
          final h = await _env.httpGet(
            healthUrl,
            timeout: const Duration(seconds: 2),
          );
          if (h.statusCode == 200) {
            _log(kind, '${kind.label} is running and healthy.');
            _emit(
              kind,
              _states[kind]!.copyWith(
                status: HostRuntimeStatus.running,
                progressStage: '',
                lastError: () => null,
              ),
            );
            return await refresh(kind);
          }
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
      throw Exception('Timed out waiting for ${kind.label} at $healthUrl.');
    } catch (e) {
      await stop(kind);
      _emit(
        kind,
        _states[kind]!.copyWith(
          status: HostRuntimeStatus.error,
          progressStage: '',
          lastError: () => e.toString().replaceFirst('Exception: ', ''),
        ),
      );
      rethrow;
    }
  }

  Future<HostRuntimeComponentState> stop(HostRuntimeKind kind) async {
    if (_kIsWeb) return _states[kind]!;
    if (kind == HostRuntimeKind.diffusers ||
        kind == HostRuntimeKind.speechStt ||
        kind == HostRuntimeKind.speechTts ||
        kind == HostRuntimeKind.speechSeamless) {
      try {
        await _env.httpPost(
          '${kind.defaultEndpoint}/shutdown',
          timeout: const Duration(seconds: 2),
        );
      } catch (_) {}
    }

    final proc = _managedProcesses.remove(kind);
    if (proc != null) {
      proc.kill();
      try {
        await proc.exitCode.timeout(const Duration(seconds: 3));
      } catch (_) {
        proc.kill(ProcessSignal.sigkill);
      }
    }

    if (kind == HostRuntimeKind.ollama && _env.osName == 'windows') {
      await _env.runCommand(
        'taskkill',
        const ['/F', '/IM', 'ollama.exe'],
        timeout: const Duration(seconds: 5),
      );
      await _env.runCommand(
        'taskkill',
        const ['/F', '/IM', 'ollama app.exe'],
        timeout: const Duration(seconds: 5),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }

    final cur = _states[kind]!;
    if (cur.status == HostRuntimeStatus.running ||
        cur.status == HostRuntimeStatus.starting) {
      _emit(
        kind,
        cur.copyWith(
          status: HostRuntimeStatus.installedStopped,
          progressStage: '',
        ),
      );
    }
    return refresh(kind);
  }

  /// Uninstalls ONLY the runtime binary/environment — NEVER deletes downloaded
  /// LLM/Diffusers model weights (`~/.ollama/models`, workspace models).
  Future<HostRuntimeComponentState> uninstall(
    HostRuntimeKind kind, {
    bool includeSystem = false,
  }) async {
    if (_kIsWeb) return _states[kind]!;
    _emit(
      kind,
      _states[kind]!.copyWith(
        status: HostRuntimeStatus.uninstalling,
        progressStage: 'Uninstalling ${kind.label}…',
        lastError: () => null,
      ),
    );

    try {
      await stop(kind);
      switch (kind) {
        case HostRuntimeKind.ollama:
          final dir = Directory(await _runtimeDir('ollama'));
          if (await dir.exists()) await dir.delete(recursive: true);
          if (includeSystem && _env.osName == 'windows') {
            final localApp = _env.environment['LOCALAPPDATA'] ?? '';
            if (localApp.isNotEmpty) {
              final unins = File(
                p.join(localApp, 'Programs', 'Ollama', 'unins000.exe'),
              );
              if (await unins.exists()) {
                _log(kind, 'Running system Ollama quiet uninstaller (preserving ~/.ollama/models)…');
                await _env.runCommand(
                  unins.path,
                  const ['/VERYSILENT', '/NORESTART'],
                  timeout: const Duration(minutes: 3),
                );
              }
            }
          }
          break;
        case HostRuntimeKind.diffusers:
          final dir = Directory(await _runtimeDir('antic-diffusers-v1'));
          if (await dir.exists()) await dir.delete(recursive: true);
          break;
        case HostRuntimeKind.comfyui:
          final dir = Directory(await _runtimeDir('comfyui'));
          if (await dir.exists()) await dir.delete(recursive: true);
          break;
        case HostRuntimeKind.speechStt:
          final dir = Directory(await _runtimeDir('speech-stt'));
          if (await dir.exists()) await dir.delete(recursive: true);
          break;
        case HostRuntimeKind.speechTts:
          final dir = Directory(await _runtimeDir('speech-voxcpm2'));
          if (await dir.exists()) await dir.delete(recursive: true);
          final legacyDir = Directory(await _runtimeDir('speech-tts'));
          if (await legacyDir.exists()) await legacyDir.delete(recursive: true);
          break;
        case HostRuntimeKind.speechSeamless:
          final dir = Directory(await _runtimeDir('speech-seamless'));
          if (await dir.exists()) await dir.delete(recursive: true);
          break;
        case HostRuntimeKind.ffmpeg:
          final binDir = await _binDir();
          for (final name in ['ffmpeg', 'ffprobe', 'ffplay']) {
            final f = File(p.join(binDir, _exeName(name)));
            if (await f.exists()) await f.delete();
          }
          break;
        case HostRuntimeKind.cloudflared:
          final f = File(p.join(await _binDir(), _exeName('cloudflared')));
          if (await f.exists()) await f.delete();
          break;
      }
      _emit(
        kind,
        _states[kind]!.copyWith(
          status: HostRuntimeStatus.notInstalled,
          managedByAntic: false,
          version: '',
          binaryPath: '',
          installPath: '',
          progressStage: '',
          progressFraction: 0.0,
        ),
      );
      return await refresh(kind);
    } catch (e) {
      _emit(
        kind,
        _states[kind]!.copyWith(
          status: HostRuntimeStatus.error,
          progressStage: '',
          lastError: () => e.toString().replaceFirst('Exception: ', ''),
        ),
      );
      rethrow;
    }
  }

  Future<void> dispose() async {
    for (final kind in _managedProcesses.keys.toList()) {
      await stop(kind);
    }
    await _controller.close();
  }
}
