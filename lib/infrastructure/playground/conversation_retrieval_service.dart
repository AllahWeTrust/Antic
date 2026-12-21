import 'dart:convert';

import '../../application/chat/historical_conversation_engine.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';

/// Workspace-scoped Model Playground Conversation Retrieval Service backed by
/// [HistoricalConversationEngine] (incremental inverted + TF-IDF index,
/// chronological pagination, full-text + semantic search, and Historical
/// Analysis Mode with strict coverage transparency).
///
/// Strictly scoped to Model Playground conversations — NEVER reads Agent Studio
/// conversations or Agent Memory.
class ConversationRetrievalService {
  ConversationRetrievalService(this._repo);

  final ModelRepository _repo;
  final Map<String, HistoricalConversationEngine> _enginesByWorkspace = {};

  static const List<AnticToolDefinition> toolDefinitions = [
    AnticToolDefinition(
      name: 'search_conversations',
      description:
          'Chronologically list or search past Model Playground conversations in this workspace (paginated, supports oldest_first, date range, and coverage stats).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'query': {
            'type': 'string',
            'description':
                'Optional search keywords. Leave empty to list all conversations.',
          },
          'oldest_first': {
            'type': 'boolean',
            'description': 'If true, orders conversations from oldest to newest.',
          },
          'offset': {'type': 'integer', 'description': 'Pagination offset (default 0).'},
          'limit': {'type': 'integer', 'description': 'Max results (default 20, max 100).'},
          'date_from': {'type': 'string', 'description': 'Optional ISO-8601 start date.'},
          'date_to': {'type': 'string', 'description': 'Optional ISO-8601 end date.'},
        },
        'required': [],
      },
    ),
    AnticToolDefinition(
      name: 'search_messages',
      description:
          'Full-text and semantic search across ALL historical messages in Model Playground conversations (paginated, supports chronological ordering and date filters).',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'description': 'Text or topic to search for'},
          'chronological': {
            'type': 'boolean',
            'description': 'Sort hits oldest-to-newest instead of by relevance.',
          },
          'offset': {'type': 'integer', 'description': 'Pagination offset (default 0).'},
          'limit': {'type': 'integer', 'description': 'Max results (default 20, max 100).'},
          'date_from': {'type': 'string', 'description': 'Optional ISO-8601 start date.'},
          'date_to': {'type': 'string', 'description': 'Optional ISO-8601 end date.'},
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
      description:
          'Paginated retrieval of original messages belonging to a specific conversation ID.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'conversation_id': {'type': 'string'},
          'offset': {'type': 'integer', 'description': 'Message offset (default 0).'},
          'limit': {'type': 'integer', 'description': 'Max messages per page (default 50, max 200).'},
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
    AnticToolDefinition(
      name: 'analyze_conversation_history',
      description:
          'Dedicated Historical Analysis Mode: processes 100% of available Model Playground conversations chronologically in batches and returns exact coverage stats, date range, recurring themes, projects, confirmed decisions, unresolved problems, priority evolution, and missing historical periods.',
      parametersSchema: {
        'type': 'object',
        'properties': {
          'include_archived': {
            'type': 'boolean',
            'description': 'Include archived conversations (default true).',
          },
        },
        'required': [],
      },
    ),
  ];

  bool handles(String toolName) =>
      toolDefinitions.any((t) => t.name == toolName);

  Future<HistoricalConversationEngine> _syncedEngine(String workspaceId) async {
    final convs = await _repo.listPlaygroundConversations(workspaceId);
    final records = <HistoricalConversationRecord>[];
    for (final c in convs) {
      final msgs = await _repo.listPlaygroundMessages(c.id);
      records.add(
        HistoricalConversationRecord(
          id: c.id,
          title: c.title,
          createdAt: msgs.isNotEmpty ? msgs.first.createdAt : c.updatedAt,
          updatedAt: c.updatedAt,
          modelRef: c.modelId,
          messages: [
            for (final m in msgs)
              HistoricalMessageRecord(
                id: m.id,
                conversationId: m.conversationId,
                role: m.role,
                content: m.content,
                createdAt: m.createdAt,
                modelRef: m.modelRef,
              ),
          ],
        ),
      );
    }
    final engine = _enginesByWorkspace.putIfAbsent(
      workspaceId,
      HistoricalConversationEngine.new,
    );
    engine.sync(records);
    return engine;
  }

  DateTime? _parseDate(Object? raw) =>
      raw == null ? null : DateTime.tryParse(raw.toString());

  Future<String> execute({
    required String workspaceId,
    required String toolName,
    required Map<String, dynamic> args,
  }) async {
    switch (toolName) {
      case 'search_conversations':
        final engine = await _syncedEngine(workspaceId);
        return jsonEncode(
          engine.listConversations(
            query: args['query']?.toString() ?? '',
            oldestFirst: args['oldest_first'] == true,
            offset: (args['offset'] as num?)?.toInt() ?? 0,
            limit: (args['limit'] as num?)?.toInt() ?? 20,
            dateFrom: _parseDate(args['date_from']),
            dateTo: _parseDate(args['date_to']),
          ),
        );
      case 'search_messages':
        final engine = await _syncedEngine(workspaceId);
        return jsonEncode(
          engine.searchMessages(
            query: args['query']?.toString() ?? '',
            chronological: args['chronological'] == true,
            offset: (args['offset'] as num?)?.toInt() ?? 0,
            limit: (args['limit'] as num?)?.toInt() ?? 20,
            dateFrom: _parseDate(args['date_from']),
            dateTo: _parseDate(args['date_to']),
          ),
        );
      case 'get_conversation':
        return _getConversation(
          workspaceId,
          args['conversation_id']?.toString() ?? '',
        );
      case 'get_messages':
        final engine = await _syncedEngine(workspaceId);
        return jsonEncode(
          engine.getConversationMessages(
            conversationId: args['conversation_id']?.toString() ?? '',
            offset: (args['offset'] as num?)?.toInt() ?? 0,
            limit: (args['limit'] as num?)?.toInt() ?? 50,
          ),
        );
      case 'get_conversation_summary':
        return _getConversationSummary(
          workspaceId,
          args['conversation_id']?.toString() ?? '',
        );
      case 'analyze_conversation_history':
        final engine = await _syncedEngine(workspaceId);
        return jsonEncode(
          engine
              .analyzeFullHistory(
                includeArchived: args['include_archived'] != false,
              )
              .toJson(),
        );
      default:
        throw Exception('Unknown conversation retrieval tool: $toolName');
    }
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
    final modelsUsed = <String>{
      for (final m in msgs)
        if (m.modelRef.isNotEmpty) m.modelRef,
    };
    return jsonEncode({
      'id': c.id,
      'title': c.title,
      'messageCount': msgs.length,
      'modelsUsed': modelsUsed.toList(),
      'updatedAt': c.updatedAt.toIso8601String(),
      'firstMessages': [
        for (final m in msgs.take(3))
          {
            'messageId': m.id,
            'role': m.role,
            'content': HistoricalConversationEngine.stripThinking(m.content),
            'createdAt': m.createdAt.toIso8601String(),
          },
      ],
      'latestMessages': [
        for (final m in msgs.length > 3 ? msgs.sublist(msgs.length - 3) : const <ModelPlaygroundMessage>[])
          {
            'messageId': m.id,
            'role': m.role,
            'content': HistoricalConversationEngine.stripThinking(m.content),
            'createdAt': m.createdAt.toIso8601String(),
          },
      ],
    });
  }
}
