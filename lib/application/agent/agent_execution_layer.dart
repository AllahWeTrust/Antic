import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../infrastructure/model/model_provider_gateway.dart';

/// Controlled execution contract for authorized agent tools.
/// Provider adapters never invoke tools directly — all calls pass through
/// [AgentExecutionLayer] for permission validation first.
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
            {'name': f.name, 'type': f.sourceType, 'size': f.sizeLabel},
        ]);

      default:
        throw Exception(
          'Tool "${call.name}" is registered on this agent but has no bound local handler.',
        );
    }
  }
}

class AgentExecutionTurnResult {
  const AgentExecutionTurnResult({
    required this.finalResponse,
    required this.timelineEvents,
    required this.executedToolNames,
    required this.iterations,
  });

  final AnticInteractionResponse finalResponse;
  final List<String> timelineEvents;
  final List<String> executedToolNames;
  final int iterations;
}

/// Orchestrates iterative agentic model interactions:
/// 1. Builds a provider-independent [AnticInteractionRequest] from the agent's
///    Soul, Memory, Tools, and model-native Reasoning configuration.
/// 2. Sends the request through [ModelProviderGateway].
/// 3. If the model requests tool calls, validates every call against the
///    agent's assigned enabled tools and [AgentPermissions], executes only
///    authorized calls, feeds [AnticToolResult]s back in the provider's native
///    protocol, and continues until a final response is produced.
class AgentExecutionLayer {
  const AgentExecutionLayer({
    required this.gateway,
    required this.toolExecutor,
    this.maxIterations = 6,
  });

  final ModelProviderGateway gateway;
  final AgentToolExecutor toolExecutor;
  final int maxIterations;

  Future<AgentExecutionTurnResult> runTurn({
    required AgentEntity agent,
    required WorkspaceModel model,
    required ProviderConnection provider,
    required AgentResourcesBundle resources,
    required List<AnticInteractionMessage> initialMessages,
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

    // Compose system instructions from structured Soul fields.
    final soul = resources.soul;
    final systemParts = <String>[
      if (soul.purpose.isNotEmpty) 'Purpose: ${soul.purpose}',
      if (soul.personality.isNotEmpty) 'Personality: ${soul.personality}',
      if (soul.systemInstructions.isNotEmpty) soul.systemInstructions,
      if (soul.behavioralPrinciples.isNotEmpty)
        'Behavioral Principles: ${soul.behavioralPrinciples}',
      if (soul.constraints.isNotEmpty) 'Constraints: ${soul.constraints}',
    ];

    // Include memory context only if permitted and retrieval is enabled.
    final memoryLines = <String>[
      if (resources.permissions.accessMemory &&
          resources.brain.memoryRetrievalMode != 'Disabled')
        for (final m in resources.memories.take(8)) '${m.title}: ${m.content}',
    ];

    // Expose only enabled tools when both agent permissions and brain allow it.
    final enabledTools =
        (resources.permissions.executeTools &&
            resources.brain.toolCallingEnabled)
        ? resources.tools
              .where((t) => t.enabled)
              .map(
                (t) => AnticToolDefinition(
                  name: t.name,
                  description: t.description.isEmpty
                      ? 'Agent tool ${t.name}'
                      : t.description,
                  requiresWrite:
                      t.permissionLevel.toLowerCase() == 'write' ||
                      t.permissionLevel.toLowerCase() == 'elevated' ||
                      t.name.startsWith('save_') ||
                      t.name.startsWith('write_'),
                  requiresDelete:
                      t.permissionLevel.toLowerCase() == 'delete' ||
                      t.name.startsWith('delete_'),
                ),
              )
              .toList(growable: false)
        : const <AnticToolDefinition>[];

    final toolIndex = {for (final t in enabledTools) t.name: t};
    final thread = <AnticInteractionMessage>[...initialMessages];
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
        temperature: resources.brain.temperature,
        topP: resources.brain.topP,
        maxTokens: resources.brain.maxTokens,
        stream: stream,
      );

      final res = await gateway.executeInteraction(
        request: req,
        provider: provider,
        templateOverride: templateOverride,
        onStreamEvent: onStreamEvent,
      );
      lastResponse = res;

      if (!res.hasToolCalls) {
        events.add(
          'Step $iteration completed (${res.text.length} chars, finish=${res.finishReason})',
        );
        return AgentExecutionTurnResult(
          finalResponse: res,
          timelineEvents: events,
          executedToolNames: executedTools,
          iterations: iteration,
        );
      }

      // Append assistant turn containing its normalized tool calls.
      thread.add(
        AnticInteractionMessage.agent(
          res.text,
          toolCalls: res.toolCalls,
          reasoningText: res.reasoningText.isEmpty ? null : res.reasoningText,
        ),
      );

      // Validate and execute each requested tool through controlled execution.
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

        try {
          events.add('Executing authorized tool: ${call.name}');
          final out = await toolExecutor.execute(
            agentId: agent.id,
            workspaceId: agent.workspaceId,
            call: call,
            resources: resources,
          );
          executedTools.add(call.name);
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
      iterations: iteration,
    );
  }
}
