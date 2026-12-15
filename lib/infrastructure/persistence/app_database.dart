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
  TextColumn get identityNotes => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {agentId};
}

@DataClassName('AgentBrainRow')
class AgentBrains extends Table {
  TextColumn get agentId => text()();
  TextColumn get provider => text().withDefault(const Constant('OpenAI'))();
  TextColumn get modelName => text().withDefault(const Constant('gpt-4.1'))();
  TextColumn get fallbackModel =>
      text().withDefault(const Constant('claude-3.7-sonnet'))();
  TextColumn get reasoningMode =>
      text().withDefault(const Constant('Balanced'))();
  RealColumn get temperature => real().withDefault(const Constant(0.4))();
  IntColumn get maxTokens => integer().withDefault(const Constant(4096))();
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
  IntColumn get createdAt => integer()();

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
  TextColumn get localPath => text().withDefault(const Constant(''))();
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
  IntColumn get createdAt => integer()();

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
    StudioPrefs,
    ProviderConnections,
    WorkspaceModels,
    ModelPlaygroundConversations,
    ModelPlaygroundMessages,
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
  int get schemaVersion => 4;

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
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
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
