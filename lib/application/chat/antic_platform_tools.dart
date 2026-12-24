import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' show Color;
import 'package:uuid/uuid.dart';

import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';
import '../../domain/agent/agent_trigger.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/media/media_generation.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_capabilities.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
import '../../domain/playground/playground_tools.dart';
import '../../domain/runtime/hardware_profile.dart';
import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_repository.dart';
import '../../domain/speech/speech_types.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_repository.dart';
import '../../infrastructure/agent/agent_templates.dart';
import '../../infrastructure/agent/mcp_client_service.dart';
import '../../infrastructure/model/model_acquisition_service.dart';
import '../../infrastructure/model/model_provider_gateway.dart';
import '../../infrastructure/runtime/managed_runtime_manager.dart';
import '../agent/agent_trigger_engine.dart';
import '../app_prefs_provider.dart';
import '../server/host_panel_sync_controller.dart';
import '../server/local_host_controller.dart';
import '../server/remote_proxy_resolver.dart';
import '../server/workspace_bundle_service.dart';
import '../server/workspace_sync_service.dart';
import '../speech/workspace_speech_controller.dart';
import '../workspace/workspace_service.dart';
import 'change_diff_engine.dart';

/// Callback fired after a live ANTIC mutation so callers can refresh UI
/// providers (e.g. StudioController, ModelHubController, SpeechController,
/// AppPrefsController, WorkspaceListController) immediately without reload.
typedef AnticPlatformMutationCallback =
    void Function(String area, {String? agentId});

/// Single DRY live discovery & full-control bridge giving both **Model
/// Playground Agentic Mode** and **Agent Studio Agent Chat** complete
/// programmatic access to inspect, create, configure, and delete every ANTIC
/// resource — workspaces, agents, soul/brain/permissions/voice overrides,
/// skills, tools, MCP servers, memories, triggers, knowledge, models,
/// providers, playground conversations, managed runtime (Desktop & Web),
/// voice/speech, studio layout, and global app theme/palettes/profile.
///
/// Models discover what ANTIC is and what live APIs/settings exist dynamically
/// through `antic_discover_platform` instead of relying on static prompt essays.
typedef AnticGenerateMediaCallback =
    Future<GeneratedMediaItem?> Function({
      required String modelId,
      required String prompt,
      String? negativePrompt,
      int? width,
      int? height,
      MediaGenerationTask task,
    });

class AnticPlatformToolBridge {
  AnticPlatformToolBridge({
    required this.workspaceId,
    this.activeAgentId,
    required this.agentRepo,
    required this.modelRepo,
    required this.speechRepo,
    required this.workspaceRepo,
    required this.prefsStore,
    required this.triggerStore,
    this.runtimeManager,
    this.modelGateway,
    this.modelAcquisition,
    this.mcpClient,
    this.workspaceService,
    this.hostPanelSync,
    this.localHostController,
    this.speechController,
    this.onGenerateMedia,
    this.onMutated,
  });

  final String workspaceId;
  final String? activeAgentId;
  final AgentRepository agentRepo;
  final ModelRepository modelRepo;
  final SpeechRepository speechRepo;
  final WorkspaceRepository workspaceRepo;
  final AppPrefsStore prefsStore;
  final AgentTriggerStore triggerStore;
  final ManagedRuntimeManager? runtimeManager;
  final ModelProviderGateway? modelGateway;
  final ModelAcquisitionService? modelAcquisition;
  final McpClientService? mcpClient;
  final WorkspaceService? workspaceService;
  final HostPanelSyncController? hostPanelSync;
  final LocalHostControllerBase? localHostController;
  final WorkspaceSpeechController? speechController;
  final AnticGenerateMediaCallback? onGenerateMedia;
  final AnticPlatformMutationCallback? onMutated;

  static const _uuid = Uuid();

  static const Set<String> toolNames = {
    'update_plan',
    'antic_discover_platform',
    'antic_manage_agents',
    'antic_manage_agent_capabilities',
    'antic_manage_models_and_runtime',
    'antic_manage_settings',
  };

  static bool handles(String toolName) => toolNames.contains(toolName);

  /// Classifies whether [call] mutates persistent ANTIC state.
  static bool isWriteCall(AnticToolCall call) {
    final action = (call.arguments['action']?.toString() ?? '').toLowerCase();
    return switch (call.name) {
      'update_plan' => false,
      'antic_discover_platform' => false,
      'antic_manage_agents' =>
        action.isNotEmpty &&
            action != 'list' &&
            action != 'inspect' &&
            action != 'list_conversations' &&
            action != 'read_messages' &&
            action != 'list_logs' &&
            action != 'list_templates',
      'antic_manage_agent_capabilities' =>
        action.isNotEmpty && action != 'list' && action != 'history',
      'antic_manage_models_and_runtime' =>
        action.isNotEmpty &&
            action != 'list_models' &&
            action != 'search_hub_models' &&
            action != 'list_providers' &&
            action != 'list_conversations' &&
            action != 'list_media' &&
            action != 'runtime_status' &&
            action != 'verify_provider' &&
            action != 'test_model',
      'antic_manage_settings' =>
        action.isNotEmpty &&
            action != 'get' &&
            action != 'list' &&
            action != 'list_connections' &&
            action != 'test_connection' &&
            action != 'export_bundle' &&
            action != 'status' &&
            action != 'list_api_tokens' &&
            action != 'list_sessions',
      _ => false,
    };
  }

  /// Classifies whether [call] performs a destructive deletion.
  static bool isDeleteCall(AnticToolCall call) {
    final action = (call.arguments['action']?.toString() ?? '').toLowerCase();
    final rtCmd =
        (call.arguments['runtime_command']?.toString() ?? '').toLowerCase();
    return action == 'delete' ||
        action == 'disconnect' ||
        action == 'delete_model' ||
        action == 'delete_provider' ||
        action == 'delete_conversation' ||
        action == 'delete_connection' ||
        action == 'delete_media' ||
        action == 'revoke_api_token' ||
        (action == 'runtime_action' && rtCmd == 'uninstall');
  }

