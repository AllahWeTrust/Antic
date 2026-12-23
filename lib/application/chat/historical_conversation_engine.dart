import 'dart:math' as math;

/// Normalized conversation record decoupled from storage backend (works
/// identically for Agent Studio `AgentConversation` and Model Playground
/// `ModelPlaygroundConversation` while keeping them strictly isolated).
class HistoricalConversationRecord {
  const HistoricalConversationRecord({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
    this.archived = false,
    this.channel = 'human',
    this.modelRef = '',
  });

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<HistoricalMessageRecord> messages;
  final bool archived;
  final String channel;
  final String modelRef;

  DateTime get earliestTimestamp => messages.isNotEmpty
      ? messages
            .map((m) => m.createdAt)
            .reduce((a, b) => a.isBefore(b) ? a : b)
      : createdAt;

  DateTime get latestTimestamp => messages.isNotEmpty
      ? messages
            .map((m) => m.createdAt)
            .reduce((a, b) => a.isAfter(b) ? a : b)
      : updatedAt;
}

class HistoricalMessageRecord {
  const HistoricalMessageRecord({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.modelRef = '',
  });

  final String id;
  final String conversationId;
  final String role;
  final String content;
  final DateTime createdAt;
  final String modelRef;
}

/// Authoritative transparency report returned alongside every retrieval or
/// historical analysis so the AI never confuses partial context with complete
/// conversation history.
class HistoricalCoverageReport {
  const HistoricalCoverageReport({
    required this.totalConversationsAvailable,
    required this.totalMessagesAvailable,
    required this.archivedConversationsAvailable,
    required this.conversationsRetrieved,
    required this.messagesScanned,
    required this.coverageComplete,
    this.earliestDate,
    this.latestDate,
    this.inaccessibleNotes = const [],
  });

  final int totalConversationsAvailable;
  final int totalMessagesAvailable;
  final int archivedConversationsAvailable;
  final int conversationsRetrieved;
  final int messagesScanned;
  final bool coverageComplete;
  final DateTime? earliestDate;
  final DateTime? latestDate;
  final List<String> inaccessibleNotes;

  Map<String, dynamic> toJson() => {
    'totalConversationsAvailable': totalConversationsAvailable,
    'totalMessagesAvailable': totalMessagesAvailable,
    'archivedConversationsAvailable': archivedConversationsAvailable,
    'conversationsRetrieved': conversationsRetrieved,
    'messagesScanned': messagesScanned,
    'coverageComplete': coverageComplete,
    'dateRange': {
      'earliest': earliestDate?.toIso8601String(),
      'latest': latestDate?.toIso8601String(),
    },
    if (inaccessibleNotes.isNotEmpty) 'inaccessibleNotes': inaccessibleNotes,
  };
}

class HistoricalSearchHit {
  const HistoricalSearchHit({
    required this.conversationId,
    required this.conversationTitle,
    required this.messageId,
    required this.role,
    required this.snippet,
    required this.createdAt,
    required this.archived,
    required this.score,
    required this.matchType,
  });

  final String conversationId;
  final String conversationTitle;
  final String messageId;
  final String role;
  final String snippet;
  final DateTime createdAt;
  final bool archived;
  final double score;
  final String matchType;

  Map<String, dynamic> toJson() => {
    'conversationId': conversationId,
    'conversationTitle': conversationTitle,
    'messageId': messageId,
    'role': role,
    'snippet': snippet,
    'createdAt': createdAt.toIso8601String(),
    'archived': archived,
    'score': double.parse(score.toStringAsFixed(3)),
    'matchType': matchType,
  };
}

class HistoricalEvidenceItem {
  const HistoricalEvidenceItem({
    required this.kind, // 'decision' | 'project' | 'unresolved' | 'milestone'
    required this.summary,
    required this.conversationId,
    required this.conversationTitle,
    required this.messageId,
    required this.timestamp,
  });

