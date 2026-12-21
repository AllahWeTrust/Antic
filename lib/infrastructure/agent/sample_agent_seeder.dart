import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_types.dart';

/// Seeds a realistic sample hierarchy matching the ANTIC Agent Studio reference
/// (Personal Intelligence -> Research, Analysis, Memory, Execution, Creation +
/// specialized leaf agents and cross-agent relationships).
///
/// Every seeded entity is clearly flagged `isSample: true`.
class SampleAgentSeeder {
  SampleAgentSeeder(this._repo, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AgentRepository _repo;
  final DateTime Function() _clock;

  Future<void> seedIfEmpty(String workspaceId) async {
    final existing = await _repo.listByWorkspace(workspaceId);
    if (existing.isNotEmpty) return;

    final now = _clock();
    const uuid = Uuid();
    String id() => uuid.v4();

    AgentEntity mk({
      required String id,
      String? parentId,
      required String name,
      required String desc,
      required String icon,
      required AgentType type,
      AgentStatus status = AgentStatus.active,
      double? x,
      double? y,
    }) => AgentEntity(
      id: id,
      workspaceId: workspaceId,
      parentId: parentId,
      name: name,
      description: desc,
      iconKey: icon,
      type: type,
      status: status,
      posX: x,
      posY: y,
      isSample: true,
      createdAt: now,
      updatedAt: now,
    );

    final rootId = id();
    final researchId = id();
    final analysisId = id();
    final memoryId = id();
    final executionId = id();
    final creationId = id();

    // Children
    final webResearchId = id();
    final academicId = id();
    final extractionId = id();

    final dataAnalysisId = id();
    final reportGenId = id();
    final insightId = id();

    final knowledgeBaseId = id();
    final longTermMemId = id();
    final contextMgrId = id();

    final taskRunnerId = id();
    final automationId = id();
    final integrationsId = id();

    final contentWriterId = id();
    final mediaGenId = id();
    final copyOptId = id();

    final all = [
      mk(
        id: rootId,
        name: 'Personal Intelligence',
        desc: 'Root orchestrator coordinating all specialized workspace agents.',
        icon: 'intel.spark',
        type: AgentType.rootOrchestrator,
        x: 0,
        y: 0,
      ),
      mk(
        id: researchId,
        parentId: rootId,
        name: 'Research Agent',
        desc: 'Find, analyze and synthesize information from trusted sources.',
        icon: 'research.target',
        type: AgentType.orchestrator,
        x: -220,
        y: -170,
      ),
      mk(
        id: analysisId,
        parentId: rootId,
        name: 'Analysis Agent',
        desc: 'Processes data, extracts meaningful insights and generates structured reports.',
        icon: 'data.chart',
        type: AgentType.orchestrator,
        x: 230,
        y: -140,
      ),
      mk(
        id: memoryId,
        parentId: rootId,
        name: 'Memory Agent',
        desc: 'Curates long-term semantic memory, context windows and knowledge graphs.',
        icon: 'intel.memory',
        type: AgentType.orchestrator,
        x: 210,
        y: 170,
      ),
      mk(
        id: executionId,
        parentId: rootId,
        name: 'Execution Agent',
        desc: 'Executes scheduled automations, workflows and external integrations.',
        icon: 'auto.bolt',
        type: AgentType.orchestrator,
        x: -180,
        y: 190,
      ),
      mk(
        id: creationId,
        parentId: rootId,
        name: 'Creation Agent',
        desc: 'Drafts written artifacts, visual briefs and optimized messaging.',
        icon: 'comm.edit',
        type: AgentType.orchestrator,
        x: -290,
        y: 10,
      ),
      // Research leaves
      mk(
        id: webResearchId,
        parentId: researchId,
        name: 'Web Research',
        desc: 'Live web search, citation verification and source triangulation.',
        icon: 'research.web',
        type: AgentType.specialized,
        x: -360,
        y: -290,
      ),
      mk(
        id: academicId,
        parentId: researchId,
        name: 'Academic Search',
        desc: 'Indexes peer-reviewed papers, preprints and technical literature.',
        icon: 'research.book',
        type: AgentType.specialized,
        x: -210,
        y: -330,
      ),
      mk(
        id: extractionId,
        parentId: researchId,
        name: 'Data Extraction',
        desc: 'Extracts structured tables and facts from unstructured documents.',
        icon: 'data.db',
        type: AgentType.specialized,
        x: -60,
        y: -290,
      ),
      // Analysis leaves
      mk(
        id: dataAnalysisId,
        parentId: analysisId,
        name: 'Data Analysis',
        desc: 'Statistical modeling, anomaly detection and metric aggregation.',
        icon: 'data.timeline',
        type: AgentType.specialized,
        x: 380,
        y: -250,
      ),
      mk(
        id: reportGenId,
        parentId: analysisId,
        name: 'Report Generator',
        desc: 'Builds executive briefs and reproducible markdown reports.',
        icon: 'data.report',
        type: AgentType.specialized,
        x: 420,
        y: -110,
      ),
      mk(
        id: insightId,
        parentId: analysisId,
        name: 'Insight Extractor',
        desc: 'Surfaces non-obvious patterns and decision recommendations.',
        icon: 'intel.insight',
        type: AgentType.specialized,
        x: 370,
        y: 20,
      ),
      // Memory leaves
      mk(
        id: knowledgeBaseId,
        parentId: memoryId,
        name: 'Knowledge Base',
        desc: 'Maintains indexed documents, references and citations.',
        icon: 'gen.folder',
        type: AgentType.specialized,
        x: 390,
        y: 140,
      ),
      mk(
        id: longTermMemId,
        parentId: memoryId,
        name: 'Long-term Memory',
        desc: 'Consolidates episodic history into persistent semantic facts.',
        icon: 'intel.brain',
        type: AgentType.specialized,
        x: 360,
        y: 280,
      ),
      mk(
        id: contextMgrId,
        parentId: memoryId,
        name: 'Context Manager',
        desc: 'Assembles minimal, high-signal context budgets per task.',
        icon: 'gen.cube',
        type: AgentType.specialized,
        x: 200,
        y: 330,
      ),
      // Execution leaves
      mk(
        id: taskRunnerId,
        parentId: executionId,
        name: 'Task Runner',
        desc: 'Runs deterministic command and tool pipelines with audit logs.',
        icon: 'auto.play',
        type: AgentType.specialized,
        x: -320,
        y: 260,
      ),
      mk(
        id: automationId,
        parentId: executionId,
        name: 'Automation',
        desc: 'Handles event-driven triggers and recurring schedules.',
        icon: 'auto.gear',
        type: AgentType.specialized,
        x: -190,
        y: 350,
      ),
      mk(
        id: integrationsId,
        parentId: executionId,
        name: 'Integrations',
        desc: 'Connects external webhooks, APIs and MCP bridges.',
        icon: 'auto.link',
        type: AgentType.specialized,
        x: -40,
        y: 320,
      ),
      // Creation leaves
      mk(
        id: contentWriterId,
        parentId: creationId,
        name: 'Content Writer',
        desc: 'Produces clear long-form documentation and articles.',
        icon: 'comm.write',
        type: AgentType.specialized,
        x: -450,
        y: -80,
      ),
      mk(
        id: mediaGenId,
        parentId: creationId,
        name: 'Media Generator',
        desc: 'Generates visual concepts, diagrams and design briefs.',
        icon: 'comm.media',
        type: AgentType.specialized,
        x: -470,
        y: 50,
      ),
      mk(
        id: copyOptId,
        parentId: creationId,
        name: 'Copy Optimizer',
        desc: 'Refines clarity, tone and precision across user-facing copy.',
        icon: 'gen.copy',
        type: AgentType.specialized,
        x: -420,
        y: 170,
      ),
    ];

    for (final a in all) {
      await _repo.saveAgent(a);
      await _repo.saveSoul(
        AgentSoul(
          agentId: a.id,
          purpose: a.description ?? '',
          personality: 'Helpful, clear, articulate, and thorough.',
          systemInstructions:
              'Answer naturally, clearly, and thoroughly—especially when asked to explain further. '
              'Use your available tools whenever they help fulfill the user\'s request.',
        ),
      );
      await _repo.saveBrain(
        AgentBrain(
          agentId: a.id,
          modelName: a.type.isOrchestrator ? 'gpt-4.1' : 'gpt-4.1-mini',
          reasoningMode: a.type.isOrchestrator ? 'Deep' : 'Fast',
        ),
      );
      await _repo.savePermissions(
        AgentPermissions(
          agentId: a.id,
          readKnowledge: true,
          executeTools: true,
          canDelegate: a.type.isOrchestrator,
          canCommunicate: true,
        ),
      );
    }

    // Sample resources for Research Agent so Inspector & Workspace feel alive.
    for (final (name, desc) in [
      ('Web Search', 'Query live web sources with domain filters'),
      ('Academic Search', 'Search arXiv, PubMed and Semantic Scholar'),
      ('Data Extraction', 'Parse structured schemas from pages and PDFs'),
    ]) {
      await _repo.saveTool(
        AgentTool(
          id: id(),
          agentId: researchId,
          name: name,
          description: desc,
          enabled: true,
          permissionLevel: 'Standard',
        ),
      );
    }
    for (final (name, endpoint, summary) in [
      ('Knowledge MCP', 'stdio://antic-knowledge-mcp', 'search_docs, read_note'),
      ('Web MCP', 'https://mcp.local/web', 'fetch_page, extract_citations'),
    ]) {
      await _repo.saveMcpServer(
        AgentMcpServer(
          id: id(),
          agentId: researchId,
          name: name,
          endpoint: endpoint,
          status: 'Connected',
          toolsSummary: summary,
        ),
      );
    }
    for (final (name, desc) in [
      ('Research', 'Multi-source verification and triangulation'),
      ('Analysis', 'Synthesize conflicting claims into evidence tables'),
      ('Synthesis', 'Produce concise executive summaries'),
    ]) {
      await _repo.saveSkill(
        AgentSkill(
          id: id(),
          agentId: researchId,
          name: name,
          description: desc,
          enabled: true,
        ),
      );
    }
    await _repo.saveMemory(
      AgentMemoryItem(
        id: id(),
        agentId: researchId,
        title: 'Primary source preference',
        content: 'Prefer official specifications and peer-reviewed papers over blogs.',
        category: 'Policy',
        createdAt: now.subtract(const Duration(hours: 6)),
      ),
    );
    await _repo.saveKnowledgeFile(
      AgentKnowledgeFile(
        id: id(),
        agentId: researchId,
        name: 'architecture-notes.md',
        sourceType: 'Markdown',
        sizeLabel: '42 KB',
        indexed: true,
      ),
    );
    final convId = id();
    await _repo.saveConversation(
      AgentConversation(
        id: convId,
        agentId: researchId,
        title: 'Initial workspace literature sweep',
        updatedAt: now.subtract(const Duration(hours: 2)),
      ),
    );
    await _repo.addMessage(
      AgentMessage(
        id: id(),
        conversationId: convId,
        role: 'user',
        content: 'Prepare a research plan for persistent agent memory architectures.',
        createdAt: now.subtract(const Duration(hours: 2, minutes: 5)),
      ),
    );
    await _repo.addMessage(
      AgentMessage(
        id: id(),
        conversationId: convId,
        role: 'agent',
        content:
            'Outline prepared: episodic logs, semantic distillation, vector + SQLite hybrid retrieval, and per-agent permission boundaries.',
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
    );

    // Sample agent-to-agent delegation conversation (from Personal Intelligence -> Research Agent)
    final delegatedConvId = id();
    await _repo.saveConversation(
      AgentConversation(
        id: delegatedConvId,
        agentId: researchId,
        title: 'Delegated: Competitive architecture brief',
        channel: ConversationChannel.agent,
        peerAgentId: rootId,
        updatedAt: now.subtract(const Duration(minutes: 45)),
      ),
    );
    await _repo.addMessage(
      AgentMessage(
        id: id(),
        conversationId: delegatedConvId,
        role: 'delegator',
        content:
            'From Personal Intelligence: Gather verified benchmarks on local SQLite + vector hybrid memory stores.',
        createdAt: now.subtract(const Duration(minutes: 48)),
      ),
    );
    await _repo.addMessage(
      AgentMessage(
        id: id(),
        conversationId: delegatedConvId,
        role: 'agent',
        content:
            'Completed initial sweep across 4 primary sources. Ready for Analysis Agent synthesis.',
        createdAt: now.subtract(const Duration(minutes: 45)),
      ),
    );

    // Cross-agent relationships (distinct from parent-child hierarchy!)
    final rels = [
      (researchId, analysisId, RelationshipType.communication, 'Shares evidence'),
      (analysisId, memoryId, RelationshipType.sharedResource, 'Shared Knowledge'),
      (researchId, memoryId, RelationshipType.dependency, 'Reads memory'),
      (analysisId, creationId, RelationshipType.delegation, 'Report briefs'),
      (creationId, executionId, RelationshipType.communication, 'Publish tasks'),
      (memoryId, executionId, RelationshipType.dependency, 'Context state'),
    ];
    for (final (src, dst, type, label) in rels) {
      await _repo.saveRelationship(
        AgentRelationship(
          id: id(),
          workspaceId: workspaceId,
          sourceAgentId: src,
          targetAgentId: dst,
          type: type,
          label: label,
          isSample: true,
        ),
      );
    }
  }
}
