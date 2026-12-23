import 'dart:convert';

import 'hardware_profile.dart';

enum ManagedRuntimeStatus {
  notInstalled('not_installed', 'Not Installed'),
  installing('installing', 'Installing Runtime'),
  installedStopped('installed_stopped', 'Installed (Stopped)'),
  starting('starting', 'Starting Runtime'),
  runningHealthy('running_healthy', 'Running (Healthy)'),
  degraded('degraded', 'Degraded / Repair Recommended'),
  updating('updating', 'Updating Packages'),
  repairing('repairing', 'Repairing Runtime'),
  uninstalling('uninstalling', 'Uninstalling'),
  error('error', 'Runtime Error'),
  unsupportedHardware('unsupported_hardware', 'Hardware Unsupported');

  const ManagedRuntimeStatus(this.wireName, this.label);
  final String wireName;
  final String label;

  bool get isInstalled =>
      this == ManagedRuntimeStatus.installedStopped ||
      this == ManagedRuntimeStatus.starting ||
      this == ManagedRuntimeStatus.runningHealthy ||
      this == ManagedRuntimeStatus.degraded;

  bool get isBusy =>
      this == ManagedRuntimeStatus.installing ||
      this == ManagedRuntimeStatus.starting ||
      this == ManagedRuntimeStatus.updating ||
      this == ManagedRuntimeStatus.repairing ||
      this == ManagedRuntimeStatus.uninstalling;

  static ManagedRuntimeStatus fromWire(String? v) =>
      ManagedRuntimeStatus.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => ManagedRuntimeStatus.notInstalled,
      );
}

class ManagedRuntimeProgress {
  const ManagedRuntimeProgress({
    required this.stage,
    required this.fraction,
    this.detail = '',
    this.downloadedBytes = 0,
    this.totalBytes = 0,
  });

  final String stage;
  final double fraction;
  final String detail;
  final int downloadedBytes;
  final int totalBytes;
}

class ManagedRuntimeHealth {
  const ManagedRuntimeHealth({
    required this.healthy,
    required this.message,
    this.torchVersion = '',
    this.diffusersVersion = '',
    this.device = '',
    this.cudaAvailable = false,
    this.loadedModelPath = '',
    this.checkedAt,
  });

  final bool healthy;
  final String message;
  final String torchVersion;
  final String diffusersVersion;
  final String device;
  final bool cudaAvailable;
  final String loadedModelPath;
  final DateTime? checkedAt;
}

/// Shared installation-level state for ANTIC's managed local PyTorch/Diffusers
/// inference runtime. Owned by the ANTIC installation and shared across all
/// workspaces on the same host (strictly separate from model weights & Ollama).
class ManagedRuntimeState {
  const ManagedRuntimeState({
    this.runtimeId = 'antic-diffusers-v1',
    this.version = '1.0.0',
    this.status = ManagedRuntimeStatus.notInstalled,
    this.backend = ExecutionBackendKind.cpu,
    this.installPath = '',
    this.pythonExecutable = '',
    this.workerScriptPath = '',
    this.wheelCachePath = '',
    this.endpointUrl = 'http://127.0.0.1:18420',
    this.port = 18420,
    this.remoteWorkerUrl = '',
    this.remoteWorkerApiKey = '',
    this.installedPackages = const {},
    this.versionPreferences = const RuntimeVersionPreferences(),
    this.hardwareScale = const HardwareScaleConfig(),
    this.availableUpdates = const {},
    this.availableVersions = const {},
    this.checkingUpdates = false,
    this.lastUpdateCheckAt,
    this.hardwareProfile,
    this.assessment,
    this.lastHealth,
    this.progress,
    this.lastError,
    this.installedAt,
    this.logs = const [],
  });

  final String runtimeId;
  final String version;
  final ManagedRuntimeStatus status;
  final ExecutionBackendKind backend;
  final String installPath;
  final String pythonExecutable;
  final String workerScriptPath;
  final String wheelCachePath;
  final String endpointUrl;
  final int port;
  final String remoteWorkerUrl;
  final String remoteWorkerApiKey;
  final Map<String, String> installedPackages;

  bool get isUsingRemoteWorker => remoteWorkerUrl.trim().isNotEmpty;

  String get activeEndpointUrl => isUsingRemoteWorker
      ? remoteWorkerUrl.trim().replaceAll(RegExp(r'/+$'), '')
      : endpointUrl;
  final RuntimeVersionPreferences versionPreferences;
  final HardwareScaleConfig hardwareScale;
  final Map<String, String> availableUpdates;
  final Map<String, List<String>> availableVersions;
  final bool checkingUpdates;
  final DateTime? lastUpdateCheckAt;
  final HardwareProfile? hardwareProfile;
  final HardwareCompatibilityAssessment? assessment;
  final ManagedRuntimeHealth? lastHealth;
  final ManagedRuntimeProgress? progress;
  final String? lastError;
  final DateTime? installedAt;
  final List<String> logs;

