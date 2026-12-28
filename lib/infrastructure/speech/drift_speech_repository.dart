import 'package:drift/drift.dart';

import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_repository.dart';
import '../../domain/speech/speech_types.dart';
import '../persistence/app_database.dart';

/// SQLite / Drift v11 implementation of [SpeechRepository].
/// Strictly workspace-scoped; credentials are never logged.
class DriftSpeechRepository implements SpeechRepository {
  DriftSpeechRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<SpeechProviderConnection>> listConnections(
    String workspaceId,
  ) async {
    final rows =
        await (_db.select(_db.speechProviderConnections)
              ..where((t) => t.workspaceId.equals(workspaceId))
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    return rows
        .map(
          (r) => SpeechProviderConnection(
            id: r.id,
            workspaceId: r.workspaceId,
            kind: SpeechProviderKind.fromWire(r.kind),
            name: r.name,
            endpointUrl: r.endpointUrl,
            apiKey: r.apiKey,
            extraConfigJson: r.extraConfigJson,
            enabled: r.enabled,
            isConnected: r.isConnected,
            lastVerifiedAt: r.lastVerifiedAt == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(r.lastVerifiedAt!),
            lastError: r.lastError,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> saveConnection(SpeechProviderConnection c) =>
      _db.into(_db.speechProviderConnections).insertOnConflictUpdate(
        SpeechProviderConnectionsCompanion.insert(
          id: c.id,
          workspaceId: c.workspaceId,
          kind: c.kind.wireName,
          name: c.name,
          endpointUrl: c.endpointUrl,
          apiKey: Value(c.apiKey),
          extraConfigJson: Value(c.extraConfigJson),
          enabled: Value(c.enabled),
          isConnected: Value(c.isConnected),
          lastVerifiedAt: Value(c.lastVerifiedAt?.millisecondsSinceEpoch),
          lastError: Value(c.lastError),
        ),
      );

  @override
  Future<void> deleteConnection(String connectionId) => (_db.delete(
    _db.speechProviderConnections,
  )..where((t) => t.id.equals(connectionId))).go();

  @override
  Future<List<String>> listWorkspaceIdsUsingKind(
    SpeechProviderKind kind, {
    String? excludeWorkspaceId,
  }) async {
    final q = _db.select(_db.speechProviderConnections)
      ..where((t) => t.kind.equals(kind.wireName) & t.enabled.equals(true));
    final rows = await q.get();
    final ids = <String>{};
    for (final r in rows) {
      if (excludeWorkspaceId != null && r.workspaceId == excludeWorkspaceId) {
        continue;
      }
      ids.add(r.workspaceId);
    }
    return ids.toList(growable: false);
  }

  @override
  Future<WorkspaceSpeechSettings> getSettings(String workspaceId) async {
    final row =
        await (_db.select(_db.workspaceSpeechSettingsTable)
              ..where((t) => t.workspaceId.equals(workspaceId)))
            .getSingleOrNull();
    if (row == null) return WorkspaceSpeechSettings(workspaceId: workspaceId);
    return WorkspaceSpeechSettings(
      workspaceId: row.workspaceId,
      defaultTtsConnectionId: row.defaultTtsConnectionId,
      defaultSttConnectionId: row.defaultSttConnectionId,
      ttsVoiceId: row.ttsVoiceId,
      ttsLanguage: row.ttsLanguage,
      ttsSpeed: row.ttsSpeed,
      ttsPitch: row.ttsPitch,
      ttsVolume: row.ttsVolume,
      sttLanguage: row.sttLanguage,
      sttAutoDetect: row.sttAutoDetect,
      sttMicrophoneId: row.sttMicrophoneId,
      autoSpeakResponses: row.autoSpeakResponses,
      continuousVoiceMode: row.continuousVoiceMode,
    );
  }

  @override
  Future<void> saveSettings(WorkspaceSpeechSettings s) =>
      _db.into(_db.workspaceSpeechSettingsTable).insertOnConflictUpdate(
        WorkspaceSpeechSettingsTableCompanion.insert(
          workspaceId: s.workspaceId,
          defaultTtsConnectionId: Value(s.defaultTtsConnectionId),
          defaultSttConnectionId: Value(s.defaultSttConnectionId),
          ttsVoiceId: Value(s.ttsVoiceId),
          ttsLanguage: Value(s.ttsLanguage),
          ttsSpeed: Value(s.ttsSpeed),
          ttsPitch: Value(s.ttsPitch),
          ttsVolume: Value(s.ttsVolume),
          sttLanguage: Value(s.sttLanguage),
          sttAutoDetect: Value(s.sttAutoDetect),
          sttMicrophoneId: Value(s.sttMicrophoneId),
          autoSpeakResponses: Value(s.autoSpeakResponses),
          continuousVoiceMode: Value(s.continuousVoiceMode),
        ),
      );
}
