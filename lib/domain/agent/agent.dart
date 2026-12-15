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
    this.identityNotes = '',
  });

  final String agentId;
  final String purpose;
  final String personality;
  final String systemInstructions;
  final String identityNotes;

  AgentSoul copyWith({
    String? purpose,
    String? personality,
    String? systemInstructions,
    String? identityNotes,
  }) => AgentSoul(
    agentId: agentId,
    purpose: purpose ?? this.purpose,
    personality: personality ?? this.personality,
    systemInstructions: systemInstructions ?? this.systemInstructions,
    identityNotes: identityNotes ?? this.identityNotes,
  );
}

class AgentBrain {
  const AgentBrain({
    required this.agentId,
    this.provider = 'OpenAI',
    this.modelName = 'gpt-4.1',
    this.fallbackModel = 'claude-3.7-sonnet',
    this.reasoningMode = 'Balanced',
    this.temperature = 0.4,
    this.maxTokens = 4096,
    this.isLocalModel = false,
    this.apiCredentialRef = '',
  });

  final String agentId;
  final String provider;
  final String modelName;
  final String fallbackModel;
  final String reasoningMode;
  final double temperature;
  final int maxTokens;
  final bool isLocalModel;
  final String apiCredentialRef;

  AgentBrain copyWith({
    String? provider,
    String? modelName,
    String? fallbackModel,
    String? reasoningMode,
    double? temperature,
    int? maxTokens,
    bool? isLocalModel,
    String? apiCredentialRef,
  }) => AgentBrain(
    agentId: agentId,
    provider: provider ?? this.provider,
    modelName: modelName ?? this.modelName,
    fallbackModel: fallbackModel ?? this.fallbackModel,
    reasoningMode: reasoningMode ?? this.reasoningMode,
    temperature: temperature ?? this.temperature,
    maxTokens: maxTokens ?? this.maxTokens,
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
  });

  final String agentId;
  final bool readKnowledge;
  final bool executeTools;
  final bool canDelegate;
  final bool canCommunicate;
  final bool allowExternalNetwork;

  AgentPermissions copyWith({
    bool? readKnowledge,
    bool? executeTools,
    bool? canDelegate,
    bool? canCommunicate,
    bool? allowExternalNetwork,
  }) => AgentPermissions(
    agentId: agentId,
    readKnowledge: readKnowledge ?? this.readKnowledge,
    executeTools: executeTools ?? this.executeTools,
    canDelegate: canDelegate ?? this.canDelegate,
    canCommunicate: canCommunicate ?? this.canCommunicate,
    allowExternalNetwork: allowExternalNetwork ?? this.allowExternalNetwork,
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
  });

  final String id;
  final String agentId;
  final String title;
  final String content;
  final String category;
  final DateTime createdAt;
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
  });

  final String id;
  final String agentId;
  final String name;
  final String description;
  final bool enabled;
}

class AgentTool {
  const AgentTool({
    required this.id,
    required this.agentId,
    required this.name,
    required this.description,
    required this.enabled,
    required this.permissionLevel,
  });

  final String id;
  final String agentId;
  final String name;
  final String description;
  final bool enabled;
  final String permissionLevel;
}

class AgentMcpServer {
  const AgentMcpServer({
    required this.id,
    required this.agentId,
    required this.name,
    required this.endpoint,
    required this.status,
    required this.toolsSummary,
  });

  final String id;
  final String agentId;
  final String name;
  final String endpoint;
  final String status;
  final String toolsSummary;
}

class AgentKnowledgeFile {
  const AgentKnowledgeFile({
    required this.id,
    required this.agentId,
    required this.name,
    required this.sourceType,
    required this.sizeLabel,
    required this.indexed,
  });

  final String id;
  final String agentId;
  final String name;
  final String sourceType;
  final String sizeLabel;
  final bool indexed;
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
}