  final String kind;
  final String summary;
  final String conversationId;
  final String conversationTitle;
  final String messageId;
  final DateTime timestamp;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'summary': summary,
    'conversationId': conversationId,
    'conversationTitle': conversationTitle,
    'messageId': messageId,
    'timestamp': timestamp.toIso8601String(),
  };
}

class HistoricalGapPeriod {
  const HistoricalGapPeriod({
    required this.from,
    required this.to,
    required this.gapDays,
  });

  final DateTime from;
  final DateTime to;
  final int gapDays;

  Map<String, dynamic> toJson() => {
    'from': from.toIso8601String(),
    'to': to.toIso8601String(),
    'gapDays': gapDays,
  };
}

class HistoricalAnalysisResult {
  const HistoricalAnalysisResult({
    required this.coverage,
    required this.recurringThemes,
    required this.earlyThemes,
    required this.recentThemes,
    required this.confirmedDecisions,
    required this.detectedProjects,
    required this.unresolvedItems,
    required this.missingPeriods,
    required this.chronologicalTimeline,
  });

  final HistoricalCoverageReport coverage;
  final List<({String term, int conversationCount, double weight})>
  recurringThemes;
  final List<String> earlyThemes;
  final List<String> recentThemes;
  final List<HistoricalEvidenceItem> confirmedDecisions;
  final List<({String name, int conversationCount, DateTime firstSeen, DateTime lastSeen, List<String> conversationIds})>
  detectedProjects;
  final List<HistoricalEvidenceItem> unresolvedItems;
  final List<HistoricalGapPeriod> missingPeriods;
  final List<Map<String, dynamic>> chronologicalTimeline;

  Map<String, dynamic> toJson() => {
    'coverage': coverage.toJson(),
    'confirmedFacts': {
      'decisions': [for (final d in confirmedDecisions) d.toJson()],
      'unresolvedProblems': [for (final u in unresolvedItems) u.toJson()],
      'timeline': chronologicalTimeline,
      'missingHistoricalPeriods': [for (final g in missingPeriods) g.toJson()],
    },
    'inferredPatterns': {
      'recurringThemes': [
        for (final t in recurringThemes)
          {
            'theme': t.term,
            'conversationCount': t.conversationCount,
            'weight': double.parse(t.weight.toStringAsFixed(2)),
          },
      ],
      'priorityEvolution': {
        'earlyPeriodFocus': earlyThemes,
        'recentPeriodFocus': recentThemes,
      },
      'projects': [
        for (final p in detectedProjects)
          {
            'name': p.name,
            'conversationCount': p.conversationCount,
            'firstSeen': p.firstSeen.toIso8601String(),
            'lastSeen': p.lastSeen.toIso8601String(),
            'conversationIds': p.conversationIds,
          },
      ],
    },
  };
}

class _IndexedConversation {
  _IndexedConversation({
    required this.record,
    required this.fingerprint,
    required this.termFreqs,
    required this.cleanedMessages,
  });

  final HistoricalConversationRecord record;
  final String fingerprint;
  final Map<String, int> termFreqs;
  final List<({HistoricalMessageRecord raw, String clean, Set<String> terms})>
  cleanedMessages;
}

/// Scalable, incremental in-memory inverted + TF-IDF index over a complete
/// conversation corpus (supports thousands of conversations, multi-year ranges,
/// archived chats, paginated chronological batches, full-text + semantic search,
/// and full historical analysis with strict coverage transparency).
class HistoricalConversationEngine {
  HistoricalConversationEngine();

  final Map<String, _IndexedConversation> _byId = {};
  final Map<String, Set<String>> _invertedIndex = {};

  static const Set<String> _stopWords = {
    'the', 'and', 'for', 'that', 'this', 'with', 'from', 'have', 'what',
    'when', 'where', 'which', 'about', 'into', 'your', 'just', 'like',
    'they', 'them', 'then', 'than', 'also', 'some', 'more', 'very', 'only',
    'been', 'were', 'will', 'would', 'could', 'should', 'there', 'their',
    'here', 'does', 'doing', 'done', 'make', 'made', 'need', 'want', 'know',
    'think', 'good', 'well', 'much', 'even', 'back', 'over', 'such', 'after',
    'before', 'between', 'through', 'during', 'without', 'again', 'further',
    'once', 'because', 'while', 'hello', 'thanks', 'please', 'sure', 'okay',
  };

