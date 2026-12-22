import 'agent.dart';

/// Persistence contract for agents, hierarchy, graph relationships, and
/// per-agent resources.
abstract interface class AgentRepository {
  Future<List<AgentEntity>> listByWorkspace(String workspaceId);

  Future<AgentEntity?> findById(String agentId);

  Future<void> saveAgent(AgentEntity agent);

  Future<void> updatePosition(String agentId, double? x, double? y);

  Future<void> deleteAgent(String agentId);

  // Graph relationships
  Future<List<AgentRelationship>> listRelationships(String workspaceId);

  Future<void> saveRelationship(AgentRelationship relationship);

  Future<void> deleteRelationship(String relationshipId);

  // Lazy-loaded per-agent resources
  Future<AgentResourcesBundle> loadResources(String agentId);

  Future<void> saveSoul(AgentSoul soul);
  Future<void> saveBrain(AgentBrain brain);
  Future<void> savePermissions(AgentPermissions permissions);

  Future<void> saveMemory(AgentMemoryItem item);
  Future<void> deleteMemory(String memoryId);

  Future<void> saveConversation(AgentConversation conversation);
  Future<void> deleteConversation(String conversationId);
  Future<List<AgentMessage>> listMessages(String conversationId);
  Future<void> addMessage(AgentMessage message);

  Future<void> saveSkill(AgentSkill skill);
  Future<void> deleteSkill(String skillId);

  Future<void> saveTool(AgentTool tool);
  Future<void> deleteTool(String toolId);

  Future<void> saveMcpServer(AgentMcpServer server);
  Future<void> deleteMcpServer(String serverId);

  Future<void> saveKnowledgeFile(AgentKnowledgeFile file);
  Future<void> deleteKnowledgeFile(String fileId);

  Future<void> saveExecutionLog(AgentExecutionLog log);
  Future<List<AgentExecutionLog>> listExecutionLogs(String agentId);

  // Workspace studio UI prefs (sidebar dock, expanded, view mode, triggers, etc.)
  Future<String?> readStudioPref(String workspaceId, String key);
  Future<void> writeStudioPref(String workspaceId, String key, String value);
  Future<Map<String, String>> listAllStudioPrefs(String workspaceId);
}

class HierarchyValidationException implements Exception {
  const HierarchyValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}
