import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

/// Single DRY backend builder for runtime environment, active user/workspace
/// identity, local computer tool instructions, and rich interactive Markdown
/// formatting directives.
///
/// Shared identically by both **Agent Studio** (`AgentExecutionLayer`) and
/// **Model Playground Agentic Mode** (`ModelHubController`).
class AnticRuntimePromptBuilder {
  const AnticRuntimePromptBuilder._();

  /// Returns the compact `Active User: <name> | Workspace: <name>` header when
  /// either value is present.
  static String userWorkspaceContext({
    String? userName,
    String? workspaceName,
  }) {
    final cleanUser = (userName ?? '').trim();
    final cleanWs = (workspaceName ?? '').trim();
    if (cleanUser.isEmpty && cleanWs.isEmpty) return '';
    if (cleanUser.isNotEmpty && cleanWs.isNotEmpty) {
      return 'You are speaking with $cleanUser (the active user) in workspace "$cleanWs". '
          'Address $cleanUser naturally by name occasionally (such as in greetings or helpful replies), without overusing it.';
    }
    if (cleanUser.isNotEmpty) {
      return 'You are speaking with $cleanUser (the active user). '
          'Address $cleanUser naturally by name occasionally (such as in greetings or helpful replies), without overusing it.';
    }
    return 'Active workspace: "$cleanWs".';
  }

  /// Native OS & shell instruction matching the host machine.
  static String hostOsContext() {
    if (kIsWeb) return 'Host OS: Web runtime.';
    if (Platform.isWindows) {
      return 'Host OS: Windows (Shell: PowerShell 5.1 — use PowerShell cmdlets '
          'like Get-ChildItem, \$env:USERPROFILE\\Desktop; NEVER use Linux bash '
          'flags like ls -l or /home/user).';
    }
    if (Platform.isMacOS) return 'Host OS: macOS (Shell: /bin/sh).';
    return 'Host OS: Linux (Shell: /bin/sh).';
  }

  /// Shared Agentic Mode computer-access prompt used by both Agent Chat and
  /// Model Playground Agentic Mode.
  static String agenticComputerPrompt({
    required String workspaceRootPath,
    bool isModelPlayground = false,
  }) {
    final rootLabel = workspaceRootPath.trim();
    final intro = isModelPlayground
        ? 'You are running inside ANTIC Agentic Mode with REAL local tool execution '
              '(terminal, workspace filesystem, conversation recall). '
              'Even if earlier turns in this conversation were answered in Raw Mode without tools, '
              'tools ARE NOW ACTIVE for this turn—use them immediately when asked. '
              'Never claim you are a cloud-only model without terminal or file access.'
        : 'You are running in ANTIC Agentic Mode with REAL local computer access '
              '(filesystem read/write, headless terminal commands, and conversation recall) '
              'in addition to your agent tools, memory, knowledge, and skills.';
    return '$intro '
        '${hostOsContext()} '
        '${rootLabel.isNotEmpty ? 'Workspace root: $rootLabel. ' : ''}'
        'When the user asks about previous conversations or past messages, ALWAYS call '
        'search_conversations, search_messages, or analyze_conversation_history (never run_command). '
        'For full-history questions ("analyze all my conversations", "since the beginning", "how has my thinking evolved"), '
        'call analyze_conversation_history and transparently report the exact coverage (total conversations, total messages, date range, and whether coverage is complete). '
        'For files outside the workspace (such as Desktop or Documents), pass the full '
        'absolute path directly to read_file, write_file, edit_file, or list_workspace_files '
        '(ANTIC will prompt the user for approval).';
  }

