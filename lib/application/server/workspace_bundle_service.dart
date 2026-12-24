import 'dart:convert';

/// Parsed `.antic.json` workspace export bundle.
class ParsedWorkspaceBundle {
  const ParsedWorkspaceBundle({
    required this.name,
    this.description,
    required this.snapshot,
    this.filesBase64 = const {},
    this.agentCount = 0,
    this.modelCount = 0,
    this.chatCount = 0,
  });

  final String name;
  final String? description;
  final Map<String, dynamic> snapshot;
  final Map<String, String> filesBase64;
  final int agentCount;
  final int modelCount;
  final int chatCount;
}

/// Pure-Dart portable workspace bundle serializer/parser/rewriter shared by
/// Desktop, Web, and `AnticServer`.
class WorkspaceBundleHelper {
  const WorkspaceBundleHelper._();

  static const String formatId = 'antic.workspace.bundle';
  static const int currentSchemaVersion = 1;

  /// Builds a portable `.antic.json` workspace bundle map.
  static Map<String, dynamic> buildBundle({
    required String name,
    String? description,
    required Map<String, dynamic> snapshot,
    Map<String, String> filesBase64 = const {},
  }) => {
    'format': formatId,
    'schemaVersion': currentSchemaVersion,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'workspace': {
      'name': name.trim().isEmpty ? 'Imported Workspace' : name.trim(),
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
    },
    'snapshot': snapshot,
    if (filesBase64.isNotEmpty) 'files': filesBase64,
  };

  /// Parses either a full `antic.workspace.bundle` JSON or a raw sync snapshot.
  static ParsedWorkspaceBundle parseBundle(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException('Invalid workspace bundle: expected a JSON object.');
    }
    final map = Map<String, dynamic>.from(decoded);
    Map<String, dynamic> snapshot;
    String name = 'Imported Workspace';
    String? description;
    final files = <String, String>{};

    if (map['snapshot'] is Map) {
      snapshot = jsonDecode(jsonEncode(map['snapshot'])) as Map<String, dynamic>;
      if (map['workspace'] is Map) {
        final ws = map['workspace'] as Map;
        final n = ws['name']?.toString().trim() ?? '';
        if (n.isNotEmpty) name = n;
        final d = ws['description']?.toString().trim();
        if (d != null && d.isNotEmpty) description = d;
      }
      if (map['files'] is Map) {
        for (final e in (map['files'] as Map).entries) {
          final k = e.key.toString().trim();
          final v = e.value?.toString().trim() ?? '';
          if (k.isNotEmpty && v.isNotEmpty) files[k] = v;
        }
      }
    } else if (map.containsKey('agents') || map.containsKey('workspaceId')) {
      snapshot = jsonDecode(jsonEncode(map)) as Map<String, dynamic>;
      if (map['workspaceMeta'] is Map) {
        final meta = map['workspaceMeta'] as Map;
        final n = meta['name']?.toString().trim() ?? '';
        if (n.isNotEmpty) name = n;
        final d = meta['description']?.toString().trim();
        if (d != null && d.isNotEmpty) description = d;
      }
    } else {
      throw const FormatException(
        'Unrecognized file format. Select an ANTIC workspace bundle (.antic.json).',
      );
    }

    final agents = snapshot['agents'] is List ? (snapshot['agents'] as List) : const [];
    final models = snapshot['models'] is List ? (snapshot['models'] as List) : const [];
    var chats = 0;
    if (snapshot['agentResources'] is Map) {
      for (final res in (snapshot['agentResources'] as Map).values) {
        if (res is Map && res['conversations'] is List) {
          chats += (res['conversations'] as List).length;
        }
      }
    }
    if (snapshot['playgroundConversations'] is List) {
      chats += (snapshot['playgroundConversations'] as List).length;
    }

    return ParsedWorkspaceBundle(
      name: name,
      description: description,
      snapshot: snapshot,
      filesBase64: files,
      agentCount: agents.length,
      modelCount: models.length,
      chatCount: chats,
    );
  }

  /// Deep-clones [snapshot] and rewrites every `workspaceId` reference (and any
  /// remapped file paths) to target [newWorkspaceId].
  static Map<String, dynamic> rewriteSnapshotWorkspaceId(
    Map<String, dynamic> snapshot,
    String newWorkspaceId, {
    String? newWorkspaceName,
    String? newWorkspaceDescription,
    Map<String, String> rewrittenFilePaths = const {},
  }) {
    final copy = jsonDecode(jsonEncode(snapshot)) as Map<String, dynamic>;
    copy['workspaceId'] = newWorkspaceId;
    if (newWorkspaceName != null && newWorkspaceName.trim().isNotEmpty) {
      copy['workspaceMeta'] = {
        'name': newWorkspaceName.trim(),
        'description': newWorkspaceDescription?.trim(),
      };
    }

    void rewriteListWorkspaceId(String key) {
      final list = copy[key];
      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            item['workspaceId'] = newWorkspaceId;
          }
        }
      }
    }

    rewriteListWorkspaceId('agents');
    rewriteListWorkspaceId('relationships');
    rewriteListWorkspaceId('providers');
    rewriteListWorkspaceId('models');
    rewriteListWorkspaceId('playgroundConversations');
    rewriteListWorkspaceId('generatedMedia');
    rewriteListWorkspaceId('speechConnections');

    if (copy['speechSettings'] is Map) {
      (copy['speechSettings'] as Map)['workspaceId'] = newWorkspaceId;
    }

    if (rewrittenFilePaths.isNotEmpty) {
      if (copy['generatedMedia'] is List) {
        for (final item in copy['generatedMedia'] as List) {
          if (item is Map) {
            final p = item['filePath']?.toString() ?? '';
            if (rewrittenFilePaths.containsKey(p)) {
              item['filePath'] = rewrittenFilePaths[p];
            }
          }
        }
      }
      if (copy['playgroundConversations'] is List) {
        for (final conv in copy['playgroundConversations'] as List) {
          if (conv is Map && conv['messages'] is List) {
            for (final msg in conv['messages'] as List) {
              if (msg is Map && msg['attachments'] is List) {
                for (final att in msg['attachments'] as List) {
                  if (att is Map) {
                    final p = att['path']?.toString() ?? '';
                    if (rewrittenFilePaths.containsKey(p)) {
                      att['path'] = rewrittenFilePaths[p];
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    return copy;
  }

  /// Builds a clean filename for exporting a workspace bundle.
  static String suggestedFileName(String workspaceName) {
    final slug = workspaceName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return '${slug.isEmpty ? 'workspace' : slug}.antic.json';
  }
}
