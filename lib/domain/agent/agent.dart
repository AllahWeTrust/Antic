import 'agent_types.dart';

/// Core persistent agent entity owned by a workspace.
///
/// All visualization modes (Radial, Tree, Graph) read from the same entities.
class AgentEntity {
  const AgentEntity({
    required this.id,
    required this.workspaceId,
    this.parentId,
    required this.name,
    this.description,
    required this.iconKey,
    required this.type,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.posX,
    this.posY,
    this.isSample = false,
  });

  final String id;
  final String workspaceId;
  final String? parentId;
  final String name;
  final String? description;
  final String iconKey;
  final AgentType type;
  final AgentStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Optional custom position persisted for Graph / manual dragging.
  final double? posX;
  final double? posY;

  /// Clearly distinguishes seeded demonstration agents from user-created ones.
  final bool isSample;

  AgentEntity copyWith({
    String? Function()? parentId,
    String? name,
    String? Function()? description,
    String? iconKey,
    AgentType? type,
    AgentStatus? status,
    DateTime? updatedAt,
    double? Function()? posX,
    double? Function()? posY,
    bool? isSample,
  }) => AgentEntity(
    id: id,
    workspaceId: workspaceId,
    parentId: parentId != null ? parentId() : this.parentId,
    name: name ?? this.name,
    description: description != null ? description() : this.description,
    iconKey: iconKey ?? this.iconKey,
    type: type ?? this.type,
    status: status ?? this.status,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    posX: posX != null ? posX() : this.posX,
    posY: posY != null ? posY() : this.posY,
    isSample: isSample ?? this.isSample,
  );
}

class AgentRelationship {
  const AgentRelationship({
    required this.id,
    required this.workspaceId,
    required this.sourceAgentId,
    required this.targetAgentId,
    required this.type,
    this.label,
    this.isSample = false,
  });

  final String id;
  final String workspaceId;
  final String sourceAgentId;
  final String targetAgentId;
  final RelationshipType type;
  final String? label;
  final bool isSample;
}

class AgentSoul {
  const AgentSoul({
    required this.agentId,
    this.purpose = '',
    this.personality = '',
    this.systemInstructions = '',
    this.behavioralPrinciples = '',
    this.constraints = '',
    this.identityNotes = '',
  });

  final String agentId;
  final String purpose;
  final String personality;
  final String systemInstructions;
  final String behavioralPrinciples;
  final String constraints;
  final String identityNotes;

  AgentSoul copyWith({
    String? purpose,
    String? personality,
    String? systemInstructions,
    String? behavioralPrinciples,
    String? constraints,
    String? identityNotes,
  }) => AgentSoul(
    agentId: agentId,
    purpose: purpose ?? this.purpose,
    personality: personality ?? this.personality,
    systemInstructions: systemInstructions ?? this.systemInstructions,
    behavioralPrinciples: behavioralPrinciples ?? this.behavioralPrinciples,
    constraints: constraints ?? this.constraints,
    identityNotes: identityNotes ?? this.identityNotes,
  );
}

class AgentBrain {
  const AgentBrain({
    required this.agentId,
    this.provider = 'OpenAI',
    this.modelName = 'gpt-4.1',
    this.fallbackModel = '',
    this.primaryModelId,
    this.fallbackModelId,
    this.reasoningMode = 'Medium',
    this.autonomyLevel = 'Adaptive',
    this.planningBehavior = 'Adaptive',
    this.taskDecomposition = 'Automatic',
    this.contextManagement = 'Adaptive',
    this.decisionStrategy = 'Adaptive',
    this.responseStyle = 'Match Soul',
    this.errorHandling = 'Retry + Fallback',
    this.delegationStrategy = 'Ask before delegating',
    this.temperature = 0.4,
    this.topP = 1.0,
    this.maxTokens = 4096,
    this.toolCallingEnabled = true,
    this.memoryRetrievalMode = 'Recent + Relevant',
    this.memoryRetentionPolicy = 'Unlimited',
    this.scheduleMode = 'Manual',
    this.scheduleExpression = '',
    this.isLocalModel = false,
    this.apiCredentialRef = '',
  });

