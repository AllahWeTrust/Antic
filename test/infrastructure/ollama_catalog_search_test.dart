import 'dart:convert';
import 'dart:io';

import 'package:antic/application/providers.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/domain/model/ollama_catalog.dart';
import 'package:antic/domain/runtime/hardware_profile.dart';
import 'package:antic/domain/runtime/managed_runtime.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/infrastructure/model/drift_model_repository.dart';
import 'package:antic/infrastructure/model/model_acquisition_service.dart';
import 'package:antic/infrastructure/model/ollama_web_catalog_adapter.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/presentation/studio/widgets/models_hub_view.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _sampleDeepseekSearchHtml = '''
<div hidden data-result-count="2" data-has-more="true"></div>
<ul role="list" class="overflow-hidden rounded-3xl border-[0.5px] border-line">
<li class="border-t-[0.5px] border-line first:border-t-0">
  <a href="/library/deepseek-r1" class="group grid">
    <h2 title="deepseek-r1"><span>deepseek-r1</span></h2>
    <span title="Updated July 2, 2025">1y</span>
    <div><span class="bg-indigo-50">tools</span><span class="bg-indigo-50">thinking</span></div>
    <p class="mt-1 line-clamp-2">DeepSeek-R1 is a family of open reasoning models.</p>
    <div>
      <span title="96,025,563 downloads"><span>96M</span></span>
      <span>35 tags</span>
      <span class="bg-[#ddf4ff]">1.5b</span>
      <span class="bg-[#ddf4ff]">8b</span>
      <span class="bg-[#ddf4ff]">14b</span>
    </div>
  </a>
</li>
<li class="border-t-[0.5px] border-line first:border-t-0">
  <a href="/library/deepseek-ocr" class="group grid">
    <h2 title="deepseek-ocr"><span>deepseek-ocr</span></h2>
    <span title="Updated October 1, 2025">10mo</span>
    <div><span class="bg-indigo-50">vision</span></div>
    <p class="mt-1 line-clamp-2">Vision OCR model by DeepSeek.</p>
    <div>
      <span title="1,250,000 downloads"><span>1.2M</span></span>
      <span>4 tags</span>
      <span class="bg-[#ddf4ff]">3b</span>
    </div>
  </a>
</li>
</ul>
''';

const _sampleQwenSearchHtml = '''
<div hidden data-result-count="1" data-has-more="false"></div>
<ul role="list" class="overflow-hidden rounded-3xl border-[0.5px] border-line">
<li class="border-t-[0.5px] border-line first:border-t-0">
  <a href="/library/qwen3" class="group grid">
    <h2 title="qwen3"><span>qwen3</span></h2>
    <span title="Updated May 1, 2026">7mo</span>
    <div><span class="bg-indigo-50">tools</span><span class="bg-indigo-50">thinking</span></div>
    <p class="mt-1 line-clamp-2">Qwen3 family of dense and MoE models.</p>
    <div>
      <span title="42,000,000 downloads"><span>42M</span></span>
      <span>28 tags</span>
      <span class="bg-[#ddf4ff]">4b</span>
      <span class="bg-[#ddf4ff]">8b</span>
    </div>
  </a>
</li>
</ul>
''';

const _sampleDeepseekTagsHtml = '''
<div class="group px-4 py-3">
  <a href="/library/deepseek-r1:latest" class="md:hidden flex flex-col">
    <span>deepseek-r1:latest</span>
    <span class="font-mono">6995872bfe4c</span> • 5.2GB • 128K context window • Text input • 1 year ago
  </a>
</div>
<div class="group px-4 py-3">
  <a href="/library/deepseek-r1:8b" class="md:hidden flex flex-col">
    <span>deepseek-r1:8b</span>
    <span class="font-mono">6995872bfe4c</span> • 5.2GB • 128K context window • Text input • 1 year ago
  </a>
</div>
<div class="group px-4 py-3">
  <a href="/library/deepseek-r1:70b-llama-distill-q4_K_M" class="md:hidden flex flex-col">
    <span>deepseek-r1:70b-llama-distill-q4_K_M</span>
    <span class="font-mono">abc123456789</span> • 42.5GB • 128K context window • Text input • 1 year ago
  </a>
