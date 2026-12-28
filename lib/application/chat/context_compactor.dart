import 'dart:math' as math;

import '../../domain/model/interaction_contract.dart';

/// Result of running [AnticContextCompactor.compact] on a conversation thread.
class ContextCompactionResult {
  const ContextCompactionResult({
    required this.messages,
    required this.wasCompacted,
    required this.originalMessageCount,
    required this.compactedMessageCount,
    required this.originalChars,
    required this.compactedChars,
    required this.budgetChars,
  });

  final List<AnticInteractionMessage> messages;
  final bool wasCompacted;
  final int originalMessageCount;
  final int compactedMessageCount;
  final int originalChars;
  final int compactedChars;
  final int budgetChars;

  String get humanSummary {
    String fmtKb(int chars) => chars >= 1000
        ? '${(chars / 1000).toStringAsFixed(1)}k'
        : '$chars';
    return '$originalMessageCount → $compactedMessageCount messages '
        '(${fmtKb(originalChars)} → ${fmtKb(compactedChars)} chars)';
  }
}

/// Shared, deterministic, zero-extra-LLM-call context compactor used across
/// Agent Studio (`AgentExecutionLayer`), Model Playground Agentic Mode
/// (`PlaygroundAgenticRunner`), and Model Playground Raw Mode.
///
/// Guarantees that low-end / small-context models (e.g. 2048–4096 token windows)
/// never crash out of context — compacting long histories, oversized tool
/// outputs, huge pasted prompts, and verbose system prompts while preserving
/// the initial goal, recent turns, latest user request, and strict
/// `tool_call` <-> `tool_result` pair integrity.
class AnticContextCompactor {
  const AnticContextCompactor._();

