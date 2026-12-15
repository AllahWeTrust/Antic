import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_types.dart';
import 'sample_agent_seeder.dart';

class AgentTemplateInfo {
  const AgentTemplateInfo({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.agentCount,
    required this.iconKey,
  });

  final String id;
  final String name;
  final String subtitle;
  final int agentCount;
  final String iconKey;
}

/// Curated starter templates users can choose from when initializing an empty
/// workspace.
abstract final class AgentTemplateCatalog {
  static const List<AgentTemplateInfo> all = [
    AgentTemplateInfo(
      id: 'personal_intelligence',
      name: 'Personal Intelligence',
      subtitle:
          'Full 21-agent flagship network: Research, Analysis, Memory, Execution & Creation.',
      agentCount: 21,
      iconKey: 'intel.spark',
    ),
    AgentTemplateInfo(
      id: 'software_studio',
      name: 'Software Engineering Studio',
      subtitle:
          'Tech Lead root coordinating Architect, Engineer, Code Reviewer, QA & DevOps.',
      agentCount: 6,
      iconKey: 'dev.code',
    ),
    AgentTemplateInfo(
      id: 'research_lab',
      name: 'Research & Knowledge Lab',
      subtitle:
          'Chief Researcher with Literature Scout, Fact Checker, Synthesis Writer & Librarian.',
      agentCount: 5,
      iconKey: 'research.target',
    ),
    AgentTemplateInfo(
      id: 'ops_marketing',
      name: 'Operations & Growth Hub',
      subtitle:
          'Operations Director coordinating Strategy, Content, Analytics & Automation.',
      agentCount: 5,
      iconKey: 'auto.bolt',
    ),
    AgentTemplateInfo(
      id: 'minimal_dual',
      name: 'Minimal Dual-Core',
      subtitle: 'Lightweight Root Orchestrator paired with Planner and Executor.',
      agentCount: 3,
      iconKey: 'intel.hub',
    ),
  ];