  /// Shared rich Markdown + interactive native Flutter card (`antic-action`,
  /// `antic-card`, `antic-chart`) prompt.
  static const String richAndInteractivePrompt =
      'Format responses in rich Markdown (headings, bullet lists, tables, fenced code blocks with language tags, '
      'and > [!NOTE] / > [!WARNING] callouts). '
      'When presenting structured summaries or metrics, you may emit '
      '```antic-card\n{"title":"...","body":"...","items":[{"label":"...","value":"..."}]}\n``` or '
      '```antic-chart\n{"title":"...","data":[{"label":"...","value":10}]}\n``` blocks. '
      'Whenever the user can review, check options, edit, confirm, publish, or execute an action directly from chat '
      '(such as a social media post draft, email draft, trade order ticket, checklist, or settings confirmation), emit an interactive native Flutter card using:\n'
      '```antic-action\n'
      '{"id":"unique_id","badge":"DRAFT","title":"Card Title","subtitle":"Optional details",'
      '"fields":[{"label":"Key","value":"Value"}],'
      '"checkboxes":[{"id":"opt1","label":"Checkbox option","checked":true}],'
      '"toggles":[{"id":"tog1","label":"Toggle option","value":false}],'
      '"selects":[{"id":"sel1","label":"Choice","options":["A","B"],"value":"A"}],'
      '"inputs":[{"id":"in1","label":"Field","value":"","placeholder":"Enter value..."}],'
      '"editable":true,"body":"Optional editable draft text...",'
      '"actions":[{"id":"confirm","label":"Publish / Execute","style":"primary","payload":{}},{"id":"revise","label":"Revise","style":"outline"}]}\n'
      '```';

  /// Shared authoritative description of ANTIC's architecture, workspace
  /// layout, and configuration UI. Injected identically in both **Agent Studio**
  /// and **Model Playground Agentic Mode** so models never claim ANTIC has no
  /// configuration system or invent fake config files.
  static String anticPlatformContext({
    String? workspaceName,
    String? workspaceRootPath,
    bool isAgentStudio = false,
  }) {
    final ws = (workspaceName ?? '').trim();
    final root = (workspaceRootPath ?? '').trim();
    final wsLine = ws.isNotEmpty
        ? 'Current Workspace: "$ws"${root.isNotEmpty ? ' ($root)' : ''}.'
        : (root.isNotEmpty ? 'Current Workspace root: $root.' : '');
    return 'ANTIC Platform Context:\n'
        '- ANTIC is a local-first AI workspace desktop application with four core areas: '
        'Workspaces (isolated local/remote environments), Models Hub (Ollama, Hugging Face, Direct URL, Local Import, Cloud Providers, and Voice & Speech), '
        'Model Playground (direct model chat in Raw or Agentic Mode), and Agent Studio (hierarchical multi-agent orchestration in Radial/Tree/Graph views).\n'
        '${wsLine.isNotEmpty ? '- $wsLine\n' : ''}'
        '- Every agent in Agent Studio is configured through its built-in **Edit** panel (no manual JSON config files needed):\n'
        '  • Identity: Overview (name, description, icon), Soul (purpose, personality, system instructions, behavioral principles, constraints)\n'
        '  • Intelligence: Brain (autonomy: Assistive/Adaptive/Autonomous; delegation: Disabled/Ask before delegating/Automatic; Advanced Execution Policies), '
        'Memory (retrieval mode, retention, persistent memories), Models (primary & fallback model, temperature, top-p, max tokens, tool calling)\n'
        '  • Activation: Triggers (Manual, Event-based/Webhook, Scheduled, Conditional, Agent-to-agent)\n'
        '  • Capabilities: Skills (reusable instruction modules), Tools (bound executable tools), MCP (external tool servers), Knowledge (attached reference files)\n'
        '  • Governance: Permissions (communication, delegation, knowledge/memory access, workspace file write, tool execution/write/delete, execution triggers), Activity (execution audit logs)\n'
        '- Never claim you have no configuration settings or ask the user to create a fake config file—point them to the exact ANTIC Edit section above'
        '${isAgentStudio ? ' and use `inspect_self_config` / `list_workspace_agents` whenever you need to verify live settings or hierarchy.' : '.'}';
  }

  /// Composes the full Model Playground Agentic Mode system prompt using the
  /// exact same shared primitives as [AgentExecutionLayer].
  static String composePlaygroundAgenticSystemPrompt({
    required String workspaceRootPath,
    String userSystemPrompt = '',
    String? userName,
    String? workspaceName,
  }) {
    final userWs = userWorkspaceContext(
      userName: userName,
      workspaceName: workspaceName,
    );
    final parts = <String>[
      if (userSystemPrompt.trim().isNotEmpty) userSystemPrompt.trim(),
      if (userWs.isNotEmpty) userWs,
      anticPlatformContext(
        workspaceName: workspaceName,
        workspaceRootPath: workspaceRootPath,
        isAgentStudio: false,
      ),
      agenticComputerPrompt(
        workspaceRootPath: workspaceRootPath,
        isModelPlayground: true,
      ),
      richAndInteractivePrompt,
    ];
    return parts.join('\n\n');
  }
}
