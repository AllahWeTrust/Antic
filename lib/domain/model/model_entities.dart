import 'dart:convert';

import '../playground/playground_tools.dart';
import 'canonical_model.dart';
import 'interaction_contract.dart';
import 'model_types.dart';

/// Workspace-scoped provider connection (API credentials + endpoint + protocol template).
class ProviderConnection {
  const ProviderConnection({
    required this.id,
    required this.workspaceId,
    required this.kind,
    required this.name,
    required this.endpointUrl,
    this.apiKey = '',
    this.requestTemplate,
    this.templateConfigJson = '',
    this.isConnected = false,
    this.lastVerifiedAt,
    this.lastError,
  });

  final String id;
  final String workspaceId;
  final ProviderKind kind;
  final String name;
  final String endpointUrl;
  final String apiKey;
  final ProviderRequestTemplateKind? requestTemplate;
  final String templateConfigJson;
  final bool isConnected;
  final DateTime? lastVerifiedAt;
  final String? lastError;

  ProviderRequestTemplateKind get effectiveTemplate =>
      requestTemplate ?? ProviderRequestTemplateKind.defaultForProvider(kind);

  ProviderTemplateConfig get effectiveTemplateConfig {
    final t = effectiveTemplate;
    if (templateConfigJson.trim().isEmpty) {
      return ProviderTemplateConfig.defaultsFor(t);
    }
    try {
      final decoded = jsonDecode(templateConfigJson);
      if (decoded is Map<String, dynamic>) {
        return ProviderTemplateConfig.fromJson(decoded, fallbackKind: t);
      }
    } catch (_) {}
    return ProviderTemplateConfig.defaultsFor(t);
  }

  ProviderConnection copyWith({
    String? name,
    String? endpointUrl,
    String? apiKey,
    ProviderRequestTemplateKind? requestTemplate,
    String? templateConfigJson,
    bool? isConnected,
    DateTime? Function()? lastVerifiedAt,
    String? Function()? lastError,
  }) => ProviderConnection(
    id: id,
    workspaceId: workspaceId,
    kind: kind,
    name: name ?? this.name,
    endpointUrl: endpointUrl ?? this.endpointUrl,
    apiKey: apiKey ?? this.apiKey,
    requestTemplate: requestTemplate ?? this.requestTemplate,
    templateConfigJson: templateConfigJson ?? this.templateConfigJson,
    isConnected: isConnected ?? this.isConnected,
    lastVerifiedAt: lastVerifiedAt != null
        ? lastVerifiedAt()
        : this.lastVerifiedAt,
    lastError: lastError != null ? lastError() : this.lastError,
  );
}

