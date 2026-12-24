import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/playground/playground_tools.dart';
import '../../infrastructure/agent/mcp_client_service.dart';
import '../../infrastructure/model/model_provider_gateway.dart';
import '../../infrastructure/playground/playground_tool_executor.dart';
import '../chat/antic_platform_tools.dart';
import '../chat/historical_conversation_engine.dart';
import '../chat/runtime_prompt_builder.dart';

/// Controlled execution contract for authorized agent tools.
/// Provider adapters never invoke tools directly — all calls pass through
/// [AgentExecutionLayer] for schema & permission validation first.
abstract interface class AgentToolExecutor {
  Future<String> execute({
    required String agentId,
    required String workspaceId,
    required AnticToolCall call,
    required AgentResourcesBundle resources,
  });
}

/// Default safe built-in tool executor backed by the agent's own persisted
/// [AgentRepository] scope (no unrestricted filesystem or shell access).
class BuiltinAgentToolExecutor implements AgentToolExecutor {
  const BuiltinAgentToolExecutor(this._repo);

  final AgentRepository _repo;
  static const _uuid = Uuid();

  @override
  Future<String> execute({
    required String agentId,
    required String workspaceId,
    required AnticToolCall call,
    required AgentResourcesBundle resources,
  }) async {
    switch (call.name) {
      case 'read_agent_memory':
        final q = (call.arguments['query']?.toString() ?? '').toLowerCase();
        final matches = resources.memories.where((m) {
          if (q.isEmpty) return true;
          return m.title.toLowerCase().contains(q) ||
              m.content.toLowerCase().contains(q);
        });
        return jsonEncode([
          for (final m in matches.take(20))
            {
              'title': m.title,
              'tier': m.tier.wireName,
              'content': m.content,
            },
        ]);

      case 'save_agent_memory':
        final title = call.arguments['title']?.toString().trim() ?? '';
        final content = call.arguments['content']?.toString().trim() ?? '';
        if (title.isEmpty || content.isEmpty) {
          throw Exception('save_agent_memory requires "title" and "content".');
        }
        await _repo.saveMemory(
          AgentMemoryItem(
            id: _uuid.v4(),
            agentId: agentId,
            title: title,
            content: content,
            category: 'Tool',
            tier: MemoryTier.shortTerm,
            source: 'Agent Tool',
            createdAt: DateTime.now(),
          ),
        );
        return jsonEncode({'saved': true, 'title': title});

      case 'list_knowledge_files':
        return jsonEncode([
          for (final f in resources.knowledgeFiles)
            {
              'name': f.name,
              'type': f.sourceType,
              'size': f.sizeLabel,
              'indexed': f.indexed,
            },
        ]);

      default:
        throw Exception(
          'Tool "${call.name}" is registered on this agent but has no bound local handler.',
        );
    }
  }
}

/// Explains why a specific memory record was selected for a model request.
class RetrievedMemoryTrace {
  const RetrievedMemoryTrace({
    required this.memory,
    required this.reason,
    required this.score,
  });

  final AgentMemoryItem memory;
  final String reason;
  final double score;
}

class AgentExecutionTurnResult {
  const AgentExecutionTurnResult({
    required this.finalResponse,
    required this.timelineEvents,
    required this.executedToolNames,
    required this.retrievedMemories,
    required this.loadedSkillNames,
    required this.retrievedKnowledgeNames,
    required this.iterations,
    this.toolRecords = const [],
  });

  final AnticInteractionResponse finalResponse;
  final List<String> timelineEvents;
  final List<String> executedToolNames;
  final List<RetrievedMemoryTrace> retrievedMemories;
  final List<String> loadedSkillNames;
  final List<String> retrievedKnowledgeNames;
  final int iterations;
  final List<PlaygroundToolExecutionRecord> toolRecords;
}

/// Orchestrates real end-to-end agentic model interactions where EVERY
/// configured section (Soul, Brain, Memory, Skills, Knowledge, Tools,
/// Permissions, Fallback Model) has a concrete runtime effect.
/// Lightweight runtime classification of incoming user requests used by
/// Adaptive planning and Automatic task decomposition.
enum AgentTaskComplexity { simple, complex }

class AgentExecutionLayer {
  const AgentExecutionLayer({
    required this.gateway,
    required this.toolExecutor,
    this.repo,
    this.maxIterations = 18,
  });

  final ModelProviderGateway gateway;
  final AgentToolExecutor toolExecutor;
  final AgentRepository? repo;
  final int maxIterations;