  ManagedRuntimeState copyWith({
    String? version,
    ManagedRuntimeStatus? status,
    ExecutionBackendKind? backend,
    String? installPath,
    String? pythonExecutable,
    String? workerScriptPath,
    String? wheelCachePath,
    String? endpointUrl,
    int? port,
    String? remoteWorkerUrl,
    String? remoteWorkerApiKey,
    Map<String, String>? installedPackages,
    RuntimeVersionPreferences? versionPreferences,
    HardwareScaleConfig? hardwareScale,
    Map<String, String>? availableUpdates,
    Map<String, List<String>>? availableVersions,
    bool? checkingUpdates,
    DateTime? Function()? lastUpdateCheckAt,
    HardwareProfile? Function()? hardwareProfile,
    HardwareCompatibilityAssessment? Function()? assessment,
    ManagedRuntimeHealth? Function()? lastHealth,
    ManagedRuntimeProgress? Function()? progress,
    String? Function()? lastError,
    DateTime? Function()? installedAt,
    List<String>? logs,
  }) => ManagedRuntimeState(
    runtimeId: runtimeId,
    version: version ?? this.version,
    status: status ?? this.status,
    backend: backend ?? this.backend,
    installPath: installPath ?? this.installPath,
    pythonExecutable: pythonExecutable ?? this.pythonExecutable,
    workerScriptPath: workerScriptPath ?? this.workerScriptPath,
    wheelCachePath: wheelCachePath ?? this.wheelCachePath,
    endpointUrl: endpointUrl ?? this.endpointUrl,
    port: port ?? this.port,
    remoteWorkerUrl: remoteWorkerUrl ?? this.remoteWorkerUrl,
    remoteWorkerApiKey: remoteWorkerApiKey ?? this.remoteWorkerApiKey,
    installedPackages: installedPackages ?? this.installedPackages,
    versionPreferences: versionPreferences ?? this.versionPreferences,
    hardwareScale: hardwareScale ?? this.hardwareScale,
    availableUpdates: availableUpdates ?? this.availableUpdates,
    availableVersions: availableVersions ?? this.availableVersions,
    checkingUpdates: checkingUpdates ?? this.checkingUpdates,
    lastUpdateCheckAt:
        lastUpdateCheckAt != null ? lastUpdateCheckAt() : this.lastUpdateCheckAt,
    hardwareProfile:
        hardwareProfile != null ? hardwareProfile() : this.hardwareProfile,
    assessment: assessment != null ? assessment() : this.assessment,
    lastHealth: lastHealth != null ? lastHealth() : this.lastHealth,
    progress: progress != null ? progress() : this.progress,
    lastError: lastError != null ? lastError() : this.lastError,
    installedAt: installedAt != null ? installedAt() : this.installedAt,
    logs: logs ?? this.logs,
  );

  Map<String, dynamic> toPersistedJson() => {
    'runtimeId': runtimeId,
    'version': version,
    'status': status.isInstalled
        ? ManagedRuntimeStatus.installedStopped.wireName
        : status.wireName,
    'backend': backend.wireName,
    'installPath': installPath,
    'pythonExecutable': pythonExecutable,
    'workerScriptPath': workerScriptPath,
    'wheelCachePath': wheelCachePath,
    'endpointUrl': endpointUrl,
    'port': port,
    'remoteWorkerUrl': remoteWorkerUrl,
    'remoteWorkerApiKey': remoteWorkerApiKey,
    'installedPackages': installedPackages,
    'versionPreferences': versionPreferences.toJson(),
    'hardwareScale': hardwareScale.toJson(),
    'installedAt': installedAt?.toIso8601String(),
    'lastError': lastError,
    'hardwareProfile': hardwareProfile?.toJson(),
  };

  /// Full live wire snapshot sent over `/api/v1/runtime/status` and
  /// `/api/v1/runtime/action` so Web & Desktop render the exact same DRY UI.
  Map<String, dynamic> toLiveWireJson() => {
    ...toPersistedJson(),
    'status': status.wireName,
    'statusLabel': status.label,
    'activeEndpointUrl': activeEndpointUrl,
    'availableUpdates': availableUpdates,
    'availableVersions': availableVersions,
    'checkingUpdates': checkingUpdates,
    'lastUpdateCheckAt': lastUpdateCheckAt?.toIso8601String(),
    'progress': progress == null
        ? null
        : {
            'stage': progress!.stage,
            'fraction': progress!.fraction,
            'detail': progress!.detail,
            'downloadedBytes': progress!.downloadedBytes,
            'totalBytes': progress!.totalBytes,
          },
    'lastHealth': lastHealth == null
        ? null
        : {
            'healthy': lastHealth!.healthy,
            'message': lastHealth!.message,
            'torchVersion': lastHealth!.torchVersion,
            'diffusersVersion': lastHealth!.diffusersVersion,
            'device': lastHealth!.device,
            'cudaAvailable': lastHealth!.cudaAvailable,
            'loadedModelPath': lastHealth!.loadedModelPath,
          },
    'logs': logs.reversed.take(40).toList().reversed.toList(),
  };

