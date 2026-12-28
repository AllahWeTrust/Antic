import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// Registry of workspaces known to this installation.
@DataClassName('WorkspaceRow')
@TableIndex(name: 'idx_workspaces_recency', columns: {#lastUsedAt, #id})
class Workspaces extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get description => text().nullable()();
  TextColumn get deployment => text()();
  TextColumn get location => text()();
  TextColumn get status => text()();
  IntColumn get createdAt => integer()();
  IntColumn get lastUsedAt => integer()();
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RegistryMetaRow')
class RegistryMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Persistent agents belonging to a workspace (schema v2).
@DataClassName('AgentRow')
@TableIndex(name: 'idx_agents_workspace', columns: {#workspaceId, #parentId})
class Agents extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get parentId => text().nullable()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get description => text().nullable()();
  TextColumn get iconKey => text()();
  TextColumn get agentType => text()();
  TextColumn get status => text()();
  RealColumn get posX => real().nullable()();
  RealColumn get posY => real().nullable()();
  BoolColumn get isSample => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentRelationshipRow')
@TableIndex(name: 'idx_rel_workspace', columns: {#workspaceId})
class AgentRelationships extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get sourceAgentId => text()();
  TextColumn get targetAgentId => text()();
  TextColumn get relType => text()();
  TextColumn get label => text().nullable()();
  BoolColumn get isSample => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentSoulRow')
class AgentSouls extends Table {
  TextColumn get agentId => text()();
  TextColumn get purpose => text().withDefault(const Constant(''))();
  TextColumn get personality => text().withDefault(const Constant(''))();
  TextColumn get systemInstructions => text().withDefault(const Constant(''))();
  TextColumn get behavioralPrinciples =>
      text().withDefault(const Constant(''))();
  TextColumn get constraints => text().withDefault(const Constant(''))();
  TextColumn get identityNotes => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {agentId};
}

@DataClassName('AgentBrainRow')
class AgentBrains extends Table {
  TextColumn get agentId => text()();
  TextColumn get provider => text().withDefault(const Constant('OpenAI'))();
  TextColumn get modelName => text().withDefault(const Constant('gpt-4.1'))();
  TextColumn get fallbackModel => text().withDefault(const Constant(''))();
  TextColumn get primaryModelId => text().nullable()();
  TextColumn get fallbackModelId => text().nullable()();
  TextColumn get reasoningMode =>
      text().withDefault(const Constant('Balanced'))();
  TextColumn get planningBehavior =>
      text().withDefault(const Constant('Direct'))();
  TextColumn get taskDecomposition =>
      text().withDefault(const Constant('Single-step'))();
  TextColumn get contextManagement =>
      text().withDefault(const Constant('Sliding window'))();
  TextColumn get decisionStrategy =>
      text().withDefault(const Constant('Deterministic'))();
  TextColumn get responseStyle =>
      text().withDefault(const Constant('Concise'))();
  TextColumn get errorHandling =>
      text().withDefault(const Constant('Surface error'))();
  TextColumn get delegationStrategy =>
      text().withDefault(const Constant('Manual'))();
  RealColumn get temperature => real().withDefault(const Constant(0.4))();
  RealColumn get topP => real().withDefault(const Constant(1.0))();
  IntColumn get maxTokens => integer().withDefault(const Constant(4096))();
  BoolColumn get toolCallingEnabled =>
      boolean().withDefault(const Constant(true))();
  TextColumn get memoryRetrievalMode =>
      text().withDefault(const Constant('Recent + Relevant'))();
  TextColumn get memoryRetentionPolicy =>
      text().withDefault(const Constant('Unlimited'))();
  TextColumn get scheduleMode =>
      text().withDefault(const Constant('Manual'))();
  TextColumn get scheduleExpression =>
      text().withDefault(const Constant(''))();
  BoolColumn get isLocalModel => boolean().withDefault(const Constant(false))();
  TextColumn get apiCredentialRef => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {agentId};
}

@DataClassName('AgentPermissionsRow')
class AgentPermissionsTable extends Table {
  TextColumn get agentId => text()();
  BoolColumn get readKnowledge => boolean().withDefault(const Constant(true))();
  BoolColumn get executeTools => boolean().withDefault(const Constant(true))();
  BoolColumn get canDelegate => boolean().withDefault(const Constant(false))();
  BoolColumn get canCommunicate =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get allowExternalNetwork =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get allowInboundInvocation =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get restrictToHierarchy =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get writeWorkspaceFiles =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get accessSharedKnowledge =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get accessMemory => boolean().withDefault(const Constant(true))();
  BoolColumn get allowToolWrite =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get allowToolDelete =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get allowManualExecution =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get allowScheduledExecution =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get allowEventExecution =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {agentId};
}

@DataClassName('AgentMemoryRow')
@TableIndex(name: 'idx_memory_agent', columns: {#agentId})
class AgentMemories extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get title => text()();
  TextColumn get content => text()();
  TextColumn get category => text()();
  TextColumn get tier => text().withDefault(const Constant('long_term'))();
  TextColumn get source => text().withDefault(const Constant('Explicit'))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentConversationRow')
@TableIndex(name: 'idx_conv_agent', columns: {#agentId})
class AgentConversations extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get title => text()();
  TextColumn get channel => text().withDefault(const Constant('human'))();
  TextColumn get peerAgentId => text().nullable()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentMessageRow')
@TableIndex(name: 'idx_msg_conv', columns: {#conversationId})
class AgentMessages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text()();
  TextColumn get role => text()();
  TextColumn get content => text()();
  TextColumn get modelRef => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentSkillRow')
@TableIndex(name: 'idx_skill_agent', columns: {#agentId})
class AgentSkills extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get name => text()();
  TextColumn get description => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get instructions => text().withDefault(const Constant(''))();
  TextColumn get version => text().withDefault(const Constant('1.0.0'))();
  TextColumn get source => text().withDefault(const Constant('Local'))();
  TextColumn get filesJson => text().withDefault(const Constant('[]'))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentToolRow')
@TableIndex(name: 'idx_tool_agent', columns: {#agentId})
class AgentTools extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get name => text()();
  TextColumn get description => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get permissionLevel =>
      text().withDefault(const Constant('Standard'))();
  TextColumn get inputSchemaJson =>
      text().withDefault(const Constant('{"type":"object","properties":{}}'))();
  TextColumn get source => text().withDefault(const Constant('Builtin'))();
  TextColumn get configJson => text().withDefault(const Constant('{}'))();
  TextColumn get lastResult => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentMcpServerRow')
@TableIndex(name: 'idx_mcp_agent', columns: {#agentId})
class AgentMcpServers extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get name => text()();
  TextColumn get endpoint => text()();
  TextColumn get status => text().withDefault(const Constant('Disconnected'))();
  TextColumn get toolsSummary => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get transport =>
      text().withDefault(const Constant('streamable_http'))();
  TextColumn get argsJson => text().withDefault(const Constant('[]'))();
  TextColumn get envJson => text().withDefault(const Constant('{}'))();
  TextColumn get authHeader => text().withDefault(const Constant(''))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  TextColumn get discoveredToolsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get discoveredResourcesJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get discoveredPromptsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get lastError => text().nullable()();
  IntColumn get lastCheckedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentKnowledgeFileRow')
@TableIndex(name: 'idx_file_agent', columns: {#agentId})
class AgentKnowledgeFiles extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get name => text()();
  TextColumn get sourceType => text()();
  TextColumn get sizeLabel => text()();
  BoolColumn get indexed => boolean().withDefault(const Constant(true))();
  TextColumn get filePath => text().withDefault(const Constant(''))();
  TextColumn get contentExcerpt => text().withDefault(const Constant(''))();
  TextColumn get indexError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('StudioPrefRow')
class StudioPrefs extends Table {
  TextColumn get workspaceId => text()();
  TextColumn get prefKey => text()();
  TextColumn get prefValue => text()();

  @override
  Set<Column> get primaryKey => {workspaceId, prefKey};
}

/// Workspace-scoped Model Hub & Playground tables (schema v4).
@DataClassName('ProviderConnectionRow')
@TableIndex(name: 'idx_provider_ws', columns: {#workspaceId})
class ProviderConnections extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  TextColumn get endpointUrl => text()();
  TextColumn get apiKey => text().withDefault(const Constant(''))();
  TextColumn get requestTemplate => text().nullable()();
  TextColumn get templateConfigJson => text().withDefault(const Constant(''))();
  BoolColumn get isConnected => boolean().withDefault(const Constant(false))();
  IntColumn get lastVerifiedAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WorkspaceModelRow')
@TableIndex(name: 'idx_model_ws', columns: {#workspaceId})
class WorkspaceModels extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get name => text()();
  TextColumn get modelIdentifier => text()();
  TextColumn get variant => text().withDefault(const Constant(''))();
  TextColumn get category => text()();
  TextColumn get source => text()();
  TextColumn get format => text()();
  TextColumn get quantization => text().withDefault(const Constant(''))();
  TextColumn get providerConnectionId => text().nullable()();
  TextColumn get sourceRepo => text().withDefault(const Constant(''))();
  TextColumn get revision => text().withDefault(const Constant(''))();
  TextColumn get architecture => text().withDefault(const Constant(''))();
  TextColumn get parameterCount => text().withDefault(const Constant(''))();
  TextColumn get license => text().withDefault(const Constant(''))();
  TextColumn get localPath => text().withDefault(const Constant(''))();
  TextColumn get manifestJson => text().withDefault(const Constant('[]'))();
  TextColumn get validationStatus =>
      text().withDefault(const Constant('registered'))();
  TextColumn get validationNotes => text().withDefault(const Constant(''))();
  TextColumn get inferenceStatus =>
      text().withDefault(const Constant('not_configured'))();
  TextColumn get inferenceNotes => text().withDefault(const Constant(''))();
  TextColumn get capabilitiesJson => text().withDefault(const Constant('[]'))();
  BoolColumn get metadataVerified =>
      boolean().withDefault(const Constant(false))();
  IntColumn get sizeBytes => integer().nullable()();
  TextColumn get checksumSha256 => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ModelPlaygroundConvRow')
@TableIndex(name: 'idx_pg_conv_ws', columns: {#workspaceId})
class ModelPlaygroundConversations extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get modelId => text()();
  TextColumn get title => text()();
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();
  RealColumn get temperature => real().withDefault(const Constant(0.7))();
  RealColumn get topP => real().withDefault(const Constant(0.95))();
  IntColumn get maxTokens => integer().withDefault(const Constant(2048))();
  TextColumn get reasoningEffort => text().withDefault(const Constant(''))();
  TextColumn get mode => text().withDefault(const Constant('raw_model'))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ModelPlaygroundMsgRow')
@TableIndex(name: 'idx_pg_msg_conv', columns: {#conversationId})
class ModelPlaygroundMessages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text()();
  TextColumn get role => text()();
  TextColumn get content => text()();
  TextColumn get modelRef => text().withDefault(const Constant(''))();
  TextColumn get attachmentsJson => text().withDefault(const Constant('[]'))();
  TextColumn get reasoningText => text().withDefault(const Constant(''))();
  TextColumn get toolEventsJson => text().withDefault(const Constant('[]'))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AgentExecutionLogRow')
@TableIndex(name: 'idx_exec_log_agent', columns: {#agentId, #startedAt})
class AgentExecutionLogs extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get workspaceId => text()();
  TextColumn get executionType => text()();
  TextColumn get status => text()();
  TextColumn get summary => text()();
  TextColumn get modelRef => text().nullable()();
  TextColumn get toolRef => text().nullable()();
  TextColumn get peerAgentId => text().nullable()();
  TextColumn get errorDetail => text().nullable()();
  TextColumn get eventsJson => text().withDefault(const Constant('[]'))();
  IntColumn get startedAt => integer()();
  IntColumn get completedAt => integer().nullable()();
  IntColumn get durationMs => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Workspace-scoped Speech (STT / TTS) provider connections (schema v11).
@DataClassName('SpeechProviderConnRow')
@TableIndex(name: 'idx_speech_conn_ws', columns: {#workspaceId})
class SpeechProviderConnections extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get kind => text()();
  TextColumn get name => text()();
  TextColumn get endpointUrl => text()();
  TextColumn get apiKey => text().withDefault(const Constant(''))();
  TextColumn get extraConfigJson => text().withDefault(const Constant('{}'))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get isConnected => boolean().withDefault(const Constant(false))();
  IntColumn get lastVerifiedAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Workspace-scoped default Voice & Speech settings (schema v11).
@DataClassName('WorkspaceSpeechSettingsRow')
class WorkspaceSpeechSettingsTable extends Table {
  TextColumn get workspaceId => text()();
  TextColumn get defaultTtsConnectionId => text().nullable()();
  TextColumn get defaultSttConnectionId => text().nullable()();
  TextColumn get ttsVoiceId => text().withDefault(const Constant(''))();
  TextColumn get ttsLanguage => text().withDefault(const Constant('en-US'))();
  RealColumn get ttsSpeed => real().withDefault(const Constant(1.0))();
  RealColumn get ttsPitch => real().withDefault(const Constant(1.0))();
  RealColumn get ttsVolume => real().withDefault(const Constant(1.0))();
  TextColumn get sttLanguage => text().withDefault(const Constant('en'))();
  BoolColumn get sttAutoDetect => boolean().withDefault(const Constant(true))();
  TextColumn get sttMicrophoneId => text().withDefault(const Constant(''))();
  BoolColumn get autoSpeakResponses =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get continuousVoiceMode =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {workspaceId};
}

/// Workspace-scoped generated image & video assets (schema v12).
@DataClassName('GeneratedMediaRow')
@TableIndex(name: 'idx_media_ws', columns: {#workspaceId, #createdAt})
class GeneratedMediaItems extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get modelId => text()();
  TextColumn get runtimeEndpoint => text()();
  TextColumn get task => text()();
  TextColumn get prompt => text()();
  TextColumn get negativePrompt => text().withDefault(const Constant(''))();
  TextColumn get filePath => text()();
  TextColumn get mimeType => text()();
  IntColumn get width => integer().withDefault(const Constant(512))();
  IntColumn get height => integer().withDefault(const Constant(512))();
  IntColumn get durationSeconds => integer().withDefault(const Constant(0))();
  IntColumn get fps => integer().withDefault(const Constant(0))();
  TextColumn get paramsJson => text().withDefault(const Constant('{}'))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Individual AI request usage accounting records (schema v13).
/// Separate from conversation content, linked via `taskId` and `messageId`.
@DataClassName('AiUsageRecordRow')
@TableIndex(name: 'idx_usage_ws_time', columns: {#workspaceId, #createdAt})
@TableIndex(name: 'idx_usage_task', columns: {#taskId, #createdAt})
@TableIndex(name: 'idx_usage_message', columns: {#messageId})
@TableIndex(name: 'idx_usage_model', columns: {#modelId, #createdAt})
class AiUsageRecords extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get agentId => text().nullable()();
  TextColumn get agentName => text().withDefault(const Constant(''))();
  TextColumn get taskId => text()();
  TextColumn get taskTitle => text().withDefault(const Constant(''))();
  TextColumn get taskCategory => text().withDefault(const Constant('agent_chat'))();
  TextColumn get messageId => text().nullable()();
  TextColumn get modelId => text()();
  TextColumn get modelName => text()();
  TextColumn get modelIdentifier => text()();
  TextColumn get providerId => text()();
  TextColumn get providerName => text()();
  TextColumn get providerKind => text()();
  BoolColumn get isLocal => boolean().withDefault(const Constant(false))();
  IntColumn get iterationNumber => integer().withDefault(const Constant(1))();
  IntColumn get inputTokens => integer().withDefault(const Constant(0))();
  IntColumn get outputTokens => integer().withDefault(const Constant(0))();
  IntColumn get reasoningTokens => integer().withDefault(const Constant(0))();
  IntColumn get cachedTokens => integer().withDefault(const Constant(0))();
  IntColumn get imageCount => integer().withDefault(const Constant(0))();
  RealColumn get audioSeconds => real().withDefault(const Constant(0.0))();
  RealColumn get videoSeconds => real().withDefault(const Constant(0.0))();
  IntColumn get toolCallsCount => integer().withDefault(const Constant(0))();
  TextColumn get toolNamesJson => text().withDefault(const Constant('[]'))();
  RealColumn get toolCostUsd => real().withDefault(const Constant(0.0))();
  RealColumn get apiCostUsd => real().withDefault(const Constant(0.0))();
  RealColumn get totalCostUsd => real().withDefault(const Constant(0.0))();
  TextColumn get costSource => text().withDefault(const Constant('unknown'))();
  TextColumn get usageSource => text().withDefault(const Constant('unknown'))();
  TextColumn get pricingSnapshotJson => text().withDefault(const Constant('{}'))();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Provider-specific pricing rates and historical snapshots (schema v13).
@DataClassName('ModelPricingRateRow')
@TableIndex(name: 'idx_pricing_provider', columns: {#providerKind, #effectiveFrom})
class ModelPricingRates extends Table {
  TextColumn get id => text()();
  TextColumn get providerKind => text()();
  TextColumn get modelPattern => text()();
  RealColumn get inputPer1MTokensUsd => real().withDefault(const Constant(0.0))();
  RealColumn get outputPer1MTokensUsd => real().withDefault(const Constant(0.0))();
  RealColumn get cachedInputPer1MTokensUsd => real().withDefault(const Constant(0.0))();
  RealColumn get reasoningPer1MTokensUsd => real().withDefault(const Constant(0.0))();
  RealColumn get imageCostUsd => real().withDefault(const Constant(0.0))();
  RealColumn get audioPerMinuteUsd => real().withDefault(const Constant(0.0))();
  RealColumn get videoPerSecondUsd => real().withDefault(const Constant(0.0))();
  RealColumn get toolCallCostUsd => real().withDefault(const Constant(0.0))();
  RealColumn get localComputePer1MTokensUsd => real().withDefault(const Constant(0.0))();
  IntColumn get effectiveFrom => integer()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Backend-enforced budget spending limits across Global/Model/Agent/Task (schema v13).
@DataClassName('UsageBudgetRuleRow')
@TableIndex(name: 'idx_budget_ws_scope', columns: {#workspaceId, #scope})
class UsageBudgetRules extends Table {
  TextColumn get id => text()();
  TextColumn get workspaceId => text()();
  TextColumn get scope => text()();
  TextColumn get targetId => text().withDefault(const Constant('*'))();
  TextColumn get targetLabel => text().withDefault(const Constant('All'))();
  TextColumn get period => text().withDefault(const Constant('monthly'))();
  RealColumn get limitUsd => real()();
  TextColumn get policy => text().withDefault(const Constant('pause_and_notify'))();
  TextColumn get fallbackModelId => text().nullable()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Workspaces,
    RegistryMeta,
    Agents,
    AgentRelationships,
    AgentSouls,
    AgentBrains,
    AgentPermissionsTable,
    AgentMemories,
    AgentConversations,
    AgentMessages,
    AgentSkills,
    AgentTools,
    AgentMcpServers,
    AgentKnowledgeFiles,
    AgentExecutionLogs,
    StudioPrefs,
    ProviderConnections,
    WorkspaceModels,
    ModelPlaygroundConversations,
    ModelPlaygroundMessages,
    SpeechProviderConnections,
    WorkspaceSpeechSettingsTable,
    GeneratedMediaItems,
    AiUsageRecords,
    ModelPricingRates,
    UsageBudgetRules,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  factory AppDatabase.open() => AppDatabase(
    driftDatabase(
      name: 'antic_registry',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    ),
  );

  @override
  int get schemaVersion => 13;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(agents);
        await m.createTable(agentRelationships);
        await m.createTable(agentSouls);
        await m.createTable(agentBrains);
        await m.createTable(agentPermissionsTable);
        await m.createTable(agentMemories);
        await m.createTable(agentConversations);
        await m.createTable(agentMessages);
        await m.createTable(agentSkills);
        await m.createTable(agentTools);
        await m.createTable(agentMcpServers);
        await m.createTable(agentKnowledgeFiles);
        await m.createTable(studioPrefs);
      }
      if (from >= 2 && from < 3) {
        await m.addColumn(agentConversations, agentConversations.channel);
        await m.addColumn(agentConversations, agentConversations.peerAgentId);
      }
      if (from >= 2 && from < 4) {
        await m.addColumn(agentMessages, agentMessages.modelRef);
      }
      if (from < 4) {
        await m.createTable(providerConnections);
        await m.createTable(workspaceModels);
        await m.createTable(modelPlaygroundConversations);
        await m.createTable(modelPlaygroundMessages);
      }
      if (from < 5) {
        await m.createTable(agentExecutionLogs);
      }
      if (from >= 2 && from < 5) {
        await m.addColumn(agentSouls, agentSouls.behavioralPrinciples);
        await m.addColumn(agentSouls, agentSouls.constraints);
        await m.addColumn(agentBrains, agentBrains.primaryModelId);
        await m.addColumn(agentBrains, agentBrains.fallbackModelId);
        await m.addColumn(agentBrains, agentBrains.planningBehavior);
        await m.addColumn(agentBrains, agentBrains.taskDecomposition);
        await m.addColumn(agentBrains, agentBrains.contextManagement);
        await m.addColumn(agentBrains, agentBrains.decisionStrategy);
        await m.addColumn(agentBrains, agentBrains.responseStyle);
        await m.addColumn(agentBrains, agentBrains.errorHandling);
        await m.addColumn(agentBrains, agentBrains.delegationStrategy);
        await m.addColumn(agentBrains, agentBrains.topP);
        await m.addColumn(agentBrains, agentBrains.toolCallingEnabled);
        await m.addColumn(agentBrains, agentBrains.memoryRetrievalMode);
        await m.addColumn(agentBrains, agentBrains.memoryRetentionPolicy);
        await m.addColumn(agentBrains, agentBrains.scheduleMode);
        await m.addColumn(agentBrains, agentBrains.scheduleExpression);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.allowInboundInvocation);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.restrictToHierarchy);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.writeWorkspaceFiles);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.accessSharedKnowledge);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.accessMemory);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.allowToolWrite);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.allowToolDelete);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.allowManualExecution);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.allowScheduledExecution);
        await m.addColumn(agentPermissionsTable, agentPermissionsTable.allowEventExecution);
        await m.addColumn(agentMemories, agentMemories.tier);
        await m.addColumn(agentMemories, agentMemories.source);
        await m.addColumn(agentMemories, agentMemories.updatedAt);
      }
      if (from >= 4 && from < 6) {
        await m.addColumn(workspaceModels, workspaceModels.revision);
        await m.addColumn(workspaceModels, workspaceModels.architecture);
        await m.addColumn(workspaceModels, workspaceModels.parameterCount);
        await m.addColumn(workspaceModels, workspaceModels.license);
        await m.addColumn(workspaceModels, workspaceModels.manifestJson);
        await m.addColumn(workspaceModels, workspaceModels.validationStatus);
        await m.addColumn(workspaceModels, workspaceModels.validationNotes);
        await m.addColumn(workspaceModels, workspaceModels.metadataVerified);
      }
      if (from >= 4 && from < 7) {
        await m.addColumn(providerConnections, providerConnections.requestTemplate);
        await m.addColumn(providerConnections, providerConnections.templateConfigJson);
      }
      if (from >= 2 && from < 8) {
        await m.addColumn(agentSkills, agentSkills.instructions);
        await m.addColumn(agentSkills, agentSkills.version);
        await m.addColumn(agentSkills, agentSkills.source);
        await m.addColumn(agentSkills, agentSkills.filesJson);
        await m.addColumn(agentTools, agentTools.inputSchemaJson);
        await m.addColumn(agentTools, agentTools.source);
        await m.addColumn(agentTools, agentTools.configJson);
        await m.addColumn(agentTools, agentTools.lastResult);
        await m.addColumn(agentMcpServers, agentMcpServers.description);
        await m.addColumn(agentMcpServers, agentMcpServers.transport);
        await m.addColumn(agentMcpServers, agentMcpServers.argsJson);
        await m.addColumn(agentMcpServers, agentMcpServers.envJson);
        await m.addColumn(agentMcpServers, agentMcpServers.authHeader);
        await m.addColumn(agentMcpServers, agentMcpServers.enabled);
        await m.addColumn(agentMcpServers, agentMcpServers.discoveredToolsJson);
        await m.addColumn(agentMcpServers, agentMcpServers.discoveredResourcesJson);
        await m.addColumn(agentMcpServers, agentMcpServers.discoveredPromptsJson);
        await m.addColumn(agentMcpServers, agentMcpServers.lastError);
        await m.addColumn(agentMcpServers, agentMcpServers.lastCheckedAt);
        await m.addColumn(agentKnowledgeFiles, agentKnowledgeFiles.filePath);
        await m.addColumn(agentKnowledgeFiles, agentKnowledgeFiles.contentExcerpt);
        await m.addColumn(agentKnowledgeFiles, agentKnowledgeFiles.indexError);
      }
      if (from >= 4 && from < 9) {
        await m.addColumn(workspaceModels, workspaceModels.inferenceStatus);
        await m.addColumn(workspaceModels, workspaceModels.inferenceNotes);
      }
      if (from >= 4 && from < 10) {
        await m.addColumn(
          modelPlaygroundConversations,
          modelPlaygroundConversations.topP,
        );
        await m.addColumn(
          modelPlaygroundConversations,
          modelPlaygroundConversations.maxTokens,
        );
        await m.addColumn(
          modelPlaygroundConversations,
          modelPlaygroundConversations.reasoningEffort,
        );
        await m.addColumn(
          modelPlaygroundMessages,
          modelPlaygroundMessages.attachmentsJson,
        );
        await m.addColumn(
          modelPlaygroundMessages,
          modelPlaygroundMessages.reasoningText,
        );
      }
      if (from < 11) {
        await m.createTable(speechProviderConnections);
        await m.createTable(workspaceSpeechSettingsTable);
      }
      if (from < 12) {
        await m.createTable(generatedMediaItems);
        if (from >= 4) {
          await m.addColumn(workspaceModels, workspaceModels.capabilitiesJson);
          await m.addColumn(
            modelPlaygroundConversations,
            modelPlaygroundConversations.mode,
          );
          await m.addColumn(
            modelPlaygroundMessages,
            modelPlaygroundMessages.toolEventsJson,
          );
        }
      }
      if (from < 13) {
        await m.createTable(aiUsageRecords);
        await m.createTable(modelPricingRates);
        await m.createTable(usageBudgetRules);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Enable SQLite WAL mode + busy_timeout so multi-write sync imports and
      // concurrent reads never stall on serial NTFS rollback-journal fsyncs.
      // Wrapped in try/catch for Web SQLite builds where WAL is a no-op.
      for (final pragma in const [
        'PRAGMA journal_mode = WAL',
        'PRAGMA synchronous = NORMAL',
        'PRAGMA busy_timeout = 5000',
        'PRAGMA temp_store = MEMORY',
      ]) {
        try {
          await customStatement(pragma);
        } catch (_) {}
      }
    },
  );

  Future<String?> readMeta(String key) async {
    final row = await (select(
      registryMeta,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> writeMeta(String key, String value) => into(
    registryMeta,
  ).insertOnConflictUpdate(RegistryMetaCompanion.insert(key: key, value: value));
}