/// A model registered in a workspace's Model Hub.
class WorkspaceModel {
  const WorkspaceModel({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.modelIdentifier,
    this.variant = '',
    required this.category,
    required this.source,
    required this.format,
    this.quantization = '',
    this.providerConnectionId,
    this.sourceRepo = '',
    this.revision = '',
    this.architecture = '',
    this.parameterCount = '',
    this.license = '',
    this.localPath = '',
    this.manifestJson = '[]',
    this.validationStatus = 'registered',
    this.validationNotes = '',
    this.inferenceStatus = InferenceConfigStatus.notConfigured,
    this.inferenceNotes = '',
    this.capabilitiesJson = '[]',
    this.metadataVerified = false,
    this.sizeBytes,
    this.checksumSha256 = '',
    required this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String name;
  final String modelIdentifier;
  final String variant;
  final ModelCategory category;
  final ModelAcquisitionSource source;
  final ModelFormat format;
  final String quantization;
  final String? providerConnectionId;
  final String sourceRepo;
  final String revision;
  final String architecture;
  final String parameterCount;
  final String license;
  final String localPath;
  final String manifestJson;
  final String validationStatus;
  final String validationNotes;
  final InferenceConfigStatus inferenceStatus;
  final String inferenceNotes;
  final String capabilitiesJson;
  final bool metadataVerified;
  final int? sizeBytes;
  final String checksumSha256;
  final DateTime createdAt;

  WorkspaceModel copyWith({
    String? name,
    String? Function()? providerConnectionId,
    String? revision,
    String? architecture,
    String? parameterCount,
    String? license,
    String? localPath,
    ModelFormat? format,
    String? variant,
    String? manifestJson,
    String? validationStatus,
    String? validationNotes,
    InferenceConfigStatus? inferenceStatus,
    String? inferenceNotes,
    String? capabilitiesJson,
    bool? metadataVerified,
    int? sizeBytes,
    String? quantization,
    String? modelIdentifier,
    String? checksumSha256,
  }) => WorkspaceModel(
    id: id,
    workspaceId: workspaceId,
    name: name ?? this.name,
    modelIdentifier: modelIdentifier ?? this.modelIdentifier,
    variant: variant ?? this.variant,
    category: category,
    source: source,
    format: format ?? this.format,
    quantization: quantization ?? this.quantization,
    providerConnectionId: providerConnectionId != null
        ? providerConnectionId()
        : this.providerConnectionId,
    sourceRepo: sourceRepo,
    revision: revision ?? this.revision,
    architecture: architecture ?? this.architecture,
    parameterCount: parameterCount ?? this.parameterCount,
    license: license ?? this.license,
    localPath: localPath ?? this.localPath,
    manifestJson: manifestJson ?? this.manifestJson,
    validationStatus: validationStatus ?? this.validationStatus,
    validationNotes: validationNotes ?? this.validationNotes,
    inferenceStatus: inferenceStatus ?? this.inferenceStatus,
    inferenceNotes: inferenceNotes ?? this.inferenceNotes,
    capabilitiesJson: capabilitiesJson ?? this.capabilitiesJson,
    metadataVerified: metadataVerified ?? this.metadataVerified,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    checksumSha256: checksumSha256 ?? this.checksumSha256,
    createdAt: createdAt,
  );

  String get formattedSize {
    final b = sizeBytes;
    if (b == null || b <= 0) return '—';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    if (b < 1024 * 1024 * 1024) {
      return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'modelIdentifier': modelIdentifier,
    'variant': variant,
    'category': category.wireName,
    'source': source.wireName,
    'format': format.wireName,
    'quantization': quantization,
    'sourceRepo': sourceRepo,
    'revision': revision,
    'architecture': architecture,
    'parameterCount': parameterCount,
    'license': license,
    'localPath': localPath,
    'manifestJson': manifestJson,
    'validationStatus': validationStatus,
    'validationNotes': validationNotes,
    'metadataVerified': metadataVerified,
    'sizeBytes': sizeBytes,
    'checksumSha256': checksumSha256,
  };
}

enum PlaygroundAttachmentKind {
  image('image', 'Image'),
  document('document', 'Document'),
  audio('audio', 'Audio');

  const PlaygroundAttachmentKind(this.wireName, this.label);

  final String wireName;
  final String label;

  static PlaygroundAttachmentKind fromWire(String? v) =>
      PlaygroundAttachmentKind.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => PlaygroundAttachmentKind.document,
      );
}

/// Persisted attachment reference attached to a Model Playground message.
class PlaygroundAttachment {
  const PlaygroundAttachment({
    required this.id,
    required this.name,
    required this.path,
    required this.mimeType,
    required this.kind,
    required this.sizeBytes,
    this.extractedText = '',
  });

  final String id;
  final String name;
  final String path;
  final String mimeType;
  final PlaygroundAttachmentKind kind;
  final int sizeBytes;
  final String extractedText;

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'path': path,
    'mimeType': mimeType,
    'kind': kind.wireName,
    'sizeBytes': sizeBytes,
    if (extractedText.isNotEmpty) 'extractedText': extractedText,
  };

  factory PlaygroundAttachment.fromJson(Map<String, dynamic> json) =>
      PlaygroundAttachment(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        path: json['path']?.toString() ?? '',
        mimeType: json['mimeType']?.toString() ?? 'application/octet-stream',
        kind: PlaygroundAttachmentKind.fromWire(json['kind']?.toString()),
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        extractedText: json['extractedText']?.toString() ?? '',
      );

  static String encodeList(List<PlaygroundAttachment> list) =>
      jsonEncode([for (final a in list) a.toJson()]);

  static List<PlaygroundAttachment> decodeList(String raw) {
    if (raw.trim().isEmpty || raw.trim() == '[]') return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return [
          for (final item in decoded.whereType<Map<String, dynamic>>())
            PlaygroundAttachment.fromJson(item),
        ];
      }
    } catch (_) {}
    return const [];
  }
}