  final String agentId;
  final String provider;
  final String modelName;
  final String fallbackModel;
  final String? primaryModelId;
  final String? fallbackModelId;
  final String reasoningMode;
  final String autonomyLevel;
  final String planningBehavior;
  final String taskDecomposition;
  final String contextManagement;
  final String decisionStrategy;
  final String responseStyle;
  final String errorHandling;
  final String delegationStrategy;
  final double temperature;
  final double topP;
  final int maxTokens;
  final bool toolCallingEnabled;
  final String memoryRetrievalMode;
  final String memoryRetentionPolicy;
  final String scheduleMode;
  final String scheduleExpression;
  final bool isLocalModel;
  final String apiCredentialRef;

  AgentBrain copyWith({
    String? provider,
    String? modelName,
    String? fallbackModel,
    String? Function()? primaryModelId,
    String? Function()? fallbackModelId,
    String? reasoningMode,
    String? autonomyLevel,
    String? planningBehavior,
    String? taskDecomposition,
    String? contextManagement,
    String? decisionStrategy,
    String? responseStyle,
    String? errorHandling,
    String? delegationStrategy,
    double? temperature,
    double? topP,
    int? maxTokens,
    bool? toolCallingEnabled,
    String? memoryRetrievalMode,
    String? memoryRetentionPolicy,
    String? scheduleMode,
    String? scheduleExpression,
    bool? isLocalModel,
    String? apiCredentialRef,
  }) => AgentBrain(
    agentId: agentId,
    provider: provider ?? this.provider,
    modelName: modelName ?? this.modelName,
    fallbackModel: fallbackModel ?? this.fallbackModel,
    primaryModelId: primaryModelId != null
        ? primaryModelId()
        : this.primaryModelId,
    fallbackModelId: fallbackModelId != null
        ? fallbackModelId()
        : this.fallbackModelId,
    reasoningMode: reasoningMode ?? this.reasoningMode,
    autonomyLevel: autonomyLevel ?? this.autonomyLevel,
    planningBehavior: planningBehavior ?? this.planningBehavior,
    taskDecomposition: taskDecomposition ?? this.taskDecomposition,
    contextManagement: contextManagement ?? this.contextManagement,
    decisionStrategy: decisionStrategy ?? this.decisionStrategy,
    responseStyle: responseStyle ?? this.responseStyle,
    errorHandling: errorHandling ?? this.errorHandling,
    delegationStrategy: delegationStrategy ?? this.delegationStrategy,
    temperature: temperature ?? this.temperature,
    topP: topP ?? this.topP,
    maxTokens: maxTokens ?? this.maxTokens,
    toolCallingEnabled: toolCallingEnabled ?? this.toolCallingEnabled,
    memoryRetrievalMode: memoryRetrievalMode ?? this.memoryRetrievalMode,
    memoryRetentionPolicy: memoryRetentionPolicy ?? this.memoryRetentionPolicy,
    scheduleMode: scheduleMode ?? this.scheduleMode,
    scheduleExpression: scheduleExpression ?? this.scheduleExpression,
    isLocalModel: isLocalModel ?? this.isLocalModel,
    apiCredentialRef: apiCredentialRef ?? this.apiCredentialRef,
  );
}

class AgentPermissions {
  const AgentPermissions({
    required this.agentId,
    this.readKnowledge = true,
    this.executeTools = true,
    this.canDelegate = false,
    this.canCommunicate = true,
    this.allowExternalNetwork = false,
    this.allowInboundInvocation = true,
    this.restrictToHierarchy = false,
    this.writeWorkspaceFiles = false,
    this.accessSharedKnowledge = true,
    this.accessMemory = true,
    this.allowToolWrite = false,
    this.allowToolDelete = false,
    this.allowManualExecution = true,
    this.allowScheduledExecution = false,
    this.allowEventExecution = false,
  });

