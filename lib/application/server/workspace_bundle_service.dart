import 'dart:convert';

import 'package:uuid/uuid.dart';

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

  static const _uuid = Uuid();

  /// Deep-clones [snapshot] and rewrites every `workspaceId` reference (and any
  /// remapped file paths) to target [newWorkspaceId].
  ///
  /// When [regenerateEntityIds] is `true` (default), every entity primary key
  /// (agents, relationships, providers, models, conversations, messages,
  /// capabilities, speech connections, generated media, and agent-keyed studio
  /// prefs) is remapped to fresh UUIDs while preserving all internal links so
  /// importing a bundle onto the same host/DB never collides with or steals
  /// rows from the source workspace.
  static Map<String, dynamic> rewriteSnapshotWorkspaceId(
    Map<String, dynamic> snapshot,
    String newWorkspaceId, {
    String? newWorkspaceName,
    String? newWorkspaceDescription,
    Map<String, String> rewrittenFilePaths = const {},
    bool regenerateEntityIds = true,
  }) {
    final copy = jsonDecode(jsonEncode(snapshot)) as Map<String, dynamic>;
    final oldWsId = copy['workspaceId']?.toString() ?? '';
    copy['workspaceId'] = newWorkspaceId;
    if (newWorkspaceName != null && newWorkspaceName.trim().isNotEmpty) {
      copy['workspaceMeta'] = {
        'name': newWorkspaceName.trim(),
        'description': newWorkspaceDescription?.trim(),
      };
    }

    final shouldRemapIds = regenerateEntityIds && newWorkspaceId != oldWsId;
    final agentIdMap = <String, String>{};
    final providerIdMap = <String, String>{};
    final modelIdMap = <String, String>{};
    final speechConnIdMap = <String, String>{};

    if (shouldRemapIds) {
      if (copy['agents'] is List) {
        for (final item in copy['agents'] as List) {
          if (item is Map && item['id'] != null) {
            final oldId = item['id'].toString();
            agentIdMap[oldId] = _uuid.v4();
          }
        }
      }
      if (copy['providers'] is List) {
        for (final item in copy['providers'] as List) {
          if (item is Map && item['id'] != null) {
            providerIdMap[item['id'].toString()] = _uuid.v4();
          }
        }
      }
      if (copy['models'] is List) {
        for (final item in copy['models'] as List) {
          if (item is Map && item['id'] != null) {
            modelIdMap[item['id'].toString()] = _uuid.v4();
          }
        }
      }
      if (copy['speechConnections'] is List) {
        for (final item in copy['speechConnections'] as List) {
          if (item is Map && item['id'] != null) {
            speechConnIdMap[item['id'].toString()] = _uuid.v4();
          }
        }
      }
    }

    String? remapOpt(Map<String, String> map, Object? raw) {
      if (raw == null) return null;
      final s = raw.toString();
      return map[s] ?? s;
    }

    if (copy['agents'] is List) {
      for (final item in copy['agents'] as List) {
        if (item is Map) {
          item['workspaceId'] = newWorkspaceId;
          if (shouldRemapIds) {
            final oldId = item['id']?.toString();
            if (oldId != null && agentIdMap.containsKey(oldId)) {
              item['id'] = agentIdMap[oldId];
            }
            if (item['parentId'] != null) {
              item['parentId'] = remapOpt(agentIdMap, item['parentId']);
            }
          }
        }
      }
    }

    if (copy['relationships'] is List) {
      for (final item in copy['relationships'] as List) {
        if (item is Map) {
          item['workspaceId'] = newWorkspaceId;
          if (shouldRemapIds) {
            item['id'] = _uuid.v4();
            item['sourceAgentId'] = remapOpt(agentIdMap, item['sourceAgentId']);
            item['targetAgentId'] = remapOpt(agentIdMap, item['targetAgentId']);
          }
        }
      }
    }

    if (copy['providers'] is List) {
      for (final item in copy['providers'] as List) {
        if (item is Map) {
          item['workspaceId'] = newWorkspaceId;
          if (shouldRemapIds && item['id'] != null) {
            item['id'] = providerIdMap[item['id'].toString()] ?? _uuid.v4();
          }
        }
      }
    }

    if (copy['models'] is List) {
      for (final item in copy['models'] as List) {
        if (item is Map) {
          item['workspaceId'] = newWorkspaceId;
          if (shouldRemapIds) {
            if (item['id'] != null) {
              item['id'] = modelIdMap[item['id'].toString()] ?? _uuid.v4();
            }
            if (item['providerConnectionId'] != null) {
              item['providerConnectionId'] = remapOpt(
                providerIdMap,
                item['providerConnectionId'],
              );
            }
          }
        }
      }
    }

    if (copy['playgroundConversations'] is List) {
      for (final conv in copy['playgroundConversations'] as List) {
        if (conv is Map) {
          conv['workspaceId'] = newWorkspaceId;
          if (shouldRemapIds) {
            final newConvId = _uuid.v4();
            conv['id'] = newConvId;
            if (conv['modelId'] != null) {
              conv['modelId'] = remapOpt(modelIdMap, conv['modelId']);
            }
            if (conv['messages'] is List) {
              for (final msg in conv['messages'] as List) {
                if (msg is Map) {
                  msg['id'] = _uuid.v4();
                  msg['conversationId'] = newConvId;
                }
              }
            }
          }
        }
      }
    }

    if (copy['generatedMedia'] is List) {
      for (final item in copy['generatedMedia'] as List) {
        if (item is Map) {
          item['workspaceId'] = newWorkspaceId;
          if (shouldRemapIds) {
            item['id'] = _uuid.v4();
            if (item['modelId'] != null) {
              item['modelId'] = remapOpt(modelIdMap, item['modelId']);
            }
          }
        }
      }
    }

    if (copy['speechConnections'] is List) {
      for (final item in copy['speechConnections'] as List) {
        if (item is Map) {
          item['workspaceId'] = newWorkspaceId;
          if (shouldRemapIds && item['id'] != null) {
            item['id'] = speechConnIdMap[item['id'].toString()] ?? _uuid.v4();
          }
        }
      }
    }

    if (copy['speechSettings'] is Map) {
      final ss = copy['speechSettings'] as Map;
      ss['workspaceId'] = newWorkspaceId;
      if (shouldRemapIds) {
        if (ss['defaultTtsConnectionId'] != null) {
          ss['defaultTtsConnectionId'] = remapOpt(
            speechConnIdMap,
            ss['defaultTtsConnectionId'],
          );
        }
        if (ss['defaultSttConnectionId'] != null) {
          ss['defaultSttConnectionId'] = remapOpt(
            speechConnIdMap,
            ss['defaultSttConnectionId'],
          );
        }
      }
    }

    if (shouldRemapIds && copy['agentResources'] is Map) {
      final oldResources = copy['agentResources'] as Map;
      final newResources = <String, dynamic>{};
      for (final entry in oldResources.entries) {
        final oldAgentId = entry.key.toString();
        final newAgentId = agentIdMap[oldAgentId] ?? oldAgentId;
        if (entry.value is! Map) continue;
        final res = Map<String, dynamic>.from(entry.value as Map);
        if (res['soul'] is Map) (res['soul'] as Map)['agentId'] = newAgentId;
        if (res['brain'] is Map) {
          final b = res['brain'] as Map;
          b['agentId'] = newAgentId;
          if (b['primaryModelId'] != null) {
            b['primaryModelId'] = remapOpt(modelIdMap, b['primaryModelId']);
          }
          if (b['fallbackModelId'] != null) {
            b['fallbackModelId'] = remapOpt(modelIdMap, b['fallbackModelId']);
          }
        }
        if (res['permissions'] is Map) {
          (res['permissions'] as Map)['agentId'] = newAgentId;
        }
        for (final listKey in const [
          'memories',
          'skills',
          'tools',
          'mcpServers',
          'knowledgeFiles',
          'executionLogs',
        ]) {
          if (res[listKey] is List) {
            for (final item in res[listKey] as List) {
              if (item is Map) {
                item['id'] = _uuid.v4();
                item['agentId'] = newAgentId;
              }
            }
          }
        }
        if (res['conversations'] is List) {
          for (final conv in res['conversations'] as List) {
            if (conv is Map) {
              final newConvId = _uuid.v4();
              conv['id'] = newConvId;
              conv['agentId'] = newAgentId;
              if (conv['peerAgentId'] != null) {
                conv['peerAgentId'] = remapOpt(agentIdMap, conv['peerAgentId']);
              }
              if (conv['messages'] is List) {
                for (final msg in conv['messages'] as List) {
                  if (msg is Map) {
                    msg['id'] = _uuid.v4();
                    msg['conversationId'] = newConvId;
                  }
                }
              }
            }
          }
        }
        newResources[newAgentId] = res;
      }
      copy['agentResources'] = newResources;
    }

    if (shouldRemapIds && copy['studioPrefs'] is Map) {
      final oldPrefs = Map<String, dynamic>.from(copy['studioPrefs'] as Map);
      final newPrefs = <String, dynamic>{};
      for (final e in oldPrefs.entries) {
        final k = e.key;
        final v = e.value?.toString() ?? '';
        if (k.startsWith('agent_triggers_')) {
          final oldAid = k.substring('agent_triggers_'.length);
          final newAid = agentIdMap[oldAid] ?? oldAid;
          try {
            final list = jsonDecode(v);
            if (list is List) {
              for (final t in list) {
                if (t is Map) {
                  t['id'] = _uuid.v4();
                  t['agentId'] = newAid;
                  t['workspaceId'] = newWorkspaceId;
                }
              }
              newPrefs['agent_triggers_$newAid'] = jsonEncode(list);
              continue;
            }
          } catch (_) {}
          newPrefs['agent_triggers_$newAid'] = v;
        } else if (k == 'agent_voice_overrides') {
          try {
            final map = jsonDecode(v);
            if (map is Map) {
              final remapped = <String, dynamic>{};
              for (final ve in map.entries) {
                final newAid = agentIdMap[ve.key.toString()] ?? ve.key.toString();
                if (ve.value is Map) {
                  final ov = Map<String, dynamic>.from(ve.value as Map);
                  if (ov['ttsConnectionId'] != null) {
                    ov['ttsConnectionId'] = remapOpt(
                      speechConnIdMap,
                      ov['ttsConnectionId'],
                    );
                  }
                  remapped[newAid] = ov;
                }
              }
              newPrefs[k] = jsonEncode(remapped);
              continue;
            }
          } catch (_) {}
          newPrefs[k] = v;
        } else {
          newPrefs[k] = v;
        }
      }
      copy['studioPrefs'] = newPrefs;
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