/// Direct human-to-model conversation owned exclusively by Model Playground.
/// Supports switching models mid-conversation while preserving history & settings.
/// Never duplicated into Agent Conversations.
class ModelPlaygroundConversation {
  const ModelPlaygroundConversation({
    required this.id,
    required this.workspaceId,
    required this.modelId,
    required this.title,
    this.systemPrompt = '',
    this.temperature = 0.7,
    this.topP = 0.95,
    this.maxTokens = 2048,
    this.reasoningEffort = '',
    this.mode = PlaygroundMode.rawModel,
    required this.updatedAt,
  });

  final String id;
  final String workspaceId;
  final String modelId;
  final String title;
  final String systemPrompt;
  final double temperature;
  final double topP;
  final int maxTokens;
  final String reasoningEffort;
  final PlaygroundMode mode;
  final DateTime updatedAt;

  ModelPlaygroundConversation copyWith({
    String? modelId,
    String? title,
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? maxTokens,
    String? reasoningEffort,
    PlaygroundMode? mode,
    DateTime? updatedAt,
  }) => ModelPlaygroundConversation(
    id: id,
    workspaceId: workspaceId,
    modelId: modelId ?? this.modelId,
    title: title ?? this.title,
    systemPrompt: systemPrompt ?? this.systemPrompt,
    temperature: temperature ?? this.temperature,
    topP: topP ?? this.topP,
    maxTokens: maxTokens ?? this.maxTokens,
    reasoningEffort: reasoningEffort ?? this.reasoningEffort,
    mode: mode ?? this.mode,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

class ModelPlaygroundMessage {
  const ModelPlaygroundMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    this.modelRef = '',
    this.attachments = const [],
    this.reasoningText = '',
    this.toolEvents = const [],
    required this.createdAt,
  });

  final String id;
  final String conversationId;
  final String role;
  final String content;
  final String modelRef;
  final List<PlaygroundAttachment> attachments;
  final String reasoningText;
  final List<PlaygroundToolExecutionRecord> toolEvents;
  final DateTime createdAt;
}

/// Live state for a single model download / pull job.
class ModelDownloadTask {
  const ModelDownloadTask({
    required this.id,
    required this.workspaceId,
    required this.source,
    required this.repoId,
    required this.modelName,
    this.variant = '',
    required this.format,
    this.quantization = '',
    required this.downloadUrl,
    required this.targetDirectory,
    this.targetFilePath = '',
    this.totalBytes = 0,
    this.downloadedBytes = 0,
    this.speedBytesPerSec = 0,
    this.etaSeconds,
    this.status = DownloadStatus.queued,
    this.statusDetail = '',
    this.expectedSha256 = '',
    this.verifiedChecksum = false,
    this.errorMessage,
    this.canResume = false,
    this.isMultiFileRepo = false,
    this.revision = 'main',
  });

  final String id;
  final String workspaceId;
  final ModelAcquisitionSource source;
  final String repoId;
  final String modelName;
  final String variant;
  final ModelFormat format;
  final String quantization;
  final String downloadUrl;
  final String targetDirectory;
  final String targetFilePath;
  final int totalBytes;
  final int downloadedBytes;
  final double speedBytesPerSec;
  final int? etaSeconds;
  final DownloadStatus status;
  final String statusDetail;
  final String expectedSha256;
  final bool verifiedChecksum;
  final String? errorMessage;
  final bool canResume;
  final bool isMultiFileRepo;
  final String revision;

  double? get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : null;