  final String agentId;
  final bool readKnowledge;
  final bool executeTools;
  final bool canDelegate;
  final bool canCommunicate;
  final bool allowExternalNetwork;
  final bool allowInboundInvocation;
  final bool restrictToHierarchy;
  final bool writeWorkspaceFiles;
  final bool accessSharedKnowledge;
  final bool accessMemory;
  final bool allowToolWrite;
  final bool allowToolDelete;
  final bool allowManualExecution;
  final bool allowScheduledExecution;
  final bool allowEventExecution;

  AgentPermissions copyWith({
    bool? readKnowledge,
    bool? executeTools,
    bool? canDelegate,
    bool? canCommunicate,
    bool? allowExternalNetwork,
    bool? allowInboundInvocation,
    bool? restrictToHierarchy,
    bool? writeWorkspaceFiles,
    bool? accessSharedKnowledge,
    bool? accessMemory,
    bool? allowToolWrite,
    bool? allowToolDelete,
    bool? allowManualExecution,
    bool? allowScheduledExecution,
    bool? allowEventExecution,
  }) => AgentPermissions(
    agentId: agentId,
    readKnowledge: readKnowledge ?? this.readKnowledge,
    executeTools: executeTools ?? this.executeTools,
    canDelegate: canDelegate ?? this.canDelegate,
    canCommunicate: canCommunicate ?? this.canCommunicate,
    allowExternalNetwork: allowExternalNetwork ?? this.allowExternalNetwork,
    allowInboundInvocation:
        allowInboundInvocation ?? this.allowInboundInvocation,
    restrictToHierarchy: restrictToHierarchy ?? this.restrictToHierarchy,
    writeWorkspaceFiles: writeWorkspaceFiles ?? this.writeWorkspaceFiles,
    accessSharedKnowledge: accessSharedKnowledge ?? this.accessSharedKnowledge,
    accessMemory: accessMemory ?? this.accessMemory,
    allowToolWrite: allowToolWrite ?? this.allowToolWrite,
    allowToolDelete: allowToolDelete ?? this.allowToolDelete,
    allowManualExecution: allowManualExecution ?? this.allowManualExecution,
    allowScheduledExecution:
        allowScheduledExecution ?? this.allowScheduledExecution,
    allowEventExecution: allowEventExecution ?? this.allowEventExecution,
  );
}

enum MemoryTier {
  working('working', 'Working'),
  shortTerm('short_term', 'Short-Term'),
  longTerm('long_term', 'Long-Term');

  const MemoryTier(this.wireName, this.label);
  final String wireName;
  final String label;

  static MemoryTier fromWire(String raw) => MemoryTier.values.firstWhere(
    (t) => t.wireName == raw,
    orElse: () => MemoryTier.longTerm,
  );
}

enum MemoryKind {
  working('working', 'Working Memory'),
  episodic('episodic', 'Episodic Memory'),
  semantic('semantic', 'Semantic Memory'),
  project('project', 'Project Memory'),
  historicalSummary('historical_summary', 'Historical Summary');

  const MemoryKind(this.wireName, this.label);
  final String wireName;
  final String label;

  static MemoryKind fromWire(String raw) => MemoryKind.values.firstWhere(
    (k) => k.wireName == raw,
    orElse: () => MemoryKind.semantic,
  );
}

class AgentMemoryItem {
  const AgentMemoryItem({
    required this.id,
    required this.agentId,
    required this.title,
    required this.content,
    required this.category,
    required this.createdAt,
    this.tier = MemoryTier.longTerm,
    this.kind = MemoryKind.semantic,
    this.source = 'Explicit',
    this.sourceConversationId,
    this.sourceMessageId,
    this.updatedAt,
  });

  final String id;
  final String agentId;
  final String title;
  final String content;
  final String category;
  final DateTime createdAt;
  final MemoryTier tier;
  final MemoryKind kind;
  final String source;
  final String? sourceConversationId;
  final String? sourceMessageId;
  final DateTime? updatedAt;
}

class AgentConversation {
  const AgentConversation({
    required this.id,
    required this.agentId,
    required this.title,
    required this.updatedAt,
    this.channel = ConversationChannel.human,
    this.peerAgentId,
  });

