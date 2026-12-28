// Unified host-level runtime suite models (100% Pure Dart — shared by
// ANTIC Desktop, Flutter Web clients, and the AOT-compilable headless
// `bin/antic_server.dart` server).
//
// Covers every external engine and binary ANTIC depends on across all
// modalities (LLM, Image, Video, Speech STT/TTS, Media/Audio, and Public
// Tunneling) so users can install, start, stop, diagnose, repair, and
// uninstall everything directly from inside ANTIC with zero external setup.

enum HostRuntimeKind {
  ollama(
    'ollama',
    'Ollama',
    'Local LLM & Vision Engine',
    defaultPort: 11434,
    isService: true,
    estimatedDownloadMb: 1750,
  ),
  diffusers(
    'diffusers',
    'ANTIC Diffusers',
    'Local Image & Video Generation (PyTorch + Diffusers)',
    defaultPort: 18420,
    isService: true,
    estimatedDownloadMb: 2650,
  ),
  comfyui(
    'comfyui',
    'ComfyUI',
    'Node-Based Image & Video Workflows',
    defaultPort: 8188,
    isService: true,
    estimatedDownloadMb: 2400,
  ),
  speechStt(
    'speech_stt',
    'Whisper Large V3',
    'Local Neural Speech-to-Text (faster-whisper, MIT)',
    defaultPort: 18430,
    isService: true,
    estimatedDownloadMb: 3100,
  ),
  speechTts(
    'speech_tts',
    'VoxCPM2',
    'Local Expressive Neural TTS & Voice Cloning (Apache 2.0)',
    defaultPort: 18432,
    isService: true,
    estimatedDownloadMb: 4200,
  ),
  speechSeamless(
    'speech_seamless',
    'SeamlessM4T v2',
    'Unified Local STT & TTS (CC-BY-NC-4.0)',
    defaultPort: 18433,
    isService: true,
    estimatedDownloadMb: 9200,
  ),
  ffmpeg(
    'ffmpeg',
    'FFmpeg',
    'Video Rendering & Audio Transcoding / Playback',
    defaultPort: 0,
    isService: false,
    estimatedDownloadMb: 95,
  ),
  cloudflared(
    'cloudflared',
    'Cloudflare Tunnel',
    'Expose ANTIC Securely to the Internet',
    defaultPort: 0,
    isService: false,
    estimatedDownloadMb: 45,
  );

  const HostRuntimeKind(
    this.wireName,
    this.label,
    this.subtitle, {
    required this.defaultPort,
    required this.isService,
    required this.estimatedDownloadMb,
  });

  final String wireName;
  final String label;
  final String subtitle;
  final int defaultPort;
  final bool isService;
  final int estimatedDownloadMb;

  String get defaultEndpoint =>
      defaultPort > 0 ? 'http://127.0.0.1:$defaultPort' : '';

  static HostRuntimeKind? tryFromWire(String? raw) {
    final norm = (raw ?? '').trim().toLowerCase().replaceAll('-', '_');
    return switch (norm) {
      'ollama' => HostRuntimeKind.ollama,
      'diffusers' || 'antic_diffusers' || 'managed_runtime' || 'antic_managed_runtime' =>
        HostRuntimeKind.diffusers,
      'comfyui' || 'comfy_ui' || 'comfy' => HostRuntimeKind.comfyui,
      'speech_stt' || 'whisper' || 'whisper_large_v3' || 'faster_whisper' || 'stt' =>
        HostRuntimeKind.speechStt,
      'speech_tts' || 'voxcpm' || 'voxcpm2' || 'piper' || 'piper_tts' || 'tts' =>
        HostRuntimeKind.speechTts,
      'speech_seamless' || 'seamless' || 'seamless_m4t_v2' || 'seamlessm4t' =>
        HostRuntimeKind.speechSeamless,
      'ffmpeg' || 'ffplay' || 'media_tools' => HostRuntimeKind.ffmpeg,
      'cloudflared' || 'cloudflare' || 'tunnel' => HostRuntimeKind.cloudflared,
      _ => null,
    };
  }
}

enum HostRuntimeStatus {
  notInstalled('not_installed', 'Not Installed'),
  installing('installing', 'Installing…'),
  installedStopped('installed_stopped', 'Installed (Stopped)'),
  starting('starting', 'Starting…'),
  running('running', 'Running'),
  ready('ready', 'Installed'),
  uninstalling('uninstalling', 'Uninstalling…'),
  error('error', 'Error');

  const HostRuntimeStatus(this.wireName, this.label);

  final String wireName;
  final String label;

  bool get isInstalled =>
      this == HostRuntimeStatus.installedStopped ||
      this == HostRuntimeStatus.starting ||
      this == HostRuntimeStatus.running ||
      this == HostRuntimeStatus.ready;

  bool get isActive =>
      this == HostRuntimeStatus.running || this == HostRuntimeStatus.ready;

  bool get isBusy =>
      this == HostRuntimeStatus.installing ||
      this == HostRuntimeStatus.starting ||
      this == HostRuntimeStatus.uninstalling;

  static HostRuntimeStatus fromWire(String? raw) =>
      HostRuntimeStatus.values.firstWhere(
        (e) => e.wireName == raw,
        orElse: () => HostRuntimeStatus.notInstalled,
      );
}

