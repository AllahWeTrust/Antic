import 'dart:convert';
import 'dart:io';

import '../../domain/runtime/hardware_profile.dart';

const bool _kIsWeb = bool.fromEnvironment('dart.library.js_util');

/// Injectable process execution result for hardware probing & runtime commands.
class CommandExecResult {
  const CommandExecResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
}

typedef SystemCommandRunner = Future<CommandExecResult> Function(
  String executable,
  List<String> arguments, {
  Duration timeout,
});

/// Real host hardware detector (Windows primary; extensible to macOS & Linux).
/// Probes GPU manufacturer/model, VRAM, driver version, max supported CUDA
/// version via `nvidia-smi`, system RAM, CPU cores/arch, and available disk.
class HardwareDetector {
  HardwareDetector({SystemCommandRunner? commandRunner})
    : _run = commandRunner ?? _defaultCommandRunner;

  final SystemCommandRunner _run;

  static Future<CommandExecResult> _defaultCommandRunner(
    String executable,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      final proc = await Process.start(executable, arguments);
      final outFuture = proc.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .join();
      final errFuture = proc.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .join();
      final exitCode = await proc.exitCode.timeout(
        timeout,
        onTimeout: () {
          proc.kill();
          return -1;
        },
      );
      return CommandExecResult(
        exitCode: exitCode,
        stdout: await outFuture,
        stderr: await errFuture,
      );
    } catch (e) {
      return CommandExecResult(exitCode: -1, stdout: '', stderr: '$e');
    }
  }

  static String _encodePowerShell(String script) {
    final bytes = <int>[];
    for (final unit in script.codeUnits) {
      bytes.add(unit & 0xFF);
      bytes.add((unit >> 8) & 0xFF);
    }
    return base64Encode(bytes);
  }

  Future<HardwareProfile> detect({String? targetDirectoryPath}) async {
    if (_kIsWeb) {
      return HardwareProfile(
        osName: 'web',
        osVersion: 'browser',
        cpuArch: 'wasm',
        cpuCores: 0,
        totalRamMb: 0,
        availableRamMb: 0,
        availableDiskBytes: 0,
        gpus: const [],
        detectedAt: DateTime.now(),
        notes: const ['Browser runtime — local hardware runs on host server.'],
      );
    }
    final notes = <String>[];
    final osName = Platform.isWindows
        ? 'windows'
        : Platform.isMacOS
            ? 'macos'
            : Platform.isLinux
                ? 'linux'
                : Platform.operatingSystem;
    final osVersion = Platform.operatingSystemVersion;
    final cpuCores = Platform.numberOfProcessors;
    final cpuArch = _detectCpuArch();

    var totalRamMb = 0;
    var availableRamMb = 0;
    var availableDiskBytes = 0;
    final gpus = <GpuDeviceInfo>[];

    // 1. Probe NVIDIA GPUs via nvidia-smi (authoritative driver + CUDA version)
    final nvidiaGpus = await _probeNvidiaSmi(notes);
    gpus.addAll(nvidiaGpus);

    // 2. Platform-specific RAM, disk, and non-NVIDIA GPU discovery
    if (osName == 'windows') {
      final winInfo = await _probeWindowsSystem(
        targetDirectoryPath: targetDirectoryPath,
        notes: notes,
      );
      totalRamMb = winInfo.totalRamMb;
      availableRamMb = winInfo.availableRamMb;
      availableDiskBytes = winInfo.availableDiskBytes;
      for (final g in winInfo.gpus) {
        final alreadyListed = gpus.any(
          (existing) =>
              existing.vendor == GpuVendor.nvidia &&
              g.vendor == GpuVendor.nvidia,
        );
        if (!alreadyListed) gpus.add(g);
      }
    } else if (osName == 'macos') {
      final macInfo = await _probeMacOs(
        targetDirectoryPath: targetDirectoryPath,
        notes: notes,
      );
      totalRamMb = macInfo.totalRamMb;
      availableRamMb = macInfo.availableRamMb;
      availableDiskBytes = macInfo.availableDiskBytes;
      if (cpuArch == 'arm64' && gpus.isEmpty) {
        gpus.add(
          GpuDeviceInfo(
            name: 'Apple Silicon Unified GPU',
            vendor: GpuVendor.apple,
            vramMb: (totalRamMb * 0.7).round(),
            isIntegrated: false,
          ),
        );
      }
    } else {
      final linInfo = await _probeLinux(
        targetDirectoryPath: targetDirectoryPath,
        notes: notes,
      );
      totalRamMb = linInfo.totalRamMb;
      availableRamMb = linInfo.availableRamMb;
      availableDiskBytes = linInfo.availableDiskBytes;
    }

    return HardwareProfile(
      osName: osName,
      osVersion: osVersion,
      cpuArch: cpuArch,
      cpuCores: cpuCores,
      totalRamMb: totalRamMb,
      availableRamMb: availableRamMb,
      availableDiskBytes: availableDiskBytes,
      gpus: gpus,
      detectedAt: DateTime.now(),
      notes: notes,
    );
  }

  String _detectCpuArch() {
    final env = Platform.environment;
    final arch = (env['PROCESSOR_ARCHITECTURE'] ?? env['HOSTTYPE'] ?? '')
        .toLowerCase();
    if (arch.contains('arm64') || arch.contains('aarch64')) return 'arm64';
    if (arch.contains('64') || arch.contains('amd64') || arch.contains('x86_64')) {
      return 'x86_64';
    }
    return Platform.version.toLowerCase().contains('arm64') ? 'arm64' : 'x86_64';
  }

  Future<List<GpuDeviceInfo>> _probeNvidiaSmi(List<String> notes) async {
    final res = await _run('nvidia-smi', const [
      '--query-gpu=name,memory.total,driver_version',
      '--format=csv,noheader,nounits',
    ]);
    if (res.exitCode != 0 || res.stdout.trim().isEmpty) {
      return const [];
    }

    // Also query header output for `CUDA Version: XX.X` or newer 600-series
    // `CUDA UMD Version: XX.X`.
    var maxCuda = '';
    final headerRes = await _run('nvidia-smi', const []);
    if (headerRes.exitCode == 0) {
      final m = RegExp(
        r'CUDA(?:\s+\w+)?\s+Version:\s*(\d+\.\d+)',
        caseSensitive: false,
      ).firstMatch(headerRes.stdout);
      if (m != null) maxCuda = m.group(1)!;
    }

    final out = <GpuDeviceInfo>[];
    for (final line in res.stdout.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final parts = trimmed.split(',').map((s) => s.trim()).toList();
      if (parts.length < 3) continue;
      final name = parts[0];
      final vramMb = int.tryParse(parts[1]) ?? 0;
      final driver = parts[2];
      out.add(
        GpuDeviceInfo(
          name: name,
          vendor: GpuVendor.nvidia,
          vramMb: vramMb,
          driverVersion: driver,
          maxCudaVersion: maxCuda,
          isIntegrated: false,
        ),
      );
    }
    if (out.isNotEmpty) {
      notes.add(
        'Verified ${out.length} NVIDIA GPU(s) via nvidia-smi (CUDA $maxCuda).',
      );
    }
    return out;
  }

  Future<_PlatformProbe> _probeWindowsSystem({
    String? targetDirectoryPath,
    required List<String> notes,
  }) async {
    final drive = (targetDirectoryPath != null && targetDirectoryPath.length >= 2 && targetDirectoryPath[1] == ':')
        ? targetDirectoryPath[0].toUpperCase()
        : 'C';
    final psScript = '''
\$os = Get-CimInstance Win32_OperatingSystem
\$gpus = @(Get-CimInstance Win32_VideoController | ForEach-Object {
  [PSCustomObject]@{
    name = [string]\$_.Name
    vramBytes = [int64]\$_.AdapterRAM
    driver = [string]\$_.DriverVersion
  }
})
\$drv = Get-PSDrive -Name '$drive' -ErrorAction SilentlyContinue
\$obj = [PSCustomObject]@{
  totalRamKb = [int64]\$os.TotalVisibleMemorySize
  freeRamKb = [int64]\$os.FreePhysicalMemory
  freeDiskBytes = if (\$drv) { [int64]\$drv.Free } else { 0 }
  gpus = \$gpus
}
\$obj | ConvertTo-Json -Depth 4 -Compress
''';

    final res = await _run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-WindowStyle',
      'Hidden',
      '-EncodedCommand',
      _encodePowerShell(psScript),
    ]);
    if (res.exitCode != 0 || res.stdout.trim().isEmpty) {
      notes.add('Windows CIM hardware probe unavailable (${res.stderr.trim()}).');
      return const _PlatformProbe();
    }

    try {
      final map = jsonDecode(res.stdout.trim()) as Map<String, dynamic>;
      final totalRamMb = ((map['totalRamKb'] as num?)?.toInt() ?? 0) ~/ 1024;
      final freeRamMb = ((map['freeRamKb'] as num?)?.toInt() ?? 0) ~/ 1024;
      final freeDisk = (map['freeDiskBytes'] as num?)?.toInt() ?? 0;
      final rawGpus = map['gpus'];
      final gpuList = <GpuDeviceInfo>[];
      final items = rawGpus is List
          ? rawGpus
          : (rawGpus is Map ? [rawGpus] : const []);
      for (final item in items) {
        if (item is! Map) continue;
        final name = item['name']?.toString().trim() ?? '';
        if (name.isEmpty) continue;
        final lower = name.toLowerCase();
        final vendor = lower.contains('nvidia') || lower.contains('geforce') || lower.contains('rtx') || lower.contains('gtx')
            ? GpuVendor.nvidia
            : (lower.contains('amd') || lower.contains('radeon'))
                ? GpuVendor.amd
                : (lower.contains('intel') || lower.contains('uhd') || lower.contains('iris') || lower.contains('arc'))
                    ? GpuVendor.intel
                    : GpuVendor.unknown;
        final vramBytes = (item['vramBytes'] as num?)?.toInt() ?? 0;
        final vramMb = vramBytes > 0 ? vramBytes ~/ (1024 * 1024) : 0;
        final integrated = lower.contains('uhd') ||
            lower.contains('iris') ||
            lower.contains('radeon(tm) graphics') ||
            lower.contains('microsoft basic');
        gpuList.add(
          GpuDeviceInfo(
            name: name,
            vendor: vendor,
            vramMb: vramMb,
            driverVersion: item['driver']?.toString().trim() ?? '',
            isIntegrated: integrated,
          ),
        );
      }
      return _PlatformProbe(
        totalRamMb: totalRamMb,
        availableRamMb: freeRamMb,
        availableDiskBytes: freeDisk,
        gpus: gpuList,
      );
    } catch (e) {
      notes.add('Failed to parse Windows hardware info: $e');
      return const _PlatformProbe();
    }
  }

  Future<_PlatformProbe> _probeMacOs({
    String? targetDirectoryPath,
    required List<String> notes,
  }) async {
    var totalRamMb = 0;
    final memRes = await _run('sysctl', const ['-n', 'hw.memsize']);
    if (memRes.exitCode == 0) {
      final bytes = int.tryParse(memRes.stdout.trim()) ?? 0;
      totalRamMb = bytes ~/ (1024 * 1024);
    }
    final freeDisk = await _probeUnixDisk(targetDirectoryPath ?? '/');
    return _PlatformProbe(
      totalRamMb: totalRamMb,
      availableRamMb: (totalRamMb * 0.6).round(),
      availableDiskBytes: freeDisk,
    );
  }

  Future<_PlatformProbe> _probeLinux({
    String? targetDirectoryPath,
    required List<String> notes,
  }) async {
    var totalRamMb = 0;
    var availRamMb = 0;
    try {
      final meminfo = await File('/proc/meminfo').readAsString();
      final tot = RegExp(r'MemTotal:\s+(\d+)').firstMatch(meminfo);
      final av = RegExp(r'MemAvailable:\s+(\d+)').firstMatch(meminfo);
      if (tot != null) totalRamMb = (int.tryParse(tot.group(1)!) ?? 0) ~/ 1024;
      if (av != null) availRamMb = (int.tryParse(av.group(1)!) ?? 0) ~/ 1024;
    } catch (_) {}
    final freeDisk = await _probeUnixDisk(targetDirectoryPath ?? '/');
    return _PlatformProbe(
      totalRamMb: totalRamMb,
      availableRamMb: availRamMb,
      availableDiskBytes: freeDisk,
    );
  }

  Future<int> _probeUnixDisk(String dir) async {
    final res = await _run('df', ['-k', dir]);
    if (res.exitCode != 0) return 0;
    final lines = res.stdout.trim().split(RegExp(r'\r?\n'));
    if (lines.length < 2) return 0;
    final cols = lines.last.trim().split(RegExp(r'\s+'));
    if (cols.length < 4) return 0;
    return (int.tryParse(cols[3]) ?? 0) * 1024;
  }
}

class _PlatformProbe {
  const _PlatformProbe({
    this.totalRamMb = 0,
    this.availableRamMb = 0,
    this.availableDiskBytes = 0,
    this.gpus = const [],
  });

  final int totalRamMb;
  final int availableRamMb;
  final int availableDiskBytes;
  final List<GpuDeviceInfo> gpus;
}