</div>
''';

class _StubOllamaCatalogAdapter implements OllamaCatalogAdapter {
  @override
  Future<OllamaCatalogSearchPage> searchModels(
    String query, {
    int page = 1,
    CancelToken? cancelToken,
  }) async {
    final q = query.toLowerCase();
    if (q.contains('deepseek')) {
      return OllamaWebCatalogAdapter.parseSearchHtml(
        _sampleDeepseekSearchHtml,
        query: query,
        page: page,
      );
    }
    if (q.contains('qwen')) {
      return OllamaWebCatalogAdapter.parseSearchHtml(
        _sampleQwenSearchHtml,
        query: query,
        page: page,
      );
    }
    return OllamaCatalogSearchPage(
      query: query,
      page: page,
      items: const [],
      hasMore: false,
    );
  }

  @override
  Future<List<OllamaCatalogVariant>> listModelVariants(
    String modelSlug, {
    CancelToken? cancelToken,
  }) async {
    if (modelSlug == 'deepseek-r1') {
      return OllamaWebCatalogAdapter.parseTagsHtml(
        _sampleDeepseekTagsHtml,
        modelSlug: 'deepseek-r1',
      );
    }
    return const [];
  }
}

class _StubOllamaDaemonAdapter implements HttpClientAdapter {
  String? pulledName;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (path == '/api/tags') {
      return ResponseBody.fromString(
        jsonEncode({
          'models': [
            if (pulledName != null)
              {
                'name': pulledName,
                'size': 5583457484,
                'details': {
                  'family': 'qwen2',
                  'parameter_size': '8B',
                  'quantization_level': 'Q4_K_M',
                },
              },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path == '/api/pull') {
      final data = options.data;
      if (data is Map) {
        pulledName = data['name']?.toString();
      }
      final streamPayload = [
        jsonEncode({'status': 'pulling manifest'}),
        jsonEncode({
          'status': 'downloading',
          'completed': 5583457484,
          'total': 5583457484,
        }),
        jsonEncode({'status': 'success'}),
      ].join('\n');
      return ResponseBody.fromString(
        '$streamPayload\n',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/x-ndjson'],
        },
      );
    }
    if (path == '/api/show') {
      return ResponseBody.fromString(
        jsonEncode({
          'details': {
            'family': 'qwen2',
            'parameter_size': '8B',
            'quantization_level': 'Q4_K_M',
          },
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString('{}', 404);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('1, 2 & 3: Parses official ollama.com search & tags HTML with zero fabricated entries', () {
    final ds = OllamaWebCatalogAdapter.parseSearchHtml(
      _sampleDeepseekSearchHtml,
      query: 'deepseek',
      page: 1,
    );
    expect(ds.items.length, 2);
    expect(ds.hasMore, isTrue);
    expect(ds.items.first.slug, 'deepseek-r1');
    expect(ds.items.first.capabilities, containsAll(['tools', 'thinking']));
    expect(ds.items.first.parameterSizes, ['1.5b', '8b', '14b']);
    expect(ds.items.first.pullCountLabel, '96M');
    expect(ds.items.first.pullCountExact, 96025563);
    expect(ds.items.first.tagCount, 35);
    expect(ds.items[1].supportsVision, isTrue);

    final qwen = OllamaWebCatalogAdapter.parseSearchHtml(
      _sampleQwenSearchHtml,
      query: 'qwen',
      page: 1,
    );
    expect(qwen.items.single.slug, 'qwen3');
    expect(qwen.hasMore, isFalse);

    final tags = OllamaWebCatalogAdapter.parseTagsHtml(
      _sampleDeepseekTagsHtml,
      modelSlug: 'deepseek-r1',
    );
    expect(tags.map((v) => v.fullTag), [
      'deepseek-r1:latest',
      'deepseek-r1:8b',
      'deepseek-r1:70b-llama-distill-q4_K_M',
    ]);
    expect(tags[1].sizeLabel, '5.2 GB');
    expect(tags[1].sizeBytes, greaterThan(5 * 1024 * 1024 * 1024));
    expect(tags[1].contextWindow, '128K');
    expect(tags[1].inputModality, 'Text');
    expect(tags[2].quantization, 'Q4_K_M');

    // Never fabricates tags for empty HTML
    expect(
      OllamaWebCatalogAdapter.parseTagsHtml('', modelSlug: 'unknown-model'),
      isEmpty,
    );
    expect(OllamaWebCatalogAdapter.pickSensibleDefault(const []), isNull);
  });

  test('Hardware & disk advisory warns honestly without substituting a smaller model', () {
    final huge = OllamaWebCatalogAdapter.parseTagsHtml(
      _sampleDeepseekTagsHtml,
      modelSlug: 'deepseek-r1',
    ).last; // 42.5 GB
    final hw = HardwareProfile(
      osName: 'windows',
      osVersion: 'Windows 11',
      cpuArch: 'x86_64',
      cpuCores: 16,
      totalRamMb: 16384,
      availableRamMb: 8192,
      availableDiskBytes: 20 * 1024 * 1024 * 1024,
      gpus: const [
        GpuDeviceInfo(
          name: 'NVIDIA RTX 3050',
          vendor: GpuVendor.nvidia,
          vramMb: 4096,
          driverVersion: '566.0',
          maxCudaVersion: '12.4',
        ),
      ],
      detectedAt: DateTime(2026),
    );
    final advisory = OllamaHardwareAdvisory.evaluate(
      variant: huge,
      availableDiskBytes: hw.availableDiskBytes,
      hardware: hw,
    );
    expect(advisory.fitsDisk, isFalse);
    expect(advisory.fitsRam, isFalse);
    expect(advisory.fitsVram, isFalse);
    expect(advisory.warnings.length, 3);
    // Variant itself is untouched (never silently substituted)
    expect(huge.fullTag, 'deepseek-r1:70b-llama-distill-q4_K_M');
  });

  testWidgets(
    '4, 5 & 6: Search -> select model -> select variant -> exact Ollama pull -> registers in Workspace Model Registry',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final daemon = _StubOllamaDaemonAdapter();
      final dio = Dio()..httpClientAdapter = daemon;
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftModelRepository(db);
      final acq = ModelAcquisitionService(
        dio,
        ollamaCatalog: _StubOllamaCatalogAdapter(),
      );
      final ws = Workspace(
        id: 'ws-ollama-e2e',
        name: 'Ollama Test',
        deployment: DeploymentType.local,
        location: Directory.systemTemp.path,
        status: ConnectionStatus.ready,
        createdAt: DateTime(2026),
        lastUsedAt: DateTime(2026),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            modelRepositoryProvider.overrideWithValue(repo),
            modelAcquisitionServiceProvider.overrideWithValue(acq),
            managedRuntimeStateProvider.overrideWith(
              (ref) => Stream.value(const ManagedRuntimeState()),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: ModelsHubView(workspace: ws)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Ollama acquisition tab (Hugging Face & all others still present)
      expect(find.text('Hugging Face'), findsWidgets);
      await tester.tap(find.text('Ollama').first);
      await tester.pumpAndSettle();

      // Type keyword `deepseek` (NOT an exact tag) and click Search
      await tester.enterText(
        find.byKey(const ValueKey('ollama-model-input')),
        'deepseek',
      );
      await tester.tap(find.byKey(const ValueKey('ollama-search-btn')));
      await tester.pumpAndSettle();

      // Verify matching Ollama catalog models appear
      expect(find.byKey(const ValueKey('ollama-result-deepseek-r1')), findsOneWidget);
      expect(find.byKey(const ValueKey('ollama-result-deepseek-ocr')), findsOneWidget);

      // Select `deepseek-r1` family -> loads published variants
      await tester.tap(find.byKey(const ValueKey('ollama-result-deepseek-r1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ollama-variant-panel')), findsOneWidget);
      expect(find.byKey(const ValueKey('ollama-variant-deepseek-r1:8b')), findsOneWidget);

      // Select `deepseek-r1:8b` and pull
      await tester.tap(find.byKey(const ValueKey('ollama-variant-deepseek-r1:8b')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ollama-pull-selected-btn')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      // Verify exact pull identifier was sent to Ollama and registered in Workspace Model Registry
      expect(daemon.pulledName, 'deepseek-r1:8b');
      final registered = await repo.listModels(ws.id);
      expect(registered.length, 1);
      expect(registered.first.modelIdentifier, 'deepseek-r1:8b');
      expect(registered.first.source, ModelAcquisitionSource.ollamaLibrary);
      expect(
        registered.first.localPath,
        'ollama://http://127.0.0.1:11434/deepseek-r1:8b',
      );
    },
  );
}