  /// Compact 6-tool schema set shared identically between Model Playground
  /// Agentic Mode and Agent Studio Agent Chat.
  static List<AnticToolDefinition> toolDefinitions() => const [
    AnticToolDefinition(
      name: 'update_plan',
      description:
          'Publish or update your live step-by-step plan checklist visible in chat while solving multi-step requests. Send the full ordered step list each time, execute steps STRICTLY in top-to-bottom order (1 -> 2 -> ... -> N) without jumping ahead to later steps before completing earlier ones, and mark completed steps "done" and the active step "in_progress".',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'steps': {
            'type': 'array',
            'items': {
              'type': 'object',
              'properties': {
                'title': {
                  'type': 'string',
                  'description': 'Short imperative step label (2-7 words).',
                },
                'status': {
                  'type': 'string',
                  'enum': ['pending', 'in_progress', 'done', 'failed'],
                },
              },
              'required': ['title', 'status'],
            },
          },
        },
        'required': ['steps'],
      },
    ),
    AnticToolDefinition(
      name: 'antic_discover_platform',
      description:
          'Discover live ANTIC workspace state, all workspaces, agents, models, providers, playground chats, speech settings/connections, managed runtime status, studio layout, global app theme/palettes/profile, tool permissions, and HTTP/WS API routes.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'include_api_routes': {
            'type': 'boolean',
            'description': 'Include the live ANTIC HTTP/WS API route catalog (default true).',
          },
        },
      },
    ),
    AnticToolDefinition(
      name: 'antic_manage_agents',
      description:
          'Full CRUD on Agent Studio agents (metadata, status, canvas posX/posY, soul, brain, permissions, voiceOverride), duplicate, templates (list/load), reset_positions, relationships, agent conversations (list/create/rename/delete), and execution logs. Creating a child agent with parent_id automatically links parent -> child on Radial/Tree/Graph (only call connect for extra peer/cross-branch links).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'action': {
            'type': 'string',
            'enum': [
              'list',
              'inspect',
              'create',
              'update',
              'duplicate',
              'delete',
              'connect',
              'disconnect',
              'list_templates',
              'load_template',
              'reset_positions',
              'list_conversations',
              'read_messages',
              'create_conversation',
              'rename_conversation',
              'delete_conversation',
              'list_logs',
            ],
          },
          'agent_id': {
            'type': 'string',
            'description': 'Target agent ID or exact name.',
          },
          'template_id': {
            'type': 'string',
            'description': 'Template ID for load_template (e.g. software_studio, research_lab, minimal_dual).',
          },
          'view_mode': {
            'type': 'string',
            'description': 'Optional radial | tree | graph for reset_positions (omit to reset all).',
          },
          'channel': {
            'type': 'string',
            'description': 'Conversation channel for create_conversation: human | agent.',
          },
          'name': {'type': 'string'},
          'description': {'type': 'string'},
          'parent_id': {'type': 'string'},
          'type': {
            'type': 'string',
            'description': 'rootOrchestrator | subOrchestrator | specialized | utility',
          },
          'status': {
            'type': 'string',
            'description': 'idle | active | paused | error',
          },
          'icon_key': {'type': 'string'},
          'pos_x': {'type': 'number'},
          'pos_y': {'type': 'number'},
          'soul': {
            'type': 'object',
            'description':
                'Soul fields: purpose, personality, systemInstructions, behavioralPrinciples, constraints, identityNotes',
          },
          'brain': {
            'type': 'object',
            'description':
                'Brain fields: primaryModelId, fallbackModelId, provider, modelName, fallbackModel, reasoningMode, autonomyLevel, delegationStrategy, planningBehavior, taskDecomposition, contextManagement, decisionStrategy, responseStyle, errorHandling, temperature, topP, maxTokens, toolCallingEnabled, memoryRetrievalMode, memoryRetentionPolicy, scheduleMode, scheduleExpression, isLocalModel, apiCredentialRef',
          },
          'permissions': {
            'type': 'object',
            'description':
                'All 15 permission flags: readKnowledge, executeTools, canDelegate, canCommunicate, allowExternalNetwork, allowInboundInvocation, restrictToHierarchy, writeWorkspaceFiles, accessSharedKnowledge, accessMemory, allowToolWrite, allowToolDelete, allowManualExecution, allowScheduledExecution, allowEventExecution',
          },
          'voice_override': {
            'type': 'object',
            'description':
                'Per-agent TTS override (null to clear): {ttsConnectionId, voiceId, speed}',
          },
          'source_agent_id': {'type': 'string'},
          'target_agent_id': {'type': 'string'},
          'relationship_id': {'type': 'string'},
          'relationship_type': {
            'type': 'string',
            'description': 'delegation | communication | collaboration | dataFlow | supervision',
          },
          'relationship_label': {'type': 'string'},
          'conversation_id': {'type': 'string'},
          'title': {'type': 'string'},
        },
        'required': ['action'],
      },
    ),
    AnticToolDefinition(
      name: 'antic_manage_agent_capabilities',
      description:
          'Full CRUD on an agent\'s skills, custom tools, MCP servers (including live connect/discover), memories, triggers (with schedules/conditions), or knowledge items.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'agent_id': {
            'type': 'string',
            'description': 'Target agent ID or exact name.',
          },
          'target': {
            'type': 'string',
            'enum': ['skill', 'tool', 'mcp', 'memory', 'trigger', 'knowledge'],
          },
          'action': {
            'type': 'string',
            'enum': ['list', 'save', 'delete', 'connect', 'history', 'fire'],
          },
          'item_id': {
            'type': 'string',
            'description': 'Existing item ID for update, delete, or MCP connect.',
          },
          'data': {
            'type': 'object',
            'description':
                'Fields by target — skill: {name, description, instructions, enabled, version}; tool: {name, description, permissionLevel, enabled, inputSchemaJson, configJson}; mcp: {name, endpoint, transport, authHeader, enabled}; memory: {title, content, tier, kind, category}; trigger: {name, description, category ("scheduled"|"event"|"webhook"), eventSource ("daily_schedule"|"interval_timer"|"cron_schedule"|...), scheduleExpression (e.g. "09:00"), enabled, inputPayloadTemplate}; knowledge: {name, content, sourceType, filePath, indexed}.',
          },
        },
        'required': ['agent_id', 'target', 'action'],
      },
    ),
    AnticToolDefinition(
      name: 'antic_manage_models_and_runtime',
      description:
          'Full CRUD on registered models (including test_model & pull_ollama_model), provider connections (including Universal Connector templateConfigJson & live verify_provider, secrets redacted), generated media (list/delete), Model Playground conversations (mode/settings/CRUD), and ANTIC Managed Runtime (status & all lifecycle/package/hardware/remote-GPU actions on Desktop & Web).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'action': {
            'type': 'string',
            'enum': [
              'list_models',
              'search_hub_models',
              'acquire_model',
              'create_model',
              'update_model',
              'delete_model',
              'test_model',
              'pull_ollama_model',
              'list_providers',
              'save_provider',
              'delete_provider',
              'verify_provider',
              'list_media',
              'generate_media',
              'delete_media',
              'list_conversations',
              'create_conversation',
              'update_conversation',
              'delete_conversation',
              'runtime_status',
              'runtime_action',
            ],
          },
          'model_id': {'type': 'string'},
          'provider_id': {'type': 'string'},
          'media_id': {'type': 'string'},
          'conversation_id': {'type': 'string'},
          'runtime_command': {
            'type': 'string',
            'enum': [
              'start',
              'stop',
              'refresh',
              'check_updates',
              'install',
              'update',
              'upgrade_packages',
              'repair',
              'uninstall',
              'set_version_prefs',
              'set_hardware_scale',
              'connect_remote',
              'disconnect_remote',
            ],
          },
          'data': {
            'type': 'object',
            'description':
                'Fields by action — create_model/acquire_model/update_model: {name, modelIdentifier, source ("hugging_face"|"ollama_library"|"direct_url"|"local_import"|"provider_api"), sourceRepo, localPath, category ("remote_api"|"local_artifact"), providerConnectionId, inferenceNotes}; save_provider: {name, kind, endpointUrl, apiKey, requestTemplate, templateConfigJson}; create_conversation/update_conversation: {title, modelId, mode ("raw_model"|"agentic"), systemPrompt, temperature, topP, maxTokens, reasoningEffort}; pull_ollama_model: {model}; runtime_action: set_version_prefs={autoUpdate, diffusersVersion, transformersVersion, torchVersion}, set_hardware_scale={cpuThreads, gpuEnabled, maxRamGb, maxVramGb}, connect_remote={url, apiKey}.',
          },
        },
        'required': ['action'],
      },
    ),
    AnticToolDefinition(
      name: 'antic_manage_settings',
      description:
          'Read or configure EVERYTHING across workspaces (list/get/create/update/delete/open_folder/export_bundle/import_bundle), voice & speech (settings + connections CRUD + test_connection/speak/stop_speaking), Agentic Mode tool policy, Agent Studio layout (view_mode/sidebar), global app settings (profile_name, theme_mode, dark/light palettes), and host_server (status, server/tunnel/tray/token/API keys/sessions).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'scope': {
            'type': 'string',
            'enum': [
              'workspace',
              'speech',
              'playground_policy',
              'studio',
              'app',
              'host_server',
            ],
          },
          'action': {
            'type': 'string',
            'enum': [
              'get',
              'list',
              'create',
              'update',
              'delete',
              'open_folder',
              'export_bundle',
              'import_bundle',
              'list_connections',
              'save_connection',
              'delete_connection',
              'test_connection',
              'speak',
              'stop_speaking',
              'status',
              'start_server',
              'stop_server',
              'start_tunnel',
              'stop_tunnel',
              'set_minimize_to_tray',
              'rotate_token',
              'list_api_tokens',
              'create_api_token',
              'revoke_api_token',
              'list_sessions',
            ],
          },
          'target_id': {
            'type': 'string',
            'description': 'Workspace ID, Speech connection ID, or API token ID.',
          },
          'data': {
            'type': 'object',
            'description':
                'Fields by scope — workspace: {name, description, path, bundleJson}; speech: {voiceEnabled, ttsVoiceId, ttsLanguage, ttsSpeed, ttsPitch, ttsVolume, sttLanguage, sttAutoDetect, autoSpeakResponses, continuousVoiceMode}; studio: {view_mode ("radial"|"tree"|"graph"), sidebar_dock ("left"|"right"|"top"|"bottom"), sidebar_expanded}; app: {profile_name, theme_mode ("dark"|"light"), dark_palette_preset ("Emerald Tech"|"Antique Gold"|"Cobalt Steel"|"Amethyst Neural"), light_palette_preset ("Emerald Mist"|"Warm Marble"|"Cobalt Day"|"Amethyst Light"), dark_palette, light_palette}; playground_policy: {allowFilesystemRead, allowFilesystemWrite, allowTerminal, ...}; host_server: {enabled, name}.',
          },
        },
        'required': ['scope', 'action'],
      },
    ),
  ];

  Future<String> execute(AnticToolCall call) async {
    final res = await executeWithDiff(call);
    return res.output;
  }

  /// Executes [call] and, for mutating ANTIC actions, captures a real
  /// before/after JSON snapshot diff (secrets redacted) so chat can display
  /// inline `+N -M` counts and inspect changes in the dockable Diff Viewer.
  Future<({String output, AnticChangeDiff? diff})> executeWithDiff(
    AnticToolCall call,
  ) async {
    if (call.name == 'update_plan') {
      final rawSteps = call.arguments['steps'];
      final count = rawSteps is List ? rawSteps.length : 0;
      return (
        output: jsonEncode({'ok': true, 'stepsCount': count}),
        diff: null,
      );
    }

    final shouldDiff = isWriteCall(call) || isDeleteCall(call);
    ({String path, String title, String kind, String text})? beforeSnap;
    if (shouldDiff) {
      beforeSnap = await _captureDiffSnapshot(call);
    }

    final output = switch (call.name) {
      'antic_discover_platform' => await _discoverPlatform(call.arguments),
      'antic_manage_agents' => await _manageAgents(call.arguments),
      'antic_manage_agent_capabilities' =>
        await _manageCapabilities(call.arguments),
      'antic_manage_models_and_runtime' =>
        await _manageModelsAndRuntime(call.arguments),
      'antic_manage_settings' => await _manageSettings(call.arguments),
      _ => throw Exception('Unsupported ANTIC platform tool: ${call.name}'),
    };

    if (!shouldDiff) {
      return (output: output, diff: null);
    }

    final afterSnap = await _captureDiffSnapshot(call, toolOutputJson: output);
    final beforeText = beforeSnap?.text ?? '';
    final afterText = afterSnap?.text ?? '';
    if (beforeText == afterText && beforeText.isEmpty && afterText.isEmpty) {
      return (output: output, diff: null);
    }
    final targetPath = afterSnap?.path ?? beforeSnap?.path ?? 'antic/change.json';
    final title = afterSnap?.title ?? beforeSnap?.title ?? call.name;
    final kind = afterSnap?.kind ?? beforeSnap?.kind ?? 'setting';
    final diff = AnticChangeDiffEngine.buildDiff(
      id: _uuid.v4(),
      targetPath: targetPath,
      title: title,
      kind: kind,
      beforeText: beforeText,
      afterText: afterText,
    );
    return (output: output, diff: diff);
  }

  static const _prettyJson = JsonEncoder.withIndent('  ');

  String _safeSlug(String raw, String fallback) {
    final clean = raw
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return clean.isEmpty ? fallback : clean;
  }

  Future<({String path, String title, String kind, String text})?>
      _captureDiffSnapshot(
    AnticToolCall call, {
    String? toolOutputJson,
  }) async {
    try {
      Map<String, dynamic>? outMap;
      if (toolOutputJson != null) {
        try {
          final dec = jsonDecode(toolOutputJson);
          if (dec is Map) outMap = Map<String, dynamic>.from(dec);
        } catch (_) {}
      }
      final args = call.arguments;
      final action = (args['action']?.toString() ?? '').trim().toLowerCase();
      final data = args['data'] is Map
          ? Map<String, dynamic>.from(args['data'] as Map)
          : const <String, dynamic>{};

      if (call.name == 'antic_manage_agents') {
        if (action == 'create' ||
            action == 'update' ||
            action == 'duplicate' ||
            action == 'delete') {
          final resolvedKey = (outMap?['agent'] is Map
                  ? (outMap!['agent'] as Map)['id']?.toString()
                  : null) ??
              outMap?['agentId']?.toString() ??
              args['agent_id']?.toString() ??
              args['name']?.toString() ??
              '';
          final agent = resolvedKey.isNotEmpty
              ? await _resolveAgent(resolvedKey)
              : null;
          final labelName = agent?.name ??
              args['name']?.toString().trim() ??
              outMap?['name']?.toString() ??
              resolvedKey;
          final slug = _safeSlug(labelName, 'agent');
          final path = 'antic/agents/$slug.json';
          if (agent == null) {
            return (path: path, title: '$slug.json', kind: 'agent', text: '');
          }
          final res = await agentRepo.loadResources(agent.id);
          final voiceMap = await _readVoiceOverridesMap();
          return (
            path: path,
            title: '$slug.json',
            kind: 'agent',
            text: _prettyJson.convert({
              'id': agent.id,
              'name': agent.name,
              'type': agent.type.name,
              'parentId': agent.parentId,
              'status': agent.status.name,
              'description': agent.description ?? '',
              'iconKey': agent.iconKey,
              'soul': {
                'purpose': res.soul.purpose,
                'personality': res.soul.personality,
                'systemInstructions': res.soul.systemInstructions,
                'constraints': res.soul.constraints,
              },
              'brain': {
                'provider': res.brain.provider,
                'modelName': res.brain.modelName,
                'reasoningMode': res.brain.reasoningMode,
                'autonomyLevel': res.brain.autonomyLevel,
                'temperature': res.brain.temperature,
                'topP': res.brain.topP,
                'maxTokens': res.brain.maxTokens,
              },
              'permissions': {
                'readKnowledge': res.permissions.readKnowledge,
                'executeTools': res.permissions.executeTools,
                'canDelegate': res.permissions.canDelegate,
                'allowToolWrite': res.permissions.allowToolWrite,
                'allowToolDelete': res.permissions.allowToolDelete,
              },
              if (voiceMap[agent.id] != null) 'voiceOverride': voiceMap[agent.id],
            }),
          );
        }
        final agents = await agentRepo.listByWorkspace(workspaceId);
        final rels = await agentRepo.listRelationships(workspaceId);
        return (
          path: 'antic/studio/hierarchy.json',
          title: 'hierarchy.json',
          kind: 'agent',
          text: _prettyJson.convert({
            'agents': [
              for (final a in agents)
                {'id': a.id, 'name': a.name, 'parentId': a.parentId, 'type': a.type.name},
            ],
            'relationships': [
              for (final r in rels)
                {
                  'id': r.id,
                  'source': r.sourceAgentId,
                  'target': r.targetAgentId,
                  'type': r.type.name,
                },
            ],
          }),
        );
      }

      if (call.name == 'antic_manage_agent_capabilities') {
        final agent = await _resolveAgent(args['agent_id']?.toString() ?? '');
        if (agent == null) return null;
        final target = (args['target']?.toString() ?? 'capability').trim().toLowerCase();
        final aSlug = _safeSlug(agent.name, 'agent');
        final fileBase = switch (target) {
          'memory' => 'memories',
          'knowledge' => 'knowledge',
          'mcp' => 'mcp_servers',
          _ => '${target}s',
        };
        final path = 'antic/agents/$aSlug/$fileBase.json';
        final res = await agentRepo.loadResources(agent.id);
        final Object payload = switch (target) {
          'skill' => [
              for (final s in res.skills)
                {
                  'id': s.id,
                  'name': s.name,
                  'description': s.description,
                  'instructions': s.instructions,
                  'enabled': s.enabled,
                  'version': s.version,
                },
            ],
          'tool' => [
              for (final t in res.tools)
                {
                  'id': t.id,
                  'name': t.name,
                  'description': t.description,
                  'permissionLevel': t.permissionLevel,
                  'enabled': t.enabled,
                },
            ],
          'mcp' => [
              for (final m in res.mcpServers)
                {
                  'id': m.id,
                  'name': m.name,
                  'endpoint': m.endpoint,
                  'transport': m.transport,
                  'status': m.status,
                  'enabled': m.enabled,
                  'hasAuthHeader': m.authHeader.trim().isNotEmpty,
                },
            ],
          'memory' => [
              for (final m in res.memories)
                {
                  'id': m.id,
                  'title': m.title,
                  'content': m.content,
                  'tier': m.tier.wireName,
                  'category': m.category,
                },
            ],
          'trigger' => [
              for (final tr in await triggerStore.listForAgent(workspaceId, agent.id))
                tr.toJson(),
            ],
          'knowledge' => [
              for (final k in res.knowledgeFiles)
                {
                  'id': k.id,
                  'name': k.name,
                  'sourceType': k.sourceType,
                  'indexed': k.indexed,
                  'sizeLabel': k.sizeLabel,
                },
            ],
          _ => const [],
        };
        return (
          path: path,
          title: '$fileBase.json',
          kind: 'capability',
          text: _prettyJson.convert(payload),
        );
      }

      if (call.name == 'antic_manage_models_and_runtime') {
        if (action.contains('provider')) {
          final providers = await modelRepo.listProviders(workspaceId);
          return (
            path: 'antic/models/providers.json',
            title: 'providers.json',
            kind: 'provider',
            text: _prettyJson.convert([
              for (final p in providers)
                {
                  'id': p.id,
                  'name': p.name,
                  'kind': p.kind.name,
                  'endpointUrl': p.endpointUrl,
                  'isConnected': p.isConnected,
                  'hasApiKey': p.apiKey.trim().isNotEmpty,
                },
            ]),
          );
        }
        if (action.contains('conversation')) {
          final convs = await modelRepo.listPlaygroundConversations(workspaceId);
          return (
            path: 'antic/models/conversations.json',
            title: 'conversations.json',
            kind: 'model',
            text: _prettyJson.convert([
              for (final c in convs)
                {
                  'id': c.id,
                  'title': c.title,
                  'modelId': c.modelId,
                  'mode': c.mode.wireName,
                  'temperature': c.temperature,
                },
            ]),
          );
        }
        if (action.contains('media')) {
          final media = await modelRepo.listGeneratedMedia(workspaceId);
          return (
            path: 'antic/models/media.json',
            title: 'media.json',
            kind: 'model',
            text: _prettyJson.convert([
              for (final m in media)
                {'id': m.id, 'task': m.task.wireName, 'prompt': m.prompt},
            ]),
          );
        }
        final models = await modelRepo.listModels(workspaceId);
        return (
          path: 'antic/models/registry.json',
          title: 'registry.json',
          kind: 'model',
          text: _prettyJson.convert([
            for (final m in models)
              {
                'id': m.id,
                'name': m.name,
                'modelIdentifier': m.modelIdentifier,
                'category': m.category.wireName,
                'format': m.format.name,
                'providerConnectionId': m.providerConnectionId,
                'inferenceStatus': m.inferenceStatus.name,
              },
          ]),
        );
      }

      if (call.name == 'antic_manage_settings') {
        final scope = (args['scope']?.toString() ?? '').trim().toLowerCase();
        switch (scope) {
          case 'workspace':
            final page = await workspaceRepo.fetchPage(limit: 100);
            return (
              path: 'antic/workspaces/registry.json',
              title: 'registry.json',
              kind: 'workspace',
              text: _prettyJson.convert([
                for (final w in page.items)
                  {
                    'id': w.id,
                    'name': w.name,
                    'description': w.description ?? '',
                    'deployment': w.deployment.name,
                    'location': w.location,
                  },
              ]),
            );
          case 'speech':
            final s = await speechRepo.getSettings(workspaceId);
            final conns = await speechRepo.listConnections(workspaceId);
            return (
              path: 'antic/settings/speech.json',
              title: 'speech.json',
              kind: 'setting',
              text: _prettyJson.convert({
                'voiceEnabled': s.ttsVolume > 0.0,
                'ttsVoiceId': s.ttsVoiceId,
                'ttsLanguage': s.ttsLanguage,
                'ttsSpeed': s.ttsSpeed,
                'ttsPitch': s.ttsPitch,
                'ttsVolume': s.ttsVolume,
                'sttLanguage': s.sttLanguage,
                'sttAutoDetect': s.sttAutoDetect,
                'continuousVoiceMode': s.continuousVoiceMode,
                'connections': [
                  for (final c in conns)
                    {
                      'id': c.id,
                      'name': c.name,
                      'kind': c.kind.name,
                      'enabled': c.enabled,
                      'hasApiKey': c.apiKey.trim().isNotEmpty,
                    },
                ],
              }),
            );
          case 'playground_policy':
            final raw = await agentRepo.readStudioPref(
              workspaceId,
              'playground_tool_policy',
            );
            return (
              path: 'antic/settings/playground_policy.json',
              title: 'playground_policy.json',
              kind: 'setting',
              text: _prettyJson.convert(
                PlaygroundToolPermissionPolicy.decode(raw).toJson(),
              ),
            );
          case 'studio':
            return (
              path: 'antic/settings/studio_layout.json',
              title: 'studio_layout.json',
              kind: 'setting',
              text: _prettyJson.convert({
                'view_mode':
                    (await agentRepo.readStudioPref(workspaceId, 'view_mode')) ??
                        'radial',
                'sidebar_dock':
                    (await agentRepo.readStudioPref(workspaceId, 'sidebar_dock')) ??
                        'right',
                'sidebar_expanded':
                    ((await agentRepo.readStudioPref(workspaceId, 'sidebar_expanded')) ??
                            'true') ==
                        'true',
              }),
            );
          case 'app':
            final darkPal = AnticPaletteColors.tryFromJson(
                  await prefsStore.read('dark_palette_json'),
                  fallback: AnticPalettePresets.darkEmerald,
                ) ??
                AnticPalettePresets.darkEmerald;
            final lightPal = AnticPaletteColors.tryFromJson(
                  await prefsStore.read('light_palette_json'),
                  fallback: AnticPalettePresets.lightEmerald,
                ) ??
                AnticPalettePresets.lightEmerald;
            return (
              path: 'antic/settings/app.json',
              title: 'app.json',
              kind: 'setting',
              text: _prettyJson.convert({
                'profile_name': (await prefsStore.read('profile_name')) ?? '',
                'theme_mode': (await prefsStore.read('theme_mode')) ?? 'dark',
                'dark_palette': _paletteSummary(darkPal),
                'light_palette': _paletteSummary(lightPal),
              }),
            );
          default:
            final label = _safeSlug(
              data['name']?.toString() ?? scope,
              'settings',
            );
            return (
              path: 'antic/settings/$label.json',
              title: '$label.json',
              kind: 'setting',
              text: toolOutputJson ?? '',
            );
        }
      }
    } catch (_) {}
    return null;
  }

  Future<AgentEntity?> _resolveAgent(String rawIdOrName) async {
    final key = rawIdOrName.trim();
    final lower = key.toLowerCase();
    final isSelfAlias =
        key.isEmpty ||
        lower == 'self' ||
        lower == 'me' ||
        lower == 'current' ||
        lower == 'this' ||
        lower == 'current_agent';
    if (isSelfAlias && activeAgentId != null && activeAgentId!.isNotEmpty) {
      final cur = await agentRepo.findById(activeAgentId!);
      if (cur != null && cur.workspaceId == workspaceId) return cur;
    }
    if (key.isEmpty && !isSelfAlias) return null;
    if (key.isNotEmpty) {
      final direct = await agentRepo.findById(key);
      if (direct != null && direct.workspaceId == workspaceId) return direct;
    }
    final all = await agentRepo.listByWorkspace(workspaceId);
    if (lower == 'root' || lower == 'root_orchestrator' || isSelfAlias) {
      return all
              .where((a) => a.type == AgentType.rootOrchestrator)
              .firstOrNull ??
          all.firstOrNull;
    }
    return all
        .where((a) => a.id == key || a.name.trim().toLowerCase() == lower)
        .firstOrNull;
  }

  Future<({String origin, String token})?> _resolveRemoteHost() async {
    final ws = await workspaceRepo.findById(workspaceId);
    String origin = '';
    if (ws != null && ws.location.trim().isNotEmpty) {
      try {
        final parsed = parseServerAddress(ws.location);
        if (parsed.scheme == 'http' || parsed.scheme == 'https') {
          origin = parsed.origin;
        }
      } catch (_) {}
    }
    if (origin.isEmpty && kIsWeb) {
      if (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') {
        origin = Uri.base.origin;
      }
    }
    if (origin.isEmpty) return null;
    final token = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: prefsStore,
      workspace: ws,
      serverOrigin: origin,
    );
    return (origin: origin, token: token);
  }

  Future<bool> _isRemoteRuntimeContext() async {
    if (kIsWeb) return true;
    final ws = await workspaceRepo.findById(workspaceId);
    return ws != null && ws.deployment != DeploymentType.local;
  }

  Future<Map<String, dynamic>> _fetchRuntimeStatusMap() async {
    if (await _isRemoteRuntimeContext()) {
      final host = await _resolveRemoteHost();
      if (host == null) {
        return const {'available': false, 'reason': 'No connected host server.'};
      }
      try {
        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 12),
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        final res = await dio.get<dynamic>(
          '${host.origin}/api/v1/runtime/status?_ts=${DateTime.now().millisecondsSinceEpoch}',
          options: Options(
            headers: {
              'Accept': 'application/json',
              if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
            },
          ),
        );
        if (res.statusCode == 200 && res.data is Map) {
          return Map<String, dynamic>.from(res.data as Map);
        }
        return {'available': false, 'httpStatus': res.statusCode};
      } catch (e) {
        return {'available': false, 'error': '$e'};
      }
    }
    final mgr = runtimeManager;
    if (mgr == null) {
      return const {'available': false};
    }
    if (mgr.state.hardwareProfile == null) {
      await mgr.initialize();
    }
    return mgr.state.toLiveWireJson();
  }

  Future<String> _discoverPlatform(Map<String, dynamic> args) async {
    final includeRoutes = args['include_api_routes'] != false;
    final ws = await workspaceRepo.findById(workspaceId);
    final wsPage = await workspaceRepo.fetchPage(limit: 100);
    final agents = await agentRepo.listByWorkspace(workspaceId);
    final rels = await agentRepo.listRelationships(workspaceId);
    final models = await modelRepo.listModels(workspaceId);
    final providers = await modelRepo.listProviders(workspaceId);
    final pgConvs = await modelRepo.listPlaygroundConversations(workspaceId);
    final speech = await speechRepo.getSettings(workspaceId);
    final speechConns = await speechRepo.listConnections(workspaceId);
    final profileName = (await prefsStore.read('profile_name')) ?? '';
    final themeMode = (await prefsStore.read('theme_mode')) ?? 'dark';
    final darkPal = AnticPaletteColors.tryFromJson(
          await prefsStore.read('dark_palette_json'),
          fallback: AnticPalettePresets.darkEmerald,
        ) ??
        AnticPalettePresets.darkEmerald;
    final lightPal = AnticPaletteColors.tryFromJson(
          await prefsStore.read('light_palette_json'),
          fallback: AnticPalettePresets.lightEmerald,
        ) ??
        AnticPalettePresets.lightEmerald;
    final viewMode = (await agentRepo.readStudioPref(workspaceId, 'view_mode')) ?? 'radial';
    final sidebarDock = (await agentRepo.readStudioPref(workspaceId, 'sidebar_dock')) ?? 'right';
    final rawPolicy = await agentRepo.readStudioPref(
      workspaceId,
      'playground_tool_policy',
    );
    final policy = PlaygroundToolPermissionPolicy.decode(rawPolicy);
    final rtMap = await _fetchRuntimeStatusMap();

    return jsonEncode({
      'activeWorkspace': ws == null
          ? {'id': workspaceId}
          : {
              'id': ws.id,
              'name': ws.name,
              'description': ws.description ?? '',
              'deployment': ws.deployment.name,
              'location': ws.location,
              'createdAt': ws.createdAt.toIso8601String(),
            },
      'allWorkspaces': [
        for (final w in wsPage.items)
          {
            'id': w.id,
            'name': w.name,
            'description': w.description ?? '',
            'deployment': w.deployment.name,
          },
      ],
      'agents': [
        for (final a in agents)
          {
            'id': a.id,
            'name': a.name,
            'type': a.type.name,
            'parentId': a.parentId,
            'status': a.status.name,
            'description': a.description ?? '',
          },
      ],
      'relationshipsCount': rels.length,
      'models': [
        for (final m in models)
          {
            'id': m.id,
            'name': m.name,
            'modelIdentifier': m.modelIdentifier,
            'format': m.format.name,
            'providerConnectionId': m.providerConnectionId,
            'inferenceStatus': m.inferenceStatus.name,
          },
      ],
      'providers': [
        for (final p in providers)
          {
            'id': p.id,
            'name': p.name,
            'kind': p.kind.name,
            'endpointUrl': p.endpointUrl,
            'isConnected': p.isConnected,
            'hasApiKey': p.apiKey.trim().isNotEmpty,
          },
      ],
      'playgroundConversationsCount': pgConvs.length,
      'speech': {
        'voiceEnabled': speech.ttsVolume > 0.0,
        'ttsVoiceId': speech.ttsVoiceId,
        'ttsLanguage': speech.ttsLanguage,
        'ttsSpeed': speech.ttsSpeed,
        'ttsPitch': speech.ttsPitch,
        'ttsVolume': speech.ttsVolume,
        'sttLanguage': speech.sttLanguage,
        'sttAutoDetect': speech.sttAutoDetect,
        'continuousVoiceMode': speech.continuousVoiceMode,
        'connections': [
          for (final c in speechConns)
            {
              'id': c.id,
              'name': c.name,
              'kind': c.kind.name,
              'enabled': c.enabled,
              'isConnected': c.isConnected,
              'hasApiKey': c.apiKey.trim().isNotEmpty,
            },
        ],
      },
      'studioLayout': {
        'viewMode': viewMode,
        'sidebarDock': sidebarDock,
      },
      'managedRuntime': rtMap,
      'appSettings': {
        'profileName': profileName,
        'themeMode': themeMode,
        'darkPalette': _paletteSummary(darkPal),
        'lightPalette': _paletteSummary(lightPal),
        'availableDarkPresets': [
          for (final p in AnticPalettePresets.darkPresets) p.name,
        ],
        'availableLightPresets': [
          for (final p in AnticPalettePresets.lightPresets) p.name,
        ],
      },
      'playgroundToolPolicy': policy.toJson(),
      'controlTools': [
        'antic_discover_platform (inspect live workspace/app/runtime/speech/studio/host state)',
        'antic_manage_agents (CRUD agents, duplicate, templates, reset_positions, soul, brain, permissions, voiceOverride, relationships, agent chats, logs)',
        'antic_manage_agent_capabilities (CRUD skills, tools, mcp + live connect, memory, triggers + history, knowledge)',
        'antic_manage_models_and_runtime (CRUD models/providers/media/playground chats, test_model, pull_ollama_model, verify_provider, Desktop & Web runtime lifecycle)',
        'antic_manage_settings (workspaces + open_folder/export_bundle/import_bundle, speech + test/speak/stop, playground_policy, studio layout, global app profile/theme/palettes, host_server + tokens/sessions)',
      ],
      if (includeRoutes)
        'httpApiEndpoints': const [
          'GET /api/v1/health',
          'GET /api/v1/auth/sessions',
          'GET/POST/DELETE /api/v1/auth/tokens',
          'GET/POST /api/v1/workspaces',
          'PUT/DELETE /api/v1/workspaces/{id}',
          'POST /api/v1/workspaces/from-folder',
          'POST /api/v1/workspaces/import',
          'GET/PUT /api/v1/workspaces/{id}/sync',
          'WS /api/v1/workspaces/{id}/ws',
          'GET/PUT /api/v1/workspaces/{id}/agents',
          'GET/PUT /api/v1/host/prefs',
          'WS /api/v1/host/ws',
          'GET /api/v1/runtime/status',
          'POST /api/v1/runtime/action',
          'ANY /api/v1/proxy/ollama/*',
          'ANY /api/v1/proxy/comfyui/*',
          'ANY /api/v1/proxy/diffusers/*',
          'ANY /api/v1/proxy/local/{port}/*',
        ],
    });
  }

  static String _colorToHex(Color c) {
    final v = c.toARGB32() & 0xFFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static Color? _parseColor(Object? raw) {
    if (raw == null) return null;
    if (raw is int) {
      return Color(raw <= 0xFFFFFF ? (0xFF000000 | raw) : raw);
    }
    final s = raw.toString().trim().replaceFirst('#', '').replaceFirst('0x', '');
    if (s.length == 6) {
      final parsed = int.tryParse('FF$s', radix: 16);
      return parsed != null ? Color(parsed) : null;
    }
    if (s.length == 8) {
      final parsed = int.tryParse(s, radix: 16);
      return parsed != null ? Color(parsed) : null;
    }
    return null;
  }

  static Map<String, dynamic> _paletteSummary(AnticPaletteColors p) => {
    'name': p.name,
    'primary': _colorToHex(p.primary),
    'accent': _colorToHex(p.accent),
    'background': _colorToHex(p.background),
    'text': _colorToHex(p.text),
  };

  Future<Map<String, dynamic>> _readVoiceOverridesMap() async {
    final raw = await agentRepo.readStudioPref(
      workspaceId,
      'agent_voice_overrides',
    );
    if (raw == null || raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> _saveAgentVoiceOverride(
    String agentId,
    Object? rawOverride,
  ) async {
    final map = await _readVoiceOverridesMap();
    if (rawOverride == null ||
        (rawOverride is Map && rawOverride.isEmpty)) {
      map.remove(agentId);
    } else if (rawOverride is Map) {
      final m = Map<String, dynamic>.from(rawOverride);
      final clean = <String, dynamic>{};
      if (m['ttsConnectionId'] != null &&
          m['ttsConnectionId'].toString().trim().isNotEmpty) {
        clean['ttsConnectionId'] = m['ttsConnectionId'].toString().trim();
      }
      if (m['voiceId'] != null && m['voiceId'].toString().trim().isNotEmpty) {
        clean['voiceId'] = m['voiceId'].toString().trim();
      }
      if (m['speed'] is num) {
        clean['speed'] = (m['speed'] as num).toDouble();
      }
      if (clean.isEmpty) {
        map.remove(agentId);
      } else {
        map[agentId] = clean;
      }
    }
    await agentRepo.writeStudioPref(
      workspaceId,
      'agent_voice_overrides',
      jsonEncode(map),
    );
    onMutated?.call('speech');
  }

  Future<bool> _wouldCreateCycle(String agentId, String candidateParentId) async {
    if (agentId == candidateParentId) return true;
    final all = await agentRepo.listByWorkspace(workspaceId);
    final byId = {for (final a in all) a.id: a};
    String? cur = candidateParentId;
    final seen = <String>{};
    while (cur != null && seen.add(cur)) {
      if (cur == agentId) return true;
      cur = byId[cur]?.parentId;
    }
    return false;
  }

  Future<String> _manageAgents(Map<String, dynamic> args) async {
    final action = (args['action']?.toString() ?? '').trim().toLowerCase();
    switch (action) {
      case 'list':
        final agents = await agentRepo.listByWorkspace(workspaceId);
        final rels = await agentRepo.listRelationships(workspaceId);
        return jsonEncode({
          'agents': [
            for (final a in agents)
              {
                'id': a.id,
                'name': a.name,
                'type': a.type.name,
                'parentId': a.parentId,
                'status': a.status.name,
                'iconKey': a.iconKey,
                'description': a.description ?? '',
                'posX': a.posX,
                'posY': a.posY,
              },
          ],
          'relationships': [
            for (final r in rels)
              {
                'id': r.id,
                'sourceAgentId': r.sourceAgentId,
                'targetAgentId': r.targetAgentId,
                'type': r.type.name,
                'label': r.label ?? '',
              },
          ],
        });

      case 'inspect':
        final rawTarget =
            args['agent_id']?.toString() ?? args['name']?.toString() ?? '';
        final agent = await _resolveAgent(rawTarget);
        if (agent == null) {
          throw Exception('Agent "$rawTarget" not found in this workspace.');
        }
        final res = await agentRepo.loadResources(agent.id);
        final triggers = await triggerStore.listForAgent(workspaceId, agent.id);
        final voiceMap = await _readVoiceOverridesMap();
        return jsonEncode({
          'agent': {
            'id': agent.id,
            'name': agent.name,
            'description': agent.description ?? '',
            'type': agent.type.name,
            'parentId': agent.parentId,
            'iconKey': agent.iconKey,
            'status': agent.status.name,
            'posX': agent.posX,
            'posY': agent.posY,
          },
          'soul': {
            'purpose': res.soul.purpose,
            'personality': res.soul.personality,
            'systemInstructions': res.soul.systemInstructions,
            'behavioralPrinciples': res.soul.behavioralPrinciples,
            'constraints': res.soul.constraints,
            'identityNotes': res.soul.identityNotes,
          },
          'brain': {
            'primaryModelId': res.brain.primaryModelId,
            'fallbackModelId': res.brain.fallbackModelId,
            'provider': res.brain.provider,
            'modelName': res.brain.modelName,
            'fallbackModel': res.brain.fallbackModel,
            'reasoningMode': res.brain.reasoningMode,
            'autonomyLevel': res.brain.autonomyLevel,
            'delegationStrategy': res.brain.delegationStrategy,
            'planningBehavior': res.brain.planningBehavior,
            'taskDecomposition': res.brain.taskDecomposition,
            'contextManagement': res.brain.contextManagement,
            'decisionStrategy': res.brain.decisionStrategy,
            'responseStyle': res.brain.responseStyle,
            'errorHandling': res.brain.errorHandling,
            'temperature': res.brain.temperature,
            'topP': res.brain.topP,
            'maxTokens': res.brain.maxTokens,
            'toolCallingEnabled': res.brain.toolCallingEnabled,
            'memoryRetrievalMode': res.brain.memoryRetrievalMode,
            'memoryRetentionPolicy': res.brain.memoryRetentionPolicy,
            'scheduleMode': res.brain.scheduleMode,
            'scheduleExpression': res.brain.scheduleExpression,
            'isLocalModel': res.brain.isLocalModel,
            'apiCredentialRef': res.brain.apiCredentialRef,
          },
          'permissions': {
            'readKnowledge': res.permissions.readKnowledge,
            'executeTools': res.permissions.executeTools,
            'canDelegate': res.permissions.canDelegate,
            'canCommunicate': res.permissions.canCommunicate,
            'allowExternalNetwork': res.permissions.allowExternalNetwork,
            'allowInboundInvocation': res.permissions.allowInboundInvocation,
            'restrictToHierarchy': res.permissions.restrictToHierarchy,
            'writeWorkspaceFiles': res.permissions.writeWorkspaceFiles,
            'accessSharedKnowledge': res.permissions.accessSharedKnowledge,
            'accessMemory': res.permissions.accessMemory,
            'allowToolWrite': res.permissions.allowToolWrite,
            'allowToolDelete': res.permissions.allowToolDelete,
            'allowManualExecution': res.permissions.allowManualExecution,
            'allowScheduledExecution': res.permissions.allowScheduledExecution,
            'allowEventExecution': res.permissions.allowEventExecution,
          },
          'voiceOverride': voiceMap[agent.id],
          'skills': [
            for (final s in res.skills)
              {
                'id': s.id,
                'name': s.name,
                'description': s.description,
                'enabled': s.enabled,
                'version': s.version,
              },
          ],
          'tools': [
            for (final t in res.tools)
              {
                'id': t.id,
                'name': t.name,
                'description': t.description,
                'enabled': t.enabled,
                'permissionLevel': t.permissionLevel,
                'source': t.source,
              },
          ],
          'mcpServers': [
            for (final m in res.mcpServers)
              {
                'id': m.id,
                'name': m.name,
                'endpoint': m.endpoint,
                'transport': m.transport,
                'status': m.status,
                'enabled': m.enabled,
              },
          ],
          'memories': [
            for (final m in res.memories)
              {
                'id': m.id,
                'title': m.title,
                'tier': m.tier.wireName,
                'kind': m.kind.wireName,
                'category': m.category,
              },
          ],
          'knowledgeFiles': [
            for (final k in res.knowledgeFiles)
              {
                'id': k.id,
                'name': k.name,
                'sourceType': k.sourceType,
                'indexed': k.indexed,
              },
          ],
          'triggers': [for (final tr in triggers) tr.toJson()],
          'conversationsCount': res.conversations.length,
          'executionLogsCount': res.executionLogs.length,
        });

      case 'create':
        final name = (args['name']?.toString() ?? '').trim();
        if (name.isEmpty) {
          throw Exception('Field "name" is required to create an agent.');
        }
        String? parentId;
        final rawParent = ((args['parent_id'] ??
                    args['parentId'] ??
                    args['parent'])
                ?.toString() ??
            '')
            .trim();
        if (rawParent.isNotEmpty) {
          final parent = await _resolveAgent(rawParent);
          if (parent == null) {
            throw Exception('Parent agent "$rawParent" not found.');
          }
          parentId = parent.id;
        }
        final type = AgentType.values.firstWhere(
          (e) =>
              e.name.toLowerCase() ==
              (args['type']?.toString() ?? '').trim().toLowerCase(),
          orElse: () => parentId == null
              ? AgentType.rootOrchestrator
              : AgentType.specialized,
        );
        final status = AgentStatus.values.firstWhere(
          (e) =>
              e.name.toLowerCase() ==
              (args['status']?.toString() ?? '').trim().toLowerCase(),
          orElse: () => AgentStatus.idle,
        );
        final now = DateTime.now();
        final id = _uuid.v4();
        final soulMap = args['soul'] is Map
            ? Map<String, dynamic>.from(args['soul'] as Map)
            : null;
        final rawDesc = (args['description']?.toString() ?? '').trim();
        final effectiveDesc = rawDesc.isNotEmpty
            ? rawDesc
            : (soulMap?['purpose']?.toString().trim().isNotEmpty == true
                ? soulMap!['purpose'].toString().trim()
                : null);
        final created = AgentEntity(
          id: id,
          workspaceId: workspaceId,
          parentId: parentId,
          name: name,
          description: effectiveDesc,
          iconKey: (args['icon_key']?.toString() ?? '').trim().isNotEmpty
              ? args['icon_key'].toString().trim()
              : 'sparkles',
          type: type,
          status: status,
          createdAt: now,
          updatedAt: now,
          posX: (args['pos_x'] as num?)?.toDouble(),
          posY: (args['pos_y'] as num?)?.toDouble(),
        );
        await agentRepo.saveAgent(created);
        if (soulMap != null) {
          await _applySoulPatch(AgentSoul(agentId: id), soulMap);
        } else if (effectiveDesc != null && effectiveDesc.isNotEmpty) {
          await agentRepo.saveSoul(
            AgentSoul(agentId: id, purpose: effectiveDesc),
          );
        }
        // Default new agents to the workspace's first registered model (when
        // no explicit modelName/primaryModelId is supplied) so newly created
        // agents can chat immediately instead of pointing at an unconnected model.
        var defaultBrain = AgentBrain(agentId: id);
        final brainPatch = args['brain'] is Map
            ? Map<String, dynamic>.from(args['brain'] as Map)
            : <String, dynamic>{};
        final hasExplicitModel =
            (brainPatch['primaryModelId']?.toString().trim().isNotEmpty == true) ||
            (brainPatch['modelName']?.toString().trim().isNotEmpty == true);
        if (!hasExplicitModel) {
          final wsModels = await modelRepo.listModels(workspaceId);
          final firstModel = wsModels
                  .where((m) => m.providerConnectionId != null)
                  .firstOrNull ??
              wsModels.firstOrNull;
          if (firstModel != null) {
            final wsProviders = await modelRepo.listProviders(workspaceId);
            final prov = firstModel.providerConnectionId == null
                ? null
                : wsProviders
                    .where((p) => p.id == firstModel.providerConnectionId)
                    .firstOrNull;
            defaultBrain = defaultBrain.copyWith(
              primaryModelId: () => firstModel.id,
              modelName: firstModel.modelIdentifier,
              provider: prov?.name ?? defaultBrain.provider,
              isLocalModel: prov?.kind == ProviderKind.ollama ||
                  firstModel.category == ModelCategory.localArtifact,
            );
          }
        }
        if (brainPatch.isNotEmpty || !hasExplicitModel) {
          await _applyBrainPatch(defaultBrain, brainPatch);
        }
        if (args['permissions'] is Map) {
          await _applyPermissionsPatch(
            AgentPermissions(agentId: id),
            Map<String, dynamic>.from(args['permissions'] as Map),
          );
        }
        if (args.containsKey('voice_override')) {
          await _saveAgentVoiceOverride(id, args['voice_override']);
        }
        onMutated?.call('agents', agentId: id);
        return jsonEncode({
          'created': true,
          'hierarchyLinkCreated': created.parentId != null,
          'agent': {
            'id': created.id,
            'name': created.name,
            'type': created.type.name,
            'parentId': created.parentId,
            'description': created.description ?? '',
          },
        });

      case 'update':
        final rawTarget = args['agent_id']?.toString() ?? '';
        final agent = await _resolveAgent(rawTarget);
        if (agent == null) {
          throw Exception('Agent "$rawTarget" not found.');
        }
        String? nextParent = agent.parentId;
        var parentSpecified = false;
        if (args.containsKey('parent_id') || args.containsKey('parentId')) {
          parentSpecified = true;
          final rawParent =
              ((args['parent_id'] ?? args['parentId'])?.toString() ?? '').trim();
          if (rawParent.isEmpty) {
            nextParent = null;
          } else {
            final p = await _resolveAgent(rawParent);
            if (p == null) {
              throw Exception('Parent agent "$rawParent" not found.');
            }
            if (await _wouldCreateCycle(agent.id, p.id)) {
              throw Exception(
                'Cannot set "${p.name}" as parent of "${agent.name}" (would create a hierarchy cycle).',
              );
            }
            nextParent = p.id;
          }
        }
        final nextType = args['type'] != null
            ? AgentType.values.firstWhere(
                (e) =>
                    e.name.toLowerCase() ==
                    args['type'].toString().trim().toLowerCase(),
                orElse: () => agent.type,
              )
            : agent.type;
        final nextStatus = args['status'] != null
            ? AgentStatus.values.firstWhere(
                (e) =>
                    e.name.toLowerCase() ==
                    args['status'].toString().trim().toLowerCase(),
                orElse: () => agent.status,
              )
            : agent.status;
        final updated = agent.copyWith(
          name: (args['name']?.toString().trim().isNotEmpty == true)
              ? args['name'].toString().trim()
              : null,
          description: args.containsKey('description')
              ? () => args['description']?.toString()
              : null,
          iconKey: (args['icon_key']?.toString().trim().isNotEmpty == true)
              ? args['icon_key'].toString().trim()
              : null,
          parentId: parentSpecified ? () => nextParent : null,
          type: nextType,
          status: nextStatus,
          posX: args.containsKey('pos_x')
              ? () => (args['pos_x'] as num?)?.toDouble()
              : null,
          posY: args.containsKey('pos_y')
              ? () => (args['pos_y'] as num?)?.toDouble()
              : null,
          updatedAt: DateTime.now(),
        );
        await agentRepo.saveAgent(updated);
        final res = await agentRepo.loadResources(agent.id);
        if (args['soul'] is Map) {
          await _applySoulPatch(
            res.soul,
            Map<String, dynamic>.from(args['soul'] as Map),
          );
        }
        if (args['brain'] is Map) {
          await _applyBrainPatch(
            res.brain,
            Map<String, dynamic>.from(args['brain'] as Map),
          );
        }
        if (args['permissions'] is Map) {
          await _applyPermissionsPatch(
            res.permissions,
            Map<String, dynamic>.from(args['permissions'] as Map),
          );
        }
        if (args.containsKey('voice_override')) {
          await _saveAgentVoiceOverride(agent.id, args['voice_override']);
        }
        onMutated?.call('agents', agentId: agent.id);
        return jsonEncode({
          'updated': true,
          'agentId': agent.id,
          'name': updated.name,
        });

      case 'duplicate':
        final rawTarget = args['agent_id']?.toString() ?? '';
        final src = await _resolveAgent(rawTarget);
        if (src == null) throw Exception('Agent "$rawTarget" not found.');
        final srcRes = await agentRepo.loadResources(src.id);
        final srcTriggers = await triggerStore.listForAgent(workspaceId, src.id);
        final now = DateTime.now();
        final newId = _uuid.v4();
        final copyName = (args['name']?.toString().trim().isNotEmpty == true)
            ? args['name'].toString().trim()
            : '${src.name} (Copy)';
        final copy = AgentEntity(
          id: newId,
          workspaceId: workspaceId,
          parentId: src.parentId,
          name: copyName,
          description: src.description,
          iconKey: src.iconKey,
          type: src.type == AgentType.rootOrchestrator
              ? AgentType.orchestrator
              : src.type,
          status: AgentStatus.idle,
          createdAt: now,
          updatedAt: now,
          posX: src.posX != null ? src.posX! + 80 : null,
          posY: src.posY != null ? src.posY! + 80 : null,
        );
        await agentRepo.saveAgent(copy);
        await agentRepo.saveSoul(
          AgentSoul(
            agentId: newId,
            purpose: srcRes.soul.purpose,
            personality: srcRes.soul.personality,
            systemInstructions: srcRes.soul.systemInstructions,
            behavioralPrinciples: srcRes.soul.behavioralPrinciples,
            constraints: srcRes.soul.constraints,
            identityNotes: srcRes.soul.identityNotes,
          ),
        );
        await agentRepo.saveBrain(
          AgentBrain(
            agentId: newId,
            provider: srcRes.brain.provider,
            modelName: srcRes.brain.modelName,
            fallbackModel: srcRes.brain.fallbackModel,
            primaryModelId: srcRes.brain.primaryModelId,
            fallbackModelId: srcRes.brain.fallbackModelId,
            reasoningMode: srcRes.brain.reasoningMode,
            autonomyLevel: srcRes.brain.autonomyLevel,
            delegationStrategy: srcRes.brain.delegationStrategy,
            planningBehavior: srcRes.brain.planningBehavior,
            taskDecomposition: srcRes.brain.taskDecomposition,
            contextManagement: srcRes.brain.contextManagement,
            decisionStrategy: srcRes.brain.decisionStrategy,
            responseStyle: srcRes.brain.responseStyle,
            errorHandling: srcRes.brain.errorHandling,
            temperature: srcRes.brain.temperature,
            topP: srcRes.brain.topP,
            maxTokens: srcRes.brain.maxTokens,
            toolCallingEnabled: srcRes.brain.toolCallingEnabled,
            memoryRetrievalMode: srcRes.brain.memoryRetrievalMode,
            memoryRetentionPolicy: srcRes.brain.memoryRetentionPolicy,
            scheduleMode: srcRes.brain.scheduleMode,
            scheduleExpression: srcRes.brain.scheduleExpression,
            isLocalModel: srcRes.brain.isLocalModel,
            apiCredentialRef: srcRes.brain.apiCredentialRef,
          ),
        );
        await agentRepo.savePermissions(
          AgentPermissions(
            agentId: newId,
            readKnowledge: srcRes.permissions.readKnowledge,
            executeTools: srcRes.permissions.executeTools,
            canDelegate: srcRes.permissions.canDelegate,
            canCommunicate: srcRes.permissions.canCommunicate,
            allowExternalNetwork: srcRes.permissions.allowExternalNetwork,
            allowInboundInvocation: srcRes.permissions.allowInboundInvocation,
            restrictToHierarchy: srcRes.permissions.restrictToHierarchy,
            writeWorkspaceFiles: srcRes.permissions.writeWorkspaceFiles,
            accessSharedKnowledge: srcRes.permissions.accessSharedKnowledge,
            accessMemory: srcRes.permissions.accessMemory,
            allowToolWrite: srcRes.permissions.allowToolWrite,
            allowToolDelete: srcRes.permissions.allowToolDelete,
            allowManualExecution: srcRes.permissions.allowManualExecution,
            allowScheduledExecution: srcRes.permissions.allowScheduledExecution,
            allowEventExecution: srcRes.permissions.allowEventExecution,
          ),
        );
        for (final s in srcRes.skills) {
          await agentRepo.saveSkill(
            AgentSkill(
              id: _uuid.v4(),
              agentId: newId,
              name: s.name,
              description: s.description,
              enabled: s.enabled,
              instructions: s.instructions,
              version: s.version,
              source: s.source,
              filesJson: s.filesJson,
            ),
          );
        }
        for (final t in srcRes.tools) {
          await agentRepo.saveTool(
            AgentTool(
              id: _uuid.v4(),
              agentId: newId,
              name: t.name,
              description: t.description,
              enabled: t.enabled,
              permissionLevel: t.permissionLevel,
              inputSchemaJson: t.inputSchemaJson,
              source: t.source,
              configJson: t.configJson,
            ),
          );
        }
        for (final tr in srcTriggers) {
          await triggerStore.saveTrigger(
            AgentTrigger(
              id: _uuid.v4(),
              agentId: newId,
              workspaceId: workspaceId,
              name: tr.name,
              description: tr.description,
              category: tr.category,
              eventSource: tr.eventSource,
              enabled: tr.enabled,
              scheduleExpression: tr.scheduleExpression,
              timezone: tr.timezone,
              eventTopic: tr.eventTopic,
              condition: tr.condition,
              inputPayloadTemplate: tr.inputPayloadTemplate,
              executionPolicy: tr.executionPolicy,
            ),
          );
        }
        onMutated?.call('agents', agentId: newId);
        return jsonEncode({
          'duplicated': true,
          'sourceAgentId': src.id,
          'agentId': newId,
          'name': copy.name,
        });

      case 'list_templates':
        return jsonEncode([
          for (final t in AgentTemplateCatalog.all)
            {
              'id': t.id,
              'name': t.name,
              'subtitle': t.subtitle,
              'agentCount': t.agentCount,
              'iconKey': t.iconKey,
            },
        ]);

      case 'load_template':
        final tid = (args['template_id']?.toString() ??
                args['name']?.toString() ??
                '')
            .trim();
        final matched = AgentTemplateCatalog.all
            .where(
              (t) =>
                  t.id.toLowerCase() == tid.toLowerCase() ||
                  t.name.toLowerCase() == tid.toLowerCase(),
            )
            .firstOrNull;
        if (matched == null) {
          throw Exception(
            'Unknown template "$tid". Available: ${AgentTemplateCatalog.all.map((t) => t.id).join(', ')}',
          );
        }
        await AgentTemplateCatalog.applyTemplate(
          agentRepo,
          workspaceId,
          matched.id,
        );
        onMutated?.call('agents');
        return jsonEncode({
          'loaded': true,
          'templateId': matched.id,
          'name': matched.name,
        });

      case 'reset_positions':
        final vm = (args['view_mode']?.toString() ?? '').trim().toLowerCase();
        final modes = const {'radial', 'tree', 'graph'}.contains(vm)
            ? [vm]
            : const ['radial', 'tree', 'graph'];
        for (final m in modes) {
          await agentRepo.writeStudioPref(workspaceId, 'node_positions_$m', '{}');
        }
        onMutated?.call('agents');
        return jsonEncode({'reset': true, 'modes': modes});

      case 'create_conversation':
        final agent = await _resolveAgent(args['agent_id']?.toString() ?? '');
        if (agent == null) throw Exception('Agent not found.');
        final title = (args['title']?.toString().trim().isNotEmpty == true)
            ? args['title'].toString().trim()
            : 'New Chat';
        final rawCh = (args['channel']?.toString() ?? 'human').trim().toLowerCase();
        final channel = rawCh == 'agent'
            ? ConversationChannel.agent
            : ConversationChannel.human;
        final conv = AgentConversation(
          id: _uuid.v4(),
          agentId: agent.id,
          title: title,
          channel: channel,
          updatedAt: DateTime.now(),
        );
        await agentRepo.saveConversation(conv);
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({
          'created': true,
          'conversationId': conv.id,
          'agentId': agent.id,
          'title': conv.title,
        });

      case 'delete':
        final rawTarget = args['agent_id']?.toString() ?? '';
        final agent = await _resolveAgent(rawTarget);
        if (agent == null) {
          throw Exception('Agent "$rawTarget" not found.');
        }
        await agentRepo.deleteAgent(agent.id);
        onMutated?.call('agents', agentId: agent.id);
        return jsonEncode({
          'deleted': true,
          'agentId': agent.id,
          'name': agent.name,
        });

      case 'connect':
        final src = await _resolveAgent(
          (args['source_agent_id'] ??
                      args['sourceAgentId'] ??
                      args['source'])
                  ?.toString() ??
              '',
        );
        final tgt = await _resolveAgent(
          (args['target_agent_id'] ??
                      args['targetAgentId'] ??
                      args['target'])
                  ?.toString() ??
              '',
        );
        if (src == null || tgt == null) {
          throw Exception(
            'Both source_agent_id and target_agent_id must resolve to existing agents.',
          );
        }
        if (src.id == tgt.id) {
          throw Exception(
            'Cannot connect "${src.name}" to itself — pass two distinct agents.',
          );
        }
        final relType = RelationshipType.values.firstWhere(
          (e) =>
              e.name.toLowerCase() ==
              (args['relationship_type']?.toString() ?? '').trim().toLowerCase(),
          orElse: () => RelationshipType.delegation,
        );
        final rel = AgentRelationship(
          id: _uuid.v4(),
          workspaceId: workspaceId,
          sourceAgentId: src.id,
          targetAgentId: tgt.id,
          type: relType,
          label: args['relationship_label']?.toString(),
        );
        await agentRepo.saveRelationship(rel);
        onMutated?.call('agents');
        return jsonEncode({
          'connected': true,
          'relationshipId': rel.id,
          'source': src.name,
          'target': tgt.name,
          'type': rel.type.name,
        });

      case 'disconnect':
        final relId = (args['relationship_id']?.toString() ?? '').trim();
        if (relId.isEmpty) {
          throw Exception('Field "relationship_id" is required to disconnect.');
        }
        await agentRepo.deleteRelationship(relId);
        onMutated?.call('agents');
        return jsonEncode({'disconnected': true, 'relationshipId': relId});

      case 'list_conversations':
        final agent = await _resolveAgent(args['agent_id']?.toString() ?? '');
        if (agent == null) throw Exception('Agent not found.');
        final res = await agentRepo.loadResources(agent.id);
        return jsonEncode([
          for (final c in res.conversations)
            {
              'id': c.id,
              'title': c.title,
              'channel': c.channel.name,
              'updatedAt': c.updatedAt.toIso8601String(),
            },
        ]);

      case 'read_messages':
        final cid = (args['conversation_id']?.toString() ?? '').trim();
        if (cid.isEmpty) throw Exception('conversation_id is required.');
        final msgs = await agentRepo.listMessages(cid);
        return jsonEncode([
          for (final m in msgs.take(80))
            {
              'id': m.id,
              'role': m.role,
              'content': m.content,
              'createdAt': m.createdAt.toIso8601String(),
            },
        ]);

      case 'rename_conversation':
        final agent = await _resolveAgent(args['agent_id']?.toString() ?? '');
        if (agent == null) throw Exception('Agent not found.');
        final cid = (args['conversation_id']?.toString() ?? '').trim();
        final title = (args['title']?.toString() ?? '').trim();
        if (cid.isEmpty || title.isEmpty) {
          throw Exception('conversation_id and title are required.');
        }
        final res = await agentRepo.loadResources(agent.id);
        final conv = res.conversations.where((c) => c.id == cid).firstOrNull;
        if (conv == null) throw Exception('Conversation "$cid" not found.');
        await agentRepo.saveConversation(
          AgentConversation(
            id: conv.id,
            agentId: conv.agentId,
            title: title,
            updatedAt: DateTime.now(),
            channel: conv.channel,
            peerAgentId: conv.peerAgentId,
          ),
        );
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({'renamed': true, 'id': cid, 'title': title});

      case 'delete_conversation':
        final cid = (args['conversation_id']?.toString() ?? '').trim();
        if (cid.isEmpty) throw Exception('conversation_id is required.');
        await agentRepo.deleteConversation(cid);
        onMutated?.call('agent_resources');
        return jsonEncode({'deleted': true, 'conversationId': cid});

      case 'list_logs':
        final agent = await _resolveAgent(args['agent_id']?.toString() ?? '');
        if (agent == null) throw Exception('Agent not found.');
        final logs = await agentRepo.listExecutionLogs(agent.id);
        return jsonEncode([
          for (final l in logs.take(25))
            {
              'id': l.id,
              'type': l.executionType.wireName,
              'status': l.status.wireName,
              'summary': l.summary,
              'modelRef': l.modelRef,
              'durationMs': l.durationMs,
              'startedAt': l.startedAt.toIso8601String(),
              if (l.errorDetail != null) 'error': l.errorDetail,
            },
        ]);

      default:
        throw Exception('Unsupported antic_manage_agents action: "$action".');
    }
  }

  Future<void> _applySoulPatch(AgentSoul base, Map<String, dynamic> m) async {
    await agentRepo.saveSoul(
      base.copyWith(
        purpose: m['purpose']?.toString(),
        personality: m['personality']?.toString(),
        systemInstructions: m['systemInstructions']?.toString(),
        behavioralPrinciples: m['behavioralPrinciples']?.toString(),
        constraints: m['constraints']?.toString(),
        identityNotes: m['identityNotes']?.toString(),
      ),
    );
  }

  Future<void> _applyBrainPatch(AgentBrain base, Map<String, dynamic> m) async {
    String? primaryId = base.primaryModelId;
    String nextModelName = m['modelName']?.toString() ?? base.modelName;
    String nextProvider = m['provider']?.toString() ?? base.provider;
    if (m.containsKey('primaryModelId')) {
      final raw = m['primaryModelId']?.toString().trim() ?? '';
      primaryId = raw.isEmpty ? null : raw;
      if (primaryId != null) {
        final models = await modelRepo.listModels(workspaceId);
        final found = models
            .where(
              (x) =>
                  x.id == primaryId ||
                  x.name == primaryId ||
                  x.modelIdentifier == primaryId,
            )
            .firstOrNull;
        if (found != null) {
          primaryId = found.id;
          nextModelName = found.name;
          if (found.providerConnectionId != null) {
            final providers = await modelRepo.listProviders(workspaceId);
            final prov = providers
                .where((p) => p.id == found.providerConnectionId)
                .firstOrNull;
            if (prov != null) nextProvider = prov.name;
          }
        }
      }
    }
    String? fallbackId = base.fallbackModelId;
    if (m.containsKey('fallbackModelId')) {
      final raw = m['fallbackModelId']?.toString().trim() ?? '';
      fallbackId = raw.isEmpty ? null : raw;
    }
    await agentRepo.saveBrain(
      base.copyWith(
        provider: nextProvider,
        modelName: nextModelName,
        fallbackModel: m['fallbackModel']?.toString(),
        primaryModelId: () => primaryId,
        fallbackModelId: () => fallbackId,
        reasoningMode: m['reasoningMode']?.toString(),
        autonomyLevel: m['autonomyLevel']?.toString(),
        delegationStrategy: m['delegationStrategy']?.toString(),
        planningBehavior: m['planningBehavior']?.toString(),
        taskDecomposition: m['taskDecomposition']?.toString(),
        contextManagement: m['contextManagement']?.toString(),
        decisionStrategy: m['decisionStrategy']?.toString(),
        responseStyle: m['responseStyle']?.toString(),
        errorHandling: m['errorHandling']?.toString(),
        temperature: (m['temperature'] as num?)?.toDouble(),
        topP: (m['topP'] as num?)?.toDouble(),
        maxTokens: (m['maxTokens'] as num?)?.toInt(),
        toolCallingEnabled: m['toolCallingEnabled'] is bool
            ? m['toolCallingEnabled'] as bool
            : null,
        memoryRetrievalMode: m['memoryRetrievalMode']?.toString(),
        memoryRetentionPolicy: m['memoryRetentionPolicy']?.toString(),
        scheduleMode: m['scheduleMode']?.toString(),
        scheduleExpression: m['scheduleExpression']?.toString(),
        isLocalModel:
            m['isLocalModel'] is bool ? m['isLocalModel'] as bool : null,
        apiCredentialRef: m['apiCredentialRef']?.toString(),
      ),
    );
  }

  Future<void> _applyPermissionsPatch(
    AgentPermissions base,
    Map<String, dynamic> m,
  ) async {
    bool? b(String camel, String snake) {
      final v = m[camel] ?? m[snake];
      return v is bool ? v : null;
    }
    await agentRepo.savePermissions(
      base.copyWith(
        readKnowledge: b('readKnowledge', 'read_knowledge'),
        executeTools: b('executeTools', 'execute_tools'),
        canDelegate: b('canDelegate', 'can_delegate'),
        canCommunicate: b('canCommunicate', 'can_communicate'),
        allowExternalNetwork:
            b('allowExternalNetwork', 'allow_external_network'),
        allowInboundInvocation:
            b('allowInboundInvocation', 'allow_inbound_invocation'),
        restrictToHierarchy:
            b('restrictToHierarchy', 'restrict_to_hierarchy'),
        writeWorkspaceFiles:
            b('writeWorkspaceFiles', 'write_workspace_files'),
        accessSharedKnowledge:
            b('accessSharedKnowledge', 'access_shared_knowledge'),
        accessMemory: b('accessMemory', 'access_memory'),
        allowToolWrite: b('allowToolWrite', 'allow_tool_write'),
        allowToolDelete: b('allowToolDelete', 'allow_tool_delete'),
        allowManualExecution:
            b('allowManualExecution', 'allow_manual_execution'),
        allowScheduledExecution:
            b('allowScheduledExecution', 'allow_scheduled_execution'),
        allowEventExecution:
            b('allowEventExecution', 'allow_event_execution'),
      ),
    );
  }

  static String _normKey(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '');

  static T? _matchItem<T>(
    Iterable<T> items,
    String? rawQuery,
    String Function(T) getId,
    String Function(T) getName,
  ) {
    final q = (rawQuery ?? '').trim();
    if (q.isEmpty) return null;
    final lower = q.toLowerCase();
    final norm = _normKey(q);
    for (final item in items) {
      if (getId(item) == q) return item;
    }
    if (q.length >= 6) {
      final prefixHits = [
        for (final item in items)
          if (getId(item).toLowerCase().startsWith(lower)) item,
      ];
      if (prefixHits.length == 1) return prefixHits.first;
    }
    for (final item in items) {
      if (getName(item).trim().toLowerCase() == lower) return item;
    }
    if (norm.isNotEmpty) {
      for (final item in items) {
        if (_normKey(getName(item)) == norm) return item;
      }
    }
    return null;
  }

  Future<String> _manageCapabilities(Map<String, dynamic> args) async {
    final agent = await _resolveAgent(args['agent_id']?.toString() ?? '');
    if (agent == null) {
      throw Exception('Agent "${args['agent_id']}" not found.');
    }
    final target = (args['target']?.toString() ?? '').trim().toLowerCase();
    final action = (args['action']?.toString() ?? '').trim().toLowerCase();
    final itemId = (args['item_id']?.toString() ?? '').trim();
    final data = args['data'] is Map
        ? Map<String, dynamic>.from(args['data'] as Map)
        : <String, dynamic>{};
    final res = await agentRepo.loadResources(agent.id);

    switch (target) {
      case 'skill':
        if (action == 'list') {
          return jsonEncode([
            for (final s in res.skills)
              {
                'id': s.id,
                'name': s.name,
                'description': s.description,
                'instructions': s.instructions,
                'enabled': s.enabled,
                'version': s.version,
                'source': s.source,
              },
          ]);
        }
        if (action == 'delete') {
          final targetQuery = itemId.isNotEmpty
              ? itemId
              : (data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
          final matched = _matchItem(
            res.skills,
            targetQuery,
            (s) => s.id,
            (s) => s.name,
          );
          final delId = matched?.id ?? targetQuery;
          if (delId.isEmpty) throw Exception('item_id is required to delete skill.');
          await agentRepo.deleteSkill(delId);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({'deleted': true, 'target': 'skill', 'id': delId});
        }
        final existing =
            _matchItem(res.skills, itemId, (s) => s.id, (s) => s.name) ??
            _matchItem(
              res.skills,
              data['name']?.toString(),
              (s) => s.id,
              (s) => s.name,
            );
        final name = (data['name']?.toString() ?? existing?.name ?? '').trim();
        if (name.isEmpty) throw Exception('Skill data.name is required.');
        final skill = AgentSkill(
          id: existing?.id ?? (itemId.isNotEmpty ? itemId : _uuid.v4()),
          agentId: agent.id,
          name: name,
          description: data['description']?.toString() ?? existing?.description ?? '',
          enabled: data['enabled'] is bool
              ? data['enabled'] as bool
              : (existing?.enabled ?? true),
          instructions: data['instructions']?.toString() ?? existing?.instructions ?? '',
          version: data['version']?.toString() ?? existing?.version ?? '1.0.0',
          source: data['source']?.toString() ?? existing?.source ?? 'Local',
          filesJson: data['filesJson']?.toString() ?? existing?.filesJson ?? '[]',
        );
        await agentRepo.saveSkill(skill);
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({
          'saved': true,
          'target': 'skill',
          'id': skill.id,
          'name': skill.name,
        });

      case 'tool':
        if (action == 'list') {
          return jsonEncode([
            for (final t in res.tools)
              {
                'id': t.id,
                'name': t.name,
                'description': t.description,
                'enabled': t.enabled,
                'permissionLevel': t.permissionLevel,
                'source': t.source,
                'inputSchemaJson': t.inputSchemaJson,
                'configJson': t.configJson,
              },
          ]);
        }
        if (action == 'delete') {
          final targetQuery = itemId.isNotEmpty
              ? itemId
              : (data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
          final matched = _matchItem(
            res.tools,
            targetQuery,
            (t) => t.id,
            (t) => t.name,
          );
          final delId = matched?.id ?? targetQuery;
          if (delId.isEmpty) throw Exception('item_id is required to delete tool.');
          await agentRepo.deleteTool(delId);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({'deleted': true, 'target': 'tool', 'id': delId});
        }
        final existing =
            _matchItem(res.tools, itemId, (t) => t.id, (t) => t.name) ??
            _matchItem(
              res.tools,
              data['name']?.toString(),
              (t) => t.id,
              (t) => t.name,
            );
        final name = (data['name']?.toString() ?? existing?.name ?? '').trim();
        if (name.isEmpty) throw Exception('Tool data.name is required.');
        final tool = AgentTool(
          id: existing?.id ?? (itemId.isNotEmpty ? itemId : _uuid.v4()),
          agentId: agent.id,
          name: name,
          description: data['description']?.toString() ?? existing?.description ?? '',
          enabled: data['enabled'] is bool
              ? data['enabled'] as bool
              : (existing?.enabled ?? true),
          permissionLevel:
              data['permissionLevel']?.toString() ?? existing?.permissionLevel ?? 'Read',
          inputSchemaJson: data['inputSchemaJson']?.toString() ??
              existing?.inputSchemaJson ??
              '{"type":"object","properties":{}}',
          source: data['source']?.toString() ?? existing?.source ?? 'Builtin',
          configJson: data['configJson']?.toString() ?? existing?.configJson ?? '{}',
        );
        await agentRepo.saveTool(tool);
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({
          'saved': true,
          'target': 'tool',
          'id': tool.id,
          'name': tool.name,
        });

      case 'mcp':
        if (action == 'list') {
          return jsonEncode([
            for (final m in res.mcpServers)
              {
                'id': m.id,
                'name': m.name,
                'endpoint': m.endpoint,
                'transport': m.transport,
                'status': m.status,
                'enabled': m.enabled,
                'toolsSummary': m.toolsSummary,
              },
          ]);
        }
        if (action == 'delete') {
          final targetQuery = itemId.isNotEmpty
              ? itemId
              : (data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
          final matched = _matchItem(
            res.mcpServers,
            targetQuery,
            (m) => m.id,
            (m) => m.name,
          );
          final delId = matched?.id ?? targetQuery;
          if (delId.isEmpty) throw Exception('item_id is required to delete MCP server.');
          await agentRepo.deleteMcpServer(delId);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({'deleted': true, 'target': 'mcp', 'id': delId});
        }
        if (action == 'connect') {
          final srv =
              _matchItem(res.mcpServers, itemId, (m) => m.id, (m) => m.name) ??
              _matchItem(
                res.mcpServers,
                data['name']?.toString(),
                (m) => m.id,
                (m) => m.name,
              );
          if (srv == null) throw Exception('MCP server "$itemId" not found.');
          final client = mcpClient ?? McpClientService(Dio());
          final disc = await client.connectAndDiscover(srv);
          final updated = srv.copyWith(
            status: disc.connected ? 'connected' : 'error',
            toolsSummary: disc.tools
                .map((t) => t['name']?.toString() ?? '')
                .where((s) => s.isNotEmpty)
                .join(', '),
            discoveredToolsJson: jsonEncode(disc.tools),
            lastError: () => disc.error,
            lastCheckedAt: () => DateTime.now(),
          );
          await agentRepo.saveMcpServer(updated);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({
            'connected': disc.connected,
            'toolsDiscovered': disc.tools.length,
            if (disc.error != null) 'error': disc.error,
          });
        }
        final existing =
            _matchItem(res.mcpServers, itemId, (m) => m.id, (m) => m.name) ??
            _matchItem(
              res.mcpServers,
              data['name']?.toString(),
              (m) => m.id,
              (m) => m.name,
            );
        final name = (data['name']?.toString() ?? existing?.name ?? '').trim();
        final endpoint =
            (data['endpoint']?.toString() ?? existing?.endpoint ?? '').trim();
        if (name.isEmpty || endpoint.isEmpty) {
          throw Exception('MCP data.name and data.endpoint are required.');
        }
        final srv = AgentMcpServer(
          id: existing?.id ?? (itemId.isNotEmpty ? itemId : _uuid.v4()),
          agentId: agent.id,
          name: name,
          endpoint: endpoint,
          status: existing?.status ?? 'disconnected',
          toolsSummary: existing?.toolsSummary ?? '',
          description: data['description']?.toString() ?? existing?.description ?? '',
          transport:
              data['transport']?.toString() ?? existing?.transport ?? 'streamable_http',
          argsJson: data['argsJson']?.toString() ?? existing?.argsJson ?? '[]',
          envJson: data['envJson']?.toString() ?? existing?.envJson ?? '{}',
          authHeader: data['authHeader']?.toString() ?? existing?.authHeader ?? '',
          enabled: data['enabled'] is bool
              ? data['enabled'] as bool
              : (existing?.enabled ?? true),
        );
        await agentRepo.saveMcpServer(srv);
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({
          'saved': true,
          'target': 'mcp',
          'id': srv.id,
          'name': srv.name,
        });

      case 'memory':
        if (action == 'list') {
          return jsonEncode([
            for (final m in res.memories)
              {
                'id': m.id,
                'title': m.title,
                'content': m.content,
                'tier': m.tier.wireName,
                'kind': m.kind.wireName,
                'category': m.category,
              },
          ]);
        }
        if (action == 'delete') {
          final targetQuery = itemId.isNotEmpty
              ? itemId
              : (data['id']?.toString() ??
                        data['title']?.toString() ??
                        data['name']?.toString() ??
                        '')
                    .trim();
          final matched = _matchItem(
            res.memories,
            targetQuery,
            (m) => m.id,
            (m) => m.title,
          );
          final delId = matched?.id ?? targetQuery;
          if (delId.isEmpty) throw Exception('item_id is required to delete memory.');
          await agentRepo.deleteMemory(delId);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({'deleted': true, 'target': 'memory', 'id': delId});
        }
        final existingMem =
            _matchItem(res.memories, itemId, (m) => m.id, (m) => m.title) ??
            _matchItem(
              res.memories,
              data['title']?.toString(),
              (m) => m.id,
              (m) => m.title,
            );
        final title =
            (data['title']?.toString() ?? existingMem?.title ?? '').trim();
        final content =
            (data['content']?.toString() ?? existingMem?.content ?? '').trim();
        if (title.isEmpty || content.isEmpty) {
          throw Exception('Memory data.title and data.content are required.');
        }
        final mem = AgentMemoryItem(
          id: existingMem?.id ?? (itemId.isNotEmpty ? itemId : _uuid.v4()),
          agentId: agent.id,
          title: title,
          content: content,
          category: data['category']?.toString() ?? 'General',
          tier: MemoryTier.fromWire(data['tier']?.toString() ?? 'long_term'),
          kind: MemoryKind.fromWire(data['kind']?.toString() ?? 'semantic'),
          source: 'ANTIC Tool',
          createdAt: DateTime.now(),
        );
        await agentRepo.saveMemory(mem);
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({
          'saved': true,
          'target': 'memory',
          'id': mem.id,
          'title': mem.title,
        });

      case 'trigger':
        final triggers = await triggerStore.listForAgent(workspaceId, agent.id);
        if (action == 'list') {
          return jsonEncode([for (final t in triggers) t.toJson()]);
        }
        if (action == 'history') {
          final hist = await triggerStore.listHistory(workspaceId, agent.id);
          return jsonEncode([for (final h in hist.take(40)) h.toJson()]);
        }
        if (action == 'fire') {
          final targetTrig =
              _matchItem(triggers, itemId, (t) => t.id, (t) => t.name) ??
              _matchItem(
                triggers,
                data['name']?.toString(),
                (t) => t.id,
                (t) => t.name,
              ) ??
              triggers.firstOrNull;
          if (targetTrig == null) {
            throw Exception('Trigger not found to fire.');
          }
          final firedAt = DateTime.now().toUtc();
          final rec = TriggerActivationRecord(
            id: _uuid.v4(),
            triggerId: targetTrig.id,
            triggerName: targetTrig.name,
            agentId: agent.id,
            eventId: _uuid.v4(),
            status: TriggerActivationStatus.completed,
            attempts: 1,
            durationMs: 0,
            timestamp: firedAt,
            outputPreview:
                'Triggered "${targetTrig.name}" (${targetTrig.category.wireName}) via platform API.',
          );
          await triggerStore.recordHistory(workspaceId, rec);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({
            'fired': true,
            'triggerId': targetTrig.id,
            'triggerName': targetTrig.name,
            'activationId': rec.id,
          });
        }
        if (action == 'delete') {
          final targetQuery = itemId.isNotEmpty
              ? itemId
              : (data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
          final matched = _matchItem(
            triggers,
            targetQuery,
            (t) => t.id,
            (t) => t.name,
          );
          final delId = matched?.id ?? targetQuery;
          if (delId.isEmpty) throw Exception('item_id is required to delete trigger.');
          await triggerStore.deleteTrigger(workspaceId, agent.id, delId);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({'deleted': true, 'target': 'trigger', 'id': delId});
        }
        final existing =
            _matchItem(triggers, itemId, (t) => t.id, (t) => t.name) ??
            _matchItem(
              triggers,
              data['name']?.toString(),
              (t) => t.id,
              (t) => t.name,
            );
        final name = (data['name']?.toString() ?? existing?.name ?? '').trim();
        if (name.isEmpty) throw Exception('Trigger data.name is required.');
        final cat = TriggerCategory.fromWire(
          data['category']?.toString() ?? existing?.category.wireName,
        );
        final src = TriggerEventSource.fromWire(
          (data['eventSource'] ?? data['event_source'])?.toString() ??
              existing?.eventSource.wireName ??
              TriggerEventSource.forCategory(cat).first.wireName,
        );
        TriggerCondition? cond = existing?.condition;
        if (data['condition'] is Map) {
          final cm = Map<String, dynamic>.from(data['condition'] as Map);
          final f = (cm['field']?.toString() ?? '').trim();
          final op = (cm['operator']?.toString() ?? '==').trim();
          final v = cm['value']?.toString() ?? '';
          if (f.isNotEmpty) {
            cond = TriggerCondition(field: f, operator: op, value: v);
          }
        }
        final trig = AgentTrigger(
          id: existing?.id ?? (itemId.isNotEmpty ? itemId : _uuid.v4()),
          agentId: agent.id,
          workspaceId: workspaceId,
          name: name,
          description: data['description']?.toString() ?? existing?.description ?? '',
          category: cat,
          eventSource: src,
          enabled: data['enabled'] is bool
              ? data['enabled'] as bool
              : (existing?.enabled ?? true),
          scheduleExpression:
              (data['scheduleExpression'] ??
                      data['schedule_expression'] ??
                      data['schedule'])
                  ?.toString() ??
              existing?.scheduleExpression ??
              '',
          timezone: data['timezone']?.toString() ?? existing?.timezone ?? 'UTC',
          eventTopic:
              (data['eventTopic'] ?? data['event_topic'])?.toString() ??
              existing?.eventTopic ??
              '',
          condition: cond,
          inputPayloadTemplate:
              (data['inputPayloadTemplate'] ??
                      data['promptTemplate'] ??
                      data['prompt_template'])
                  ?.toString() ??
              existing?.inputPayloadTemplate ??
              '',
          executionPolicy:
              (existing?.executionPolicy ?? const TriggerExecutionPolicy())
                  .copyWith(
                    cooldownSeconds:
                        ((data['cooldownSeconds'] ?? data['cooldown_seconds'])
                                as num?)
                            ?.toInt(),
                    maxRetries:
                        ((data['maxRetries'] ?? data['max_retries']) as num?)
                            ?.toInt(),
                  ),
        );
        await triggerStore.saveTrigger(trig);
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({
          'saved': true,
          'target': 'trigger',
          'id': trig.id,
          'name': trig.name,
        });

      case 'knowledge':
        if (action == 'list') {
          return jsonEncode([
            for (final k in res.knowledgeFiles)
              {
                'id': k.id,
                'name': k.name,
                'sourceType': k.sourceType,
                'sizeLabel': k.sizeLabel,
                'indexed': k.indexed,
                'filePath': k.filePath,
              },
          ]);
        }
        if (action == 'delete') {
          final targetQuery = itemId.isNotEmpty
              ? itemId
              : (data['id']?.toString() ??
                        data['name']?.toString() ??
                        data['title']?.toString() ??
                        '')
                    .trim();
          final matched = _matchItem(
            res.knowledgeFiles,
            targetQuery,
            (k) => k.id,
            (k) => k.name,
          );
          final delId = matched?.id ?? targetQuery;
          if (delId.isEmpty) throw Exception('item_id is required to delete knowledge item.');
          await agentRepo.deleteKnowledgeFile(delId);
          onMutated?.call('agent_resources', agentId: agent.id);
          return jsonEncode({'deleted': true, 'target': 'knowledge', 'id': delId});
        }
        final existingK =
            _matchItem(res.knowledgeFiles, itemId, (k) => k.id, (k) => k.name) ??
            _matchItem(
              res.knowledgeFiles,
              (data['name'] ?? data['title'])?.toString(),
              (k) => k.id,
              (k) => k.name,
            );
        final name =
            ((data['name'] ?? data['title'])?.toString() ?? existingK?.name ?? '')
                .trim();
        final content =
            ((data['content'] ?? data['contentExcerpt'] ?? data['text'])
                        ?.toString() ??
                    existingK?.contentExcerpt ??
                    '')
                .trim();
        if (name.isEmpty || content.isEmpty) {
          throw Exception('Knowledge data.name and data.content are required.');
        }
        final kItem = AgentKnowledgeFile(
          id: existingK?.id ?? (itemId.isNotEmpty ? itemId : _uuid.v4()),
          agentId: agent.id,
          name: name,
          sourceType: data['sourceType']?.toString() ?? 'Note',
          sizeLabel: '${content.length} chars',
          indexed: data['indexed'] is bool ? data['indexed'] as bool : true,
          filePath: data['filePath']?.toString() ?? '',
          contentExcerpt: content,
        );
        await agentRepo.saveKnowledgeFile(kItem);
        onMutated?.call('agent_resources', agentId: agent.id);
        return jsonEncode({
          'saved': true,
          'target': 'knowledge',
          'id': kItem.id,
          'name': kItem.name,
        });

      default:
        throw Exception('Unsupported capability target: "$target".');
    }
  }

  Future<String> _manageModelsAndRuntime(Map<String, dynamic> args) async {
    final action = (args['action']?.toString() ?? '').trim().toLowerCase();
    final data = args['data'] is Map
        ? Map<String, dynamic>.from(args['data'] as Map)
        : <String, dynamic>{};

    switch (action) {
      case 'list_models':
        final models = await modelRepo.listModels(workspaceId);
        return jsonEncode([
          for (final m in models)
            {
              'id': m.id,
              'name': m.name,
              'modelIdentifier': m.modelIdentifier,
              'category': m.category.wireName,
              'source': m.source.wireName,
              'format': m.format.name,
              'providerConnectionId': m.providerConnectionId,
              'inferenceStatus': m.inferenceStatus.name,
              'inferenceNotes': m.inferenceNotes,
            },
        ]);

      case 'acquire_model':
      case 'create_model':
        final rawSource =
            (data['source']?.toString() ?? '').trim().toLowerCase();
        if (action == 'acquire_model' &&
            (rawSource == 'ollama' || rawSource == 'ollama_library') &&
            (data['pull'] == true || data['download'] == true)) {
          return _manageModelsAndRuntime({
            'action': 'pull_ollama_model',
            'model_id': args['model_id'],
            'data': data,
          });
        }
        final sourceRepo =
            ((data['sourceRepo'] ?? data['source_repo'] ?? data['repoId'] ?? data['repo_id'] ?? data['url'] ?? data['downloadUrl'])
                    ?.toString() ??
                '')
                .trim();
        final localPath =
            ((data['localPath'] ?? data['local_path'] ?? data['path'])
                    ?.toString() ??
                '')
                .trim();
        final rawName = (data['name']?.toString() ?? '').trim();
        final rawIdent = ((data['modelIdentifier'] ??
                    data['model_identifier'] ??
                    data['identifier'] ??
                    data['model'])
                ?.toString() ??
            '')
            .trim();
        final inferredIdent = rawIdent.isNotEmpty
            ? rawIdent
            : (sourceRepo.isNotEmpty
                ? sourceRepo
                : (localPath.isNotEmpty ? localPath.split(RegExp(r'[/\\]')).last : rawName));
        final name = rawName.isNotEmpty
            ? rawName
            : (inferredIdent.contains('/') ? inferredIdent.split('/').last : inferredIdent);
        final identifier = inferredIdent.isNotEmpty ? inferredIdent : name;
        if (name.isEmpty || identifier.isEmpty) {
          throw Exception('data.name (or data.repoId / data.url / data.localPath) is required.');
        }
        final source = rawSource.isNotEmpty
            ? ModelAcquisitionSource.fromWire(
                rawSource == 'huggingface' || rawSource == 'hf'
                    ? 'hugging_face'
                    : (rawSource == 'url' || rawSource == 'direct'
                        ? 'direct_url'
                        : (rawSource == 'local' || rawSource == 'import'
                            ? 'local_import'
                            : (rawSource == 'ollama' ? 'ollama_library' : rawSource))),
              )
            : (sourceRepo.startsWith('http://') || sourceRepo.startsWith('https://')
                ? ModelAcquisitionSource.directUrl
                : (sourceRepo.contains('/')
                    ? ModelAcquisitionSource.huggingFace
                    : (localPath.isNotEmpty
                        ? ModelAcquisitionSource.localImport
                        : ModelAcquisitionSource.providerApi)));
        final category = data['category'] != null
            ? ModelCategory.fromWire(data['category']?.toString())
            : (source == ModelAcquisitionSource.providerApi
                ? ModelCategory.remoteApi
                : ModelCategory.localArtifact);
        final format = ModelFormat.values.firstWhere(
          (f) =>
              f.name.toLowerCase() ==
              (data['format']?.toString() ?? '').trim().toLowerCase(),
          orElse: () {
            final lowerRef = '$identifier $sourceRepo $localPath'.toLowerCase();
            if (lowerRef.contains('.gguf')) return ModelFormat.gguf;
            if (lowerRef.contains('.safetensors')) return ModelFormat.safetensors;
            if (lowerRef.contains('.onnx')) return ModelFormat.onnx;
            if (source == ModelAcquisitionSource.ollamaLibrary) {
              return ModelFormat.ollamaBlob;
            }
            return category == ModelCategory.remoteApi
                ? ModelFormat.remoteApi
                : ModelFormat.other;
          },
        );
        String capsJson = '["text_generation"]';
        final rawCaps = data['capabilitiesJson'] ?? data['capabilities'];
        if (rawCaps is String && rawCaps.trim().isNotEmpty) {
          capsJson = rawCaps.trim();
        } else if (rawCaps is List && rawCaps.isNotEmpty) {
          capsJson = jsonEncode(rawCaps.map((e) => e.toString()).toList());
        }
        final created = WorkspaceModel(
          id: _uuid.v4(),
          workspaceId: workspaceId,
          name: name,
          modelIdentifier: identifier,
          category: category,
          source: source,
          format: format,
          quantization: (data['quantization']?.toString() ?? '').trim(),
          architecture: (data['architecture']?.toString() ?? '').trim(),
          sourceRepo: sourceRepo,
          localPath: localPath,
          capabilitiesJson: capsJson,
          providerConnectionId: data['providerConnectionId']?.toString(),
          inferenceStatus: InferenceConfigStatus.values.firstWhere(
            (s) =>
                s.name.toLowerCase() ==
                (data['inferenceStatus']?.toString() ?? '').trim().toLowerCase(),
            orElse: () => category == ModelCategory.remoteApi ||
                    data['providerConnectionId'] != null
                ? InferenceConfigStatus.ready
                : InferenceConfigStatus.notConfigured,
          ),
          inferenceNotes: data['inferenceNotes']?.toString() ??
              (source == ModelAcquisitionSource.huggingFace
                  ? 'Acquired from Hugging Face ($sourceRepo)'
                  : (source == ModelAcquisitionSource.directUrl
                      ? 'Acquired from Direct URL ($sourceRepo)'
                      : (source == ModelAcquisitionSource.localImport
                          ? 'Imported from local path ($localPath)'
                          : ''))),
          createdAt: DateTime.now(),
        );
        await modelRepo.saveModel(created);
        onMutated?.call('models');
        return jsonEncode({
          'created': true,
          'acquired': action == 'acquire_model',
          'modelId': created.id,
          'name': created.name,
          'modelIdentifier': created.modelIdentifier,
          'source': created.source.wireName,
          'format': created.format.name,
          'sourceRepo': created.sourceRepo,
          'localPath': created.localPath,
        });

      case 'update_model':
        final targetId = (args['model_id']?.toString() ?? data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
        final models = await modelRepo.listModels(workspaceId);
        final model = _matchItem(models, targetId, (m) => m.id, (m) => m.name) ??
            _matchItem(models, targetId, (m) => m.id, (m) => m.modelIdentifier);
        if (model == null) {
          throw Exception('Model "$targetId" not found in this workspace.');
        }
        final updated = model.copyWith(
          name: (data['name']?.toString().trim().isNotEmpty == true)
              ? data['name'].toString().trim()
              : null,
          modelIdentifier:
              (data['modelIdentifier']?.toString().trim().isNotEmpty == true)
                  ? data['modelIdentifier'].toString().trim()
                  : null,
          localPath: data.containsKey('localPath')
              ? data['localPath']?.toString()
              : null,
          quantization: data.containsKey('quantization')
              ? data['quantization']?.toString()
              : null,
          providerConnectionId: data.containsKey('providerConnectionId')
              ? () => data['providerConnectionId']?.toString()
              : null,
          inferenceNotes: data['inferenceNotes']?.toString(),
        );
        await modelRepo.saveModel(updated);
        onMutated?.call('models');
        return jsonEncode({
          'updated': true,
          'modelId': updated.id,
          'name': updated.name,
        });

      case 'delete_model':
        final targetId = (args['model_id']?.toString() ?? data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
        final models = await modelRepo.listModels(workspaceId);
        final model = _matchItem(models, targetId, (m) => m.id, (m) => m.name) ??
            _matchItem(models, targetId, (m) => m.id, (m) => m.modelIdentifier);
        if (model == null) throw Exception('Model "$targetId" not found.');
        await modelRepo.deleteModel(model.id);
        onMutated?.call('models');
        return jsonEncode({'deleted': true, 'modelId': model.id, 'name': model.name});

      case 'test_model':
        final targetId = (args['model_id']?.toString() ?? data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
        final models = await modelRepo.listModels(workspaceId);
        final model = _matchItem(models, targetId, (m) => m.id, (m) => m.name) ??
            _matchItem(models, targetId, (m) => m.id, (m) => m.modelIdentifier);
        if (model == null) throw Exception('Model "$targetId" not found.');
        final providers = await modelRepo.listProviders(workspaceId);
        final provider = model.providerConnectionId == null
            ? null
            : providers
                .where((p) => p.id == model.providerConnectionId)
                .firstOrNull;
        if (provider == null) {
          throw Exception('No provider connection linked to "${model.name}".');
        }
        final gw = modelGateway;
        if (gw == null) {
          throw Exception('Model gateway unavailable in this context.');
        }
        final prompt = (data['prompt']?.toString().trim().isNotEmpty == true)
            ? data['prompt'].toString().trim()
            : 'Reply with OK.';
        final sw = Stopwatch()..start();
        try {
          final resp = await gw.executeInteraction(
            provider: provider,
            request: AnticInteractionRequest(
              modelIdentifier: model.modelIdentifier,
              maxTokens: 64,
              temperature: 0.0,
              stream: false,
              messages: [AnticInteractionMessage.human(prompt)],
            ),
          );
          sw.stop();
          await modelRepo.saveModel(
            model.copyWith(
              inferenceStatus: InferenceConfigStatus.ready,
              inferenceNotes:
                  'Verified via live tool test (${sw.elapsedMilliseconds}ms).',
            ),
          );
          onMutated?.call('models');
          return jsonEncode({
            'ok': true,
            'modelId': model.id,
            'name': model.name,
            'latencyMs': sw.elapsedMilliseconds,
            'reply': resp.text.trim(),
          });
        } catch (e) {
          sw.stop();
          await modelRepo.saveModel(
            model.copyWith(
              inferenceStatus: InferenceConfigStatus.unavailable,
              inferenceNotes: '$e',
            ),
          );
          onMutated?.call('models');
          return jsonEncode({
            'ok': false,
            'modelId': model.id,
            'error': e.toString().replaceFirst('Exception: ', ''),
          });
        }

      case 'pull_ollama_model':
        final tag = (data['model']?.toString() ??
                data['modelIdentifier']?.toString() ??
                args['model_id']?.toString() ??
                '')
            .trim();
        if (tag.isEmpty) {
          throw Exception('data.model (e.g. "llama3.2:3b") is required to pull from Ollama.');
        }
        final providers = await modelRepo.listProviders(workspaceId);
        var ollama = providers
            .where((p) => p.kind == ProviderKind.ollama)
            .firstOrNull;
        if (ollama == null) {
          ollama = ProviderConnection(
            id: _uuid.v4(),
            workspaceId: workspaceId,
            kind: ProviderKind.ollama,
            name: 'Local Ollama',
            endpointUrl: 'http://127.0.0.1:11434',
          );
          await modelRepo.saveProvider(ollama);
        }
        final ws = await workspaceRepo.findById(workspaceId);
        final host = await _resolveRemoteHost();
        final resolved = RemoteProxyResolver.resolveUrl(
          ollama.endpointUrl,
          kind: ProviderKind.ollama,
          workspace: ws,
          authToken: host?.token ?? '',
        );
        final base = resolved.endpointUrl.replaceAll(RegExp(r'/$'), '');
        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(minutes: 15),
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        final pullRes = await dio.post<dynamic>(
          '$base/api/pull',
          data: {'name': tag, 'stream': false},
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              ...resolved.headers,
            },
          ),
        );
        if (pullRes.statusCode != 200) {
          throw Exception(
            'Ollama pull failed (HTTP ${pullRes.statusCode}): ${pullRes.data}',
          );
        }
        final existingModels = await modelRepo.listModels(workspaceId);
        final existingM = existingModels
            .where((m) => m.modelIdentifier == tag || m.name == tag)
            .firstOrNull;
        final savedModel = existingM ??
            WorkspaceModel(
              id: _uuid.v4(),
              workspaceId: workspaceId,
              name: tag,
              modelIdentifier: tag,
              category: ModelCategory.localArtifact,
              source: ModelAcquisitionSource.ollamaLibrary,
              format: ModelFormat.ollamaBlob,
              providerConnectionId: ollama.id,
              inferenceStatus: InferenceConfigStatus.ready,
              inferenceNotes: 'Pulled via Ollama',
              createdAt: DateTime.now(),
            );
        await modelRepo.saveModel(savedModel);
        onMutated?.call('models');
        return jsonEncode({
          'pulled': true,
          'modelId': savedModel.id,
          'model': tag,
          'status': pullRes.data is Map
              ? (pullRes.data as Map)['status']
              : 'success',
        });

      case 'list_media':
        final media = await modelRepo.listGeneratedMedia(workspaceId);
        return jsonEncode([
          for (final item in media)
            {
              'id': item.id,
              'modelId': item.modelId,
              'task': item.task.wireName,
              'prompt': item.prompt,
              'mimeType': item.mimeType,
              'width': item.width,
              'height': item.height,
              'filePath': item.filePath,
              'createdAt': item.createdAt.toIso8601String(),
            },
        ]);

      case 'search_hub_models':
        final source =
            (data['source']?.toString() ?? 'huggingface').trim().toLowerCase();
        final query = (data['query']?.toString() ?? '').trim();
        if (query.isEmpty) {
          throw Exception('data.query is required for search_hub_models.');
        }
        final acq = modelAcquisition;
        if (acq == null) {
          throw Exception('Model acquisition service is unavailable here.');
        }
        if (source == 'ollama') {
          final page = await acq.searchOllamaCatalog(query);
          return jsonEncode({
            'source': 'ollama',
            'query': query,
            'results': [
              for (final r in page.items.take(15))
                {
                  'name': r.name,
                  'slug': r.slug,
                  'description': r.description,
                  'pulls': r.pullCountLabel,
                  'sizes': r.parameterSizes,
                },
            ],
          });
        }
        final hfResults = await acq.searchHuggingFace(query);
        return jsonEncode({
          'source': 'huggingface',
          'query': query,
          'results': [
            for (final r in hfResults.take(15))
              {
                'repoId': r.repoId,
                'author': r.author,
                'downloads': r.downloads,
                'likes': r.likes,
                'pipelineTag': r.pipelineTag,
              },
          ],
        });

      case 'generate_media':
        final prompt = (data['prompt']?.toString() ?? '').trim();
        if (prompt.isEmpty) {
          throw Exception('data.prompt is required for generate_media.');
        }
        final reqTaskStr =
            (data['task']?.toString() ?? 'text_to_image').trim().toLowerCase();
        final task = reqTaskStr.contains('video')
            ? MediaGenerationTask.textToVideo
            : MediaGenerationTask.textToImage;
        final allModels = await modelRepo.listModels(workspaceId);
        final mediaModels = allModels.where((m) {
          final caps = ModelCapabilitiesResolver.resolve(m);
          return task == MediaGenerationTask.textToVideo
              ? caps.supports(ModelModalityCapability.textToVideo)
              : caps.supports(ModelModalityCapability.imageGeneration);
        }).toList(growable: false);
        final rawModelId = (args['model_id']?.toString() ??
                data['model_id']?.toString() ??
                data['modelId']?.toString() ??
                '')
            .trim();
        WorkspaceModel? chosen;
        if (rawModelId.isNotEmpty) {
          chosen = allModels
              .where(
                (m) =>
                    m.id == rawModelId ||
                    m.name.toLowerCase() == rawModelId.toLowerCase() ||
                    m.modelIdentifier.toLowerCase() == rawModelId.toLowerCase(),
              )
              .firstOrNull;
        }
        if (chosen == null) {
          return jsonEncode({
            'requiresModelSelection': true,
            'message': mediaModels.isEmpty
                ? 'No dedicated image/video model is registered in this workspace yet. Ask the user to pick/pull an image model in Models Hub (or generate SVG/pixel art directly if they prefer).'
                : 'Multiple or unspecified image/video models available. Prompt the user to select which model to use (you may emit an antic-action select card), then call generate_media again with model_id.',
            'availableMediaModels': [
              for (final m in mediaModels)
                {
                  'id': m.id,
                  'name': m.name,
                  'modelIdentifier': m.modelIdentifier,
                  'category': m.category.wireName,
                },
            ],
          });
        }
        final cb = onGenerateMedia;
        if (cb == null) {
          throw Exception('Media generation callback unavailable in this context.');
        }
        final item = await cb(
          modelId: chosen.id,
          prompt: prompt,
          negativePrompt:
              (data['negativePrompt'] ?? data['negative_prompt'])?.toString(),
          width: (data['width'] as num?)?.toInt(),
          height: (data['height'] as num?)?.toInt(),
          task: task,
        );
        if (item == null) {
          throw Exception('Media generation did not return an output artifact.');
        }
        onMutated?.call('models');
        return jsonEncode({
          'generated': true,
          'id': item.id,
          'model': chosen.name,
          'task': item.task.wireName,
          'filePath': item.filePath,
          'width': item.width,
          'height': item.height,
        });

      case 'delete_media':
        final mediaId = (args['media_id']?.toString() ??
                data['id']?.toString() ??
                '')
            .trim();
        if (mediaId.isEmpty) throw Exception('media_id is required.');
        await modelRepo.deleteGeneratedMedia(mediaId);
        onMutated?.call('models');
        return jsonEncode({'deleted': true, 'mediaId': mediaId});

      case 'list_providers':
        final providers = await modelRepo.listProviders(workspaceId);
        return jsonEncode([
          for (final p in providers)
            {
              'id': p.id,
              'name': p.name,
              'kind': p.kind.name,
              'endpointUrl': p.endpointUrl,
              'isConnected': p.isConnected,
              'hasApiKey': p.apiKey.trim().isNotEmpty,
            },
        ]);

      case 'save_provider':
        final provId = (args['provider_id']?.toString() ?? '').trim();
        final existingList = await modelRepo.listProviders(workspaceId);
        final existing = provId.isEmpty
            ? null
            : existingList.where((p) => p.id == provId || p.name == provId).firstOrNull;
        final name = (data['name']?.toString() ?? existing?.name ?? '').trim();
        final endpoint =
            (data['endpointUrl']?.toString() ?? existing?.endpointUrl ?? '').trim();
        if (name.isEmpty || endpoint.isEmpty) {
          throw Exception('Provider data.name and data.endpointUrl are required.');
        }
        final kind = ProviderKind.values.firstWhere(
          (k) =>
              k.name.toLowerCase() ==
              (data['kind']?.toString() ?? existing?.kind.name ?? '')
                  .trim()
                  .toLowerCase(),
          orElse: () => existing?.kind ?? ProviderKind.openaiCompatible,
        );
        final rawReqTpl = data['requestTemplate']?.toString().trim() ?? '';
        final parsedTpl = rawReqTpl.isEmpty
            ? existing?.requestTemplate
            : ProviderRequestTemplateKind.values
                .where(
                  (t) =>
                      t.name.toLowerCase() == rawReqTpl.toLowerCase() ||
                      t.wireName.toLowerCase() == rawReqTpl.toLowerCase(),
                )
                .firstOrNull;
        final saved = ProviderConnection(
          id: existing?.id ?? (provId.isNotEmpty ? provId : _uuid.v4()),
          workspaceId: workspaceId,
          kind: kind,
          name: name,
          endpointUrl: endpoint,
          apiKey: data.containsKey('apiKey')
              ? (data['apiKey']?.toString() ?? '')
              : (existing?.apiKey ?? ''),
          requestTemplate: parsedTpl,
          templateConfigJson: data.containsKey('templateConfigJson')
              ? (data['templateConfigJson']?.toString() ?? '')
              : (existing?.templateConfigJson ?? ''),
          isConnected: existing?.isConnected ?? false,
        );
        await modelRepo.saveProvider(saved);
        onMutated?.call('models');
        return jsonEncode({
          'saved': true,
          'providerId': saved.id,
          'name': saved.name,
          'endpointUrl': saved.endpointUrl,
        });

      case 'delete_provider':
        final provId = (args['provider_id']?.toString() ?? data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
        final existingList = await modelRepo.listProviders(workspaceId);
        final existing = _matchItem(existingList, provId, (p) => p.id, (p) => p.name);
        if (existing == null) throw Exception('Provider "$provId" not found.');
        await modelRepo.deleteProvider(existing.id);
        onMutated?.call('models');
        return jsonEncode({'deleted': true, 'providerId': existing.id, 'name': existing.name});

      case 'verify_provider':
        final provId = (args['provider_id']?.toString() ?? data['id']?.toString() ?? data['name']?.toString() ?? '').trim();
        final existingList = await modelRepo.listProviders(workspaceId);
        final existing = _matchItem(existingList, provId, (p) => p.id, (p) => p.name);
        if (existing == null) throw Exception('Provider "$provId" not found.');
        final gw = modelGateway;
        if (gw == null) {
          throw Exception('Provider verification gateway not available in this context.');
        }
        final res = await gw.verifyConnection(existing);
        await modelRepo.saveProvider(
          existing.copyWith(isConnected: res.ok),
        );
        onMutated?.call('models');
        return jsonEncode({
          'ok': res.ok,
          'message': res.message,
          'discoveredModels': res.discoveredModels,
        });

      case 'list_conversations':
        final convs = await modelRepo.listPlaygroundConversations(workspaceId);
        return jsonEncode([
          for (final c in convs)
            {
              'id': c.id,
              'title': c.title,
              'modelId': c.modelId,
              'mode': c.mode.wireName,
              'temperature': c.temperature,
              'topP': c.topP,
              'maxTokens': c.maxTokens,
              'reasoningEffort': c.reasoningEffort,
              'updatedAt': c.updatedAt.toIso8601String(),
            },
        ]);

      case 'create_conversation':
        final models = await modelRepo.listModels(workspaceId);
        final modelId =
            (data['modelId']?.toString().trim().isNotEmpty == true)
                ? data['modelId'].toString().trim()
                : (models.isNotEmpty ? models.first.id : '');
        if (modelId.isEmpty) {
          throw Exception('No registered model available to create a conversation.');
        }
        final conv = ModelPlaygroundConversation(
          id: _uuid.v4(),
          workspaceId: workspaceId,
          modelId: modelId,
          title: (data['title']?.toString().trim().isNotEmpty == true)
              ? data['title'].toString().trim()
              : 'New Model Chat',
          systemPrompt: data['systemPrompt']?.toString() ?? '',
          temperature: (data['temperature'] as num?)?.toDouble() ?? 0.7,
          topP: (data['topP'] as num?)?.toDouble() ?? 0.95,
          maxTokens: (data['maxTokens'] as num?)?.toInt() ?? 2048,
          reasoningEffort: data['reasoningEffort']?.toString() ?? '',
          mode: PlaygroundMode.fromWire(data['mode']?.toString()),
          updatedAt: DateTime.now(),
        );
        await modelRepo.savePlaygroundConversation(conv);
        onMutated?.call('models');
        return jsonEncode({'created': true, 'conversationId': conv.id, 'title': conv.title});

      case 'update_conversation':
        final cid = (args['conversation_id']?.toString() ?? '').trim();
        final convs = await modelRepo.listPlaygroundConversations(workspaceId);
        final existing = convs.where((c) => c.id == cid).firstOrNull;
        if (existing == null) throw Exception('Conversation "$cid" not found.');
        final updated = existing.copyWith(
          title: (data['title']?.toString().trim().isNotEmpty == true)
              ? data['title'].toString().trim()
              : null,
          modelId: (data['modelId']?.toString().trim().isNotEmpty == true)
              ? data['modelId'].toString().trim()
              : null,
          systemPrompt: data['systemPrompt']?.toString(),
          temperature: (data['temperature'] as num?)?.toDouble(),
          topP: (data['topP'] as num?)?.toDouble(),
          maxTokens: (data['maxTokens'] as num?)?.toInt(),
          reasoningEffort: data['reasoningEffort']?.toString(),
          mode: data['mode'] != null
              ? PlaygroundMode.fromWire(data['mode'].toString())
              : null,
          updatedAt: DateTime.now(),
        );
        await modelRepo.savePlaygroundConversation(updated);
        onMutated?.call('models');
        return jsonEncode({'updated': true, 'conversationId': updated.id});

      case 'delete_conversation':
        final cid = (args['conversation_id']?.toString() ?? '').trim();
        if (cid.isEmpty) throw Exception('conversation_id is required.');
        await modelRepo.deletePlaygroundConversation(cid);
        onMutated?.call('models');
        return jsonEncode({'deleted': true, 'conversationId': cid});

      case 'runtime_status':
        return jsonEncode(await _fetchRuntimeStatusMap());

      case 'runtime_action':
        final cmd = (args['runtime_command']?.toString() ?? '').trim().toLowerCase();
        if (cmd.isEmpty) throw Exception('runtime_command is required.');
        if (await _isRemoteRuntimeContext()) {
          final host = await _resolveRemoteHost();
          if (host == null) {
            throw Exception('No connected ANTIC host server to execute runtime_action.');
          }
          final dio = Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(minutes: 2),
              validateStatus: (s) => s != null && s < 600,
            ),
          );
          final res = await dio.post<dynamic>(
            '${host.origin}/api/v1/runtime/action',
            data: {'action': cmd, ...data},
            options: Options(
              headers: {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
              },
            ),
          );
          if (res.statusCode == 200 && res.data is Map) {
            return jsonEncode(res.data);
          }
          final err = res.data is Map ? (res.data as Map)['error']?.toString() : null;
          throw Exception(err ?? 'Runtime action "$cmd" failed (HTTP ${res.statusCode}).');
        }
        final mgr = runtimeManager;
        if (mgr == null) {
          throw Exception('Managed runtime manager is unavailable in this context.');
        }
        switch (cmd) {
          case 'start':
            await mgr.start();
          case 'stop':
            await mgr.stop();
          case 'refresh':
            await mgr.initialize();
          case 'check_updates':
            await mgr.checkForUpdates(applyIfAutoUpdate: false);
          case 'install':
            await mgr.installOrReuse();
          case 'update':
            await mgr.update();
          case 'upgrade_packages':
            await mgr.upgradePackages();
          case 'repair':
            await mgr.repair();
          case 'uninstall':
            await mgr.uninstall();
          case 'set_version_prefs':
            final rawPrefs = data['preferences'] is Map ? data['preferences'] as Map : data;
            await mgr.setVersionPreferences(
              RuntimeVersionPreferences.fromJson(Map<String, dynamic>.from(rawPrefs)),
            );
          case 'set_hardware_scale':
            final rawScale = data['hardwareScale'] is Map ? data['hardwareScale'] as Map : data;
            await mgr.setHardwareScale(
              HardwareScaleConfig.fromJson(Map<String, dynamic>.from(rawScale)),
            );
          case 'connect_remote':
            await mgr.connectRemoteGpuWorker(
              url: (data['url']?.toString() ?? '').trim(),
              apiKey: (data['apiKey']?.toString() ?? '').trim(),
            );
          case 'disconnect_remote':
            await mgr.disconnectRemoteGpuWorker();
          default:
            throw Exception('Unsupported runtime_command: "$cmd".');
        }
        return jsonEncode(mgr.state.toLiveWireJson());

      default:
        throw Exception('Unsupported antic_manage_models_and_runtime action: "$action".');
    }
  }

  Future<String> _manageSettings(Map<String, dynamic> args) async {
    final scope = (args['scope']?.toString() ?? '').trim().toLowerCase();
    final action = (args['action']?.toString() ?? 'get').trim().toLowerCase();
    final targetId = (args['target_id']?.toString() ?? '').trim();
    final data = args['data'] is Map
        ? Map<String, dynamic>.from(args['data'] as Map)
        : <String, dynamic>{};

    switch (scope) {
      case 'workspace':
        if (action == 'list') {
          final page = await workspaceRepo.fetchPage(limit: 100);
          return jsonEncode([
            for (final w in page.items)
              {
                'id': w.id,
                'name': w.name,
                'description': w.description ?? '',
                'deployment': w.deployment.name,
                'location': w.location,
                'isActive': w.id == workspaceId,
              },
          ]);
        }
        if (action == 'create') {
          final name = (data['name']?.toString() ?? '').trim();
          final desc = data['description']?.toString().trim();
          if (name.isEmpty) throw Exception('data.name is required to create a workspace.');
          final hostSync = hostPanelSync;
          if (kIsWeb && hostSync != null && hostSync.isActive) {
            final ws = await hostSync.createHostWorkspace(
              name: name,
              description: desc,
            );
            onMutated?.call('workspace');
            return jsonEncode({'created': true, 'id': ws.id, 'name': ws.name});
          }
          final svc = workspaceService;
          if (svc != null && !kIsWeb) {
            final ws = await svc.create(
              CreateWorkspaceRequest(
                name: name,
                deployment: DeploymentType.local,
                description: desc,
              ),
            );
            onMutated?.call('workspace');
            return jsonEncode({'created': true, 'id': ws.id, 'name': ws.name});
          }
          final now = DateTime.now().toUtc();
          final ws = Workspace(
            id: _uuid.v4(),
            name: name,
            description: desc,
            deployment: DeploymentType.local,
            location: '/workspaces/$name',
            status: ConnectionStatus.ready,
            createdAt: now,
            lastUsedAt: now,
          );
          await workspaceRepo.save(ws);
          onMutated?.call('workspace');
          return jsonEncode({'created': true, 'id': ws.id, 'name': ws.name});
        }
        if (action == 'open_folder') {
          final folderPath = (data['path']?.toString() ??
                  data['location']?.toString() ??
                  '')
              .trim();
          if (folderPath.isEmpty) {
            throw Exception('data.path is required to open an existing folder as a workspace.');
          }
          final name = data['name']?.toString().trim();
          final desc = data['description']?.toString().trim();
          if (kIsWeb) {
            final host = await _resolveRemoteHost();
            if (host == null) {
              throw Exception('No connected ANTIC host server to open folder.');
            }
            final res = await Dio(
              BaseOptions(validateStatus: (s) => s != null && s < 600),
            ).post<dynamic>(
              '${host.origin}/api/v1/workspaces/from-folder',
              data: {
                'path': folderPath,
                if (name != null && name.isNotEmpty) 'name': name,
                if (desc != null && desc.isNotEmpty) 'description': desc,
              },
              options: Options(
                headers: {
                  'Content-Type': 'application/json',
                  if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
                },
              ),
            );
            if (res.statusCode != 200 && res.statusCode != 201) {
              final err = res.data is Map ? (res.data as Map)['error'] : res.data;
              throw Exception('open_folder failed (HTTP ${res.statusCode}): $err');
            }
            onMutated?.call('workspace');
            return jsonEncode(res.data);
          }
          final svc = workspaceService;
          if (svc == null) {
            throw Exception('WorkspaceService unavailable in this context.');
          }
          final opened = await svc.openExistingLocalFolder(
            location: folderPath,
            name: name,
            description: desc,
          );
          onMutated?.call('workspace');
          return jsonEncode({
            'opened': true,
            'id': opened.id,
            'name': opened.name,
            'location': opened.location,
          });
        }
        if (action == 'export_bundle') {
          final targetWsId = targetId.isNotEmpty ? targetId : workspaceId;
          final targetWs = await workspaceRepo.findById(targetWsId);
          if (targetWs == null) {
            throw Exception('Workspace "$targetWsId" not found.');
          }
          final syncSvc = WorkspaceSyncService(
            agentRepo: agentRepo,
            modelRepo: modelRepo,
            prefsStore: prefsStore,
            speechRepo: speechRepo,
            workspaceRepo: workspaceRepo,
          );
          final snap = await syncSvc.exportSnapshot(targetWsId);
          final bundle = WorkspaceBundleHelper.buildBundle(
            name: targetWs.name,
            description: targetWs.description,
            snapshot: snap,
          );
          final includeFull = data['include_bundle'] == true;
          final rawJson = jsonEncode(bundle);
          return jsonEncode({
            'exported': true,
            'workspaceId': targetWs.id,
            'name': targetWs.name,
            'bytes': rawJson.length,
            'agentsCount': (snap['agents'] is List) ? (snap['agents'] as List).length : 0,
            'modelsCount': (snap['models'] is List) ? (snap['models'] as List).length : 0,
            if (includeFull) 'bundleJson': rawJson,
          });
        }
        if (action == 'import_bundle') {
          final rawJson = data['bundle_json']?.toString() ??
              (data['bundle'] is Map ? jsonEncode(data['bundle']) : '');
          if (rawJson.trim().isEmpty) {
            throw Exception('data.bundle_json (or data.bundle object) is required.');
          }
          final parsed = WorkspaceBundleHelper.parseBundle(rawJson);
          final overrideName = (data['name']?.toString().trim().isNotEmpty == true)
              ? data['name'].toString().trim()
              : parsed.name;
          if (kIsWeb) {
            final host = await _resolveRemoteHost();
            if (host == null) {
              throw Exception('No connected ANTIC host server to import bundle.');
            }
            final res = await Dio(
              BaseOptions(validateStatus: (s) => s != null && s < 600),
            ).post<dynamic>(
              '${host.origin}/api/v1/workspaces/import',
              data: {
                'name': overrideName,
                if (parsed.description != null) 'description': parsed.description,
                'snapshot': parsed.snapshot,
                if (parsed.filesBase64.isNotEmpty) 'files': parsed.filesBase64,
              },
              options: Options(
                headers: {
                  'Content-Type': 'application/json',
                  if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
                },
              ),
            );
            if (res.statusCode != 200 && res.statusCode != 201) {
              final err = res.data is Map ? (res.data as Map)['error'] : res.data;
              throw Exception('import_bundle failed (HTTP ${res.statusCode}): $err');
            }
            onMutated?.call('workspace');
            return jsonEncode(res.data);
          }
          final now = DateTime.now().toUtc();
          final newWs = Workspace(
            id: _uuid.v4(),
            name: overrideName,
            description: parsed.description,
            deployment: DeploymentType.local,
            location: '/workspaces/$overrideName',
            status: ConnectionStatus.ready,
            createdAt: now,
            lastUsedAt: now,
          );
          await workspaceRepo.save(newWs);
          final rewritten = WorkspaceBundleHelper.rewriteSnapshotWorkspaceId(
            parsed.snapshot,
            newWs.id,
            newWorkspaceName: newWs.name,
            newWorkspaceDescription: newWs.description,
          );
          final syncSvc = WorkspaceSyncService(
            agentRepo: agentRepo,
            modelRepo: modelRepo,
            prefsStore: prefsStore,
            speechRepo: speechRepo,
            workspaceRepo: workspaceRepo,
          );
          await syncSvc.importSnapshot(newWs.id, rewritten);
          onMutated?.call('workspace');
          return jsonEncode({
            'imported': true,
            'id': newWs.id,
            'name': newWs.name,
            'agentCount': parsed.agentCount,
            'modelCount': parsed.modelCount,
          });
        }
        final wsIdToTarget = targetId.isNotEmpty ? targetId : workspaceId;
        final ws = await workspaceRepo.findById(wsIdToTarget);
        if (ws == null) throw Exception('Workspace "$wsIdToTarget" not found.');
        if (action == 'get') {
          return jsonEncode({
            'id': ws.id,
            'name': ws.name,
            'description': ws.description ?? '',
            'deployment': ws.deployment.name,
            'location': ws.location,
          });
        }
        if (action == 'delete') {
          if (ws.id == workspaceId) {
            throw Exception('Cannot delete the currently open active workspace.');
          }
          final hostSync = hostPanelSync;
          if (kIsWeb && hostSync != null && hostSync.isActive && hostSync.isHostOriginWorkspace(ws)) {
            await hostSync.deleteHostWorkspace(ws.id);
          } else if (workspaceService != null && !kIsWeb) {
            await workspaceService!.delete(ws.id);
          } else {
            await workspaceRepo.delete(ws.id);
          }
          onMutated?.call('workspace');
          return jsonEncode({'deleted': true, 'id': ws.id, 'name': ws.name});
        }
        // update
        final nextName = (data['name']?.toString().trim().isNotEmpty == true)
            ? data['name'].toString().trim()
            : ws.name;
        final nextDesc = data.containsKey('description')
            ? data['description']?.toString()
            : ws.description;
        final hostSync = hostPanelSync;
        Workspace updated;
        if (kIsWeb && hostSync != null && hostSync.isActive && hostSync.isHostOriginWorkspace(ws)) {
          updated = await hostSync.updateHostWorkspace(
            existing: ws,
            name: nextName,
            description: nextDesc,
          );
        } else if (workspaceService != null && !kIsWeb) {
          updated = await workspaceService!.update(
            UpdateWorkspaceRequest(
              id: ws.id,
              name: nextName,
              description: nextDesc,
            ),
          );
        } else {
          updated = ws.copyWith(name: nextName, description: nextDesc);
          await workspaceRepo.save(updated);
        }
        onMutated?.call('workspace');
        return jsonEncode({
          'updated': true,
          'scope': 'workspace',
          'id': updated.id,
          'name': updated.name,
          'description': updated.description ?? '',
        });

      case 'speech':
        if (action == 'list_connections') {
          final conns = await speechRepo.listConnections(workspaceId);
          return jsonEncode([
            for (final c in conns)
              {
                'id': c.id,
                'name': c.name,
                'kind': c.kind.name,
                'endpointUrl': c.endpointUrl,
                'enabled': c.enabled,
                'isConnected': c.isConnected,
                'hasApiKey': c.apiKey.trim().isNotEmpty,
              },
          ]);
        }
        if (action == 'save_connection') {
          final conns = await speechRepo.listConnections(workspaceId);
          final lookup = targetId.isNotEmpty
              ? targetId
              : (data['id']?.toString().trim().isNotEmpty == true
                  ? data['id'].toString().trim()
                  : (data['name']?.toString().trim() ?? ''));
          final existing = _matchItem(conns, lookup, (c) => c.id, (c) => c.name);
          final name = (data['name']?.toString() ?? existing?.name ?? '').trim();
          if (name.isEmpty) throw Exception('Speech connection data.name is required.');
          final rawEndpoint = ((data['endpointUrl'] ??
                      data['endpoint_url'] ??
                      data['endpoint'] ??
                      data['url'])
                  ?.toString() ??
              '')
              .trim();
          final rawKind = (data['kind']?.toString() ??
                  existing?.kind.name ??
                  '')
              .trim()
              .toLowerCase();
          final kind = SpeechProviderKind.values.firstWhere(
            (k) =>
                k.name.toLowerCase() == rawKind ||
                k.wireName.toLowerCase() == rawKind,
            orElse: () => existing?.kind ??
                (rawEndpoint.startsWith('http://') ||
                        rawEndpoint.startsWith('https://')
                    ? SpeechProviderKind.openai
                    : SpeechProviderKind.osNative),
          );
          final saved = SpeechProviderConnection(
            id: existing?.id ?? (targetId.isNotEmpty ? targetId : _uuid.v4()),
            workspaceId: workspaceId,
            kind: kind,
            name: name,
            endpointUrl: rawEndpoint.isNotEmpty
                ? rawEndpoint
                : (existing?.endpointUrl ?? kind.defaultEndpoint),
            apiKey: data.containsKey('apiKey')
                ? (data['apiKey']?.toString() ?? '')
                : (existing?.apiKey ?? ''),
            extraConfigJson:
                data['extraConfigJson']?.toString() ?? existing?.extraConfigJson ?? '{}',
            enabled: data['enabled'] is bool
                ? data['enabled'] as bool
                : (existing?.enabled ?? true),
            isConnected: existing?.isConnected ?? false,
          );
          await speechRepo.saveConnection(saved);
          onMutated?.call('speech');
          return jsonEncode({'saved': true, 'id': saved.id, 'name': saved.name});
        }
        if (action == 'delete_connection') {
          final lookup = targetId.isNotEmpty
              ? targetId
              : (data['id']?.toString().trim().isNotEmpty == true
                  ? data['id'].toString().trim()
                  : (data['name']?.toString().trim() ?? ''));
          if (lookup.isEmpty) throw Exception('target_id is required to delete speech connection.');
          final conns = await speechRepo.listConnections(workspaceId);
          final existing = _matchItem(conns, lookup, (c) => c.id, (c) => c.name);
          final idToDelete = existing?.id ?? lookup;
          await speechRepo.deleteConnection(idToDelete);
          onMutated?.call('speech');
          return jsonEncode({'deleted': true, 'id': idToDelete, 'name': existing?.name ?? lookup});
        }
        if (action == 'test_connection') {
          final conns = await speechRepo.listConnections(workspaceId);
          final conn = targetId.isEmpty
              ? conns.firstOrNull
              : _matchItem(conns, targetId, (c) => c.id, (c) => c.name);
          if (conn == null) throw Exception('Speech connection "$targetId" not found.');
          final ctrl = speechController;
          if (ctrl == null) {
            throw Exception('Speech controller unavailable in this context.');
          }
          final cap = await ctrl.testAndDiscoverConnection(conn);
          if (cap == null) {
            return jsonEncode({
              'ok': false,
              'connectionId': conn.id,
              'error': ctrl.currentError ?? 'Failed to discover capabilities.',
            });
          }
          return jsonEncode({
            'ok': true,
            'connectionId': conn.id,
            'name': conn.name,
            'voicesCount': cap.voices.length,
            'sampleVoices': [
              for (final v in cap.voices.take(15))
                {'id': v.id, 'name': v.name, 'language': v.language},
            ],
            'languages': cap.languages.take(20).toList(),
          });
        }
        if (action == 'speak') {
          final text = (data['text']?.toString() ?? '').trim();
          if (text.isEmpty) throw Exception('data.text is required for speech.speak.');
          final ctrl = speechController;
          if (ctrl == null) {
            throw Exception('Speech controller unavailable in this context.');
          }
          await ctrl.speakMessage(
            messageId: 'tool-speak-${DateTime.now().millisecondsSinceEpoch}',
            text: text,
            agentId: data['agent_id']?.toString(),
            overrideVoiceId: data['voice_id']?.toString(),
            overrideSpeed: (data['speed'] as num?)?.toDouble(),
          );
          return jsonEncode({'speaking': true, 'length': text.length});
        }
        if (action == 'stop_speaking') {
          final ctrl = speechController;
          if (ctrl != null) await ctrl.stopSpeaking();
          return jsonEncode({'stopped': true});
        }
        final current = await speechRepo.getSettings(workspaceId);
        if (action == 'get') {
          return jsonEncode({
            'voiceEnabled': current.ttsVolume > 0.0,
            'ttsVoiceId': current.ttsVoiceId,
            'ttsLanguage': current.ttsLanguage,
            'ttsSpeed': current.ttsSpeed,
            'ttsPitch': current.ttsPitch,
            'ttsVolume': current.ttsVolume,
            'sttLanguage': current.sttLanguage,
            'sttAutoDetect': current.sttAutoDetect,
            'sttMicrophoneId': current.sttMicrophoneId,
            'autoSpeakResponses': current.autoSpeakResponses,
            'continuousVoiceMode': current.continuousVoiceMode,
            'defaultTtsConnectionId': current.defaultTtsConnectionId,
            'defaultSttConnectionId': current.defaultSttConnectionId,
          });
        }
        final rawVol = data['ttsVolume'] ?? data['tts_volume'] ?? data['volume'];
        var nextVolume =
            (rawVol as num?)?.toDouble() ?? current.ttsVolume;
        final rawVoiceEnabled = data['voiceEnabled'] ?? data['voice_enabled'];
        if (rawVoiceEnabled is bool) {
          nextVolume = rawVoiceEnabled
              ? (nextVolume <= 0.0 ? 1.0 : nextVolume)
              : 0.0;
        }
        final rawSpeed = data['ttsSpeed'] ?? data['tts_speed'] ?? data['speed'];
        final rawPitch = data['ttsPitch'] ?? data['tts_pitch'] ?? data['pitch'];
        final rawAutoDetect = data['sttAutoDetect'] ?? data['stt_auto_detect'];
        final rawAutoSpeak =
            data['autoSpeakResponses'] ?? data['auto_speak_responses'];
        final rawContVoice =
            data['continuousVoiceMode'] ?? data['continuous_voice_mode'];
        final updated = current.copyWith(
          ttsVoiceId: (data['ttsVoiceId'] ?? data['tts_voice_id'])?.toString(),
          ttsLanguage:
              (data['ttsLanguage'] ?? data['tts_language'])?.toString(),
          ttsSpeed: (rawSpeed as num?)?.toDouble(),
          ttsPitch: (rawPitch as num?)?.toDouble(),
          ttsVolume: nextVolume,
          sttLanguage:
              (data['sttLanguage'] ?? data['stt_language'])?.toString(),
          sttAutoDetect: rawAutoDetect is bool ? rawAutoDetect : null,
          sttMicrophoneId:
              (data['sttMicrophoneId'] ?? data['stt_microphone_id'])?.toString(),
          autoSpeakResponses: rawAutoSpeak is bool ? rawAutoSpeak : null,
          continuousVoiceMode: rawContVoice is bool ? rawContVoice : null,
          defaultTtsConnectionId:
              data.containsKey('defaultTtsConnectionId') ||
                  data.containsKey('default_tts_connection_id')
              ? () => (data['defaultTtsConnectionId'] ??
                      data['default_tts_connection_id'])
                  ?.toString()
              : null,
          defaultSttConnectionId:
              data.containsKey('defaultSttConnectionId') ||
                  data.containsKey('default_stt_connection_id')
              ? () => (data['defaultSttConnectionId'] ??
                      data['default_stt_connection_id'])
                  ?.toString()
              : null,
        );
        await speechRepo.saveSettings(updated);
        onMutated?.call('speech');
        return jsonEncode({
          'updated': true,
          'scope': 'speech',
          'voiceEnabled': updated.ttsVolume > 0.0,
          'ttsSpeed': updated.ttsSpeed,
          'ttsLanguage': updated.ttsLanguage,
          'sttLanguage': updated.sttLanguage,
        });

      case 'playground_policy':
        final raw = await agentRepo.readStudioPref(
          workspaceId,
          'playground_tool_policy',
        );
        final current = PlaygroundToolPermissionPolicy.decode(raw);
        if (action == 'get') {
          return jsonEncode(current.toJson());
        }
        bool? b(String k) => data[k] is bool ? data[k] as bool : null;
        final updated = current.copyWith(
          allowFilesystemRead: b('allowFilesystemRead'),
          allowFilesystemWrite: b('allowFilesystemWrite'),
          allowFilesystemDelete: b('allowFilesystemDelete'),
          allowOutsideWorkspaceAccess: b('allowOutsideWorkspaceAccess'),
          allowTerminal: b('allowTerminal'),
          allowDevTools: b('allowDevTools'),
          allowConversationRecall: b('allowConversationRecall'),
          allowWebSearch: b('allowWebSearch'),
          requireApprovalForOutsideWorkspace:
              b('requireApprovalForOutsideWorkspace'),
          requireApprovalForDestructive: b('requireApprovalForDestructive'),
          requireApprovalForInstallOrPrivileged:
              b('requireApprovalForInstallOrPrivileged'),
          requireApprovalForNetwork: b('requireApprovalForNetwork'),
          enableStructuredToolFallback: b('enableStructuredToolFallback'),
        );
        await agentRepo.writeStudioPref(
          workspaceId,
          'playground_tool_policy',
          updated.encode(),
        );
        onMutated?.call('playground_policy');
        return jsonEncode({
          'updated': true,
          'scope': 'playground_policy',
          'policy': updated.toJson(),
        });

      case 'studio':
        if (action == 'get') {
          return jsonEncode({
            'view_mode': (await agentRepo.readStudioPref(workspaceId, 'view_mode')) ?? 'radial',
            'sidebar_dock': (await agentRepo.readStudioPref(workspaceId, 'sidebar_dock')) ?? 'right',
            'sidebar_expanded':
                ((await agentRepo.readStudioPref(workspaceId, 'sidebar_expanded')) ?? 'true') ==
                    'true',
          });
        }
        Object? studioVal(String snake, String camel) =>
            data[snake] ?? data[camel] ?? args[snake] ?? args[camel];
        final rawVm = studioVal('view_mode', 'viewMode');
        if (rawVm != null) {
          final vm = rawVm.toString().trim().toLowerCase();
          if (const {'radial', 'tree', 'graph'}.contains(vm)) {
            await agentRepo.writeStudioPref(workspaceId, 'view_mode', vm);
          }
        }
        final rawSd = studioVal('sidebar_dock', 'sidebarDock');
        if (rawSd != null) {
          final sd = rawSd.toString().trim().toLowerCase();
          if (const {'left', 'right', 'top', 'bottom'}.contains(sd)) {
            await agentRepo.writeStudioPref(workspaceId, 'sidebar_dock', sd);
          }
        }
        final rawExp = studioVal('sidebar_expanded', 'sidebarExpanded');
        if (rawExp is bool) {
          await agentRepo.writeStudioPref(
            workspaceId,
            'sidebar_expanded',
            '$rawExp',
          );
        }
        final rawSec = studioVal('active_section', 'section');
        if (rawSec != null) {
          final sec = rawSec.toString().trim().toLowerCase();
          if (const {'agent_studio', 'models', 'workspace', 'settings'}
              .contains(sec)) {
            await agentRepo.writeStudioPref(workspaceId, 'active_section', sec);
          }
        }
        onMutated?.call('agents');
        return jsonEncode({
          'updated': true,
          'scope': 'studio',
          'view_mode': await agentRepo.readStudioPref(workspaceId, 'view_mode'),
          'sidebar_dock': await agentRepo.readStudioPref(workspaceId, 'sidebar_dock'),
          'active_section':
              await agentRepo.readStudioPref(workspaceId, 'active_section'),
        });

      case 'app':
        final profileName = (await prefsStore.read('profile_name')) ?? '';
        final themeMode = (await prefsStore.read('theme_mode')) ?? 'dark';
        var darkPal = AnticPaletteColors.tryFromJson(
              await prefsStore.read('dark_palette_json'),
              fallback: AnticPalettePresets.darkEmerald,
            ) ??
            AnticPalettePresets.darkEmerald;
        var lightPal = AnticPaletteColors.tryFromJson(
              await prefsStore.read('light_palette_json'),
              fallback: AnticPalettePresets.lightEmerald,
            ) ??
            AnticPalettePresets.lightEmerald;
        if (action == 'get') {
          return jsonEncode({
            'profile_name': profileName,
            'theme_mode': themeMode,
            'dark_palette': _paletteSummary(darkPal),
            'light_palette': _paletteSummary(lightPal),
            'available_dark_presets': [
              for (final p in AnticPalettePresets.darkPresets) p.name,
            ],
            'available_light_presets': [
              for (final p in AnticPalettePresets.lightPresets) p.name,
            ],
          });
        }
        Object? appVal(String snake, String camel) =>
            data[snake] ?? data[camel] ?? args[snake] ?? args[camel];
        var nextName = profileName;
        var nextTheme = themeMode;
        final rawProfileName = appVal('profile_name', 'profileName');
        if (rawProfileName != null && rawProfileName.toString().trim().isNotEmpty) {
          nextName = rawProfileName.toString().trim();
          await prefsStore.write('profile_name', nextName);
        }
        var rawThemeMode =
            appVal('theme_mode', 'themeMode') ?? data['theme'] ?? data['mode'];
        if (rawThemeMode == null) {
          if (data['light_mode'] == true || data['lightMode'] == true) {
            rawThemeMode = 'light';
          } else if (data['dark_mode'] == true || data['darkMode'] == true) {
            rawThemeMode = 'dark';
          } else {
            final hasLightHint =
                appVal('light_palette_preset', 'lightPalettePreset') != null ||
                appVal('light_palette', 'lightPalette') != null;
            final hasDarkHint =
                appVal('dark_palette_preset', 'darkPalettePreset') != null ||
                appVal('dark_palette', 'darkPalette') != null;
            if (hasLightHint && !hasDarkHint) {
              rawThemeMode = 'light';
            } else if (hasDarkHint && !hasLightHint) {
              rawThemeMode = 'dark';
            }
          }
        }
        if (rawThemeMode != null) {
          final rawTheme = rawThemeMode.toString().trim().toLowerCase();
          if (rawTheme == 'dark' || rawTheme == 'light') {
            nextTheme = rawTheme;
            await prefsStore.write('theme_mode', nextTheme);
          }
        }
        AnticPaletteColors? matchPreset(
          List<AnticPaletteColors> presets,
          Object? raw,
        ) {
          if (raw == null || raw is Map) return null;
          final s = raw.toString().trim();
          if (s.isEmpty) return null;
          final norm = _normKey(s);
          final lower = s.toLowerCase();
          for (final p in presets) {
            if (_normKey(p.name) == norm || p.name.toLowerCase().contains(lower)) {
              return p;
            }
          }
          // Friendly color-word fallback for natural implicit prompts (e.g. "blue daytime", "purple")
          if (lower.contains('blue') || lower.contains('cobalt')) {
            return presets
                .where((p) => p.name.toLowerCase().contains('cobalt') || p.name.toLowerCase().contains('sapphire'))
                .firstOrNull;
          }
          if (lower.contains('purple') || lower.contains('violet') || lower.contains('amethyst')) {
            return presets
                .where((p) => p.name.toLowerCase().contains('amethyst'))
                .firstOrNull;
          }
          if (lower.contains('emerald') || lower.contains('green')) {
            return presets
                .where((p) => p.name.toLowerCase().contains('emerald'))
                .firstOrNull;
          }
          return null;
        }

        final rawDarkPreset =
            appVal('dark_palette_preset', 'darkPalettePreset') ??
            (appVal('dark_palette', 'darkPalette') is String
                ? appVal('dark_palette', 'darkPalette')
                : null) ??
            (nextTheme == 'dark'
                ? (data['palette'] ?? data['palette_preset'] ?? data['color_scheme'])
                : null);
        final matchedDark = matchPreset(
          AnticPalettePresets.darkPresets,
          rawDarkPreset,
        );
        if (matchedDark != null) {
          darkPal = matchedDark;
          await prefsStore.write('dark_palette_json', jsonEncode(darkPal.toJson()));
        }
        final rawLightPreset =
            appVal('light_palette_preset', 'lightPalettePreset') ??
            (appVal('light_palette', 'lightPalette') is String
                ? appVal('light_palette', 'lightPalette')
                : null) ??
            (nextTheme == 'light'
                ? (data['palette'] ?? data['palette_preset'] ?? data['color_scheme'])
                : null);
        final matchedLight = matchPreset(
          AnticPalettePresets.lightPresets,
          rawLightPreset,
        );
        if (matchedLight != null) {
          lightPal = matchedLight;
          await prefsStore.write('light_palette_json', jsonEncode(lightPal.toJson()));
        }
        final rawDarkPal = appVal('dark_palette', 'darkPalette');
        if (rawDarkPal is Map) {
          final m = Map<String, dynamic>.from(rawDarkPal);
          darkPal = darkPal.copyWith(
            name: m['name']?.toString().trim().isNotEmpty == true
                ? m['name'].toString().trim()
                : 'Custom Dark',
            primary: _parseColor(m['primary']),
            accent: _parseColor(m['accent']),
            background: _parseColor(m['background']),
            text: _parseColor(m['text']),
          );
          await prefsStore.write('dark_palette_json', jsonEncode(darkPal.toJson()));
        }
        final rawLightPal = appVal('light_palette', 'lightPalette');
        if (rawLightPal is Map) {
          final m = Map<String, dynamic>.from(rawLightPal);
          lightPal = lightPal.copyWith(
            name: m['name']?.toString().trim().isNotEmpty == true
                ? m['name'].toString().trim()
                : 'Custom Light',
            primary: _parseColor(m['primary']),
            accent: _parseColor(m['accent']),
            background: _parseColor(m['background']),
            text: _parseColor(m['text']),
          );
          await prefsStore.write('light_palette_json', jsonEncode(lightPal.toJson()));
        }
        onMutated?.call('app_prefs');
        return jsonEncode({
          'updated': true,
          'scope': 'app',
          'profile_name': nextName,
          'theme_mode': nextTheme,
          'dark_palette': _paletteSummary(darkPal),
          'light_palette': _paletteSummary(lightPal),
        });

      case 'host_server':
        return _manageHostServer(action, targetId, data);

      default:
        throw Exception('Unsupported settings scope: "$scope".');
    }
  }

  Future<String> _manageHostServer(
    String action,
    String targetId,
    Map<String, dynamic> data,
  ) async {
    final hostCtrl = localHostController;
    switch (action) {
      case 'get':
      case 'status':
        if (hostCtrl != null && !kIsWeb) {
          final s = hostCtrl.currentState;
          return jsonEncode({
            'supported': s.isSupported,
            'serverRunning': s.serverRunning,
            'port': s.port,
            'localUrl': s.localUrl,
            'tunnelRunning': s.tunnelRunning,
            'publicUrl': s.publicUrl,
            'tunnelStatus': s.tunnelStatus,
            'minimizeToTrayOnClose': s.minimizeToTrayOnClose,
            'customHostname': s.customHostname,
            'hasAccessToken': s.accessToken.trim().isNotEmpty,
            if (s.lastError != null) 'lastError': s.lastError,
          });
        }
        final host = await _resolveRemoteHost();
        if (host == null) {
          return jsonEncode({'connected': false});
        }
        final res = await Dio(
          BaseOptions(validateStatus: (s) => s != null && s < 600),
        ).get<dynamic>(
          '${host.origin}/api/v1/health',
          options: Options(
            headers: {
              'Accept': 'application/json',
              if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
            },
          ),
        );
        return jsonEncode({
          'origin': host.origin,
          'hasToken': host.token.isNotEmpty,
          'healthStatus': res.statusCode,
          'health': res.data,
        });

      case 'start_server':
        if (hostCtrl == null || kIsWeb) {
          throw Exception('start_server is only available on Desktop Host.');
        }
        await hostCtrl.startLocalServer(port: (data['port'] as num?)?.toInt());
        return jsonEncode({
          'serverRunning': hostCtrl.currentState.serverRunning,
          'localUrl': hostCtrl.currentState.localUrl,
        });

      case 'stop_server':
        if (hostCtrl == null || kIsWeb) {
          throw Exception('stop_server is only available on Desktop Host.');
        }
        await hostCtrl.stopLocalServer();
        return jsonEncode({'serverRunning': hostCtrl.currentState.serverRunning});

      case 'start_tunnel':
        if (hostCtrl == null || kIsWeb) {
          throw Exception('start_tunnel is only available on Desktop Host.');
        }
        await hostCtrl.startCloudflareTunnel();
        return jsonEncode({
          'tunnelRunning': hostCtrl.currentState.tunnelRunning,
          'publicUrl': hostCtrl.currentState.publicUrl,
        });

      case 'stop_tunnel':
        if (hostCtrl == null || kIsWeb) {
          throw Exception('stop_tunnel is only available on Desktop Host.');
        }
        await hostCtrl.stopCloudflareTunnel();
        return jsonEncode({'tunnelRunning': hostCtrl.currentState.tunnelRunning});

      case 'set_minimize_to_tray':
        if (hostCtrl == null || kIsWeb) {
          throw Exception('set_minimize_to_tray is only available on Desktop Host.');
        }
        final enabled = data['enabled'] == true;
        await hostCtrl.setMinimizeToTray(enabled);
        return jsonEncode({'minimizeToTrayOnClose': hostCtrl.currentState.minimizeToTrayOnClose});

      case 'rotate_token':
        if (hostCtrl == null || kIsWeb) {
          throw Exception('rotate_token is only available on Desktop Host.');
        }
        await hostCtrl.rotateAccessToken();
        return jsonEncode({'rotated': true, 'hasAccessToken': hostCtrl.currentState.accessToken.isNotEmpty});

      case 'list_api_tokens':
      case 'create_api_token':
      case 'revoke_api_token':
      case 'list_sessions':
        final host = await _resolveRemoteHost();
        final origin = host?.origin ??
            ((hostCtrl != null && hostCtrl.currentState.localUrl.isNotEmpty)
                ? hostCtrl.currentState.localUrl
                : '');
        final token = host?.token.isNotEmpty == true
            ? host!.token
            : (hostCtrl?.currentState.accessToken ?? '');
        if (origin.isEmpty) {
          throw Exception('No running ANTIC host server available for "$action".');
        }
        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 8),
            receiveTimeout: const Duration(seconds: 15),
            validateStatus: (s) => s != null && s < 600,
          ),
        );
        final headers = {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        };
        if (action == 'list_sessions') {
          final r = await dio.get<dynamic>(
            '$origin/api/v1/auth/sessions',
            options: Options(headers: headers),
          );
          return jsonEncode(r.data);
        }
        if (action == 'list_api_tokens') {
          final r = await dio.get<dynamic>(
            '$origin/api/v1/auth/tokens',
            options: Options(headers: headers),
          );
          return jsonEncode(r.data);
        }
        if (action == 'create_api_token') {
          final name = (data['name']?.toString().trim().isNotEmpty == true)
              ? data['name'].toString().trim()
              : 'Agent Token';
          final r = await dio.post<dynamic>(
            '$origin/api/v1/auth/tokens',
            data: {'name': name},
            options: Options(headers: headers),
          );
          return jsonEncode(r.data);
        }
        // revoke_api_token — resolve by exact ID, prefix, name, or slug so
        // natural prompts like "revoke Temp PAT" never hit a 404.
        final tokQuery = targetId.isNotEmpty
            ? targetId
            : (data['id']?.toString().trim().isNotEmpty == true
                  ? data['id'].toString().trim()
                  : (data['name']?.toString().trim() ?? ''));
        if (tokQuery.isEmpty) {
          throw Exception('target_id (or token name) is required to revoke API token.');
        }
        var tokId = tokQuery;
        try {
          final listRes = await dio.get<dynamic>(
            '$origin/api/v1/auth/tokens',
            options: Options(headers: headers),
          );
          final rawTokens = (listRes.data is Map
              ? (listRes.data as Map)['tokens']
              : null);
          if (rawTokens is List) {
            final maps = rawTokens
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList(growable: false);
            final matched = _matchItem<Map<String, dynamic>>(
              maps,
              tokQuery,
              (m) => m['id']?.toString() ?? '',
              (m) => m['name']?.toString() ?? '',
            );
            if (matched != null && (matched['id']?.toString() ?? '').isNotEmpty) {
              tokId = matched['id'].toString();
            }
          }
        } catch (_) {}
        final r = await dio.delete<dynamic>(
          '$origin/api/v1/auth/tokens/$tokId',
          options: Options(headers: headers),
        );
        return jsonEncode({'revoked': r.statusCode == 200, 'id': tokId});

      default:
        throw Exception('Unsupported host_server action: "$action".');
    }
  }
}
