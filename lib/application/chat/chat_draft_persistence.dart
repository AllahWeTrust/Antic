import 'dart:async';
import 'dart:convert';

import '../../domain/model/model_entities.dart';
import '../app_prefs_provider.dart';

/// Persists unsent chat composer drafts, queued/steered messages, staged
/// attachments, active conversation IDs, and unsaved form drafts to
/// [AppPrefsStore] (SQLite on Desktop, localStorage on Web) so nothing the
/// user was typing or configuring is lost if ANTIC closes unexpectedly.
class ChatDraftPersistence {
  ChatDraftPersistence(this._store);

  final AppPrefsStore _store;
  final Map<String, Timer> _debounceTimers = {};

  static String _draftKey(String scopeKey) => 'chat_draft_$scopeKey';
  static String _steersKey(String scopeKey) => 'chat_steers_$scopeKey';
  static String _attsKey(String scopeKey) => 'chat_atts_$scopeKey';
  static String _activeConvKey(String scopeKey) => 'chat_active_conv_$scopeKey';
  static String _formKey(String scopeKey) => 'form_draft_$scopeKey';

  Future<String> loadDraft(String scopeKey) async {
    try {
      return (await _store.read(_draftKey(scopeKey))) ?? '';
    } catch (_) {
      return '';
    }
  }

  void saveDraftDebounced(
    String scopeKey,
    String text, {
    Duration delay = const Duration(milliseconds: 250),
  }) {
    _debounceTimers[_draftKey(scopeKey)]?.cancel();
    if (text.isEmpty) {
      _debounceTimers.remove(_draftKey(scopeKey));
      unawaited(_writeOrClear(_draftKey(scopeKey), ''));
      return;
    }
    _debounceTimers[_draftKey(scopeKey)] = Timer(delay, () {
      _debounceTimers.remove(_draftKey(scopeKey));
      unawaited(_writeOrClear(_draftKey(scopeKey), text));
    });
  }

  Future<void> clearDraft(String scopeKey) async {
    _debounceTimers.remove(_draftKey(scopeKey))?.cancel();
    await _writeOrClear(_draftKey(scopeKey), '');
  }

  Future<List<String>> loadSteers(String scopeKey) async {
    try {
      final raw = await _store.read(_steersKey(scopeKey));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((e) => e?.toString() ?? '')
            .where((e) => e.trim().isNotEmpty)
            .toList(growable: true);
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveSteers(String scopeKey, List<String> steers) async {
    final cleaned = steers
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    await _writeOrClear(
      _steersKey(scopeKey),
      cleaned.isEmpty ? '' : jsonEncode(cleaned),
    );
  }

  Future<String?> loadActiveConvId(String scopeKey) async {
    try {
      final v = (await _store.read(_activeConvKey(scopeKey)))?.trim();
      return (v != null && v.isNotEmpty) ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveActiveConvId(String scopeKey, String? convId) async {
    await _writeOrClear(_activeConvKey(scopeKey), convId?.trim() ?? '');
  }

  Future<List<PlaygroundAttachment>> loadAttachments(String scopeKey) async {
    try {
      final raw = await _store.read(_attsKey(scopeKey));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map(
              (m) => PlaygroundAttachment.fromJson(
                m.cast<String, dynamic>(),
              ),
            )
            .toList(growable: true);
      }
    } catch (_) {}
    return const [];
  }

  Future<void> saveAttachments(
    String scopeKey,
    List<PlaygroundAttachment> attachments,
  ) async {
    if (attachments.isEmpty) {
      await _writeOrClear(_attsKey(scopeKey), '');
      return;
    }
    // Cap inline base64 payloads at 256 KB per attachment to keep localStorage
    // / SQLite fast and bounded while preserving paths & extracted text.
    final serialized = <Map<String, dynamic>>[];
    for (final a in attachments) {
      final json = Map<String, dynamic>.from(a.toJson());
      final b64 = json['base64Data']?.toString() ?? '';
      if (b64.length > 350000) {
        json.remove('base64Data');
      }
      serialized.add(json);
    }
    await _writeOrClear(_attsKey(scopeKey), jsonEncode(serialized));
  }

  Future<Map<String, String>> loadFormDraft(String scopeKey) async {
    try {
      final raw = await _store.read(_formKey(scopeKey));
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
        );
      }
    } catch (_) {}
    return const {};
  }

  void saveFormDraftDebounced(
    String scopeKey,
    Map<String, String> fields, {
    Duration delay = const Duration(milliseconds: 250),
  }) {
    final key = _formKey(scopeKey);
    _debounceTimers[key]?.cancel();
    final hasNonEmpty = fields.values.any((v) => v.trim().isNotEmpty);
    if (!hasNonEmpty) {
      _debounceTimers.remove(key);
      unawaited(_writeOrClear(key, ''));
      return;
    }
    _debounceTimers[key] = Timer(delay, () {
      _debounceTimers.remove(key);
      unawaited(_writeOrClear(key, jsonEncode(fields)));
    });
  }

  Future<void> clearFormDraft(String scopeKey) async {
    final key = _formKey(scopeKey);
    _debounceTimers.remove(key)?.cancel();
    await _writeOrClear(key, '');
  }

  Future<void> _writeOrClear(String key, String value) async {
    try {
      await _store.write(key, value);
    } catch (_) {}
  }

  void dispose() {
    for (final t in _debounceTimers.values) {
      t.cancel();
    }
    _debounceTimers.clear();
  }
}
