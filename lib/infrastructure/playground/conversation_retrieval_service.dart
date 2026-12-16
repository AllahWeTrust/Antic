import 'dart:convert';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';

/// Workspace-scoped Conversation Retrieval Service.
/// Exposes explicit recall tools so Agentic Mode can inspect historical
/// Model Playground conversations ONLY when requested — never auto-injecting
/// old conversations into Raw Model mode and never mixing with Agent Memory.
class ConversationRetrievalService {
  const ConversationRetrievalService(this._repo);

  final ModelRepository _repo;

  static const List<AnticToolDefinition> toolDefinitions = [
    AnticToolDefinition(
      name: 'search_conversations',
      description:
          'List or search past Model Playground conversations in this workspace. Pass an empty query (or omit query) to list recent conversations.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'query': {
            'type': 'string',
            'description':
                'Optional search keywords. Leave empty to list all recent conversations.',
          },
          'limit': {'type': 'integer', 'description': 'Max results (default 10)'},
        },
        'required': [],
      },
    ),
    AnticToolDefinition(
      name: 'search_messages',
      description:
          'Search individual messages across all Model Playground conversations in this workspace.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'description': 'Text to search for'},
          'limit': {'type': 'integer', 'description': 'Max results (default 15)'},
        },
        'required': ['query'],
      },
    ),
    AnticToolDefinition(
      name: 'get_conversation',
      description: 'Fetch metadata for a specific conversation by ID.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'conversation_id': {'type': 'string'},
        },
        'required': ['conversation_id'],
      },
    ),
    AnticToolDefinition(
      name: 'get_messages',
      description: 'Fetch messages belonging to a specific conversation ID.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'conversation_id': {'type': 'string'},
          'limit': {'type': 'integer', 'description': 'Max messages (default 30)'},
        },
        'required': ['conversation_id'],
      },
    ),
    AnticToolDefinition(
      name: 'get_conversation_summary',
      description:
          'Return a structured summary (message count, models used, first and latest exchanges) of a conversation.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'conversation_id': {'type': 'string'},
        },
        'required': ['conversation_id'],
      },
    ),
  ];

  bool handles(String toolName) =>
      toolDefinitions.any((t) => t.name == toolName);

  Future<String> execute({
    required String workspaceId,
    required String toolName,
    required Map<String, dynamic> args,
  }) async {
    switch (toolName) {
      case 'search_conversations':
        return _searchConversations(
          workspaceId,
          args['query']?.toString() ?? '',
          limit: (args['limit'] as num?)?.toInt() ?? 10,
        );
      case 'search_messages':
        return _searchMessages(
          workspaceId,
          args['query']?.toString() ?? '',
          limit: (args['limit'] as num?)?.toInt() ?? 15,
        );
      case 'get_conversation':
        return _getConversation(
          workspaceId,
          args['conversation_id']?.toString() ?? '',
        );
      case 'get_messages':
        return _getMessages(
          workspaceId,
          args['conversation_id']?.toString() ?? '',
          limit: (args['limit'] as num?)?.toInt() ?? 30,
        );
      case 'get_conversation_summary':
        return _getConversationSummary(
          workspaceId,
          args['conversation_id']?.toString() ?? '',
        );
      default:
        throw Exception('Unknown conversation retrieval tool: $toolName');
    }
  }

  Future<String> _searchConversations(
    String workspaceId,
    String query, {
    int limit = 10,
  }) async {
    final q = query.trim().toLowerCase();
    final isListAll = q.isEmpty ||
        q == '*' ||
        q == 'all' ||
        q == 'recent' ||
        q == 'history' ||
        q == 'previous' ||
        q == 'previous chats' ||
        q == 'previous conversations' ||
        q == 'past chats' ||
        q == 'past conversations';
    final tokens = q
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 3)
        .toList(growable: false);

    final convs = await _repo.listPlaygroundConversations(workspaceId);
    final maxResults = limit.clamp(1, 50);
    final matches = <Map<String, dynamic>>[];

    for (final c in convs) {
      final msgs = await _repo.listPlaygroundMessages(c.id);
      var matched = isListAll || c.title.toLowerCase().contains(q);
      String snippet = '';
      if (!matched) {
        for (final m in msgs) {
          final lower = m.content.toLowerCase();
          if (lower.contains(q) ||
              (tokens.isNotEmpty && tokens.any(lower.contains))) {
            matched = true;
            snippet = m.content.length > 160
                ? '${m.content.substring(0, 160)}…'
                : m.content;
            break;
          }
        }
      } else if (msgs.isNotEmpty) {
        final preview = msgs.firstWhere(
          (m) => m.role == 'user' && m.content.trim().isNotEmpty,
          orElse: () => msgs.first,
        );
        snippet = preview.content.length > 160
            ? '${preview.content.substring(0, 160)}…'
            : preview.content;
      }
      if (matched) {
        matches.add({
          'id': c.id,
          'title': c.title,
          'modelId': c.modelId,
          'mode': c.mode.wireName,
          'messageCount': msgs.length,
          'updatedAt': c.updatedAt.toIso8601String(),
          if (snippet.isNotEmpty) 'preview': snippet,
        });
        if (matches.length >= maxResults) break;
      }
    }

    // If a narrow query matched nothing but the workspace DOES have past chats,
    // still return recent conversations so the model can inspect them instead
    // of falsely claiming no past conversations exist.
    if (matches.isEmpty && convs.isNotEmpty) {
      final recent = <Map<String, dynamic>>[];
      for (final c in convs.take(maxResults)) {
        final msgs = await _repo.listPlaygroundMessages(c.id);
        final firstUser = msgs
            .where((m) => m.role == 'user' && m.content.trim().isNotEmpty)
            .firstOrNull;
        recent.add({
          'id': c.id,
          'title': c.title,
          'messageCount': msgs.length,
          'updatedAt': c.updatedAt.toIso8601String(),
          if (firstUser != null)
            'preview': firstUser.content.length > 140
                ? '${firstUser.content.substring(0, 140)}…'
                : firstUser.content,
        });
      }
      return jsonEncode({
        'count': recent.length,
        'note':
            'No exact match for "$query"; returning recent conversations in this workspace.',
        'conversations': recent,
      });
    }

    return jsonEncode({'count': matches.length, 'conversations': matches});
  }

  Future<String> _searchMessages(
    String workspaceId,
    String query, {
    int limit = 15,
  }) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      throw Exception('search_messages requires a non-empty "query".');
    }
    final convs = await _repo.listPlaygroundConversations(workspaceId);
    final hits = <Map<String, dynamic>>[];
    for (final c in convs) {
      final msgs = await _repo.listPlaygroundMessages(c.id);
      for (final m in msgs) {
        if (m.content.toLowerCase().contains(q)) {
          hits.add({
            'messageId': m.id,
            'conversationId': c.id,
            'conversationTitle': c.title,
            'role': m.role,
            'modelRef': m.modelRef,
            'content': m.content.length > 320
                ? '${m.content.substring(0, 320)}…'
                : m.content,
            'createdAt': m.createdAt.toIso8601String(),
          });
          if (hits.length >= limit.clamp(1, 50)) break;
        }
      }
      if (hits.length >= limit.clamp(1, 50)) break;
    }
    return jsonEncode({'count': hits.length, 'messages': hits});
  }

  Future<String> _getConversation(String workspaceId, String convId) async {
    final convs = await _repo.listPlaygroundConversations(workspaceId);
    final c = convs.where((x) => x.id == convId).firstOrNull;
    if (c == null) {
      throw Exception('Conversation "$convId" not found in this workspace.');
    }
    final msgs = await _repo.listPlaygroundMessages(c.id);
    return jsonEncode({
      'id': c.id,
      'title': c.title,
      'modelId': c.modelId,
      'mode': c.mode.wireName,
      'messageCount': msgs.length,
      'updatedAt': c.updatedAt.toIso8601String(),
    });
  }

  Future<String> _getMessages(
    String workspaceId,
    String convId, {
    int limit = 30,
  }) async {
    final convs = await _repo.listPlaygroundConversations(workspaceId);
    if (!convs.any((x) => x.id == convId)) {
      throw Exception('Conversation "$convId" not found in this workspace.');
    }
    final msgs = await _repo.listPlaygroundMessages(convId);
    final slice = msgs.length > limit ? msgs.sublist(msgs.length - limit) : msgs;
    return jsonEncode({
      'conversationId': convId,
      'totalMessages': msgs.length,
      'messages': [
        for (final ModelPlaygroundMessage m in slice)
          {
            'id': m.id,
            'role': m.role,
            'modelRef': m.modelRef,
            'content': m.content,
            'createdAt': m.createdAt.toIso8601String(),
          },
      ],
    });
  }

  Future<String> _getConversationSummary(
    String workspaceId,
    String convId,
  ) async {
    final convs = await _repo.listPlaygroundConversations(workspaceId);
    final c = convs.where((x) => x.id == convId).firstOrNull;
    if (c == null) {
      throw Exception('Conversation "$convId" not found in this workspace.');
    }
    final msgs = await _repo.listPlaygroundMessages(c.id);
    final modelsUsed = {
      for (final m in msgs)
        if (m.modelRef.isNotEmpty) m.modelRef,
    }.toList();
    return jsonEncode({
      'conversationId': c.id,
      'title': c.title,
      'messageCount': msgs.length,
      'modelsUsed': modelsUsed,
      'firstMessage': msgs.isEmpty ? null : msgs.first.content,
      'lastMessage': msgs.isEmpty ? null : msgs.last.content,
      'updatedAt': c.updatedAt.toIso8601String(),
    });
  }
}
