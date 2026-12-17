import 'package:dio/dio.dart';

import '../../domain/model/ollama_catalog.dart';

/// Replaceable adapter backed by the official Ollama public library web pages:
/// - `https://ollama.com/search?q=<query>&p=<page>`
/// - `https://ollama.com/library/<slug>/tags` (or `https://ollama.com/<ns>/<name>/tags`)
///
/// Ollama's local daemon API does not expose a catalog search endpoint; this
/// adapter isolates HTML parsing behind [OllamaCatalogAdapter] so it can be
/// swapped cleanly if Ollama publishes an official JSON catalog API.
class OllamaWebCatalogAdapter implements OllamaCatalogAdapter {
  OllamaWebCatalogAdapter(this._dio, {this.baseUrl = 'https://ollama.com'});

  final Dio _dio;
  final String baseUrl;

  @override
  Future<OllamaCatalogSearchPage> searchModels(
    String query, {
    int page = 1,
    CancelToken? cancelToken,
  }) async {
    final clean = query.trim();
    // If the user typed an explicit `model:tag` (e.g. `llama3.2:3B`), search
    // the base model family so ollama.com/search returns the official family
    // instead of obscure community forks matching the colon string.
    final searchTerm = clean.contains(':')
        ? clean.split(':').first.trim()
        : clean;
    final p = page < 1 ? 1 : page;
    final res = await _dio.get<String>(
      '$baseUrl/search',
      queryParameters: {
        if (searchTerm.isNotEmpty) 'q': searchTerm,
        if (p > 1) 'p': p,
      },
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.plain,
        headers: const {'Accept': 'text/html,application/xhtml+xml'},
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 10),
      ),
    );
    return parseSearchHtml(res.data ?? '', query: clean, page: p);
  }

  @override
  Future<List<OllamaCatalogVariant>> listModelVariants(
    String modelSlug, {
    CancelToken? cancelToken,
  }) async {
    final cleanSlug = _normalizeSlug(modelSlug);
    if (cleanSlug.isEmpty) return const [];
    final path = cleanSlug.contains('/')
        ? '$baseUrl/$cleanSlug/tags'
        : '$baseUrl/library/$cleanSlug/tags';
    final res = await _dio.get<String>(
      path,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.plain,
        headers: const {'Accept': 'text/html,application/xhtml+xml'},
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 10),
      ),
    );
    return parseTagsHtml(res.data ?? '', modelSlug: cleanSlug);
  }

  /// Picks a sensible default variant ONLY from actual published variants.
  /// Prefers a non-cloud `:latest` tag when available, otherwise the first
  /// non-cloud variant with known size, otherwise the first published variant.
  /// Returns `null` when [variants] is empty (never fabricates a tag).
  static OllamaCatalogVariant? pickSensibleDefault(
    List<OllamaCatalogVariant> variants,
  ) {
    if (variants.isEmpty) return null;
    final localLatest = variants.where(
      (v) => v.tag == 'latest' && !v.isCloud && v.sizeBytes > 0,
    );
    if (localLatest.isNotEmpty) return localLatest.first;
    final anyLocalSized = variants.where((v) => !v.isCloud && v.sizeBytes > 0);
    if (anyLocalSized.isNotEmpty) return anyLocalSized.first;
    return variants.first;
  }

  static String _normalizeSlug(String input) {
    var s = input.trim();
    if (s.startsWith('/library/')) s = s.substring('/library/'.length);
    if (s.startsWith('library/')) s = s.substring('library/'.length);
    if (s.startsWith('/')) s = s.substring(1);
    final colonIdx = s.indexOf(':');
    if (colonIdx > 0) s = s.substring(0, colonIdx);
    return s.trim();
  }

  /// Parses `https://ollama.com/search` server-rendered HTML into structured
  /// [OllamaCatalogSearchPage] items without hardcoding any model names.
  static OllamaCatalogSearchPage parseSearchHtml(
    String html, {
    required String query,
    required int page,
  }) {
    if (html.isEmpty) {
      return OllamaCatalogSearchPage(
        query: query,
        page: page,
        items: const [],
        hasMore: false,
      );
    }

    final metaMatch = RegExp(
      r'data-has-more="(true|false)"',
      caseSensitive: false,
    ).firstMatch(html);
    final hasMore = metaMatch?.group(1)?.toLowerCase() == 'true';

    final liRe = RegExp(
      r'<li\b[^>]*class="[^"]*border-t-\[0\.5px\][^"]*"[^>]*>([\s\S]*?)</li>',
      caseSensitive: false,
    );
    final items = <OllamaCatalogModel>[];
    final seenSlugs = <String>{};

    for (final m in liRe.allMatches(html)) {
      final block = m.group(1) ?? '';
      final hrefMatch = RegExp(
        r'<a\s+href="(/[^"]+)"',
        caseSensitive: false,
      ).firstMatch(block);
      if (hrefMatch == null) continue;
      final href = hrefMatch.group(1) ?? '';
      final slug = _normalizeSlug(href);
      if (slug.isEmpty || !seenSlugs.add(slug)) continue;

      final titleMatch = RegExp(
        r'<h2\b[^>]*title="([^"]+)"',
        caseSensitive: false,
      ).firstMatch(block);
      final name = _decodeHtml(titleMatch?.group(1) ?? slug).trim();

      final descMatch = RegExp(
        r'<p\b[^>]*class="[^"]*line-clamp-2[^"]*"[^>]*>([\s\S]*?)</p>',
        caseSensitive: false,
      ).firstMatch(block);
      final description = _stripTags(descMatch?.group(1) ?? '');

      final updatedMatch = RegExp(
        r'title="Updated[^"]*"[^>]*>([^<]+)<',
        caseSensitive: false,
      ).firstMatch(block);
      final updatedLabel = _decodeHtml(updatedMatch?.group(1) ?? '').trim();

      // Capabilities: indigo badges (vision, tools, thinking, embedding) + cyan (cloud)
      final caps = <String>[];
      final capRe = RegExp(
        r'<span\b[^>]*class="[^"]*(?:bg-indigo-50|bg-cyan-50)[^"]*"[^>]*>([^<]+)</span>',
        caseSensitive: false,
      );
      for (final cm in capRe.allMatches(block)) {
        final c = _decodeHtml(cm.group(1) ?? '').trim();
        if (c.isNotEmpty && !caps.contains(c)) caps.add(c);
      }

      // Parameter sizes: blue pill badges (`bg-[#ddf4ff]`)
      final sizes = <String>[];
      final sizeRe = RegExp(
        r'<span\b[^>]*class="[^"]*bg-\[#ddf4ff\][^"]*"[^>]*>([^<]+)</span>',
        caseSensitive: false,
      );
      for (final sm in sizeRe.allMatches(block)) {
        final s = _decodeHtml(sm.group(1) ?? '').trim();
        if (s.isNotEmpty && !sizes.contains(s)) sizes.add(s);
      }

      // Downloads / pulls: `title="96,025,563 downloads"` ... `<span>96M</span>`
      var pullExact = 0;
      var pullLabel = '';
      final pullMatch = RegExp(
        r'title="([\d,]+)\s+downloads"[^>]*>[\s\S]*?<span[^>]*>([^<]+)</span>',
        caseSensitive: false,
      ).firstMatch(block);
      if (pullMatch != null) {
        pullExact =
            int.tryParse((pullMatch.group(1) ?? '').replaceAll(',', '')) ?? 0;
        pullLabel = _decodeHtml(pullMatch.group(2) ?? '').trim();
      }

      // Tag count: `<span>35 tags</span>`
      var tagCount = 0;
      final tagMatch = RegExp(
        r'>(\d+)\s+tags?</span>',
        caseSensitive: false,
      ).firstMatch(block);
      if (tagMatch != null) {
        tagCount = int.tryParse(tagMatch.group(1) ?? '') ?? 0;
      }

      // Context window: `title="Context window"` ... `<span>1M</span>`
      var ctxWindow = '';
      final ctxMatch = RegExp(
        r'title="Context window"[^>]*>[\s\S]*?<span[^>]*>([^<]+)</span>',
        caseSensitive: false,
      ).firstMatch(block);
      if (ctxMatch != null) {
        ctxWindow = _decodeHtml(ctxMatch.group(1) ?? '').trim();
      }

      items.add(
        OllamaCatalogModel(
          name: name,
          slug: slug,
          description: description,
          capabilities: caps,
          parameterSizes: sizes,
          pullCountLabel: pullLabel,
          pullCountExact: pullExact,
          tagCount: tagCount,
          updatedLabel: updatedLabel,
          contextWindow: ctxWindow,
          isCloud: caps.any((c) => c.toLowerCase() == 'cloud'),
        ),
      );
    }

    return OllamaCatalogSearchPage(
      query: query,
      page: page,
      items: items,
      hasMore: hasMore && items.isNotEmpty,
    );
  }

  /// Parses `https://ollama.com/library/<slug>/tags` HTML into concrete
  /// published [OllamaCatalogVariant] entries.
  static List<OllamaCatalogVariant> parseTagsHtml(
    String html, {
    required String modelSlug,
  }) {
    if (html.isEmpty) return const [];
    final escapedSlug = RegExp.escape(modelSlug);
    // Each tag entry has a mobile `<a href="/library/<slug>:<tag>" ...>` (or
    // `<a href="/<ns>/<name>:<tag>" ...>` for community models) block
    // containing digest, size, context window, input modality, and updated time.
    final blockRe = RegExp(
      '<a\\s+href="(?:/library/|/)?$escapedSlug:([^"]+)"[^>]*class="[^"]*md:hidden[^"]*"[^>]*>([\\s\\S]*?)</a>',
      caseSensitive: false,
    );

    final out = <OllamaCatalogVariant>[];
    final seen = <String>{};

    for (final m in blockRe.allMatches(html)) {
      final tag = _decodeHtml(m.group(1) ?? '').trim();
      if (tag.isEmpty) continue;
      final fullTag = '$modelSlug:$tag';
      if (!seen.add(fullTag)) continue;

      final body = m.group(2) ?? '';
      final digestMatch = RegExp(
        r'class="font-mono"[^>]*>\s*([a-f0-9]{8,64})\s*<',
        caseSensitive: false,
      ).firstMatch(body);
      final digest = digestMatch?.group(1)?.trim() ?? '';

      final plain = _stripTags(body);

      // Size: e.g. `5.2GB`, `637MB`, `1.1 GB`, or `-` for cloud tags
      final sizeMatch = RegExp(
        r'(\d+(?:\.\d+)?)\s*(TB|GB|MB|KB)\b',
        caseSensitive: false,
      ).firstMatch(plain);
      final sizeLabel = sizeMatch != null
          ? '${sizeMatch.group(1)} ${sizeMatch.group(2)!.toUpperCase()}'
          : '';
      final sizeBytes = sizeMatch != null ? parseSizeBytes(sizeLabel) : 0;

      // Context window: e.g. `128K context window`
      final ctxMatch = RegExp(
        r'(\d+(?:\.\d+)?[KMG])\s+context\s+window',
        caseSensitive: false,
      ).firstMatch(plain);
      final contextWindow = ctxMatch?.group(1)?.toUpperCase() ?? '';

      // Input modality: e.g. `Text input`, `Text, Image input`
      final inputMatch = RegExp(
        r'([A-Za-z,\s]+?)\s+input\b',
        caseSensitive: false,
      ).firstMatch(plain);
      final inputModality = (inputMatch?.group(1) ?? '')
          .replaceAll(RegExp(r'^[^A-Za-z]+'), '')
          .trim();

      // Updated label: e.g. `1 year ago`, `3 months ago`, `2 days ago`
      final updMatch = RegExp(
        r'(\d+\s+(?:second|minute|hour|day|week|month|year)s?\s+ago)',
        caseSensitive: false,
      ).firstMatch(plain);
      final updatedLabel = updMatch?.group(1) ?? '';

      final isCloud = tag.toLowerCase().contains('cloud') ||
          (sizeBytes == 0 && plain.toLowerCase().contains('cloud'));

      out.add(
        OllamaCatalogVariant(
          fullTag: fullTag,
          tag: tag,
          digest: digest,
          sizeLabel: sizeLabel,
          sizeBytes: sizeBytes,
          contextWindow: contextWindow,
          inputModality: inputModality,
          quantization: inferQuantizationFromTag(tag),
          updatedLabel: updatedLabel,
          isCloud: isCloud,
        ),
      );
    }

    return out;
  }

  static int parseSizeBytes(String label) {
    final m = RegExp(
      r'(\d+(?:\.\d+)?)\s*(TB|GB|MB|KB)\b',
      caseSensitive: false,
    ).firstMatch(label.trim());
    if (m == null) return 0;
    final val = double.tryParse(m.group(1) ?? '') ?? 0;
    return switch (m.group(2)!.toUpperCase()) {
      'TB' => (val * 1024 * 1024 * 1024 * 1024).round(),
      'GB' => (val * 1024 * 1024 * 1024).round(),
      'MB' => (val * 1024 * 1024).round(),
      'KB' => (val * 1024).round(),
      _ => 0,
    };
  }

  static String inferQuantizationFromTag(String tag) {
    final m = RegExp(
      r'\b(q\d+_[01k](?:_[sml])?|iq\d+_[a-z0-9]+|fp16|bf16|f16|f32|mxfp4)\b',
      caseSensitive: false,
    ).firstMatch(tag);
    return m?.group(1)?.toUpperCase() ?? '';
  }

  static String _stripTags(String html) {
    return _decodeHtml(
      html
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
    );
  }

  static String _decodeHtml(String s) {
    return s
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#x27;', "'");
  }
}
