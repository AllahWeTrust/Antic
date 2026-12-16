import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../infrastructure/model/model_provider_gateway.dart';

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
  });

  final AnticInteractionResponse finalResponse;
  final List<String> timelineEvents;
  final List<String> executedToolNames;
  final List<RetrievedMemoryTrace> retrievedMemories;
  final List<String> loadedSkillNames;
  final List<String> retrievedKnowledgeNames;
  final int iterations;
}

/// Orchestrates real end-to-end agentic model interactions where EVERY
/// configured section (Soul, Brain, Memory, Skills, Knowledge, Tools,
/// Permissions, Fallback Model) has a concrete runtime effect.
class AgentExecutionLayer {
  const AgentExecutionLayer({
    required this.gateway,
    required this.toolExecutor,
    this.repo,
    this.maxIterations = 6,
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

  /// Shapes the message history according to `brain.contextManagement`.
  static List<AnticInteractionMessage> applyContextPolicy(
    List<AnticInteractionMessage> messages,
    String contextPolicy,
  ) {
    if (contextPolicy == 'Full thread' || messages.length <= 12) {
      return messages;
    }
    if (contextPolicy == 'Summary + recent') {
      final recent = messages.sublist(messages.length - 8);
      final earlierCount = messages.length - 8;
      return [
        AnticInteractionMessage.human(
          '[Earlier context: $earlierCount prior messages condensed by Summary + recent policy]',
        ),
        ...recent,
      ];
    }
    // Sliding window (last 12 messages)
    return messages.sublist(messages.length - 12);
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
    void Function(AnticStreamEvent event)? onStreamEvent,
  }) async {
    final events = <String>[];
    final executedTools = <String>[];

    if (!resources.permissions.allowManualExecution) {
      throw Exception(
        'Execution blocked by Permissions: "Manual execution (Chat)" is disabled for ${agent.name}.',
      );
    }

    final latestPrompt = initialMessages.isNotEmpty
        ? initialMessages.last.plainText
        : '';

    // 1. Soul + Brain execution directives (every Brain setting affects execution)
    final soul = resources.soul;
    final brain = resources.brain;
    final systemParts = <String>[
      if (soul.purpose.isNotEmpty) 'Purpose: ${soul.purpose}',
      if (soul.personality.isNotEmpty) 'Personality: ${soul.personality}',
      if (soul.systemInstructions.isNotEmpty) soul.systemInstructions,
      if (soul.behavioralPrinciples.isNotEmpty)
        'Behavioral Principles: ${soul.behavioralPrinciples}',
      if (soul.constraints.isNotEmpty) 'Constraints: ${soul.constraints}',
      'Execution Policies: '
          'Planning=${brain.planningBehavior}; '
          'Decomposition=${brain.taskDecomposition}; '
          'Delegation=${brain.delegationStrategy}; '
          'Decision=${brain.decisionStrategy}; '
          'ResponseStyle=${brain.responseStyle}.',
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
    final enabledTools =
        (resources.permissions.executeTools && brain.toolCallingEnabled)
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

    final toolIndex = {for (final t in enabledTools) t.name: t};
    final toolEntities = {for (final t in resources.tools) t.name: t};

    // 6. Apply Context Management policy
    final thread = <AnticInteractionMessage>[
      ...applyContextPolicy(initialMessages, brain.contextManagement),
    ];

    var iteration = 0;
    AnticInteractionResponse? lastResponse;

    while (iteration < maxIterations) {
      iteration++;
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
      try {
        res = await gateway.executeInteraction(
          request: req,
          provider: provider,
          templateOverride: templateOverride,
          onStreamEvent: onStreamEvent,
        );
      } catch (e) {
        if (brain.errorHandling == 'Retry once') {
          events.add('Primary call failed; retrying once per Brain policy…');
          res = await gateway.executeInteraction(
            request: req,
            provider: provider,
            templateOverride: templateOverride,
            onStreamEvent: onStreamEvent,
          );
        } else if (brain.errorHandling == 'Fallback model' &&
            fallbackModel != null &&
            fallbackProvider != null) {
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
            onStreamEvent: onStreamEvent,
          );
        } else {
          rethrow;
        }
      }
      lastResponse = res;

      if (!res.hasToolCalls) {
        events.add(
          'Step $iteration completed (${res.text.length} chars, finish=${res.finishReason})',
        );
        return AgentExecutionTurnResult(
          finalResponse: res,
          timelineEvents: events,
          executedToolNames: executedTools,
          retrievedMemories: retrievedMemories,
          loadedSkillNames: activeSkills.map((s) => s.name).toList(),
          retrievedKnowledgeNames:
              retrievedKnowledge.map((k) => k.name).toList(),
          iterations: iteration,
        );
      }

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

        try {
          events.add('Executing authorized tool: ${call.name}');
          final out = await toolExecutor.execute(
            agentId: agent.id,
            workspaceId: agent.workspaceId,
            call: call,
            resources: resources,
          );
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
          final errMsg = e.toString().replaceFirst('Exception: ', '');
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
    }

    return AgentExecutionTurnResult(
      finalResponse: lastResponse ?? const AnticInteractionResponse(),
      timelineEvents: [...events, 'Stopped after maxIterations ($maxIterations)'],
      executedToolNames: executedTools,
      retrievedMemories: retrievedMemories,
      loadedSkillNames: activeSkills.map((s) => s.name).toList(),
      retrievedKnowledgeNames:
          retrievedKnowledge.map((k) => k.name).toList(),
      iterations: iteration,
    );
  }
}
