import '../../application/app_prefs_provider.dart';
import 'app_database.dart';

/// Persists global app preferences (profile name, theme mode, palette) in
/// Drift's `RegistryMeta` table.
class DriftAppPrefsStore implements AppPrefsStore {
  DriftAppPrefsStore(this._db);

  final AppDatabase _db;

  @override
  Future<String?> read(String key) => _db.readMeta('app_pref_$key');

  @override
  Future<void> write(String key, String value) =>
      _db.writeMeta('app_pref_$key', value);
}