  /// Detects real context-length / KV-cache overflow errors returned by
  /// Ollama, OpenAI, Anthropic, Gemini, vLLM, and llama.cpp.
  static bool isContextOverflowError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('context length') ||
        msg.contains('context_length_exceeded') ||
        msg.contains('maximum context') ||
        msg.contains('prompt is too long') ||
        msg.contains('prompt_too_long') ||
        msg.contains('input is too long') ||
        msg.contains('too many tokens') ||
        msg.contains('exceeds the context') ||
        msg.contains('exceeds context') ||
        msg.contains('token limit') ||
        msg.contains('n_ctx') ||
        msg.contains('kv cache') ||
        msg.contains('request too large') ||
        msg.contains('context window');
  }

  /// Estimates serialized character length of an [AnticInteractionMessage]
  /// including tool call arguments and tool outputs.
  static int measureMessageChars(AnticInteractionMessage m) {
    var total = m.plainText.length;
    if (m.toolResult != null) {
      total += m.toolResult!.output.length + m.toolResult!.toolName.length + 24;
    }
    for (final tc in m.toolCalls) {
      total += tc.name.length + tc.arguments.toString().length + 24;
    }
    return total;
  }

  /// Estimates total prompt overhead from tool definitions.
  static int estimateToolSchemaChars(List<AnticToolDefinition> tools) {
    var total = 0;
    for (final t in tools) {
      total += t.name.length +
          t.description.length +
          t.parametersSchema.toString().length +
          48;
    }
    return total;
  }

  /// Trims overly verbose system instructions when targeting a small-context
  /// model so system boilerplate + tool schemas never starve the conversation.
  static String compactSystemInstructions(
    String systemInstructions, {
    required int? maxContextTokens,
    int toolSchemaChars = 0,
    bool aggressive = false,
  }) {
    if (maxContextTokens == null || maxContextTokens <= 0) {
      return systemInstructions;
    }
    // Cap system instructions to at most ~45% of total context tokens
    // (or ~28% during aggressive overflow recovery).
    final ratio = aggressive ? 0.28 : 0.45;
    final maxSysChars = math.max(
      900,
      ((maxContextTokens * 3.0) * ratio).round() - (toolSchemaChars ~/ 3),
    );
    if (systemInstructions.length <= maxSysChars) {
      return systemInstructions;
    }
    final headLen = (maxSysChars * 0.65).round();
    final tailLen = math.max(200, maxSysChars - headLen - 64);
    final omitted = systemInstructions.length - headLen - tailLen;
    if (omitted <= 64) return systemInstructions;
    return '${systemInstructions.substring(0, headLen)}\n'
        '[… $omitted system prompt chars compacted for $maxContextTokens-token context window …]\n'
        '${systemInstructions.substring(systemInstructions.length - tailLen)}';
  }

  /// Computes the character budget available for conversation messages after
  /// reserving headroom for system instructions, tool schemas, and reply tokens.
  static int computeMessageCharBudget({
    int maxCharsBudget = 24000,
    int? maxContextTokens,
    int systemPromptChars = 0,
    int toolSchemaChars = 0,
    int maxOutputTokens = 1024,
    bool aggressive = false,
  }) {
    int budget;
    if (maxContextTokens != null && maxContextTokens > 0) {
      final reservedOutput = math.min(
        maxOutputTokens,
        math.max(256, maxContextTokens ~/ 3),
      );
      final fixedPromptTokens =
          ((systemPromptChars + toolSchemaChars) / 3.5).ceil();
      final availableTokens = math.max(
        360,
        maxContextTokens - reservedOutput - fixedPromptTokens - 128,
      );
      // Guarantee sensible conversation headroom so verbose tool catalogs never
      // crush normal short chats down to 1,000 chars on capable models.
      final minFloor = maxContextTokens >= 16384
          ? 12000
          : (maxContextTokens >= 8192
                ? 4800
                : (maxContextTokens >= 4096 ? 2400 : 1200));
      budget = math.max(
        minFloor,
        (availableTokens * 2.8).round().clamp(1000, 400000),
      );
    } else {
      budget = maxCharsBudget;
    }
    if (aggressive) {
      budget = math.max(750, (budget * 0.5).round());
    }
    return budget;
  }

  /// Shapes [messages] to fit cleanly within the model's context budget while
  /// preserving the initial goal, recent turns, latest human prompt, and valid
  /// `tool_call` <-> `tool_result` adjacency.
  static ContextCompactionResult compact(
    List<AnticInteractionMessage> messages, {
    String policy = 'Adaptive',
    int maxCharsBudget = 24000,
    int? maxContextTokens,
    int systemPromptChars = 0,
    int toolSchemaChars = 0,
    int maxOutputTokens = 1024,
    bool aggressive = false,
  }) {
    if (messages.isEmpty) {
      return ContextCompactionResult(
        messages: messages,
        wasCompacted: false,
        originalMessageCount: 0,
        compactedMessageCount: 0,
        originalChars: 0,
        compactedChars: 0,
        budgetChars: maxCharsBudget,
      );
    }

    final originalChars = messages.fold<int>(
      0,
      (sum, m) => sum + measureMessageChars(m),
    );
    final budget = computeMessageCharBudget(
      maxCharsBudget: maxCharsBudget,
      maxContextTokens: maxContextTokens,
      systemPromptChars: systemPromptChars,
      toolSchemaChars: toolSchemaChars,
      maxOutputTokens: maxOutputTokens,
      aggressive: aggressive,
    );

    final fitsFullThread =
        policy == 'Full thread' &&
        !aggressive &&
        originalChars <= budget * 2;
    final fitsSmallThread =
        !aggressive &&
        originalChars <= 4000 &&
        messages.length <= 6 &&
        (maxContextTokens == null || maxContextTokens >= 4096);
    final fitsDefault =
        !aggressive &&
        originalChars <= budget &&
        (maxContextTokens != null || messages.length <= 12);
    if (fitsFullThread || fitsSmallThread || fitsDefault) {
      return ContextCompactionResult(
        messages: messages,
        wasCompacted: false,
        originalMessageCount: messages.length,
        compactedMessageCount: messages.length,
        originalChars: originalChars,
        compactedChars: originalChars,
        budgetChars: budget,
      );
    }

    // Protect the active turn (latest user prompt + any tool calls/results
    // generated during THIS turn) from being shredded before older turns are
    // condensed.
    var latestHumanIdx = messages.length - 1;
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].role == AnticMessageRole.human) {
        latestHumanIdx = i;
        break;
      }
    }

    // Stage 1: Shrink oversized older tool outputs / assistant walls of text
    // strictly BEFORE the active turn first.
    final maxSingleOlderChars = math.max(400, (budget * 0.24).round());
    final working = <AnticInteractionMessage>[
      for (var i = 0; i < messages.length; i++)
        (i < latestHumanIdx)
            ? _condenseOversizedMessage(messages[i], maxSingleOlderChars)
            : messages[i],
    ];

    final stage1Chars = working.fold<int>(
      0,
      (sum, m) => sum + measureMessageChars(m),
    );
    if (!aggressive &&
        stage1Chars <= budget &&
        (maxContextTokens != null || working.length <= 12)) {
      return ContextCompactionResult(
        messages: working,
        wasCompacted: true,
        originalMessageCount: messages.length,
        compactedMessageCount: working.length,
        originalChars: originalChars,
        compactedChars: stage1Chars,
        budgetChars: budget,
      );
    }

    // Sliding window policy (explicitly requested by agent brain):
    if (policy == 'Sliding window' && !aggressive && working.length > 12) {
      final first = working.first;
      var tailStart = working.length - 11;
      tailStart = _alignTailStartToAvoidOrphanToolResult(working, tailStart);
      var out = <AnticInteractionMessage>[first, ...working.sublist(tailStart)];
      out = _enforceHardCharCap(out, budget);
      final outChars = out.fold<int>(0, (s, m) => s + measureMessageChars(m));
      return ContextCompactionResult(
        messages: out,
        wasCompacted: true,
        originalMessageCount: messages.length,
        compactedMessageCount: out.length,
        originalChars: originalChars,
        compactedChars: outChars,
        budgetChars: budget,
      );
    }

    // Stage 2: Chronological compaction — preserve the ENTIRE active turn
    // (latest user request + its fresh tool_calls/tool_results) whenever it
    // fits within ~85% of the budget, then pack recent earlier turns up to
    // ~65% and condense older history into ONE structured summary.
    final tailCharBudget = math.max(600, (budget * 0.65).round());
    final activeTurnBudget = math.max(800, (budget * 0.85).round());
    final maxRecentCount = aggressive ? 4 : 8;
    var splitAt = working.length - 1;
    var tailChars = measureMessageChars(working.last);

    while (splitAt > 0) {
      final inActiveTurn = splitAt > latestHumanIdx;
      final prevChars = measureMessageChars(working[splitAt - 1]);
      if (inActiveTurn) {
        if (tailChars + prevChars > activeTurnBudget &&
            (working.length - splitAt) >= 1) {
          break;
        }
      } else {
        if ((working.length - splitAt) >= maxRecentCount) break;
        if (tailChars + prevChars > tailCharBudget &&
            (working.length - splitAt) >= 1) {
          break;
        }
      }
      splitAt--;
      tailChars += prevChars;
    }

    // Never orphan a toolResult at the start of the kept tail — pull back to
    // include the preceding assistant message that issued the tool_calls.
    splitAt = _alignTailStartToAvoidOrphanToolResult(working, splitAt);

    final earlier = splitAt > 0
        ? working.sublist(0, splitAt)
        : const <AnticInteractionMessage>[];
    final recent = working.sublist(splitAt);

    final compacted = <AnticInteractionMessage>[];
    if (earlier.isNotEmpty) {
      final summaryBudget = math.max(320, budget - tailChars - 120);
      final summaryText = _buildEarlierSummary(
        earlier,
        policy: policy,
        maxChars: summaryBudget,
      );
      compacted.add(AnticInteractionMessage.human(summaryText));
    }
    compacted.addAll(recent);

    // Stage 3: Hard safety cap — even if a single giant pasted prompt or
    // 2 recent messages still exceed `budget`, trim their middles cleanly so
    // the request NEVER crashes out of context!
    final capped = _enforceHardCharCap(compacted, budget);
    final finalChars = capped.fold<int>(
      0,
      (sum, m) => sum + measureMessageChars(m),
    );
    return ContextCompactionResult(
      messages: capped,
      wasCompacted: true,
      originalMessageCount: messages.length,
      compactedMessageCount: capped.length,
      originalChars: originalChars,
      compactedChars: finalChars,
      budgetChars: budget,
    );
  }

  static int _alignTailStartToAvoidOrphanToolResult(
    List<AnticInteractionMessage> list,
    int splitAt,
  ) {
    var idx = splitAt.clamp(0, list.length - 1);
    while (idx > 0 && list[idx].role == AnticMessageRole.toolResult) {
      idx--;
    }
    return idx;
  }

  static String _buildEarlierSummary(
    List<AnticInteractionMessage> earlier, {
    required String policy,
    required int maxChars,
  }) {
    final firstUser = earlier
        .where((m) => m.role == AnticMessageRole.human)
        .firstOrNull;
    final highlights = <String>[];
    if (firstUser != null && firstUser.plainText.trim().isNotEmpty) {
      final goal = firstUser.plainText.replaceAll(RegExp(r'\s+'), ' ').trim();
      highlights.add(
        'Initial goal: ${goal.length > 220 ? '${goal.substring(0, 220)}…' : goal}',
      );
    }

    // Sample chronologically across earlier turns (first few + most recent earlier
    // turns) so both early facts and recent milestones survive compaction.
    final rest = <AnticInteractionMessage>[
      for (final m in earlier)
        if (!identical(m, firstUser)) m,
    ];
    final sampled = rest.length <= 8
        ? rest
        : <AnticInteractionMessage>[
            ...rest.take(4),
            ...rest.skip(rest.length - 4),
          ];

    for (final m in sampled) {
      final raw = m.role == AnticMessageRole.toolResult && m.toolResult != null
          ? '${m.toolResult!.toolName}: ${m.toolResult!.output}'
          : m.plainText;
      final t = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (t.isEmpty) continue;
      final roleLabel = switch (m.role) {
        AnticMessageRole.human => 'User',
        AnticMessageRole.agent => 'Agent',
        AnticMessageRole.toolResult => 'Tool',
      };
      highlights.add(
        '- $roleLabel: ${t.length > 120 ? '${t.substring(0, 120)}…' : t}',
      );
    }

    final header =
        '[Earlier conversation summary (${earlier.length} messages condensed by $policy policy):';
    final buf = StringBuffer(header);
    for (final line in highlights) {
      if (buf.length + line.length + 4 > maxChars && highlights.length > 1) {
        break;
      }
      buf.write('\n$line');
    }
    buf.write(']');
    final out = buf.toString();
    if (out.length <= maxChars) return out;
    return '${out.substring(0, math.max(120, maxChars - 2))}…]';
  }

  static AnticInteractionMessage _condenseOversizedMessage(
    AnticInteractionMessage m,
    int maxChars,
  ) {
    if (m.role == AnticMessageRole.toolResult && m.toolResult != null) {
      final tr = m.toolResult!;
      if (tr.output.length <= maxChars) return m;
      return AnticInteractionMessage.toolResult(
        AnticToolResult(
          toolCallId: tr.toolCallId,
          toolName: tr.toolName,
          output: _middleTrim(tr.output, maxChars),
          isError: tr.isError,
        ),
      );
    }
    final text = m.plainText;
    if (text.length <= maxChars ||
        m.parts.any((p) => p.type != AnticContentPartType.text)) {
      return m;
    }
    return AnticInteractionMessage(
      role: m.role,
      parts: [AnticContentPart.text(_middleTrim(text, maxChars))],
      toolCalls: m.toolCalls,
      reasoningText: m.reasoningText,
    );
  }

  static List<AnticInteractionMessage> _enforceHardCharCap(
    List<AnticInteractionMessage> messages,
    int budget,
  ) {
    final total = messages.fold<int>(0, (s, m) => s + measureMessageChars(m));
    if (total <= budget) return messages;
    var latestHumanIdx = messages.length - 1;
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].role == AnticMessageRole.human) {
        latestHumanIdx = i;
        break;
      }
    }
    final activeCount = math.max(1, messages.length - latestHumanIdx);
    final olderCount = latestHumanIdx;
    final activeBudget = olderCount > 0 ? (budget * 0.78).round() : budget;
    final olderBudget = math.max(240, budget - activeBudget);
    final perOlderCap = olderCount > 0
        ? math.max(200, olderBudget ~/ olderCount)
        : 200;
    final perActiveCap = math.max(320, activeBudget ~/ activeCount);

    final result = <AnticInteractionMessage>[
      for (var i = 0; i < messages.length; i++)
        _condenseOversizedMessage(
          messages[i],
          i >= latestHumanIdx ? perActiveCap : perOlderCap,
        ),
    ];
    // Final pass: if STILL above budget, scale proportionally.
    final after = result.fold<int>(0, (s, m) => s + measureMessageChars(m));
    if (after <= budget) return result;
    final ratio = budget / math.max(1, after);
    return [
      for (final m in result)
        _condenseOversizedMessage(
          m,
          math.max(180, (measureMessageChars(m) * ratio).floor()),
        ),
    ];
  }

  static String _middleTrim(String text, int maxChars) {
    if (text.length <= maxChars) return text;
    if (maxChars < 120) return '${text.substring(0, math.max(40, maxChars - 1))}…';
    final headLen = (maxChars * 0.55).round();
    final tailLen = math.max(40, maxChars - headLen - 64);
    final omitted = text.length - headLen - tailLen;
    if (omitted <= 32) return text;
    return '${text.substring(0, headLen)}\n'
        '[… $omitted chars compacted to fit context window …]\n'
        '${text.substring(text.length - tailLen)}';
  }
}