  ModelDownloadTask copyWith({
    String? targetFilePath,
    int? totalBytes,
    int? downloadedBytes,
    double? speedBytesPerSec,
    int? Function()? etaSeconds,
    DownloadStatus? status,
    String? statusDetail,
    bool? verifiedChecksum,
    String? Function()? errorMessage,
    bool? canResume,
    bool? isMultiFileRepo,
    String? revision,
  }) => ModelDownloadTask(
    id: id,
    workspaceId: workspaceId,
    source: source,
    repoId: repoId,
    modelName: modelName,
    variant: variant,
    format: format,
    quantization: quantization,
    downloadUrl: downloadUrl,
    targetDirectory: targetDirectory,
    targetFilePath: targetFilePath ?? this.targetFilePath,
    totalBytes: totalBytes ?? this.totalBytes,
    downloadedBytes: downloadedBytes ?? this.downloadedBytes,
    speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
    etaSeconds: etaSeconds != null ? etaSeconds() : this.etaSeconds,
    status: status ?? this.status,
    statusDetail: statusDetail ?? this.statusDetail,
    expectedSha256: expectedSha256,
    verifiedChecksum: verifiedChecksum ?? this.verifiedChecksum,
    errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    canResume: canResume ?? this.canResume,
    isMultiFileRepo: isMultiFileRepo ?? this.isMultiFileRepo,
    revision: revision ?? this.revision,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'workspaceId': workspaceId,
    'source': source.wireName,
    'repoId': repoId,
    'modelName': modelName,
    'variant': variant,
    'format': format.wireName,
    'quantization': quantization,
    'downloadUrl': downloadUrl,
    'targetDirectory': targetDirectory,
    'targetFilePath': targetFilePath,
    'totalBytes': totalBytes,
    'downloadedBytes': downloadedBytes,
    'status': status.name,
    'statusDetail': statusDetail,
    'expectedSha256': expectedSha256,
    'verifiedChecksum': verifiedChecksum,
    'errorMessage': errorMessage,
    'canResume': canResume,
    'isMultiFileRepo': isMultiFileRepo,
    'revision': revision,
  };

  static ModelDownloadTask? tryFromJson(Map<String, dynamic> m) {
    final id = m['id']?.toString() ?? '';
    final wsId = m['workspaceId']?.toString() ?? '';
    if (id.isEmpty || wsId.isEmpty) return null;
    final rawStatus = m['status']?.toString() ?? '';
    final status = DownloadStatus.values.firstWhere(
      (s) => s.name == rawStatus,
      orElse: () => DownloadStatus.paused,
    );
    return ModelDownloadTask(
      id: id,
      workspaceId: wsId,
      source: ModelAcquisitionSource.fromWire(m['source']?.toString()),
      repoId: m['repoId']?.toString() ?? '',
      modelName: m['modelName']?.toString() ?? '',
      variant: m['variant']?.toString() ?? '',
      format: ModelFormat.fromWire(m['format']?.toString()),
      quantization: m['quantization']?.toString() ?? '',
      downloadUrl: m['downloadUrl']?.toString() ?? '',
      targetDirectory: m['targetDirectory']?.toString() ?? '',
      targetFilePath: m['targetFilePath']?.toString() ?? '',
      totalBytes: (m['totalBytes'] as num?)?.toInt() ?? 0,
      downloadedBytes: (m['downloadedBytes'] as num?)?.toInt() ?? 0,
      status: status,
      statusDetail: m['statusDetail']?.toString() ?? '',
      expectedSha256: m['expectedSha256']?.toString() ?? '',
      verifiedChecksum: m['verifiedChecksum'] == true,
      errorMessage: m['errorMessage']?.toString(),
      canResume: m['canResume'] == true,
      isMultiFileRepo: m['isMultiFileRepo'] == true,
      revision: (m['revision']?.toString() ?? '').isNotEmpty
          ? m['revision'].toString()
          : 'main',
    );
  }
}

/// Inspected remote file from Hugging Face Hub or GitHub Releases.
class RemoteModelArtifact {
  const RemoteModelArtifact({
    required this.name,
    required this.path,
    required this.downloadUrl,
    required this.sizeBytes,
    required this.format,
    this.quantization = '',
    this.sha256 = '',
    this.isCompanion = false,
  });

  final String name;
  final String path;
  final String downloadUrl;
  final int sizeBytes;
  final ModelFormat format;
  final String quantization;
  final String sha256;
  final bool isCompanion;