  factory ManagedRuntimeState.fromLiveWireJson(Map<String, dynamic> j) {
    final base = ManagedRuntimeState.fromPersistedJson(j);
    final rawUpdates = j['availableUpdates'];
    final rawVersions = j['availableVersions'];
    final rawProg = j['progress'];
    final rawHealth = j['lastHealth'];
    final rawLogs = j['logs'];
    return base.copyWith(
      availableUpdates: rawUpdates is Map
          ? {
              for (final e in rawUpdates.entries)
                e.key.toString(): e.value.toString(),
            }
          : const {},
      availableVersions: rawVersions is Map
          ? {
              for (final e in rawVersions.entries)
                e.key.toString(): e.value is List
                    ? (e.value as List).map((v) => v.toString()).toList()
                    : const <String>[],
            }
          : const {},
      checkingUpdates: j['checkingUpdates'] == true,
      lastUpdateCheckAt: () =>
          DateTime.tryParse(j['lastUpdateCheckAt']?.toString() ?? ''),
      progress: () => rawProg is Map
          ? ManagedRuntimeProgress(
              stage: rawProg['stage']?.toString() ?? '',
              fraction: (rawProg['fraction'] as num?)?.toDouble() ?? 0.0,
              detail: rawProg['detail']?.toString() ?? '',
              downloadedBytes: (rawProg['downloadedBytes'] as num?)?.toInt() ?? 0,
              totalBytes: (rawProg['totalBytes'] as num?)?.toInt() ?? 0,
            )
          : null,
      lastHealth: () => rawHealth is Map
          ? ManagedRuntimeHealth(
              healthy: rawHealth['healthy'] == true,
              message: rawHealth['message']?.toString() ?? '',
              torchVersion: rawHealth['torchVersion']?.toString() ?? '',
              diffusersVersion: rawHealth['diffusersVersion']?.toString() ?? '',
              device: rawHealth['device']?.toString() ?? '',
              cudaAvailable: rawHealth['cudaAvailable'] == true,
              loadedModelPath: rawHealth['loadedModelPath']?.toString() ?? '',
            )
          : null,
      logs: rawLogs is List
          ? rawLogs.map((e) => e.toString()).toList()
          : const [],
    );
  }

  factory ManagedRuntimeState.fromPersistedJson(Map<String, dynamic> j) {
    final hwRaw = j['hardwareProfile'];
    final hw = hwRaw is Map<String, dynamic>
        ? HardwareProfile.fromJson(hwRaw)
        : null;
    final assessment =
        hw != null ? HardwareCompatibilityAnalyzer.assess(hw) : null;
    return ManagedRuntimeState(
      runtimeId: j['runtimeId']?.toString() ?? 'antic-diffusers-v1',
      version: j['version']?.toString() ?? '1.0.0',
      status: ManagedRuntimeStatus.fromWire(j['status']?.toString()),
      backend: ExecutionBackendKind.fromWire(j['backend']?.toString()),
      installPath: j['installPath']?.toString() ?? '',
      pythonExecutable: j['pythonExecutable']?.toString() ?? '',
      workerScriptPath: j['workerScriptPath']?.toString() ?? '',
      wheelCachePath: j['wheelCachePath']?.toString() ?? '',
      endpointUrl: j['endpointUrl']?.toString() ?? 'http://127.0.0.1:18420',
      port: (j['port'] as num?)?.toInt() ?? 18420,
      remoteWorkerUrl: j['remoteWorkerUrl']?.toString() ?? '',
      remoteWorkerApiKey: j['remoteWorkerApiKey']?.toString() ?? '',
      installedPackages: {
        for (final e in (j['installedPackages'] as Map? ?? const {}).entries)
          e.key.toString(): e.value.toString(),
      },
      versionPreferences: j['versionPreferences'] is Map<String, dynamic>
          ? RuntimeVersionPreferences.fromJson(
              j['versionPreferences'] as Map<String, dynamic>,
            )
          : const RuntimeVersionPreferences(),
      hardwareScale: j['hardwareScale'] is Map<String, dynamic>
          ? HardwareScaleConfig.fromJson(
              j['hardwareScale'] as Map<String, dynamic>,
            )
          : const HardwareScaleConfig(),
      hardwareProfile: hw,
      assessment: assessment,
      lastError: j['lastError']?.toString(),
      installedAt: DateTime.tryParse(j['installedAt']?.toString() ?? ''),
    );
  }

  String toPersistedJsonString() => jsonEncode(toPersistedJson());

  static ManagedRuntimeState? tryParsePersisted(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ManagedRuntimeState.fromPersistedJson(decoded);
      }
    } catch (_) {}
    return null;
  }
}

/// Progress snapshot during automatic model provisioning (detect → validate →
/// install/reuse runtime → load model → inference health check → ready).
class ModelProvisioningUpdate {
  const ModelProvisioningUpdate({
    required this.stepIndex,
    required this.totalSteps,
    required this.stage,
    required this.fraction,
    this.detail = '',
    this.reusedExistingRuntime = false,
  });

  final int stepIndex;
  final int totalSteps;
  final String stage;
  final double fraction;
  final String detail;
  final bool reusedExistingRuntime;
}