  /// Relevance + recency memory retrieval respecting [mode] and a char budget.
  static List<RetrievedMemoryTrace> selectMemories({
    required List<AgentMemoryItem> all,
    required String queryText,
    required String mode,
    int maxItems = 6,
    int maxChars = 2400,
  }) {
    if (all.isEmpty || mode == 'Disabled') return const [];
    final tokens = _tokenize(queryText);

    final scored = <RetrievedMemoryTrace>[];
    for (var i = 0; i < all.length; i++) {
      final m = all[i];
      if (mode == 'Explicit Only' && m.source != 'Explicit') continue;

      final memTokens = _tokenize('${m.title} ${m.content}');
      final overlap = tokens.isEmpty
          ? 0
          : tokens.where((t) => memTokens.contains(t)).length;
      final recency = 1.0 / (1.0 + i * 0.25);
      final tierBoost = switch (m.tier) {
        MemoryTier.working => 0.4,
        MemoryTier.shortTerm => 0.2,
        MemoryTier.longTerm => 0.0,
      };

      final double score;
      final String reason;
      if (mode == 'Recent Only') {
        score = recency + tierBoost;
        reason = 'Recent (${m.tier.label})';
      } else if (mode == 'Relevant Only') {
        if (overlap == 0 && tokens.isNotEmpty) continue;
        score = overlap.toDouble() + tierBoost;
        reason = 'Keyword match ($overlap term${overlap == 1 ? '' : 's'})';
      } else {
        // Hybrid (Recent + Relevant) or Explicit Only
        score = overlap * 1.5 + recency + tierBoost;
        reason = overlap > 0
            ? 'Hybrid match ($overlap term${overlap == 1 ? '' : 's'} + ${m.tier.label})'
            : 'Recent ${m.tier.label} context';
      }
      scored.add(RetrievedMemoryTrace(memory: m, reason: reason, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    final out = <RetrievedMemoryTrace>[];
    var usedChars = 0;
    for (final s in scored) {
      if (out.length >= maxItems) break;
      final len = s.memory.title.length + s.memory.content.length;
      if (usedChars + len > maxChars && out.isNotEmpty) continue;
      usedChars += len;
      out.add(s);
    }
    return out;
  }

  /// Selects indexed knowledge snippets matching [queryText] within char budget.
  static List<AgentKnowledgeFile> selectKnowledge({
    required List<AgentKnowledgeFile> files,
    required String queryText,
    int maxFiles = 3,
    int maxCharsPerFile = 1200,
  }) {
    final indexed = files
        .where((f) => f.indexed && f.contentExcerpt.trim().isNotEmpty)
        .toList(growable: false);
    if (indexed.isEmpty) return const [];
    final tokens = _tokenize(queryText);
    final scored = <(AgentKnowledgeFile, int)>[];
    for (final f in indexed) {
      final fTokens = _tokenize('${f.name} ${f.contentExcerpt}');
      final overlap = tokens.where((t) => fTokens.contains(t)).length;
      scored.add((f, overlap));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored
        .take(maxFiles)
        .map(
          (e) => AgentKnowledgeFile(
            id: e.$1.id,
            agentId: e.$1.agentId,
            name: e.$1.name,
            sourceType: e.$1.sourceType,
            sizeLabel: e.$1.sizeLabel,
            indexed: true,
            filePath: e.$1.filePath,
            contentExcerpt: e.$1.contentExcerpt.length > maxCharsPerFile
                ? '${e.$1.contentExcerpt.substring(0, maxCharsPerFile)}…'
                : e.$1.contentExcerpt,
          ),
        )
        .toList(growable: false);
  }

  static Set<String> _tokenize(String text) => text
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9_]+'))
      .where((w) => w.length >= 3)
      .toSet();

  /// Classifies a prompt as [AgentTaskComplexity.simple] or
  /// [AgentTaskComplexity.complex] so Adaptive planning & Automatic
  /// decomposition only activate when a request genuinely benefits from them.
  static AgentTaskComplexity assessTaskComplexity(String prompt) {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty) return AgentTaskComplexity.simple;
    final lower = trimmed.toLowerCase();
    final words = trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final hasMultiLineList = RegExp(r'(^|\n)\s*([-*]|\d+[.)])\s+').hasMatch(trimmed);
    final hasMultiStepCue = RegExp(
      r'\b(step[\s-]by[\s-]step|plan|architect|design|refactor|migrate|implement|compare|audit|investigate|analyze|debug|orchestrate|delegate|workflow|pipeline|roadmap|multi-step)\b',
    ).hasMatch(lower);
    final multiPartCues = RegExp(
      r'\b(and then|after that|first\b.*\bthen\b|finally|also\b.*\band\b)\b',
    ).hasMatch(lower);
    final sentenceCount = trimmed
        .split(RegExp(r'[.!?]+'))
        .where((s) => s.trim().isNotEmpty)
        .length;
    if (hasMultiLineList ||
        multiPartCues ||
        words >= 28 ||
        (hasMultiStepCue && words >= 6) ||
        sentenceCount >= 3) {
      return AgentTaskComplexity.complex;
    }
    return AgentTaskComplexity.simple;
  }

  /// Normalizes both current and legacy delegation strategy labels to one of:
  /// `'Disabled'`, `'Ask before delegating'`, or `'Automatic'`.
  static String normalizeDelegationMode(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'disabled':
      case 'manual':
      case 'off':
        return 'Disabled';
      case 'automatic':
      case 'auto-delegate':
      case 'auto':
        return 'Automatic';
      default:
        return 'Ask before delegating';
    }
  }

  /// Returns whether a tool exception looks transient/recoverable (timeout,
  /// network hiccup, temporary busy/rate-limit) vs permanent (permission,
  /// schema, missing file, invalid argument).
  static bool isRecoverableToolError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('permission denied') ||
        msg.contains('schema error') ||
        msg.contains('missing required') ||
        msg.contains('unknown child agent') ||
        msg.contains('delegation is disabled') ||
        msg.contains('denied by user') ||
        msg.contains('not found')) {
      return false;
    }
    return msg.contains('timeout') ||
        msg.contains('timed out') ||
        msg.contains('temporar') ||
        msg.contains('transient') ||
        msg.contains('rate limit') ||
        msg.contains('429') ||
        msg.contains('503') ||
        msg.contains('connection reset') ||
        msg.contains('busy') ||
        msg.contains('try again');
  }

  /// Shapes the message history according to `brain.contextManagement` while
  /// preserving the initial user goal and respecting a character budget.
  static List<AnticInteractionMessage> applyContextPolicy(
    List<AnticInteractionMessage> messages,
    String contextPolicy, {
    int maxCharsBudget = 24000,
    int? maxContextTokens,
  }) {
    // Derive char budget (~3.5 chars/token, using ~70% of model context window
    // so system prompt + tools + reply have headroom) when maxContextTokens is
    // provided, instead of cutting off prematurely at a small fixed message count.
    final effectiveBudget = maxContextTokens != null && maxContextTokens > 0
        ? (maxContextTokens * 2.4).round().clamp(16000, 400000)
        : maxCharsBudget;
    final totalChars = messages.fold<int>(
      0,
      (sum, m) => sum + m.plainText.length,
    );
    if (contextPolicy == 'Full thread' && totalChars <= effectiveBudget * 2) {
      return messages;
    }
    if (totalChars <= effectiveBudget &&
        (maxContextTokens != null || messages.length <= 12)) {
      return messages;
    }

    if (contextPolicy == 'Summary + recent' || contextPolicy == 'Adaptive') {
      final keepRecent = messages.length > 8 ? 8 : messages.length;
      final splitAt = messages.length - keepRecent;
      final earlier = messages.sublist(0, splitAt);
      final recent = messages.sublist(splitAt);
      if (earlier.isEmpty) return recent;

      // Preserve key highlights from earlier messages so important facts/goals
      // are never silently dropped.
      final firstUser = earlier
          .where((m) => m.role == AnticMessageRole.human)
          .firstOrNull;
      final highlights = <String>[];
      if (firstUser != null && firstUser.plainText.trim().isNotEmpty) {
        final goal = firstUser.plainText.trim();
        highlights.add(
          'Initial goal: ${goal.length > 220 ? '${goal.substring(0, 220)}…' : goal}',
        );
      }
      for (final m in earlier.skip(firstUser != null ? 1 : 0).take(6)) {
        final t = m.plainText.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (t.isEmpty) continue;
        final roleLabel = m.role == AnticMessageRole.human ? 'User' : 'Agent';
        highlights.add(
          '- $roleLabel: ${t.length > 120 ? '${t.substring(0, 120)}…' : t}',
        );
      }
      final summaryText =
          '[Earlier conversation summary (${earlier.length} messages condensed by $contextPolicy policy):\n'
          '${highlights.join('\n')}]';
      return [
        AnticInteractionMessage.human(summaryText),
        ...recent,
      ];
    }

    // Sliding window: preserve first user message + most recent 11 messages.
    if (messages.length <= 12) return messages;
    final first = messages.first;
    final tail = messages.sublist(messages.length - 11);
    return [first, ...tail];
  }

  static String? _validateToolArguments(
    Map<String, dynamic> schema,
    Map<String, dynamic> args,
  ) {
    final requiredFields = schema['required'];
    if (requiredFields is List) {
      for (final f in requiredFields) {
        final key = f.toString();
        if (!args.containsKey(key) ||
            args[key] == null ||
            args[key].toString().trim().isEmpty) {
          return 'Missing required tool parameter "$key".';
        }
      }
    }
    return null;
  }

  Future<AgentExecutionTurnResult> runTurn({
    required AgentEntity agent,
    required WorkspaceModel model,
    required ProviderConnection provider,
    required AgentResourcesBundle resources,
    required List<AnticInteractionMessage> initialMessages,
    WorkspaceModel? fallbackModel,
    ProviderConnection? fallbackProvider,
    AnticReasoningConfig? reasoning,
    ProviderRequestTemplateKind? templateOverride,
    bool stream = false,
    ExecutionType executionType = ExecutionType.humanChat,
    McpClientService? mcpClient,
    void Function(AnticStreamEvent event)? onStreamEvent,
    void Function(List<PlaygroundToolExecutionRecord> records)?
        onToolTimelineUpdate,
    Future<List<String>> Function()? drainSteeredMessages,
    CancelToken? cancelToken,
    PlaygroundToolExecutor? computerExecutor,
    PlaygroundToolPermissionPolicy? computerPolicy,
    ToolApprovalCallback? onComputerApprovalRequired,
    AnticPlatformToolBridge? platformBridge,
    String? workspaceRootPath,
    String? userName,
    String? workspaceName,
    List<AgentEntity> childAgents = const [],
    List<AgentEntity> workspaceAgents = const [],
    Future<String> Function({
      required String toAgentId,
      required String prompt,
    })? onDelegateToChild,
    Future<bool> Function({
      required AgentEntity targetAgent,
      required String task,
    })? onDelegationApprovalRequired,
  }) async {
    final events = <String>[];
    final executedTools = <String>[];

    switch (executionType) {
      case ExecutionType.humanChat ||
          ExecutionType.modelInvocation ||
          ExecutionType.toolCall ||
          ExecutionType.mcpCall:
        if (!resources.permissions.allowManualExecution) {
          throw Exception(
            'Execution blocked by Permissions: "Manual execution (Chat)" is disabled for ${agent.name}.',
          );
        }
      case ExecutionType.scheduled:
        if (!resources.permissions.allowScheduledExecution) {
          throw Exception(
            'Execution blocked by Permissions: "Scheduled execution" is disabled for ${agent.name}.',
          );
        }
      case ExecutionType.event:
        if (!resources.permissions.allowEventExecution) {
          throw Exception(
            'Execution blocked by Permissions: "Event-driven execution" is disabled for ${agent.name}.',
          );
        }
      case ExecutionType.agentDelegation:
        if (!resources.permissions.allowInboundInvocation) {
          throw Exception(
            'Execution blocked by Permissions: "Inbound invocation" is disabled for ${agent.name}.',
          );
        }
    }

    final latestPrompt = initialMessages.isNotEmpty
        ? initialMessages.last.plainText
        : '';

    // 1. Soul + Brain adaptive execution directives
    final soul = resources.soul;
    final brain = resources.brain;
    final autonomy = const {'Assistive', 'Adaptive', 'Autonomous'}
            .contains(brain.autonomyLevel)
        ? brain.autonomyLevel
        : 'Adaptive';
    final delegationMode = normalizeDelegationMode(brain.delegationStrategy);
    final taskComplexity = assessTaskComplexity(latestPrompt);
    final usePlanning = brain.planningBehavior == 'Outline-first' ||
        brain.planningBehavior == 'Step-by-step' ||
        (brain.planningBehavior == 'Adaptive' &&
            taskComplexity == AgentTaskComplexity.complex);
    final useDecomposition = brain.taskDecomposition == 'Subtask list' ||
        brain.taskDecomposition == 'Recursive' ||
        (brain.taskDecomposition == 'Automatic' &&
            taskComplexity == AgentTaskComplexity.complex);
    final effectiveMaxIterations = autonomy == 'Assistive'
        ? (maxIterations > 3 ? 3 : maxIterations)
        : maxIterations;

    events.add(
      'Brain policy: autonomy=$autonomy, delegation=$delegationMode, '
      'complexity=${taskComplexity.name}, planning=${usePlanning ? brain.planningBehavior : 'direct'}, '
      'decomposition=${useDecomposition ? brain.taskDecomposition : 'none'}',
    );

    final computerPrompt = computerExecutor != null
        ? AnticRuntimePromptBuilder.agenticComputerPrompt(
            workspaceRootPath: workspaceRootPath ?? '',
            isModelPlayground: false,
          )
        : '';
    const richAndInteractivePrompt =
        AnticRuntimePromptBuilder.richAndInteractivePrompt;

    final brainDirectives = <String>[
      switch (autonomy) {
        'Assistive' =>
          'Autonomy: Assistive — answer questions directly, propose a plan before making state-changing edits or delegating, and wait for user confirmation on multi-step side effects.',
        'Autonomous' =>
          'Autonomy: Autonomous — pursue the user\'s goal end-to-end using authorized tools and sub-agents without unnecessary back-and-forth.',
        _ =>
          'Autonomy: Adaptive — handle straightforward requests directly, use tools autonomously for read/analysis tasks, and confirm high-impact changes when appropriate.',
      },
      if (usePlanning)
        'Planning (${brain.planningBehavior}): This task benefits from structured planning—briefly outline your approach before executing.',
      if (useDecomposition)
        'Task Decomposition (${brain.taskDecomposition}): Break this complex task into clear, manageable subtasks and work through them systematically.',
      if (brain.decisionStrategy != 'Adaptive' &&
          brain.decisionStrategy.isNotEmpty)
        'Decision Strategy: ${brain.decisionStrategy}.',
      if (brain.responseStyle != 'Match Soul' &&
          brain.responseStyle.isNotEmpty)
        'Response Style: ${brain.responseStyle}.',
    ];

    final canDelegateByPolicy = resources.permissions.canDelegate &&
        delegationMode != 'Disabled' &&
        childAgents.isNotEmpty &&
        onDelegateToChild != null;

    final userWsHeader = AnticRuntimePromptBuilder.userWorkspaceContext(
      userName: userName,
      workspaceName: workspaceName,
    );
    final platformContext = AnticRuntimePromptBuilder.anticPlatformContext(
      workspaceName: workspaceName,
      workspaceRootPath: workspaceRootPath,
      isAgentStudio: true,
    );
    final p = resources.permissions;
    final liveConfigSummary =
        'Your Live ANTIC Configuration Snapshot:\n'
        '- Assigned Model: ${model.name} (${model.modelIdentifier}) via ${provider.name}'
        '${fallbackModel != null ? ' | Fallback: ${fallbackModel.name}' : ''}\n'
        '- Brain: autonomy=$autonomy, delegation=$delegationMode, planning=${brain.planningBehavior}, '
        'decomposition=${brain.taskDecomposition}, context=${brain.contextManagement}, errorHandling=${brain.errorHandling}\n'
        '- Memory: retrieval=${brain.memoryRetrievalMode}, retention=${brain.memoryRetentionPolicy}, stored=${resources.memories.length}\n'
        '- Capabilities: skills=${resources.skills.where((s) => s.enabled).length}, '
        'knowledge=${resources.knowledgeFiles.length}, '
        'customTools=${resources.tools.where((t) => t.enabled).length}, '
        'mcpServers=${resources.mcpServers.length}, '
        'childAgents=${childAgents.length}\n'
        '- Effective Permissions: readKnowledge=${p.readKnowledge}, accessMemory=${p.accessMemory}, '
        'executeTools=${p.executeTools}, allowToolWrite=${p.allowToolWrite}, allowToolDelete=${p.allowToolDelete}, '
        'writeWorkspaceFiles=${p.writeWorkspaceFiles}, canDelegate=${p.canDelegate}, '
        'allowExternalNetwork=${p.allowExternalNetwork}, allowScheduled=${p.allowScheduledExecution}, allowEvent=${p.allowEventExecution}';

    final systemParts = <String>[
      'You are "${agent.name}" (${agent.type.label}), an AI agent inside ANTIC.',
      if (userWsHeader.isNotEmpty) userWsHeader,
      platformContext,
      liveConfigSummary,
      if (soul.purpose.isNotEmpty) 'Purpose: ${soul.purpose}',
      if (soul.personality.isNotEmpty) 'Personality: ${soul.personality}',
      if (soul.systemInstructions.isNotEmpty) soul.systemInstructions,
      if (soul.behavioralPrinciples.isNotEmpty)
        'Behavioral Principles: ${soul.behavioralPrinciples}',
      if (soul.constraints.isNotEmpty) 'Constraints: ${soul.constraints}',
      brainDirectives.join('\n'),
      if (computerPrompt.isNotEmpty) computerPrompt,
      if (canDelegateByPolicy)
        'Subordinate Specialist Agents Available (delegation mode: $delegationMode). '
            'CRITICAL ORCHESTRATOR RULE: You have specialized child agents under you. '
            'Whenever a user request matches or overlaps ANY subordinate agent\'s specialty (for example, research/web research, coding, auditing, etc.), '
            'you MUST call `delegate_to_agent(agent_id=..., task=...)` FIRST EVEN IF the user never says "delegate" and never mentions the child agent\'s name! '
            'Do NOT answer specialist tasks directly from memory when a matching subordinate exists — delegate to them, wait for their result, and synthesize their answer:\n'
            '${childAgents.map((c) => '- id="${c.id}" | name="${c.name}" | role="${c.type.label}"${(c.description ?? '').trim().isNotEmpty ? ' | specialty="${c.description!.trim()}"' : ''}').join('\n')}',
      richAndInteractivePrompt,
    ];

    // 2. Enabled Skills loaded into execution context
    final activeSkills = resources.skills
        .where((s) => s.enabled)
        .toList(growable: false);
    if (activeSkills.isNotEmpty) {
      final skillBlock = activeSkills
          .map(
            (s) =>
                '### Skill: ${s.name} (v${s.version})\n'
                '${s.description.isNotEmpty ? '${s.description}\n' : ''}'
                '${s.instructions.isNotEmpty ? s.instructions : 'Active skill enabled.'}',
          )
          .join('\n\n');
      systemParts.add('Active Skills:\n$skillBlock');
      events.add(
        'Loaded ${activeSkills.length} skill(s): ${activeSkills.map((s) => s.name).join(', ')}',
      );
    }

    // 3. Indexed Knowledge retrieval (only when readKnowledge is permitted)
    final retrievedKnowledge = resources.permissions.readKnowledge
        ? selectKnowledge(
            files: resources.knowledgeFiles,
            queryText: latestPrompt,
          )
        : const <AgentKnowledgeFile>[];
    if (retrievedKnowledge.isNotEmpty) {
      final kBlock = retrievedKnowledge
          .map((k) => '[${k.name}]\n${k.contentExcerpt}')
          .join('\n\n');
      systemParts.add('Retrieved Agent Knowledge:\n$kBlock');
      events.add(
        'Retrieved ${retrievedKnowledge.length} knowledge source(s): ${retrievedKnowledge.map((k) => k.name).join(', ')}',
      );
    }

    // 4. Memory retrieval (only when accessMemory is permitted)
    final retrievedMemories = resources.permissions.accessMemory
        ? selectMemories(
            all: resources.memories,
            queryText: latestPrompt,
            mode: brain.memoryRetrievalMode,
          )
        : const <RetrievedMemoryTrace>[];
    if (retrievedMemories.isNotEmpty) {
      events.add(
        'Retrieved ${retrievedMemories.length} memory record(s) via ${brain.memoryRetrievalMode}: '
        '${retrievedMemories.map((m) => '${m.memory.title} (${m.reason})').join('; ')}',
      );
    }
    final memoryLines = [
      for (final m in retrievedMemories)
        '[${m.memory.tier.label}] ${m.memory.title}: ${m.memory.content}',
    ];

    // 5. Enabled Tools with real parsed JSON input schemas
    // Merge agent-specific tools + built-in computer tools (Agentic by default).
    // IMPORTANT: Strictly isolate Agent Studio from Model Playground chats by
    // disabling PlaygroundToolExecutor's conversation recall (`allowConversationRecall: false`).
    // Agent Studio provides its own agent-scoped `search_conversations` /
    // `get_conversation_messages` backed exclusively by this agent's chats.
    final baseComputerPolicy = computerPolicy ??
        PlaygroundToolPermissionPolicy(
          allowFilesystemRead: true,
          allowFilesystemWrite: resources.permissions.writeWorkspaceFiles ||
              resources.permissions.allowToolWrite,
          allowFilesystemDelete: resources.permissions.allowToolDelete,
          allowOutsideWorkspaceAccess: true,
          requireApprovalForOutsideWorkspace: true,
          allowTerminal: true,
          allowDevTools: true,
          allowConversationRecall: false,
          allowWebSearch: resources.permissions.allowExternalNetwork,
        );
    final effectiveComputerPolicy = baseComputerPolicy.copyWith(
      allowConversationRecall: false,
    );
    final agentToolDefs = (resources.permissions.executeTools &&
            brain.toolCallingEnabled)
        ? resources.tools
            .where((t) => t.enabled)
            .map((t) {
              Map<String, dynamic> schema = const {
                'type': 'object',
                'properties': {},
              };
              try {
                final decoded = jsonDecode(t.inputSchemaJson);
                if (decoded is Map<String, dynamic>) schema = decoded;
              } catch (_) {}
              return AnticToolDefinition(
                name: t.name,
                description: t.description.isEmpty
                    ? 'Agent tool ${t.name}'
                    : t.description,
                parametersSchema: schema,
                requiresWrite:
                    t.permissionLevel.toLowerCase() == 'write' ||
                    t.permissionLevel.toLowerCase() == 'elevated' ||
                    t.name.startsWith('save_') ||
                    t.name.startsWith('write_'),
                requiresDelete:
                    t.permissionLevel.toLowerCase() == 'delete' ||
                    t.name.startsWith('delete_'),
              );
            })
            .toList(growable: false)
        : const <AnticToolDefinition>[];

    final computerToolDefs = (computerExecutor != null &&
            resources.permissions.executeTools &&
            brain.toolCallingEnabled)
        ? computerExecutor.availableTools(effectiveComputerPolicy)
        : const <AnticToolDefinition>[];
    final agentToolNames = {for (final t in agentToolDefs) t.name};
    final computerToolNames = <String>{};
    final enabledTools = <AnticToolDefinition>[...agentToolDefs];
    for (final ct in computerToolDefs) {
      if (!agentToolNames.contains(ct.name)) {
        enabledTools.add(ct);
        computerToolNames.add(ct.name);
      }
    }
    final reservedBuiltinToolNames = <String>{
      'search_conversations',
      'search_messages',
      'get_conversation_messages',
      'analyze_conversation_history',
      'inspect_self_config',
      'list_workspace_agents',
      'delegate_to_agent',
      ...AnticPlatformToolBridge.toolNames,
    };
    final toolsAllowed =
        resources.permissions.executeTools && brain.toolCallingEnabled;
    final mcpToolTargets = <String, (AgentMcpServer server, String rawName)>{};
    if (toolsAllowed) {
      for (final srv in resources.mcpServers) {
        if (srv.status != 'connected' || srv.discoveredToolsJson.trim().isEmpty) {
          continue;
        }
        try {
          final decoded = jsonDecode(srv.discoveredToolsJson);
          if (decoded is! List) continue;
          for (final item in decoded.whereType<Map<String, dynamic>>()) {
            final rawName = item['name']?.toString().trim() ?? '';
            if (rawName.isEmpty) continue;
            var wireName = agentToolNames.contains(rawName) ||
                    computerToolNames.contains(rawName) ||
                    reservedBuiltinToolNames.contains(rawName) ||
                    mcpToolTargets.containsKey(rawName)
                ? 'mcp_${srv.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '')}_$rawName'
                : rawName;
            if (wireName.length > 64) {
              wireName = wireName.substring(0, 64);
            }
            final rawSchema = item['inputSchema'];
            final schema = rawSchema is Map<String, dynamic>
                ? rawSchema
                : const <String, dynamic>{'type': 'object', 'properties': {}};
            enabledTools.add(
              AnticToolDefinition(
                name: wireName,
                description:
                    item['description']?.toString().trim().isNotEmpty == true
                    ? '${item['description']} (MCP: ${srv.name})'
                    : 'MCP tool $rawName from ${srv.name}',
                parametersSchema: schema,
              ),
            );
            mcpToolTargets[wireName] = (srv, rawName);
          }
        } catch (_) {}
      }
    }
    if (toolsAllowed &&
        repo != null &&
        resources.permissions.accessMemory &&
        !agentToolNames.contains('search_conversations')) {
      enabledTools.add(
        const AnticToolDefinition(
          name: 'search_conversations',
          description:
              'Chronologically list or search THIS agent\'s own past conversations (paginated, supports oldest_first and date range, returns coverage metadata).',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'query': {
                'type': 'string',
                'description': 'Optional keyword filter (empty lists all conversations).',
              },
              'oldest_first': {
                'type': 'boolean',
                'description': 'If true, returns conversations starting from the very first conversation chronologically.',
              },
              'offset': {'type': 'integer', 'description': 'Pagination offset (default 0).'},
              'limit': {'type': 'integer', 'description': 'Page size (default 20, max 100).'},
              'date_from': {'type': 'string', 'description': 'Optional ISO-8601 start date.'},
              'date_to': {'type': 'string', 'description': 'Optional ISO-8601 end date.'},
            },
          },
        ),
      );
    }
    if (toolsAllowed &&
        repo != null &&
        resources.permissions.accessMemory &&
        !agentToolNames.contains('search_messages')) {
      enabledTools.add(
        const AnticToolDefinition(
          name: 'search_messages',
          description:
              'Full-text and semantic search across ALL historical messages of THIS agent (paginated, supports chronological order and date filters).',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'query': {'type': 'string', 'description': 'Search query or topic.'},
              'chronological': {'type': 'boolean', 'description': 'Sort hits oldest-to-newest.'},
              'offset': {'type': 'integer', 'description': 'Pagination offset (default 0).'},
              'limit': {'type': 'integer', 'description': 'Page size (default 20, max 100).'},
              'date_from': {'type': 'string', 'description': 'Optional ISO-8601 start date.'},
              'date_to': {'type': 'string', 'description': 'Optional ISO-8601 end date.'},
            },
            'required': ['query'],
          },
        ),
      );
    }
    if (toolsAllowed &&
        repo != null &&
        resources.permissions.accessMemory &&
        !agentToolNames.contains('get_conversation_messages')) {
      enabledTools.add(
        const AnticToolDefinition(
          name: 'get_conversation_messages',
          description:
              'Paginated retrieval of original messages from one of THIS agent\'s conversations by conversation_id.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'conversation_id': {
                'type': 'string',
                'description': 'ID of a conversation returned by search_conversations.',
              },
              'offset': {'type': 'integer', 'description': 'Message offset (default 0).'},
              'limit': {'type': 'integer', 'description': 'Max messages per page (default 50, max 200).'},
            },
            'required': ['conversation_id'],
          },
        ),
      );
    }
    if (toolsAllowed &&
        repo != null &&
        resources.permissions.accessMemory &&
        !agentToolNames.contains('analyze_conversation_history')) {
      enabledTools.add(
        const AnticToolDefinition(
          name: 'analyze_conversation_history',
          description:
              'Dedicated Historical Analysis Mode: processes 100% of THIS agent\'s available conversations chronologically in batches and returns exact coverage stats, date range, recurring themes, projects, confirmed decisions with conversation/message IDs, unresolved problems, priority evolution, and missing historical gaps.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'include_archived': {'type': 'boolean', 'description': 'Include archived chats (default true).'},
            },
          },
        ),
      );
    }
    if (toolsAllowed && platformBridge != null) {
      for (final pt in AnticPlatformToolBridge.toolDefinitions()) {
        if (!agentToolNames.contains(pt.name) &&
            !computerToolNames.contains(pt.name)) {
          enabledTools.add(pt);
        }
      }
    }
    if (toolsAllowed && !agentToolNames.contains('inspect_self_config')) {
      enabledTools.add(
        const AnticToolDefinition(
          name: 'inspect_self_config',
          description:
              'Read-only inspection of this agent\'s live ANTIC configuration (Soul, Brain, Models, Memory, Skills, Tools, MCP, Knowledge, Permissions).',
          parametersSchema: {'type': 'object', 'properties': {}},
        ),
      );
    }
    if (toolsAllowed && !agentToolNames.contains('list_workspace_agents')) {
      enabledTools.add(
        const AnticToolDefinition(
          name: 'list_workspace_agents',
          description:
              'Read-only listing of all agents in the current ANTIC workspace (id, name, role, parentId, status, description).',
          parametersSchema: {'type': 'object', 'properties': {}},
        ),
      );
    }
    if (toolsAllowed &&
        canDelegateByPolicy &&
        !agentToolNames.contains('delegate_to_agent')) {
      final rosterSummary = childAgents
          .map(
            (c) =>
                '${c.name} (id=${c.id}${(c.description ?? '').trim().isNotEmpty ? ', specialty=${c.description!.trim()}' : ''})',
          )
          .join('; ');
      enabledTools.add(
        AnticToolDefinition(
          name: 'delegate_to_agent',
          description:
              'Hand off a subtask to a specialized subordinate agent and return its response. '
              'Use this autonomously whenever a request falls within a subordinate agent\'s specialty (even without the user saying "delegate" or naming the agent). '
              'Available subordinates: $rosterSummary.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'to_agent_id': {
                'type': 'string',
                'description':
                    'Exact id (or name) of the target child agent from the available child agents list.',
              },
              'task': {
                'type': 'string',
                'description': 'Clear instructions or question for the child agent.',
              },
            },
            'required': ['to_agent_id', 'task'],
          },
        ),
      );
    }

    final toolIndex = {for (final t in enabledTools) t.name: t};
    final toolEntities = {for (final t in resources.tools) t.name: t};

    // 6. Apply Context Management policy
    final thread = <AnticInteractionMessage>[
      ...applyContextPolicy(initialMessages, brain.contextManagement),
    ];

    var iteration = 0;
    var emptyContinuationRetries = 0;
    AnticInteractionResponse? lastResponse;
    final toolTimeline = <PlaygroundToolExecutionRecord>[];
    final accumulatedReasoning = StringBuffer();

    while (iteration < effectiveMaxIterations) {
      iteration++;
      final stepStartedAt = DateTime.now();
      events.add(
        'Step $iteration: Invoking ${model.modelIdentifier} via ${provider.name}',
      );

      final req = AnticInteractionRequest(
        modelIdentifier: model.modelIdentifier,
        systemInstructions: systemParts.join('\n\n'),
        memoryContext: memoryLines,
        messages: List.unmodifiable(thread),
        tools: enabledTools,
        reasoning: reasoning ?? const AnticReasoningConfig(),
        temperature: brain.temperature,
        topP: brain.topP,
        maxTokens: brain.maxTokens,
        stream: stream,
      );

      AnticInteractionResponse res;
      var emittedStreamOutput = false;
      void trackedStreamEvent(AnticStreamEvent ev) {
        if ((ev.type == AnticStreamEventType.textDelta ||
                ev.type == AnticStreamEventType.reasoningDelta) &&
            ev.text.isNotEmpty) {
          emittedStreamOutput = true;
        }
        onStreamEvent?.call(ev);
      }

      try {
        res = await gateway.executeInteraction(
          request: req,
          provider: provider,
          templateOverride: templateOverride,
          cancelToken: cancelToken,
          onStreamEvent: onStreamEvent != null ? trackedStreamEvent : null,
        );
      } catch (e) {
        if (cancelToken?.isCancelled == true || emittedStreamOutput) rethrow;
        final allowRetry = brain.errorHandling == 'Retry once' ||
            brain.errorHandling == 'Retry + Fallback';
        final allowFallback = (brain.errorHandling == 'Fallback model' ||
                brain.errorHandling == 'Retry + Fallback') &&
            fallbackModel != null &&
            fallbackProvider != null;
        if (allowRetry) {
          events.add('Primary call failed; retrying once per Brain policy…');
          try {
            res = await gateway.executeInteraction(
              request: req,
              provider: provider,
              templateOverride: templateOverride,
              cancelToken: cancelToken,
              onStreamEvent: onStreamEvent,
            );
          } catch (retryErr) {
            if (cancelToken?.isCancelled == true) rethrow;
            if (allowFallback) {
              events.add(
                'Retry failed; switching to fallback model ${fallbackModel.modelIdentifier}…',
              );
              res = await gateway.executeInteraction(
                request: AnticInteractionRequest(
                  modelIdentifier: fallbackModel.modelIdentifier,
                  systemInstructions: req.systemInstructions,
                  memoryContext: req.memoryContext,
                  messages: req.messages,
                  tools: req.tools,
                  reasoning: req.reasoning,
                  temperature: req.temperature,
                  topP: req.topP,
                  maxTokens: req.maxTokens,
                  stream: req.stream,
                ),
                provider: fallbackProvider,
                cancelToken: cancelToken,
                onStreamEvent: onStreamEvent,
              );
            } else {
              rethrow;
            }
          }
        } else if (allowFallback) {
          events.add(
            'Primary call failed; switching to fallback model ${fallbackModel.modelIdentifier}…',
          );
          res = await gateway.executeInteraction(
            request: AnticInteractionRequest(
              modelIdentifier: fallbackModel.modelIdentifier,
              systemInstructions: req.systemInstructions,
              memoryContext: req.memoryContext,
              messages: req.messages,
              tools: req.tools,
              reasoning: req.reasoning,
              temperature: req.temperature,
              topP: req.topP,
              maxTokens: req.maxTokens,
              stream: req.stream,
            ),
            provider: fallbackProvider,
            cancelToken: cancelToken,
            onStreamEvent: onStreamEvent,
          );
        } else {
          rethrow;
        }
      }
      lastResponse = res;
      if (res.reasoningText.trim().isNotEmpty) {
        if (accumulatedReasoning.isNotEmpty) {
          accumulatedReasoning.write('\n\n');
        }
        accumulatedReasoning.write(res.reasoningText.trim());
      }

      if (!res.hasToolCalls) {
        final steered = drainSteeredMessages != null
            ? await drainSteeredMessages()
            : const <String>[];
        if (steered.isNotEmpty && cancelToken?.isCancelled != true) {
          if (res.text.trim().isNotEmpty || res.reasoningText.trim().isNotEmpty) {
            thread.add(
              AnticInteractionMessage.agent(
                res.text,
                reasoningText:
                    res.reasoningText.isEmpty ? null : res.reasoningText,
              ),
            );
          }
          for (final msg in steered) {
            thread.add(AnticInteractionMessage.human(msg));
          }
          events.add(
            'Steered mid-turn after step $iteration (${steered.length} message(s)); continuing…',
          );
          continue;
        }
        // Guard against local reasoning models exhausting output tokens inside
        // <think> right after update_plan / a tool call and returning 0 visible
        // chars with unfinished work.
        if (res.text.trim().isEmpty &&
            executedTools.isNotEmpty &&
            emptyContinuationRetries < 2 &&
            cancelToken?.isCancelled != true) {
          emptyContinuationRetries++;
          thread.add(
            AnticInteractionMessage.human(
              'You ended the previous step with an empty response while your plan/task is still incomplete. '
              'Do not repeat a long thought block — call the required tools directly now, then reply concisely when finished.',
            ),
          );
          events.add(
            'Step $iteration returned empty output after tool call; nudging continuation ($emptyContinuationRetries/2)…',
          );
          continue;
        }
        events.add(
          'Step $iteration completed (${res.text.length} chars, finish=${res.finishReason})',
        );
        // When earlier thinking phases were already recorded chronologically
        // in `toolTimeline` (`_thinking_phase`), keep ONLY this final step's
        // reasoning on `finalResponse` so each phase renders separately in
        // exact chronological order (never duplicated in one merged block).
        final hasChronologicalPhases =
            toolTimeline.any((r) => r.toolName == '_thinking_phase');
        final fullReasoning = accumulatedReasoning.toString().trim();
        final mergedRes = !hasChronologicalPhases &&
                fullReasoning.isNotEmpty &&
                fullReasoning != res.reasoningText.trim()
            ? AnticInteractionResponse(
                text: res.text,
                reasoningText: fullReasoning,
                toolCalls: res.toolCalls,
                finishReason: res.finishReason,
                usage: res.usage,
                rawProviderMetadata: res.rawProviderMetadata,
              )
            : res;
        return AgentExecutionTurnResult(
          finalResponse: mergedRes,
          timelineEvents: events,
          executedToolNames: executedTools,
          retrievedMemories: retrievedMemories,
          loadedSkillNames: activeSkills.map((s) => s.name).toList(),
          retrievedKnowledgeNames:
              retrievedKnowledge.map((k) => k.name).toList(),
          iterations: iteration,
          toolRecords: List.unmodifiable(toolTimeline),
        );
      }

      // Commit this step's reasoning as its own chronological thinking phase
      // right before the tools it invoked, then reset the live reasoning
      // buffer so the next step starts cleanly below these tool results.
      final stepThought = res.reasoningText.trim();
      if (stepThought.isNotEmpty) {
        final stepMs = DateTime.now().difference(stepStartedAt).inMilliseconds;
        final stepSecs = (stepMs / 1000).round().clamp(1, 86400);
        toolTimeline.add(
          PlaygroundToolExecutionRecord(
            id: 'think-$iteration-${stepStartedAt.millisecondsSinceEpoch}',
            toolName: '_thinking_phase',
            arguments: {'step': iteration, 'elapsedSeconds': stepSecs},
            status: ToolExecutionStatus.completed,
            output: stepThought,
            durationMs: stepMs,
            timestamp: stepStartedAt,
          ),
        );
        onToolTimelineUpdate?.call(List.unmodifiable(toolTimeline));
      }
      onStreamEvent?.call(
        const AnticStreamEvent(type: AnticStreamEventType.reasoningReset),
      );

      thread.add(
        AnticInteractionMessage.agent(
          res.text,
          toolCalls: res.toolCalls,
          reasoningText: res.reasoningText.isEmpty ? null : res.reasoningText,
        ),
      );

      for (final call in res.toolCalls) {
        final def = toolIndex[call.name];
        if (!resources.permissions.executeTools || def == null) {
          final reason =
              'Permission denied: tool "${call.name}" is not assigned or enabled on ${agent.name}.';
          events.add('Blocked tool call: ${call.name}');
          thread.add(
            AnticInteractionMessage.toolResult(
              AnticToolResult(
                toolCallId: call.id,
                toolName: call.name,
                output: reason,
                isError: true,
              ),
            ),
          );
          continue;
        }
        if (def.requiresWrite && !resources.permissions.allowToolWrite) {
          final reason =
              'Permission denied: write tool "${call.name}" requires "Permit write tool operations".';
          events.add('Blocked write tool: ${call.name}');
          thread.add(
            AnticInteractionMessage.toolResult(
              AnticToolResult(
                toolCallId: call.id,
                toolName: call.name,
                output: reason,
                isError: true,
              ),
            ),
          );
          continue;
        }
        if (def.requiresDelete && !resources.permissions.allowToolDelete) {
          final reason =
              'Permission denied: delete tool "${call.name}" requires "Permit destructive / delete operations".';
          events.add('Blocked delete tool: ${call.name}');
          thread.add(
            AnticInteractionMessage.toolResult(
              AnticToolResult(
                toolCallId: call.id,
                toolName: call.name,
                output: reason,
                isError: true,
              ),
            ),
          );
          continue;
        }

        // Validate input schema before execution
        final schemaErr = _validateToolArguments(
          def.parametersSchema,
          call.arguments,
        );
        if (schemaErr != null) {
          events.add('Schema validation failed for ${call.name}: $schemaErr');
          thread.add(
            AnticInteractionMessage.toolResult(
              AnticToolResult(
                toolCallId: call.id,
                toolName: call.name,
                output: 'Schema error: $schemaErr',
                isError: true,
              ),
            ),
          );
          continue;
        }

        final toolSw = Stopwatch()..start();
        final recIdx = toolTimeline.length;
        final recStartedAt = DateTime.now();
        toolTimeline.add(
          PlaygroundToolExecutionRecord(
            id: call.id,
            toolName: call.name,
            arguments: call.arguments,
            status: ToolExecutionStatus.running,
            timestamp: recStartedAt,
          ),
        );
        onToolTimelineUpdate?.call(List.unmodifiable(toolTimeline));

        AnticChangeDiff? capturedDiff;
        try {
          events.add('Executing authorized tool: ${call.name}');
          Future<String> invokeToolOnce() async {
            if ((call.name == 'search_conversations' ||
                    call.name == 'search_messages' ||
                    call.name == 'get_conversation_messages' ||
                    call.name == 'analyze_conversation_history') &&
                repo != null) {
              // Build agent-isolated historical index on demand from Drift.
              final records = <HistoricalConversationRecord>[];
              for (final c in resources.conversations) {
                final msgs = await repo!.listMessages(c.id);
                records.add(
                  HistoricalConversationRecord(
                    id: c.id,
                    title: c.title,
                    createdAt: msgs.isNotEmpty
                        ? msgs.first.createdAt
                        : c.updatedAt,
                    updatedAt: c.updatedAt,
                    channel: c.channel.name,
                    messages: [
                      for (final m in msgs)
                        HistoricalMessageRecord(
                          id: m.id,
                          conversationId: m.conversationId,
                          role: m.role,
                          content: m.content,
                          createdAt: m.createdAt,
                        ),
                    ],
                  ),
                );
              }
              final histEngine = HistoricalConversationEngine()..sync(records);
              DateTime? parseDate(Object? v) =>
                  v == null ? null : DateTime.tryParse(v.toString());

              if (call.name == 'search_conversations') {
                return jsonEncode(
                  histEngine.listConversations(
                    query: call.arguments['query']?.toString() ?? '',
                    oldestFirst: call.arguments['oldest_first'] == true,
                    offset: (call.arguments['offset'] as num?)?.toInt() ?? 0,
                    limit: (call.arguments['limit'] as num?)?.toInt() ?? 20,
                    dateFrom: parseDate(call.arguments['date_from']),
                    dateTo: parseDate(call.arguments['date_to']),
                  ),
                );
              } else if (call.name == 'search_messages') {
                return jsonEncode(
                  histEngine.searchMessages(
                    query: call.arguments['query']?.toString() ?? '',
                    chronological: call.arguments['chronological'] == true,
                    offset: (call.arguments['offset'] as num?)?.toInt() ?? 0,
                    limit: (call.arguments['limit'] as num?)?.toInt() ?? 20,
                    dateFrom: parseDate(call.arguments['date_from']),
                    dateTo: parseDate(call.arguments['date_to']),
                  ),
                );
              } else if (call.name == 'get_conversation_messages') {
                final cid =
                    call.arguments['conversation_id']?.toString().trim() ?? '';
                if (!resources.conversations.any((c) => c.id == cid)) {
                  throw Exception(
                    'Conversation "$cid" does not belong to ${agent.name}.',
                  );
                }
                return jsonEncode(
                  histEngine.getConversationMessages(
                    conversationId: cid,
                    offset: (call.arguments['offset'] as num?)?.toInt() ?? 0,
                    limit: (call.arguments['limit'] as num?)?.toInt() ?? 50,
                  ),
                );
              } else {
                final analysis = histEngine.analyzeFullHistory(
                  includeArchived: call.arguments['include_archived'] != false,
                );
                return jsonEncode(analysis.toJson());
              }
            } else if (platformBridge != null &&
                AnticPlatformToolBridge.handles(call.name)) {
              final isDel = AnticPlatformToolBridge.isDeleteCall(call);
              final isWr = AnticPlatformToolBridge.isWriteCall(call);
              if (isDel) {
                if (onComputerApprovalRequired != null) {
                  final approved = await onComputerApprovalRequired(
                    ToolApprovalRequest(
                      id: call.id,
                      toolName: call.name,
                      summary:
                          'Destructive ANTIC configuration change requires approval',
                      detail: '${call.name}(${jsonEncode(call.arguments)})',
                      riskLevel: ToolRiskLevel.destructive,
                    ),
                  );
                  if (!approved) {
                    throw Exception('Action denied by user approval policy.');
                  }
                } else if (!resources.permissions.allowToolDelete) {
                  throw Exception(
                    'Permission denied: destructive ANTIC action "${call.name}" requires "Permit destructive / delete operations".',
                  );
                }
              } else if (isWr && !resources.permissions.allowToolWrite) {
                if (onComputerApprovalRequired != null) {
                  final approved = await onComputerApprovalRequired(
                    ToolApprovalRequest(
                      id: call.id,
                      toolName: call.name,
                      summary: 'Approve ANTIC configuration update?',
                      detail: '${call.name}(${jsonEncode(call.arguments)})',
                      riskLevel: ToolRiskLevel.medium,
                    ),
                  );
                  if (!approved) {
                    throw Exception('Configuration update denied by user.');
                  }
                } else {
                  throw Exception(
                    'Permission denied: ANTIC configuration write "${call.name}" requires "Permit write tool operations".',
                  );
                }
              }
              final res = await platformBridge.executeWithDiff(call);
              capturedDiff = res.diff;
              return res.output;
            } else if (call.name == 'inspect_self_config') {
              return jsonEncode({
                'agent': {
                  'id': agent.id,
                  'name': agent.name,
                  'role': agent.type.label,
                  'parentId': agent.parentId,
                  'description': agent.description,
                },
                'model': {
                  'primary': model.name,
                  'identifier': model.modelIdentifier,
                  'provider': provider.name,
                  'fallback': fallbackModel?.name,
                  'temperature': brain.temperature,
                  'topP': brain.topP,
                  'maxTokens': brain.maxTokens,
                  'reasoningMode': brain.reasoningMode,
                },
                'brain': {
                  'autonomy': autonomy,
                  'delegation': delegationMode,
                  'planning': brain.planningBehavior,
                  'decomposition': brain.taskDecomposition,
                  'contextManagement': brain.contextManagement,
                  'decisionStrategy': brain.decisionStrategy,
                  'errorHandling': brain.errorHandling,
                  'responseStyle': brain.responseStyle,
                },
                'permissions': {
                  'readKnowledge': p.readKnowledge,
                  'accessMemory': p.accessMemory,
                  'executeTools': p.executeTools,
                  'allowToolWrite': p.allowToolWrite,
                  'allowToolDelete': p.allowToolDelete,
                  'writeWorkspaceFiles': p.writeWorkspaceFiles,
                  'canDelegate': p.canDelegate,
                  'canCommunicate': p.canCommunicate,
                  'allowExternalNetwork': p.allowExternalNetwork,
                  'allowManualExecution': p.allowManualExecution,
                  'allowScheduledExecution': p.allowScheduledExecution,
                  'allowEventExecution': p.allowEventExecution,
                },
                'counts': {
                  'memories': resources.memories.length,
                  'skills': activeSkills.length,
                  'knowledgeFiles': resources.knowledgeFiles.length,
                  'customTools': resources.tools.length,
                  'mcpServers': resources.mcpServers.length,
                  'childAgents': childAgents.length,
                },
              });
            } else if (call.name == 'list_workspace_agents') {
              final all = workspaceAgents.isNotEmpty
                  ? workspaceAgents
                  : [agent, ...childAgents];
              return jsonEncode([
                for (final a in all)
                  {
                    'id': a.id,
                    'name': a.name,
                    'role': a.type.label,
                    'parentId': a.parentId,
                    'status': a.status.name,
                    'description': a.description ?? '',
                    'isSelf': a.id == agent.id,
                  },
              ]);
            } else if (call.name == 'delegate_to_agent') {
              if (!canDelegateByPolicy) {
                throw Exception(
                  'Delegation is disabled by Brain/Permissions policy.',
                );
              }
              final rawTarget =
                  call.arguments['to_agent_id']?.toString().trim() ?? '';
              final task = call.arguments['task']?.toString().trim() ?? '';
              final target = childAgents
                  .where(
                    (c) =>
                        c.id == rawTarget ||
                        c.name.toLowerCase() == rawTarget.toLowerCase(),
                  )
                  .firstOrNull;
              if (target == null) {
                throw Exception(
                  'Unknown child agent "$rawTarget". Available: ${childAgents.map((c) => '${c.name} (${c.id})').join(', ')}',
                );
              }
              final needsApproval = delegationMode == 'Ask before delegating' ||
                  autonomy == 'Assistive';
              if (needsApproval) {
                bool approved = false;
                if (onDelegationApprovalRequired != null) {
                  approved = await onDelegationApprovalRequired(
                    targetAgent: target,
                    task: task,
                  );
                } else if (onComputerApprovalRequired != null) {
                  approved = await onComputerApprovalRequired(
                    ToolApprovalRequest(
                      id: call.id,
                      toolName: 'delegate_to_agent',
                      summary: 'Delegate task to ${target.name}?',
                      detail: task,
                      riskLevel: ToolRiskLevel.low,
                    ),
                  );
                }
                if (!approved) {
                  throw Exception(
                    'Delegation to "${target.name}" was denied by user approval policy.',
                  );
                }
              }
              events.add('Delegating to ${target.name} ($delegationMode)');
              return onDelegateToChild(toAgentId: target.id, prompt: task);
            } else if (computerExecutor != null &&
                computerToolNames.contains(call.name)) {
              final record = await computerExecutor.executeCall(
                call: call,
                policy: effectiveComputerPolicy,
                onApprovalRequired: onComputerApprovalRequired,
                cancelToken: cancelToken,
              );
              capturedDiff = record.diff;
              if (record.status == ToolExecutionStatus.failed ||
                  record.status == ToolExecutionStatus.denied) {
                throw Exception(record.output);
              }
              return record.output;
            } else if (mcpToolTargets.containsKey(call.name)) {
              final target = mcpToolTargets[call.name]!;
              final client = mcpClient ?? McpClientService(Dio());
              return client.callTool(
                server: target.$1,
                toolName: target.$2,
                arguments: call.arguments,
              );
            } else {
              return toolExecutor.execute(
                agentId: agent.id,
                workspaceId: agent.workspaceId,
                call: call,
                resources: resources,
              );
            }
          }

          String out;
          try {
            out = await invokeToolOnce();
          } catch (firstErr) {
            if (cancelToken?.isCancelled == true) rethrow;
            final allowToolRetry = brain.errorHandling == 'Retry + Fallback' ||
                brain.errorHandling == 'Retry once';
            if (allowToolRetry && isRecoverableToolError(firstErr)) {
              events.add(
                'Recoverable tool failure on "${call.name}"; retrying once…',
              );
              out = await invokeToolOnce();
            } else {
              rethrow;
            }
          }
          toolSw.stop();
          toolTimeline[recIdx] = toolTimeline[recIdx].copyWith(
            output: out,
            status: ToolExecutionStatus.completed,
            durationMs: toolSw.elapsedMilliseconds,
            diff: capturedDiff,
          );
          onToolTimelineUpdate?.call(List.unmodifiable(toolTimeline));
          executedTools.add(call.name);
          final ent = toolEntities[call.name];
          if (repo != null && ent != null) {
            await repo!.saveTool(
              ent.copyWith(
                lastResult: () => out.length > 240 ? '${out.substring(0, 240)}…' : out,
              ),
            );
          }
          thread.add(
            AnticInteractionMessage.toolResult(
              AnticToolResult(
                toolCallId: call.id,
                toolName: call.name,
                output: out,
              ),
            ),
          );
        } catch (e) {
          toolSw.stop();
          final errMsg = e.toString().replaceFirst('Exception: ', '');
          toolTimeline[recIdx] = toolTimeline[recIdx].copyWith(
            output: errMsg,
            status: errMsg.toLowerCase().contains('denied')
                ? ToolExecutionStatus.denied
                : ToolExecutionStatus.failed,
            durationMs: toolSw.elapsedMilliseconds,
          );
          onToolTimelineUpdate?.call(List.unmodifiable(toolTimeline));
          events.add('Tool "${call.name}" failed: $errMsg');
          thread.add(
            AnticInteractionMessage.toolResult(
              AnticToolResult(
                toolCallId: call.id,
                toolName: call.name,
                output: 'Tool error: $errMsg',
                isError: true,
              ),
            ),
          );
        }
      }

      if (drainSteeredMessages != null && cancelToken?.isCancelled != true) {
        final steeredAfterTools = await drainSteeredMessages();
        if (steeredAfterTools.isNotEmpty) {
          for (final msg in steeredAfterTools) {
            thread.add(AnticInteractionMessage.human(msg));
          }
          events.add(
            'Steered mid-turn after tools in step $iteration (${steeredAfterTools.length} message(s))',
          );
        }
      }
    }

    // If the tool loop hit effectiveMaxIterations while still emitting tool
    // calls (leaving lastResponse.text empty with only reasoning), run one
    // final synthesis turn with tools disabled so the user ALWAYS receives a
    // complete final answer instead of a truncated thought-only bubble.
    if (lastResponse != null &&
        (lastResponse.text.trim().isEmpty || lastResponse.hasToolCalls) &&
        cancelToken?.isCancelled != true) {
      events.add(
        'Reached maxIterations ($effectiveMaxIterations); running final synthesis turn without tools…',
      );
      thread.add(
        AnticInteractionMessage.human(
          'You have gathered enough tool results. Stop calling tools and now write your complete final answer for the user.',
        ),
      );
      try {
        final finalSynth = await gateway.executeInteraction(
          request: AnticInteractionRequest(
            modelIdentifier: model.modelIdentifier,
            systemInstructions: systemParts.join('\n\n'),
            memoryContext: memoryLines,
            messages: List.unmodifiable(thread),
            tools: const [],
            reasoning: reasoning ?? const AnticReasoningConfig(),
            temperature: brain.temperature,
            topP: brain.topP,
            maxTokens: brain.maxTokens,
            stream: stream,
          ),
          provider: provider,
          templateOverride: templateOverride,
          cancelToken: cancelToken,
          onStreamEvent: onStreamEvent,
        );
        if (finalSynth.text.trim().isNotEmpty) {
          lastResponse = finalSynth;
          iteration++;
        }
      } catch (e) {
        events.add('Final synthesis turn failed: $e');
      }
    }

    return AgentExecutionTurnResult(
      finalResponse: lastResponse ?? const AnticInteractionResponse(),
      timelineEvents: [...events, 'Completed after $iteration step(s)'],
      executedToolNames: executedTools,
      retrievedMemories: retrievedMemories,
      loadedSkillNames: activeSkills.map((s) => s.name).toList(),
      retrievedKnowledgeNames:
          retrievedKnowledge.map((k) => k.name).toList(),
      iterations: iteration,
      toolRecords: List.unmodifiable(toolTimeline),
    );
  }
}
