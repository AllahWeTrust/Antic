import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// Registry of workspaces known to this installation.
///
/// Values are stored with explicit, stable encodings (wire names, epoch
/// milliseconds) so the schema maps cleanly to the portable export format.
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

/// Small key/value table for registry-level flags (e.g. one-time seeding).
@DataClassName('RegistryMetaRow')
class RegistryMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Workspaces, RegistryMeta])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens the on-device registry database for the current platform.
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

  /// Bump on every schema change and add a step in [migration].
  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // Stepwise migrations go here, e.g. `if (from < 2) { ... }`.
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