  String get formattedSize {
    if (sizeBytes <= 0) return 'Unknown size';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    if (sizeBytes < 1024 * 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

/// Live Hugging Face Hub search filter parameters mapped directly to official
/// `https://huggingface.co/api/models` query parameters.
class HfSearchFilter {
  const HfSearchFilter({
    this.query = '',
    this.author = '',
    this.pipelineTag = '',
    this.library = '',
    this.extraTags = const [],
    this.sort = 'downloads',
    this.limit = 20,
  });

  final String query;
  final String author;
  final String pipelineTag;
  final String library;
  final List<String> extraTags;
  final String sort; // downloads, likes, lastModified, trendingScore
  final int limit;
}

class RemoteRepoSummary {
  const RemoteRepoSummary({
    required this.repoId,
    this.author = '',
    this.downloads = 0,
    this.likes = 0,
    this.pipelineTag = '',
    this.libraryName = '',
    this.tags = const [],
    this.license = '',
    this.gated = false,
    this.lastModified,
    this.parameterCount = '',
  });

  final String repoId;
  final String author;
  final int downloads;
  final int likes;
  final String pipelineTag;
  final String libraryName;
  final List<String> tags;
  final String license;
  final bool gated;
  final DateTime? lastModified;
  final String parameterCount;
}

class HfRepoMetadata {
  const HfRepoMetadata({
    required this.repoId,
    this.author = '',
    this.commitSha = '',
    this.architecture = '',
    this.pipelineClassName = '',
    this.libraryName = '',
    this.parameterCount = '',
    this.license = '',
    this.gated = false,
    this.pipelineTag = '',
    this.tags = const [],
    this.precision = '',
    this.description = '',
    this.modelCardExcerpt = '',
    this.hasTokenizerConfig = false,
    this.hasGenerationConfig = false,
    this.hasModelIndex = false,
    this.capabilityProfile,
    this.verified = false,
  });

  final String repoId;
  final String author;
  final String commitSha;
  final String architecture;
  final String pipelineClassName;
  final String libraryName;
  final String parameterCount;
  final String license;
  final bool gated;
  final String pipelineTag;
  final List<String> tags;
  final String precision;
  final String description;
  final String modelCardExcerpt;
  final bool hasTokenizerConfig;
  final bool hasGenerationConfig;
  final bool hasModelIndex;
  final ModelCapabilityProfile? capabilityProfile;
  final bool verified;
}

class LocalImportInspection {
  const LocalImportInspection({
    required this.directoryPath,
    required this.name,
    required this.primaryFormat,
    this.quantization = '',
    this.architecture = '',
    this.pipelineClassName = '',
    this.artifactRole = ModelArtifactRole.unknown,
    this.capabilityProfile,
    this.metadataVerified = false,
    this.weightFiles = const [],
    this.companionFiles = const [],
    this.componentDirs = const [],
    this.shardGroups = const {},
    this.missingShards = const [],
    this.hasModelIndex = false,
    this.hasAdapterConfig = false,
    this.baseModelName = '',
    this.isComplete = true,
    this.totalBytes = 0,
    this.warnings = const [],
  });

  final String directoryPath;
  final String name;
  final ModelFormat primaryFormat;
  final String quantization;
  final String architecture;
  final String pipelineClassName;
  final ModelArtifactRole artifactRole;
  final ModelCapabilityProfile? capabilityProfile;
  final bool metadataVerified;
  final List<String> weightFiles;
  final List<String> companionFiles;
  final List<String> componentDirs;
  final Map<String, List<String>> shardGroups;
  final List<String> missingShards;
  final bool hasModelIndex;
  final bool hasAdapterConfig;
  final String baseModelName;
  final bool isComplete;
  final int totalBytes;
  final List<String> warnings;

  bool get isDiffusersPipeline =>
      hasModelIndex || primaryFormat == ModelFormat.diffusers;

  bool get isAdapterOrComponent =>
      artifactRole == ModelArtifactRole.loraAdapter ||
      artifactRole == ModelArtifactRole.vaeComponent ||
      artifactRole == ModelArtifactRole.controlNet ||
      artifactRole == ModelArtifactRole.tokenizerOnly;
}

class OllamaModelVariant {
  const OllamaModelVariant({
    required this.fullTag,
    required this.tag,
    this.sizeBytes = 0,
    this.quantization = '',
    this.digest = '',
    this.alreadyInstalled = false,
  });

  final String fullTag;
  final String tag;
  final int sizeBytes;
  final String quantization;
  final String digest;
  final bool alreadyInstalled;

  String get formattedSize {
    if (sizeBytes <= 0) return 'Size resolved on pull';
    if (sizeBytes < 1024 * 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class OllamaModelInspection {
  const OllamaModelInspection({
    required this.modelName,
    required this.endpointUrl,
    required this.variants,
    this.architecture = '',
    this.parameterCount = '',
    this.license = '',
    this.endpointReachable = false,
    this.verified = false,
    this.note = '',
  });

  final String modelName;
  final String endpointUrl;
  final List<OllamaModelVariant> variants;
  final String architecture;
  final String parameterCount;
  final String license;
  final bool endpointReachable;
  final bool verified;
  final String note;
}
