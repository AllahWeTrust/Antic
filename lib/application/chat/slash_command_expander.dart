import '../../domain/agent/agent.dart';

/// Structured reference for a real `@mention` (Agent, Model, Knowledge, MCP)
/// that expands cleanly behind the scenes for the LLM while staying compact in UI.
class AnticChatMentionRef {
  const AnticChatMentionRef({
    required this.slug,
    required this.kind,
    required this.label,
    required this.summary,
  });

  final String slug;
  final String kind; // 'Agent' | 'Model' | 'Knowledge' | 'MCP'
  final String label;
  final String summary;
}

/// Pure-Dart DRY helper that normalizes skill/mention slugs and expands clean
/// Antigravity-style `/skill-slug`, `/action`, and `@mention` tokens behind the
/// scenes for the LLM while keeping the user's visible chat message clean.
abstract final class AnticSlashCommandExpander {
  static String slugify(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');

  static final RegExp tokenPattern = RegExp(
    r'(^|\s)(/[a-zA-Z0-9][a-zA-Z0-9_-]*)(?=\s|$|[.,!?:;])',
  );

  /// Matches `@slug` preceded by start-of-string or whitespace (never emails).
  static final RegExp mentionPattern = RegExp(
    r'(^|\s)(@[a-zA-Z0-9][a-zA-Z0-9_.:-]*)(?=\s|$|[.,!?:;])',
  );

  static const Map<String, String> builtinDirectives = {
    'learn':
        'Distill the lessons, corrections, procedures, facts, or integrations from this conversation and persist them right now into whatever ANTIC capability fits best — Skill, Knowledge, Memory, Tool, MCP server, or Trigger — using `antic_manage_agent_capabilities` (and `antic_manage_agents` if updating Soul/Brain/Permissions). Confirm clearly what was saved.',
    'plan':
        'Before executing, publish a clear step-by-step live plan checklist using `update_plan` (`pending`/`in_progress`/`done`) and keep it updated as you execute each step.',
    'goal':
        'Work autonomously step-by-step until the goal is completely achieved and verified. Use `update_plan` to track progress and verify every change against live state before finishing.',
    'schedule':
        'Create or configure a scheduled or event-driven trigger using `antic_manage_agent_capabilities` with target="trigger" and action="save" (specify scheduleExpression or eventSource cleanly).',
    'compact':
        'Summarize the conversation so far cleanly and concisely (key goals, decisions, changes made, and remaining work) so context stays compact and focused.',
    'btw':
        'Answer this quick side question concisely and directly without disrupting, altering, or abandoning the main task.',
    'grill-me':
        'Before making changes, ask sharp, focused clarifying questions to resolve design decisions, edge cases, and requirements with the user.',
    'boost':
        'Think carefully from multiple angles, plan rigorously with `update_plan`, audit related code/settings, and verify every detail before reporting completion.',
    'web':
        'Use `web_search` and/or `fetch_url` to gather live web information and cite exact URLs in your response.',
    'history':
        'Use `analyze_conversation_history` (or `search_conversations` / `search_messages`) to search and analyze past conversations chronologically.',
  };

  /// Returns an enriched prompt for the LLM when [userMessage] references
  /// `/skill-slug`, built-in `/action`, or `@mention` tokens. Returns
  /// [userMessage] unchanged if no known token is present.
  static String expandForModel(
    String userMessage, {
    List<AgentSkill> skills = const [],
    List<AnticChatMentionRef> mentions = const [],
  }) {
    final slashMatches = tokenPattern.allMatches(userMessage).toList();
    final mentionMatches = mentions.isEmpty
        ? const <RegExpMatch>[]
        : mentionPattern.allMatches(userMessage).toList();
    if (slashMatches.isEmpty && mentionMatches.isEmpty) return userMessage;

    final skillBySlug = <String, AgentSkill>{};
    for (final s in skills) {
      if (!s.enabled) continue;
      final slug = slugify(s.name);
      if (slug.isNotEmpty) skillBySlug[slug] = s;
    }

    final mentionBySlug = <String, AnticChatMentionRef>{};
    for (final m in mentions) {
      final k = m.slug.trim().toLowerCase();
      if (k.isNotEmpty) mentionBySlug[k] = m;
    }

    final directives = <String>[];
    final seenSlash = <String>{};
    for (final m in slashMatches) {
      final token = (m.group(2) ?? '').substring(1).toLowerCase();
      if (!seenSlash.add(token)) continue;
      final skill = skillBySlug[token];
      if (skill != null) {
        final instr = skill.instructions.trim().isNotEmpty
            ? skill.instructions.trim()
            : skill.description.trim();
        directives.add(
          '[Active Skill "/$token" — ${skill.name} (prompt instruction only — apply directly in your audit/reply; NEVER run it as a shell command and do NOT re-save skills.json)]: ${instr.isNotEmpty ? instr : 'Apply this skill carefully to the user request.'}',
        );
        continue;
      }
      final builtin = builtinDirectives[token];
      if (builtin != null) {
        directives.add('[Active Action "/$token"]: $builtin');
      }
    }

    final seenMention = <String>{};
    for (final m in mentionMatches) {
      final token = (m.group(2) ?? '').substring(1).toLowerCase();
      if (!seenMention.add(token)) continue;
      final ref = mentionBySlug[token] ?? mentionBySlug[slugify(token)];
      if (ref != null) {
        directives.add(
          '[Mentioned ${ref.kind} "@${ref.slug}" (${ref.label})]: ${ref.summary}',
        );
      }
    }

    if (directives.isEmpty) return userMessage;
    return '$userMessage\n\n${directives.join('\n')}';
  }
}