  final String id;
  final String agentId;
  final String title;
  final DateTime updatedAt;
  final ConversationChannel channel;

  /// When [channel] is [ConversationChannel.agent], identifies the orchestrator
  /// or peer agent that delegated/communicated in this thread.
  final String? peerAgentId;
}

class AgentMessage {
  const AgentMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String conversationId;
  final String role; // 'user' | 'agent' | 'system'
  final String content;
  final DateTime createdAt;
}

class AgentSkill {
  const AgentSkill({
    required this.id,
    required this.agentId,
    required this.name,
    required this.description,
    required this.enabled,
    this.instructions = '',
    this.version = '1.0.0',
    this.source = 'Local',
    this.filesJson = '[]',
  });

  final String id;
  final String agentId;
  final String name;
  final String description;
  final bool enabled;
  final String instructions;
  final String version;
  final String source;
  final String filesJson;

  AgentSkill copyWith({
    String? name,
    String? description,
    bool? enabled,
    String? instructions,
    String? version,
    String? source,
    String? filesJson,
  }) => AgentSkill(
    id: id,
    agentId: agentId,
    name: name ?? this.name,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
    instructions: instructions ?? this.instructions,
    version: version ?? this.version,
    source: source ?? this.source,
    filesJson: filesJson ?? this.filesJson,
  );
}

class AgentTool {
  const AgentTool({
    required this.id,
    required this.agentId,
    required this.name,
    required this.description,
    required this.enabled,
    required this.permissionLevel,
    this.inputSchemaJson = '{"type":"object","properties":{}}',
    this.source = 'Builtin',
    this.configJson = '{}',
    this.lastResult,
  });

  final String id;
  final String agentId;
  final String name;
  final String description;
  final bool enabled;
  final String permissionLevel;
  final String inputSchemaJson;
  final String source;
  final String configJson;
  final String? lastResult;

  AgentTool copyWith({
    String? name,
    String? description,
    bool? enabled,
    String? permissionLevel,
    String? inputSchemaJson,
    String? source,
    String? configJson,
    String? Function()? lastResult,
  }) => AgentTool(
    id: id,
    agentId: agentId,
    name: name ?? this.name,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
    permissionLevel: permissionLevel ?? this.permissionLevel,
    inputSchemaJson: inputSchemaJson ?? this.inputSchemaJson,
    source: source ?? this.source,
    configJson: configJson ?? this.configJson,
    lastResult: lastResult != null ? lastResult() : this.lastResult,
  );
}

class AgentMcpServer {
  const AgentMcpServer({
    required this.id,
    required this.agentId,
    required this.name,
    required this.endpoint,
    required this.status,
    required this.toolsSummary,
    this.description = '',
    this.transport = 'streamable_http',
    this.argsJson = '[]',
    this.envJson = '{}',
    this.authHeader = '',
    this.enabled = true,
    this.discoveredToolsJson = '[]',
    this.discoveredResourcesJson = '[]',
    this.discoveredPromptsJson = '[]',
    this.lastError,
    this.lastCheckedAt,
  });

  final String id;
  final String agentId;
  final String name;
  final String endpoint;
  final String status;
  final String toolsSummary;
  final String description;
  final String transport; // 'streamable_http' | 'stdio'
  final String argsJson;
  final String envJson;
  final String authHeader;
  final bool enabled;
  final String discoveredToolsJson;
  final String discoveredResourcesJson;
  final String discoveredPromptsJson;
  final String? lastError;
  final DateTime? lastCheckedAt;