  static Future<void> applyTemplate(
    AgentRepository repo,
    String workspaceId,
    String templateId,
  ) async {
    if (templateId == 'personal_intelligence') {
      await SampleAgentSeeder(repo).seedIfEmpty(workspaceId);
      return;
    }

    final now = DateTime.now();
    const uuid = Uuid();
    String id() => uuid.v4();

    Future<String> add({
      String? parentId,
      required String name,
      required String desc,
      required String icon,
      required AgentType type,
      double? x,
      double? y,
    }) async {
      final aid = id();
      await repo.saveAgent(
        AgentEntity(
          id: aid,
          workspaceId: workspaceId,
          parentId: parentId,
          name: name,
          description: desc,
          iconKey: icon,
          type: type,
          status: AgentStatus.active,
          posX: x,
          posY: y,
          isSample: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repo.saveSoul(AgentSoul(agentId: aid, purpose: desc));
      await repo.saveBrain(
        AgentBrain(
          agentId: aid,
          provider: 'Local Runtime',
          modelName: 'Llama 3.3 8B (Local)',
          isLocalModel: true,
        ),
      );
      await repo.savePermissions(
        AgentPermissions(
          agentId: aid,
          canDelegate: type.isOrchestrator,
          canCommunicate: true,
        ),
      );
      return aid;
    }

    switch (templateId) {
      case 'software_studio':
        final root = await add(
          name: 'Tech Lead',
          desc: 'Root engineering orchestrator overseeing architecture and delivery.',
          icon: 'intel.hub',
          type: AgentType.rootOrchestrator,
          x: 0,
          y: 0,
        );
        final arch = await add(
          parentId: root,
          name: 'System Architect',
          desc: 'Designs schemas, module boundaries and technical specs.',
          icon: 'dev.api',
          type: AgentType.orchestrator,
          x: -220,
          y: -140,
        );
        final eng = await add(
          parentId: root,
          name: 'Core Engineer',
          desc: 'Implements features, refactors modules and fixes bugs.',
          icon: 'dev.code',
          type: AgentType.specialized,
          x: 220,
          y: -140,
        );
        final rev = await add(
          parentId: root,
          name: 'Code Reviewer',
          desc: 'Audits diffs for correctness, security and performance.',
          icon: 'sys.shield',
          type: AgentType.specialized,
          x: 240,
          y: 130,
        );
        final qa = await add(
          parentId: root,
          name: 'QA Engineer',
          desc: 'Writes unit, integration and UI regression tests.',
          icon: 'dev.bug',
          type: AgentType.specialized,
          x: -220,
          y: 140,
        );
        await add(
          parentId: root,
          name: 'DevOps Runner',
          desc: 'Manages builds, deployments and environment health.',
          icon: 'dev.terminal',
          type: AgentType.specialized,
          x: 0,
          y: 230,
        );
        await repo.saveRelationship(
          AgentRelationship(
            id: id(),
            workspaceId: workspaceId,
            sourceAgentId: arch,
            targetAgentId: eng,
            type: RelationshipType.delegation,
            label: 'Specs',
          ),
        );
        await repo.saveRelationship(
          AgentRelationship(
            id: id(),
            workspaceId: workspaceId,
            sourceAgentId: eng,
            targetAgentId: rev,
            type: RelationshipType.communication,
            label: 'PR Review',
          ),
        );
        await repo.saveRelationship(
          AgentRelationship(
            id: id(),
            workspaceId: workspaceId,
            sourceAgentId: rev,
            targetAgentId: qa,
            type: RelationshipType.dependency,
            label: 'Test Gate',
          ),
        );

      case 'research_lab':
        final root = await add(
          name: 'Chief Researcher',
          desc: 'Directs multi-source inquiries and synthesis pipelines.',
          icon: 'research.target',
          type: AgentType.rootOrchestrator,
          x: 0,
          y: 0,
        );
        final scout = await add(
          parentId: root,
          name: 'Literature Scout',
          desc: 'Finds primary papers, documentation and datasets.',
          icon: 'research.book',
          type: AgentType.specialized,
          x: -220,
          y: -130,
        );
        final verify = await add(
          parentId: root,
          name: 'Fact Checker',
          desc: 'Cross-checks citations and detects contradictions.',
          icon: 'research.search',
          type: AgentType.specialized,
          x: 220,
          y: -130,
        );
        final writer = await add(
          parentId: root,
          name: 'Synthesis Writer',
          desc: 'Compiles structured research briefs and summaries.',
          icon: 'comm.write',
          type: AgentType.specialized,
          x: 200,
          y: 160,
        );
        await add(
          parentId: root,
          name: 'Knowledge Librarian',
          desc: 'Curates persistent memory and indexed reference files.',
          icon: 'gen.folder',
          type: AgentType.specialized,
          x: -200,
          y: 160,
        );
        await repo.saveRelationship(
          AgentRelationship(
            id: id(),
            workspaceId: workspaceId,
            sourceAgentId: scout,
            targetAgentId: verify,
            type: RelationshipType.communication,
            label: 'Sources',
          ),
        );
        await repo.saveRelationship(
          AgentRelationship(
            id: id(),
            workspaceId: workspaceId,
            sourceAgentId: verify,
            targetAgentId: writer,
            type: RelationshipType.dependency,
            label: 'Verified Claims',
          ),
        );

      case 'ops_marketing':
        final root = await add(
          name: 'Operations Director',
          desc: 'Orchestrates campaigns, reporting and recurring automations.',
          icon: 'auto.bolt',
          type: AgentType.rootOrchestrator,
          x: 0,
          y: 0,
        );
        await add(
          parentId: root,
          name: 'Growth Strategist',
          desc: 'Plans experiments, funnels and positioning.',
          icon: 'intel.insight',
          type: AgentType.specialized,
          x: -220,
          y: -120,
        );
        await add(
          parentId: root,
          name: 'Content Producer',
          desc: 'Drafts posts, landing copy and visual briefs.',
          icon: 'comm.edit',
          type: AgentType.specialized,
          x: 220,
          y: -120,
        );
        await add(
          parentId: root,
          name: 'Analytics Monitor',
          desc: 'Tracks conversion metrics and anomalies.',
          icon: 'data.chart',
          type: AgentType.specialized,
          x: 200,
          y: 160,
        );
        await add(
          parentId: root,
          name: 'Automation Runner',
          desc: 'Executes scheduled workflows and external webhooks.',
          icon: 'auto.gear',
          type: AgentType.specialized,
          x: -200,
          y: 160,
        );

      case 'minimal_dual':
      default:
        final root = await add(
          name: 'Root Orchestrator',
          desc: 'Central coordinator routing goals to Planner and Executor.',
          icon: 'intel.spark',
          type: AgentType.rootOrchestrator,
          x: 0,
          y: 0,
        );
        final planner = await add(
          parentId: root,
          name: 'Planner',
          desc: 'Breaks down complex objectives into concrete steps.',
          icon: 'intel.brain',
          type: AgentType.specialized,
          x: -210,
          y: 120,
        );
        final executor = await add(
          parentId: root,
          name: 'Executor',
          desc: 'Carries out actions and reports verified outcomes.',
          icon: 'auto.play',
          type: AgentType.specialized,
          x: 210,
          y: 120,
        );
        await repo.saveRelationship(
          AgentRelationship(
            id: id(),
            workspaceId: workspaceId,
            sourceAgentId: planner,
            targetAgentId: executor,
            type: RelationshipType.delegation,
            label: 'Action Plan',
          ),
        );
    }
  }
}