  /// Strips `<think>...</think>` blocks so internal chain-of-thought never
  /// pollutes historical indexing or search results.
  static String stripThinking(String raw) {
    return raw
        .replaceAll(
          RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'<think>[\s\S]*$', caseSensitive: false), '')
        .trim();
  }

  static List<String> tokenize(String text) {
    final lower = text.toLowerCase();
    final matches = RegExp(r'[a-z0-9][a-z0-9_\-\.]{2,}').allMatches(lower);
    final out = <String>[];
    for (final m in matches) {
      final w = m.group(0)!;
      if (!_stopWords.contains(w)) out.add(w);
    }
    return out;
  }

  static String _fingerprintOf(HistoricalConversationRecord c) {
    final lastMsgId = c.messages.isNotEmpty ? c.messages.last.id : '';
    return '${c.updatedAt.millisecondsSinceEpoch}:${c.messages.length}:$lastMsgId:${c.archived}:${c.title}';
  }

  /// Incrementally synchronizes the index with [conversations]:
  /// - Unchanged conversations are skipped in O(1)
  /// - Deleted conversations are removed from the inverted index
  /// - New or modified conversations are indexed once
  void sync(List<HistoricalConversationRecord> conversations) {
    final incomingIds = <String>{};
    for (final c in conversations) {
      incomingIds.add(c.id);
      final fp = _fingerprintOf(c);
      final existing = _byId[c.id];
      if (existing != null && existing.fingerprint == fp) continue;
      if (existing != null) _removeFromInverted(c.id, existing.termFreqs.keys);
      _indexOne(c, fp);
    }
    final removedIds = _byId.keys
        .where((id) => !incomingIds.contains(id))
        .toList(growable: false);
    for (final id in removedIds) {
      final old = _byId.remove(id);
      if (old != null) _removeFromInverted(id, old.termFreqs.keys);
    }
  }

  void _removeFromInverted(String convId, Iterable<String> terms) {
    for (final t in terms) {
      final set = _invertedIndex[t];
      if (set != null) {
        set.remove(convId);
        if (set.isEmpty) _invertedIndex.remove(t);
      }
    }
  }

  void _indexOne(HistoricalConversationRecord c, String fp) {
    final termFreqs = <String, int>{};
    for (final t in tokenize(c.title)) {
      termFreqs[t] = (termFreqs[t] ?? 0) + 3; // Title boost
    }
    final cleanedMessages =
        <({HistoricalMessageRecord raw, String clean, Set<String> terms})>[];
    for (final m in c.messages) {
      final clean = stripThinking(m.content);
      final toks = tokenize(clean);
      for (final t in toks) {
        termFreqs[t] = (termFreqs[t] ?? 0) + 1;
      }
      cleanedMessages.add((raw: m, clean: clean, terms: toks.toSet()));
    }
    for (final t in termFreqs.keys) {
      _invertedIndex.putIfAbsent(t, () => <String>{}).add(c.id);
    }
    _byId[c.id] = _IndexedConversation(
      record: c,
      fingerprint: fp,
      termFreqs: termFreqs,
      cleanedMessages: cleanedMessages,
    );
  }

  HistoricalCoverageReport _baseCoverage({
    required int retrievedConvs,
    required int scannedMsgs,
    required bool complete,
    List<String> inaccessibleNotes = const [],
  }) {
    var totalMsgs = 0;
    var archivedCount = 0;
    DateTime? earliest;
    DateTime? latest;
    for (final entry in _byId.values) {
      final c = entry.record;
      totalMsgs += c.messages.length;
      if (c.archived) archivedCount++;
      final e = c.earliestTimestamp;
      final l = c.latestTimestamp;
      if (earliest == null || e.isBefore(earliest)) earliest = e;
      if (latest == null || l.isAfter(latest)) latest = l;
    }
    return HistoricalCoverageReport(
      totalConversationsAvailable: _byId.length,
      totalMessagesAvailable: totalMsgs,
      archivedConversationsAvailable: archivedCount,
      conversationsRetrieved: retrievedConvs,
      messagesScanned: scannedMsgs,
      coverageComplete: complete,
      earliestDate: earliest,
      latestDate: latest,
      inaccessibleNotes: inaccessibleNotes,
    );
  }

  /// Chronological or reverse-chronological paginated conversation listing
  /// (supports date range filtering and archived inclusion).
  Map<String, dynamic> listConversations({
    String query = '',
    bool oldestFirst = false,
    bool includeArchived = true,
    DateTime? dateFrom,
    DateTime? dateTo,
    int offset = 0,
    int limit = 20,
  }) {
    final q = query.trim().toLowerCase();
    final qTokens = tokenize(q);
    final isListAll = q.isEmpty ||
        q == '*' ||
        q == 'all' ||
        q == 'history' ||
        q == 'recent';

    final candidates = _byId.values.where((ic) {
      if (!includeArchived && ic.record.archived) return false;
      if (dateFrom != null && ic.record.latestTimestamp.isBefore(dateFrom)) {
        return false;
      }
      if (dateTo != null && ic.record.earliestTimestamp.isAfter(dateTo)) {
        return false;
      }
      if (isListAll) return true;
      if (ic.record.title.toLowerCase().contains(q)) return true;
      if (qTokens.isNotEmpty &&
          qTokens.any((t) => ic.termFreqs.containsKey(t))) {
        return true;
      }
      return ic.cleanedMessages.any((m) => m.clean.toLowerCase().contains(q));
    }).toList();

    candidates.sort((a, b) {
      if (oldestFirst) {
        return a.record.earliestTimestamp.compareTo(b.record.earliestTimestamp);
      }
      return b.record.latestTimestamp.compareTo(a.record.latestTimestamp);
    });

    final safeOffset = offset.clamp(0, candidates.length);
    final safeLimit = limit.clamp(1, 100);
    final page = candidates.skip(safeOffset).take(safeLimit).toList();
    final hasMore = safeOffset + page.length < candidates.length;

    final items = <Map<String, dynamic>>[];
    var scannedMsgs = 0;
    for (final ic in page) {
      final c = ic.record;
      scannedMsgs += c.messages.length;
      final previews = ic.cleanedMessages
          .where((m) => m.raw.role == 'user' || m.raw.role == 'assistant')
          .take(3)
          .map((m) {
            final s = m.clean.length > 140
                ? '${m.clean.substring(0, 140)}…'
                : m.clean;
            return '${m.raw.role}: $s';
          })
          .toList();
      items.add({
        'conversationId': c.id,
        'title': c.title,
        'archived': c.archived,
        'channel': c.channel,
        'messageCount': c.messages.length,
        'earliestAt': c.earliestTimestamp.toIso8601String(),
        'updatedAt': c.latestTimestamp.toIso8601String(),
        'preview': previews,
      });
    }

    return {
      'coverage': _baseCoverage(
        retrievedConvs: page.length,
        scannedMsgs: scannedMsgs,
        complete: !hasMore && safeOffset == 0 && isListAll && includeArchived,
      ).toJson(),
      'totalMatchingConversations': candidates.length,
      'offset': safeOffset,
      'limit': safeLimit,
      'hasMore': hasMore,
      if (hasMore) 'nextOffset': safeOffset + page.length,
      'conversations': items,
    };
  }

  /// Paginated message retrieval for arbitrarily long individual conversations
  /// (never drops messages — caller can page through from `offset: 0` to end).
  Map<String, dynamic> getConversationMessages({
    required String conversationId,
    int offset = 0,
    int limit = 50,
  }) {
    final ic = _byId[conversationId];
    if (ic == null) {
      throw Exception('Conversation "$conversationId" not found.');
    }
    final all = ic.cleanedMessages;
    final safeOffset = offset.clamp(0, all.length);
    final safeLimit = limit.clamp(1, 200);
    final slice = all.skip(safeOffset).take(safeLimit).toList();
    final hasMore = safeOffset + slice.length < all.length;

    return {
      'conversationId': ic.record.id,
      'title': ic.record.title,
      'archived': ic.record.archived,
      'totalMessages': all.length,
      'offset': safeOffset,
      'returnedCount': slice.length,
      'hasMore': hasMore,
      if (hasMore) 'nextOffset': safeOffset + slice.length,
      'messages': [
        for (final m in slice)
          {
            'messageId': m.raw.id,
            'role': m.raw.role,
            'content': m.clean,
            'createdAt': m.raw.createdAt.toIso8601String(),
            if (m.raw.modelRef.isNotEmpty) 'modelRef': m.raw.modelRef,
          },
      ],
    };
  }

  /// Full-text + TF-IDF semantic search across ALL historical messages
  /// (including archived conversations), with pagination and chronological option.
  Map<String, dynamic> searchMessages({
    required String query,
    bool includeArchived = true,
    bool chronological = false,
    DateTime? dateFrom,
    DateTime? dateTo,
    int offset = 0,
    int limit = 20,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      throw Exception('search_messages requires a non-empty "query".');
    }
    final qTokens = tokenize(q);
    final totalDocs = math.max(1, _byId.length);

    // Candidate pruning via inverted index (scales cleanly to thousands of chats).
    final candidateIds = <String>{};
    for (final t in qTokens) {
      final posting = _invertedIndex[t];
      if (posting != null) candidateIds.addAll(posting);
    }
    // Fallback substring scan if query had only short/punctuation tokens.
    if (candidateIds.isEmpty) {
      candidateIds.addAll(_byId.keys);
    }

    final hits = <HistoricalSearchHit>[];
    var scannedMsgs = 0;

    for (final cid in candidateIds) {
      final ic = _byId[cid];
      if (ic == null) continue;
      if (!includeArchived && ic.record.archived) continue;

      for (final m in ic.cleanedMessages) {
        scannedMsgs++;
        if (dateFrom != null && m.raw.createdAt.isBefore(dateFrom)) continue;
        if (dateTo != null && m.raw.createdAt.isAfter(dateTo)) continue;

        final lower = m.clean.toLowerCase();
        final exactPhrase = lower.contains(q);
        var tfidfScore = 0.0;
        var matchedTokens = 0;
        for (final t in qTokens) {
          if (m.terms.contains(t)) {
            matchedTokens++;
            final df = _invertedIndex[t]?.length ?? 1;
            final idf = math.log((totalDocs + 1) / (df + 1)) + 1.0;
            tfidfScore += idf;
          }
        }
        if (!exactPhrase && matchedTokens == 0) continue;

        final score = (exactPhrase ? 5.0 : 0.0) +
            tfidfScore +
            (qTokens.isNotEmpty ? (matchedTokens / qTokens.length) * 2.0 : 0.0);
        hits.add(
          HistoricalSearchHit(
            conversationId: ic.record.id,
            conversationTitle: ic.record.title,
            messageId: m.raw.id,
            role: m.raw.role,
            snippet: m.clean.length > 300
                ? '${m.clean.substring(0, 300)}…'
                : m.clean,
            createdAt: m.raw.createdAt,
            archived: ic.record.archived,
            score: score,
            matchType: exactPhrase ? 'exact+semantic' : 'semantic',
          ),
        );
      }
    }

    if (chronological) {
      hits.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    } else {
      hits.sort((a, b) {
        final cmp = b.score.compareTo(a.score);
        return cmp != 0 ? cmp : b.createdAt.compareTo(a.createdAt);
      });
    }

    final safeOffset = offset.clamp(0, hits.length);
    final safeLimit = limit.clamp(1, 100);
    final page = hits.skip(safeOffset).take(safeLimit).toList();
    final hasMore = safeOffset + page.length < hits.length;

    return {
      'coverage': _baseCoverage(
        retrievedConvs: candidateIds.length,
        scannedMsgs: scannedMsgs,
        complete: true,
      ).toJson(),
      'totalMatches': hits.length,
      'offset': safeOffset,
      'limit': safeLimit,
      'hasMore': hasMore,
      if (hasMore) 'nextOffset': safeOffset + page.length,
      'hits': [for (final h in page) h.toJson()],
    };
  }

  /// Dedicated **Historical Analysis Mode**: processes 100% of available
  /// conversations in chronological batches, extracts recurring themes,
  /// projects, confirmed decisions, unresolved problems, priority evolution,
  /// and missing time periods — always reporting exact coverage transparency.
  HistoricalAnalysisResult analyzeFullHistory({
    bool includeArchived = true,
    int batchSize = 100,
    int gapThresholdDays = 30,
  }) {
    final ordered = _byId.values
        .where((ic) => includeArchived || !ic.record.archived)
        .toList()
      ..sort(
        (a, b) => a.record.earliestTimestamp.compareTo(
          b.record.earliestTimestamp,
        ),
      );

    final totalConvs = ordered.length;
    var scannedMsgs = 0;

    // Cross-conversation term stats (overall, early half, recent half)
    final docFreq = <String, int>{};
    final earlyDocFreq = <String, int>{};
    final recentDocFreq = <String, int>{};
    final splitPoint = totalConvs ~/ 2;

    final decisions = <HistoricalEvidenceItem>[];
    final unresolved = <HistoricalEvidenceItem>[];
    final projectTracker = <String, List<HistoricalConversationRecord>>{};
    final missingPeriods = <HistoricalGapPeriod>[];

    final decisionRegex = RegExp(
      r'\b(decided to|we will use|chose to|going with|switched to|final decision|settled on|abandoned|dropped)\b',
      caseSensitive: false,
    );
    final unresolvedRegex = RegExp(
      r'\b(still broken|unresolved|todo|blocked by|not working yet|need to fix|pending)\b',
      caseSensitive: false,
    );
    final projectRegex = RegExp(
      r'\bproject\s+([A-Za-z][A-Za-z0-9_\-]{2,24})\b',
      caseSensitive: false,
    );

    DateTime? prevLatest;

    // Process in chronological batches (never loading raw text into one giant prompt)
    for (var start = 0; start < totalConvs; start += batchSize) {
      final end = math.min(start + batchSize, totalConvs);
      for (var idx = start; idx < end; idx++) {
        final ic = ordered[idx];
        final c = ic.record;
        scannedMsgs += c.messages.length;

        // Detect missing historical periods (> gapThresholdDays)
        if (prevLatest != null) {
          final gapDays = c.earliestTimestamp.difference(prevLatest).inDays;
          if (gapDays >= gapThresholdDays) {
            missingPeriods.add(
              HistoricalGapPeriod(
                from: prevLatest,
                to: c.earliestTimestamp,
                gapDays: gapDays,
              ),
            );
          }
        }
        if (prevLatest == null || c.latestTimestamp.isAfter(prevLatest)) {
          prevLatest = c.latestTimestamp;
        }

        // Accumulate cross-conversation themes
        final isEarly = idx < splitPoint;
        for (final term in ic.termFreqs.keys) {
          docFreq[term] = (docFreq[term] ?? 0) + 1;
          if (isEarly) {
            earlyDocFreq[term] = (earlyDocFreq[term] ?? 0) + 1;
          } else {
            recentDocFreq[term] = (recentDocFreq[term] ?? 0) + 1;
          }
        }

        // Extract projects from title & messages (case-insensitive key)
        final seenProjectsInConv = <String>{};
        void scanForProjects(String text) {
          for (final m in projectRegex.allMatches(text)) {
            final name = m.group(1)!.trim();
            final key = name.toLowerCase();
            if (seenProjectsInConv.add(key)) {
              final existingKey = projectTracker.keys
                  .where((k) => k.toLowerCase() == key)
                  .firstOrNull;
              projectTracker.putIfAbsent(existingKey ?? name, () => []).add(c);
            }
          }
        }

        scanForProjects(c.title);

        for (final m in ic.cleanedMessages) {
          scanForProjects(m.clean);
          if (decisions.length < 25 && decisionRegex.hasMatch(m.clean)) {
            decisions.add(
              HistoricalEvidenceItem(
                kind: 'decision',
                summary: m.clean.length > 200
                    ? '${m.clean.substring(0, 200)}…'
                    : m.clean,
                conversationId: c.id,
                conversationTitle: c.title,
                messageId: m.raw.id,
                timestamp: m.raw.createdAt,
              ),
            );
          }
          if (unresolved.length < 25 && unresolvedRegex.hasMatch(m.clean)) {
            unresolved.add(
              HistoricalEvidenceItem(
                kind: 'unresolved',
                summary: m.clean.length > 200
                    ? '${m.clean.substring(0, 200)}…'
                    : m.clean,
                conversationId: c.id,
                conversationTitle: c.title,
                messageId: m.raw.id,
                timestamp: m.raw.createdAt,
              ),
            );
          }
        }
      }
    }

    // Rank recurring themes across conversations
    final rankedThemes = docFreq.entries
        .where((e) => e.value >= (totalConvs >= 4 ? 2 : 1))
        .map(
          (e) => (
            term: e.key,
            conversationCount: e.value,
            weight: e.value / math.max(1, totalConvs),
          ),
        )
        .toList()
      ..sort((a, b) => b.conversationCount.compareTo(a.conversationCount));

    List<String> topKeys(Map<String, int> m) {
      final list = m.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return list.take(8).map((e) => e.key).toList();
    }

    final detectedProjects = projectTracker.entries.map((e) {
      final convs = e.value;
      convs.sort((a, b) => a.earliestTimestamp.compareTo(b.earliestTimestamp));
      return (
        name: e.key,
        conversationCount: convs.length,
        firstSeen: convs.first.earliestTimestamp,
        lastSeen: convs.last.latestTimestamp,
        conversationIds: convs.take(10).map((c) => c.id).toList(),
      );
    }).toList()
      ..sort((a, b) => b.conversationCount.compareTo(a.conversationCount));

    // Compact chronological timeline: sample evenly across the entire history
    // (always including the earliest & latest conversations) so 1,000+ chats
    // never overflow the LLM context window.
    final timeline = <Map<String, dynamic>>[];
    const maxTimelinePoints = 20;
    if (ordered.isNotEmpty) {
      final step = ordered.length <= maxTimelinePoints
          ? 1
          : (ordered.length / maxTimelinePoints).ceil();
      final pickedIndices = <int>{0, ordered.length - 1};
      for (var i = 0; i < ordered.length; i += step) {
        pickedIndices.add(i);
      }
      final sortedIdx = pickedIndices.toList()..sort();
      for (final idx in sortedIdx) {
        final c = ordered[idx].record;
        timeline.add({
          'conversationId': c.id,
          'title': c.title,
          'date': c.earliestTimestamp.toIso8601String(),
          'messageCount': c.messages.length,
          'archived': c.archived,
        });
      }
    }

    final coverage = _baseCoverage(
      retrievedConvs: totalConvs,
      scannedMsgs: scannedMsgs,
      complete: includeArchived && totalConvs == _byId.length,
      inaccessibleNotes: includeArchived
          ? const []
          : const ['Archived conversations were excluded by query parameter.'],
    );

    return HistoricalAnalysisResult(
      coverage: coverage,
      recurringThemes: rankedThemes.take(15).toList(),
      earlyThemes: topKeys(earlyDocFreq),
      recentThemes: topKeys(recentDocFreq),
      confirmedDecisions: decisions,
      detectedProjects: detectedProjects.take(15).toList(),
      unresolvedItems: unresolved,
      missingPeriods: missingPeriods,
      chronologicalTimeline: timeline,
    );
  }
}