  AgentMcpServer copyWith({
    String? name,
    String? endpoint,
    String? status,
    String? toolsSummary,
    String? description,
    String? transport,
    String? argsJson,
    String? envJson,
    String? authHeader,
    bool? enabled,
    String? discoveredToolsJson,
    String? discoveredResourcesJson,
    String? discoveredPromptsJson,
    String? Function()? lastError,
    DateTime? Function()? lastCheckedAt,
  }) => AgentMcpServer(
    id: id,
    agentId: agentId,
    name: name ?? this.name,
    endpoint: endpoint ?? this.endpoint,
    status: status ?? this.status,
    toolsSummary: toolsSummary ?? this.toolsSummary,
    description: description ?? this.description,
    transport: transport ?? this.transport,
    argsJson: argsJson ?? this.argsJson,
    envJson: envJson ?? this.envJson,
    authHeader: authHeader ?? this.authHeader,
    enabled: enabled ?? this.enabled,
    discoveredToolsJson: discoveredToolsJson ?? this.discoveredToolsJson,
    discoveredResourcesJson:
        discoveredResourcesJson ?? this.discoveredResourcesJson,
    discoveredPromptsJson:
        discoveredPromptsJson ?? this.discoveredPromptsJson,
    lastError: lastError != null ? lastError() : this.lastError,
    lastCheckedAt:
        lastCheckedAt != null ? lastCheckedAt() : this.lastCheckedAt,
  );
}

class AgentKnowledgeFile {
  const AgentKnowledgeFile({
    required this.id,
    required this.agentId,
    required this.name,
    required this.sourceType,
    required this.sizeLabel,
    required this.indexed,
    this.filePath = '',
    this.contentExcerpt = '',
    this.indexError,
  });

  final String id;
  final String agentId;
  final String name;
  final String sourceType;
  final String sizeLabel;
  final bool indexed;
  final String filePath;
  final String contentExcerpt;
  final String? indexError;
}

enum ExecutionType {
  humanChat('human_chat', 'Human Chat'),
  agentDelegation('agent_delegation', 'Delegation'),
  scheduled('scheduled', 'Scheduled'),
  event('event', 'Event'),
  modelInvocation('model_invocation', 'Model Call'),
  toolCall('tool_call', 'Tool Call'),
  mcpCall('mcp_call', 'MCP Call');

  const ExecutionType(this.wireName, this.label);
  final String wireName;
  final String label;

  static ExecutionType fromWire(String raw) => ExecutionType.values.firstWhere(
    (e) => e.wireName == raw,
    orElse: () => ExecutionType.humanChat,
  );
}

enum ExecutionStatus {
  running('running', 'Running'),
  completed('completed', 'Completed'),
  failed('failed', 'Failed'),
  blocked('blocked', 'Blocked');

  const ExecutionStatus(this.wireName, this.label);
  final String wireName;
  final String label;

  static ExecutionStatus fromWire(String raw) =>
      ExecutionStatus.values.firstWhere(
        (e) => e.wireName == raw,
        orElse: () => ExecutionStatus.completed,
      );
}

class AgentExecutionLog {
  const AgentExecutionLog({
    required this.id,
    required this.agentId,
    required this.workspaceId,
    required this.executionType,
    required this.status,
    required this.summary,
    required this.startedAt,
    this.completedAt,
    this.durationMs,
    this.modelRef,
    this.toolRef,
    this.peerAgentId,
    this.errorDetail,
    this.eventsJson = '[]',
  });

  final String id;
  final String agentId;
  final String workspaceId;
  final ExecutionType executionType;
  final ExecutionStatus status;
  final String summary;
  final DateTime startedAt;
  final DateTime? completedAt;
  final int? durationMs;
  final String? modelRef;
  final String? toolRef;
  final String? peerAgentId;
  final String? errorDetail;
  final String eventsJson;
}

/// Aggregated lazy-loaded resources belonging to one specific agent.
class AgentResourcesBundle {
  const AgentResourcesBundle({
    required this.soul,
    required this.brain,
    required this.permissions,
    required this.memories,
    required this.conversations,
    required this.skills,
    required this.tools,
    required this.mcpServers,
    required this.knowledgeFiles,
    this.executionLogs = const [],
  });

  final AgentSoul soul;
  final AgentBrain brain;
  final AgentPermissions permissions;
  final List<AgentMemoryItem> memories;
  final List<AgentConversation> conversations;
  final List<AgentSkill> skills;
  final List<AgentTool> tools;
  final List<AgentMcpServer> mcpServers;
  final List<AgentKnowledgeFile> knowledgeFiles;
  final List<AgentExecutionLog> executionLogs;
}
