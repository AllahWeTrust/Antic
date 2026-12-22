import 'package:antic/domain/agent/agent.dart';
import 'package:antic/domain/agent/agent_repository.dart';

/// Fast pure-Dart in-memory [AgentRepository] for widget tests (avoids
/// Drift background timers inside Flutter's FakeAsync test zone).
class MemoryAgentRepository implements AgentRepository {
  final Map<String, AgentEntity> agents = {};
  final Map<String, AgentRelationship> relationships = {};
  final Map<String, AgentSoul> souls = {};
  final Map<String, AgentBrain> brains = {};
  final Map<String, AgentPermissions> permissions = {};
  final Map<String, AgentMemoryItem> memories = {};
  final Map<String, AgentConversation> conversations = {};
  final Map<String, AgentMessage> messages = {};
  final Map<String, AgentSkill> skills = {};
  final Map<String, AgentTool> tools = {};
  final Map<String, AgentMcpServer> mcpServers = {};
  final Map<String, AgentKnowledgeFile> files = {};
  final Map<String, AgentExecutionLog> executionLogs = {};
  final Map<String, String> prefs = {};

  @override
  Future<List<AgentEntity>> listByWorkspace(String workspaceId) async =>
      agents.values.where((a) => a.workspaceId == workspaceId).toList();

  @override
  Future<AgentEntity?> findById(String agentId) async => agents[agentId];

  @override
  Future<void> saveAgent(AgentEntity agent) async => agents[agent.id] = agent;

  @override
  Future<void> updatePosition(String agentId, double? x, double? y) async {
    final a = agents[agentId];
    if (a != null) {
      agents[agentId] = a.copyWith(posX: () => x, posY: () => y);
    }
  }

  @override
  Future<void> deleteAgent(String agentId) async {
    agents.remove(agentId);
    relationships.removeWhere(
      (_, r) => r.sourceAgentId == agentId || r.targetAgentId == agentId,
    );
  }

  @override
  Future<List<AgentRelationship>> listRelationships(String workspaceId) async =>
      relationships.values.where((r) => r.workspaceId == workspaceId).toList();

  @override
  Future<void> saveRelationship(AgentRelationship r) async =>
      relationships[r.id] = r;

  @override
  Future<void> deleteRelationship(String id) async => relationships.remove(id);

  @override
  Future<AgentResourcesBundle> loadResources(String agentId) async =>
      AgentResourcesBundle(
        soul: souls[agentId] ?? AgentSoul(agentId: agentId),
        brain: brains[agentId] ?? AgentBrain(agentId: agentId),
        permissions: permissions[agentId] ?? AgentPermissions(agentId: agentId),
        memories: memories.values.where((m) => m.agentId == agentId).toList(),
        conversations: conversations.values
            .where((c) => c.agentId == agentId)
            .toList(),
        skills: skills.values.where((s) => s.agentId == agentId).toList(),
        tools: tools.values.where((t) => t.agentId == agentId).toList(),
        mcpServers: mcpServers.values
            .where((m) => m.agentId == agentId)
            .toList(),
        knowledgeFiles: files.values
            .where((f) => f.agentId == agentId)
            .toList(),
        executionLogs: executionLogs.values
            .where((e) => e.agentId == agentId)
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      );

  @override
  Future<void> saveSoul(AgentSoul s) async => souls[s.agentId] = s;
  @override
  Future<void> saveBrain(AgentBrain b) async => brains[b.agentId] = b;
  @override
  Future<void> savePermissions(AgentPermissions p) async =>
      permissions[p.agentId] = p;
  @override
  Future<void> saveMemory(AgentMemoryItem m) async => memories[m.id] = m;
  @override
  Future<void> deleteMemory(String id) async => memories.remove(id);
  @override
  Future<void> saveConversation(AgentConversation c) async =>
      conversations[c.id] = c;
  @override
  Future<void> deleteConversation(String id) async => conversations.remove(id);
  @override
  Future<List<AgentMessage>> listMessages(String convId) async =>
      messages.values.where((m) => m.conversationId == convId).toList();
  @override
  Future<void> addMessage(AgentMessage m) async => messages[m.id] = m;
  @override
  Future<void> saveSkill(AgentSkill s) async => skills[s.id] = s;
  @override
  Future<void> deleteSkill(String id) async => skills.remove(id);
  @override
  Future<void> saveTool(AgentTool t) async => tools[t.id] = t;
  @override
  Future<void> deleteTool(String id) async => tools.remove(id);
  @override
  Future<void> saveMcpServer(AgentMcpServer s) async => mcpServers[s.id] = s;
  @override
  Future<void> deleteMcpServer(String id) async => mcpServers.remove(id);
  @override
  Future<void> saveKnowledgeFile(AgentKnowledgeFile f) async => files[f.id] = f;
  @override
  Future<void> deleteKnowledgeFile(String id) async => files.remove(id);
  @override
  Future<void> saveExecutionLog(AgentExecutionLog log) async =>
      executionLogs[log.id] = log;
  @override
  Future<List<AgentExecutionLog>> listExecutionLogs(String agentId) async =>
      executionLogs.values.where((e) => e.agentId == agentId).toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  @override
  Future<String?> readStudioPref(String wsId, String key) async =>
      prefs['$wsId:$key'];
  @override
  Future<void> writeStudioPref(String wsId, String key, String value) async =>
      prefs['$wsId:$key'] = value;

  @override
  Future<Map<String, String>> listAllStudioPrefs(String wsId) async {
    final prefix = '$wsId:';
    return {
      for (final e in prefs.entries)
        if (e.key.startsWith(prefix)) e.key.substring(prefix.length): e.value,
    };
  }
}