class HostRuntimeComponentState {
  const HostRuntimeComponentState({
    required this.kind,
    this.status = HostRuntimeStatus.notInstalled,
    this.managedByAntic = false,
    this.version = '',
    this.binaryPath = '',
    this.installPath = '',
    this.endpointUrl = '',
    this.detail = '',
    this.progressFraction = 0.0,
    this.progressStage = '',
    this.lastError,
    this.checkedAt,
    this.logs = const [],
  });

  final HostRuntimeKind kind;
  final HostRuntimeStatus status;
  final bool managedByAntic;
  final String version;
  final String binaryPath;
  final String installPath;
  final String endpointUrl;
  final String detail;
  final double progressFraction;
  final String progressStage;
  final String? lastError;
  final DateTime? checkedAt;
  final List<String> logs;

  HostRuntimeComponentState copyWith({
    HostRuntimeStatus? status,
    bool? managedByAntic,
    String? version,
    String? binaryPath,
    String? installPath,
    String? endpointUrl,
    String? detail,
    double? progressFraction,
    String? progressStage,
    String? Function()? lastError,
    DateTime? Function()? checkedAt,
    List<String>? logs,
  }) => HostRuntimeComponentState(
    kind: kind,
    status: status ?? this.status,
    managedByAntic: managedByAntic ?? this.managedByAntic,
    version: version ?? this.version,
    binaryPath: binaryPath ?? this.binaryPath,
    installPath: installPath ?? this.installPath,
    endpointUrl: endpointUrl ?? this.endpointUrl,
    detail: detail ?? this.detail,
    progressFraction: progressFraction ?? this.progressFraction,
    progressStage: progressStage ?? this.progressStage,
    lastError: lastError != null ? lastError() : this.lastError,
    checkedAt: checkedAt != null ? checkedAt() : this.checkedAt,
    logs: logs ?? this.logs,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.wireName,
    'label': kind.label,
    'subtitle': kind.subtitle,
    'isService': kind.isService,
    'defaultPort': kind.defaultPort,
    'estimatedDownloadMb': kind.estimatedDownloadMb,
    'status': status.wireName,
    'statusLabel': status.label,
    'installed': status.isInstalled,
    'running': status.isActive,
    'managedByAntic': managedByAntic,
    'version': version,
    'binaryPath': binaryPath,
    'installPath': installPath,
    'endpointUrl': endpointUrl.isNotEmpty ? endpointUrl : kind.defaultEndpoint,
    'detail': detail,
    'progressFraction': progressFraction,
    'progressStage': progressStage,
    'lastError': lastError,
    'checkedAt': checkedAt?.toUtc().toIso8601String(),
    'logs': logs.length > 40 ? logs.sublist(logs.length - 40) : logs,
  };

  factory HostRuntimeComponentState.fromJson(Map<String, dynamic> j) {
    final kind =
        HostRuntimeKind.tryFromWire(j['kind']?.toString()) ??
        HostRuntimeKind.ollama;
    return HostRuntimeComponentState(
      kind: kind,
      status: HostRuntimeStatus.fromWire(j['status']?.toString()),
      managedByAntic: j['managedByAntic'] == true,
      version: j['version']?.toString() ?? '',
      binaryPath: j['binaryPath']?.toString() ?? '',
      installPath: j['installPath']?.toString() ?? '',
      endpointUrl: j['endpointUrl']?.toString() ?? kind.defaultEndpoint,
      detail: j['detail']?.toString() ?? '',
      progressFraction: (j['progressFraction'] as num?)?.toDouble() ?? 0.0,
      progressStage: j['progressStage']?.toString() ?? '',
      lastError: j['lastError']?.toString(),
      checkedAt: DateTime.tryParse(j['checkedAt']?.toString() ?? ''),
      logs: [
        for (final l in (j['logs'] as List? ?? const [])) l.toString(),
      ],
    );
  }
}

class HostRuntimeSuiteSnapshot {
  const HostRuntimeSuiteSnapshot({
    required this.components,
    this.osName = '',
    this.cpuArch = '',
    this.baseDirectory = '',
    this.canManage = true,
  });

  final Map<HostRuntimeKind, HostRuntimeComponentState> components;
  final String osName;
  final String cpuArch;
  final String baseDirectory;
  final bool canManage;

  HostRuntimeComponentState component(HostRuntimeKind kind) =>
      components[kind] ?? HostRuntimeComponentState(kind: kind);

  Map<String, dynamic> toJson() => {
    'osName': osName,
    'cpuArch': cpuArch,
    'baseDirectory': baseDirectory,
    'canManage': canManage,
    'components': {
      for (final kind in HostRuntimeKind.values)
        kind.wireName: component(kind).toJson(),
    },
  };

  factory HostRuntimeSuiteSnapshot.fromJson(Map<String, dynamic> j) {
    final map = <HostRuntimeKind, HostRuntimeComponentState>{};
    final rawComps = j['components'];
    if (rawComps is Map) {
      for (final entry in rawComps.entries) {
        final kind = HostRuntimeKind.tryFromWire(entry.key.toString());
        if (kind != null && entry.value is Map) {
          map[kind] = HostRuntimeComponentState.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
    }
    for (final kind in HostRuntimeKind.values) {
      map.putIfAbsent(kind, () => HostRuntimeComponentState(kind: kind));
    }
    return HostRuntimeSuiteSnapshot(
      components: map,
      osName: j['osName']?.toString() ?? '',
      cpuArch: j['cpuArch']?.toString() ?? '',
      baseDirectory: j['baseDirectory']?.toString() ?? '',
      canManage: j['canManage'] != false,
    );
  }
}
