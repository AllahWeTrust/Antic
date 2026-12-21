import 'package:antic/application/agent/agent_execution_layer.dart';
import 'package:antic/application/chat/historical_conversation_engine.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HistoricalConversationEngine — Scale, Traceability & Accuracy', () {
    test('handles 1,500 multi-year conversations with fast incremental sync & complete coverage', () {
      final engine = HistoricalConversationEngine();
      final base = DateTime(2022, 1, 1);
      final convs = <HistoricalConversationRecord>[];

      for (var i = 0; i < 1500; i++) {
        final date = base.add(Duration(days: i));
        final isEarly = i < 750;
        final topic = isEarly ? 'ecommerce funnel' : 'autonomous trading';
        convs.add(
          HistoricalConversationRecord(
            id: 'conv-$i',
            title: i == 0
                ? 'Earliest Vision: Project Atlas Launch'
                : 'Session $i about $topic',
            createdAt: date,
            updatedAt: date.add(const Duration(minutes: 15)),
            archived: i % 10 == 0,
            messages: [
              HistoricalMessageRecord(
                id: 'msg-$i-0',
                conversationId: 'conv-$i',
                role: 'user',
                content: i == 0
                    ? 'We decided to build Project Atlas using local-first architecture.'
                    : 'Working on $topic milestone $i.',
                createdAt: date,
              ),
              HistoricalMessageRecord(
                id: 'msg-$i-1',
                conversationId: 'conv-$i',
                role: 'assistant',
                content: '<think>Internal thought that must be stripped</think>\n'
                    'Recorded progress on $topic.',
                createdAt: date.add(const Duration(minutes: 2)),
              ),
            ],
          ),
        );
      }

      engine.sync(convs);

      // Re-syncing unchanged corpus is O(1) per conversation (no duplicates).
      engine.sync(convs);

      // 1. Chronological pagination from the very first 2022 conversation
      final firstPage = engine.listConversations(
        oldestFirst: true,
        offset: 0,
        limit: 10,
      );
      expect(firstPage['totalMatchingConversations'], 1500);
      expect(firstPage['hasMore'], isTrue);
      expect(firstPage['nextOffset'], 10);
      final firstList = firstPage['conversations'] as List;
      expect((firstList.first as Map)['conversationId'], 'conv-0');

      // 2. Full-text + semantic search reaches earliest 2022 conversation
      final earliestHit = engine.searchMessages(query: 'Project Atlas local-first');
      expect((earliestHit['totalMatches'] as int), greaterThanOrEqualTo(1));
      final hits = earliestHit['hits'] as List;
      expect((hits.first as Map)['conversationId'], 'conv-0');
      expect((hits.first as Map)['messageId'], 'msg-0-0');
      expect((hits.first as Map)['archived'], isTrue);

      // Internal <think> content is stripped and never returned as a match
      final thinkHit = engine.searchMessages(query: 'Internal thought that must be stripped');
      expect(thinkHit['totalMatches'], 0);

      // 3. Dedicated Historical Analysis Mode processes 100% of conversations
      final analysis = engine.analyzeFullHistory();
      expect(analysis.coverage.totalConversationsAvailable, 1500);
      expect(analysis.coverage.totalMessagesAvailable, 3000);
      expect(analysis.coverage.archivedConversationsAvailable, 150);
      expect(analysis.coverage.conversationsRetrieved, 1500);
      expect(analysis.coverage.coverageComplete, isTrue);
      expect(analysis.coverage.earliestDate, DateTime(2022, 1, 1));
      expect(analysis.earlyThemes, contains('ecommerce'));
      expect(analysis.recentThemes, contains('trading'));
      expect(
        analysis.confirmedDecisions.any(
          (d) => d.conversationId == 'conv-0' && d.messageId == 'msg-0-0',
        ),
        isTrue,
      );
      expect(
        analysis.detectedProjects.any((p) => p.name == 'Atlas'),
        isTrue,
      );
    });

    test('paginates arbitrarily long individual conversations without dropping messages', () {
      final engine = HistoricalConversationEngine();
      final t0 = DateTime(2025, 3, 1);
      final longMsgs = [
        for (var i = 0; i < 300; i++)
          HistoricalMessageRecord(
            id: 'long-m-$i',
            conversationId: 'conv-long',
            role: i.isEven ? 'user' : 'assistant',
            content: 'Message #$i content',
            createdAt: t0.add(Duration(minutes: i)),
          ),
      ];
      engine.sync([
        HistoricalConversationRecord(
          id: 'conv-long',
          title: 'Deep 300-message Thread',
          createdAt: t0,
          updatedAt: t0.add(const Duration(minutes: 300)),
          messages: longMsgs,
        ),
      ]);

      final collectedIds = <String>[];
      var offset = 0;
      while (true) {
        final page = engine.getConversationMessages(
          conversationId: 'conv-long',
          offset: offset,
          limit: 80,
        );
        final msgs = page['messages'] as List;
        for (final m in msgs) {
          collectedIds.add((m as Map)['messageId'] as String);
        }
        if (page['hasMore'] != true) break;
        offset = page['nextOffset'] as int;
      }

      expect(collectedIds.length, 300);
      expect(collectedIds.first, 'long-m-0');
      expect(collectedIds.last, 'long-m-299');
    });

    test('detects missing historical periods, archived exclusion transparency, and project evolution', () {
      final engine = HistoricalConversationEngine();
      engine.sync([
        HistoricalConversationRecord(
          id: 'c-old',
          title: 'Project Orion Kickoff',
          createdAt: DateTime(2023, 1, 10),
          updatedAt: DateTime(2023, 1, 10),
          archived: true,
          messages: [
            HistoricalMessageRecord(
              id: 'm-old',
              conversationId: 'c-old',
              role: 'user',
              content: 'We chose to start Project Orion with PostgreSQL.',
              createdAt: DateTime(2023, 1, 10),
            ),
          ],
        ),
        HistoricalConversationRecord(
          id: 'c-new',
          title: 'Project Orion Migration',
          createdAt: DateTime(2023, 6, 20), // 161-day gap
          updatedAt: DateTime(2023, 6, 20),
          archived: false,
          messages: [
            HistoricalMessageRecord(
              id: 'm-new',
              conversationId: 'c-new',
              role: 'user',
              content: 'We switched to SQLite for Project Orion; sync is still broken and unresolved.',
              createdAt: DateTime(2023, 6, 20),
            ),
          ],
        ),
      ]);

      final full = engine.analyzeFullHistory(includeArchived: true);
      expect(full.coverage.coverageComplete, isTrue);
      expect(full.missingPeriods.length, 1);
      expect(full.missingPeriods.first.gapDays, greaterThan(150));
      expect(full.detectedProjects.first.name, 'Orion');
      expect(full.detectedProjects.first.conversationIds, ['c-old', 'c-new']);
      expect(full.confirmedDecisions.length, 2);
      expect(full.unresolvedItems.length, 1);
      expect(full.unresolvedItems.first.messageId, 'm-new');

      // Excluding archived conversations MUST report coverageComplete == false
      final partial = engine.analyzeFullHistory(includeArchived: false);
      expect(partial.coverage.coverageComplete, isFalse);
      expect(partial.coverage.conversationsRetrieved, 1);
      expect(partial.coverage.totalConversationsAvailable, 2);
      expect(partial.coverage.inaccessibleNotes, isNotEmpty);
    });

    test('applyContextPolicy respects model maxContextTokens instead of premature 12-msg cutoff', () {
      final msgs = [
        for (var i = 0; i < 20; i++)
          AnticInteractionMessage.human('Turn $i: short message'),
      ];
      // With a 32k-token model, all 20 short messages fit verbatim!
      final verbatim = AgentExecutionLayer.applyContextPolicy(
        msgs,
        'Adaptive',
        maxContextTokens: 32768,
      );
      expect(verbatim.length, 20);

      // Legacy fallback without maxContextTokens still preserves compact behavior
      final compacted = AgentExecutionLayer.applyContextPolicy(msgs, 'Adaptive');
      expect(compacted.length, lessThan(20));
    });
  });
}
