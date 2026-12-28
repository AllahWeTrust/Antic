import 'dart:convert';
import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
import '../../domain/usage/usage_entities.dart';
import '../../infrastructure/model/model_provider_gateway.dart';

/// Backend-authoritative AI Usage Accounting, Pricing Rate Snapshot,
/// Budget Enforcement, and Multi-Scope Analytics engine.
///
/// Every individual model request (including every refinement round or
/// tool-loop iteration) is recorded as its own [AiUsageRecord] without ever
/// sending extra LLM requests to compute usage.
class AiUsageService {
  AiUsageService({
    required this.usageRepo,
    this.modelRepo,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final UsageRepository usageRepo;
  final ModelRepository? modelRepo;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  /// Seeded provider pricing catalog (USD per 1M tokens / unit).
  /// Users can edit rates or add new dated historical snapshots at any time.
  static List<ModelPricingRate> defaultPricingCatalog() {
    final eff = DateTime.utc(2026, 1, 1);
    return [
      ModelPricingRate(
        id: 'rate-openai-gpt-5',
        providerKind: 'openai',
        modelPattern: 'gpt-5',
        inputPer1MTokensUsd: 2.50,
        outputPer1MTokensUsd: 10.00,
        cachedInputPer1MTokensUsd: 0.625,
        reasoningPer1MTokensUsd: 10.00,
        imageCostUsd: 0.04,
        toolCallCostUsd: 0.0,
        effectiveFrom: eff,
        notes: 'OpenAI GPT-5 class baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-openai-gpt-4.1',
        providerKind: 'openai',
        modelPattern: 'gpt-4.1',
        inputPer1MTokensUsd: 2.00,
        outputPer1MTokensUsd: 8.00,
        cachedInputPer1MTokensUsd: 0.50,
        imageCostUsd: 0.04,
        effectiveFrom: eff,
        notes: 'OpenAI GPT-4.1 baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-openai-gpt-4.1-mini',
        providerKind: 'openai',
        modelPattern: 'gpt-4.1-mini',
        inputPer1MTokensUsd: 0.40,
        outputPer1MTokensUsd: 1.60,
        cachedInputPer1MTokensUsd: 0.10,
        imageCostUsd: 0.04,
        effectiveFrom: eff,
        notes: 'OpenAI GPT-4.1-mini baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-openai-gpt-4o-mini',
        providerKind: 'openai',
        modelPattern: 'gpt-4o-mini',
        inputPer1MTokensUsd: 0.15,
        outputPer1MTokensUsd: 0.60,
        cachedInputPer1MTokensUsd: 0.075,
        effectiveFrom: eff,
        notes: 'OpenAI GPT-4o-mini baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-anthropic-sonnet',
        providerKind: 'anthropic',
        modelPattern: 'claude-sonnet',
        inputPer1MTokensUsd: 3.00,
        outputPer1MTokensUsd: 15.00,
        cachedInputPer1MTokensUsd: 0.30,
        reasoningPer1MTokensUsd: 15.00,
        effectiveFrom: eff,
        notes: 'Anthropic Claude Sonnet baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-anthropic-haiku',
        providerKind: 'anthropic',
        modelPattern: 'claude-haiku',
        inputPer1MTokensUsd: 0.80,
        outputPer1MTokensUsd: 4.00,
        cachedInputPer1MTokensUsd: 0.08,
        effectiveFrom: eff,
        notes: 'Anthropic Claude Haiku baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-anthropic-opus',
        providerKind: 'anthropic',
        modelPattern: 'claude-opus',
        inputPer1MTokensUsd: 15.00,
        outputPer1MTokensUsd: 75.00,
        cachedInputPer1MTokensUsd: 1.50,
        reasoningPer1MTokensUsd: 75.00,
        effectiveFrom: eff,
        notes: 'Anthropic Claude Opus baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-gemini-2.5-pro',
        providerKind: 'google_gemini',
        modelPattern: 'gemini-2.5-pro',
        inputPer1MTokensUsd: 1.25,
        outputPer1MTokensUsd: 10.00,
        cachedInputPer1MTokensUsd: 0.31,
        reasoningPer1MTokensUsd: 10.00,
        imageCostUsd: 0.039,
        effectiveFrom: eff,
        notes: 'Google Gemini 2.5 Pro baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-gemini-2.5-flash',
        providerKind: 'google_gemini',
        modelPattern: 'gemini-2.5-flash',
        inputPer1MTokensUsd: 0.15,
        outputPer1MTokensUsd: 0.60,
        cachedInputPer1MTokensUsd: 0.0375,
        reasoningPer1MTokensUsd: 3.50,
        imageCostUsd: 0.039,
        effectiveFrom: eff,
        notes: 'Google Gemini 2.5 Flash baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-deepseek-chat',
        providerKind: 'openai_compatible',
        modelPattern: 'deepseek',
        inputPer1MTokensUsd: 0.27,
        outputPer1MTokensUsd: 1.10,
        cachedInputPer1MTokensUsd: 0.07,
        effectiveFrom: eff,
        notes: 'DeepSeek API baseline rate',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-openrouter-default',
        providerKind: 'openrouter',
        modelPattern: '*',
        inputPer1MTokensUsd: 0.50,
        outputPer1MTokensUsd: 1.50,
        cachedInputPer1MTokensUsd: 0.125,
        effectiveFrom: eff,
        notes: 'OpenRouter fallback estimate (customize per model)',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-local-ollama',
        providerKind: 'ollama',
        modelPattern: '*',
        inputPer1MTokensUsd: 0.0,
        outputPer1MTokensUsd: 0.0,
        localComputePer1MTokensUsd: 0.0,
        effectiveFrom: eff,
        notes: r'Local inference ($0.00)',
        updatedAt: eff,
      ),
      ModelPricingRate(
        id: 'rate-local-lmstudio',
        providerKind: 'lm_studio',
        modelPattern: '*',
        inputPer1MTokensUsd: 0.0,
        outputPer1MTokensUsd: 0.0,
        localComputePer1MTokensUsd: 0.0,
        effectiveFrom: eff,
        notes: r'Local LM Studio inference ($0.00)',
        updatedAt: eff,
      ),
    ];
  }

  Future<List<ModelPricingRate>> ensureAndListPricingRates() async {
    final existing = await usageRepo.listPricingRates();
    if (existing.isNotEmpty) return existing;
    final defaults = defaultPricingCatalog();
    for (final rate in defaults) {
      await usageRepo.savePricingRate(rate);
    }
    return defaults;
  }

  /// Resolves the best matching pricing rate effective at [at], preferring
  /// exact/longest model pattern match for [providerKind], then wildcard `*`.
  Future<ModelPricingRate?> resolvePricingRate({
    required String providerKind,
    required String modelIdentifier,
    DateTime? at,
  }) async {
    final rates = await ensureAndListPricingRates();
    final refTime = at ?? _clock();
    final pk = providerKind.trim().toLowerCase();
    final mid = modelIdentifier.trim().toLowerCase();

    ModelPricingRate? best;
    int bestScore = -1;
    for (final r in rates) {
      if (r.effectiveFrom.isAfter(refTime)) continue;
      final rpk = r.providerKind.trim().toLowerCase();
      final pat = r.modelPattern.trim().toLowerCase();
      final provMatch = rpk == pk || rpk == '*';
      if (!provMatch) continue;
      final patMatch = pat == '*' || mid.contains(pat) || pat.contains(mid);
      if (!patMatch) continue;

      final score = (rpk == pk ? 1000 : 0) +
          (pat == '*' ? 1 : (pat == mid ? 500 : pat.length * 10));
      if (score > bestScore ||
          (score == bestScore &&
              best != null &&
              r.effectiveFrom.isAfter(best.effectiveFrom))) {
        bestScore = score;
        best = r;
      }
    }
    return best;
  }

  /// Estimates token count strictly from existing text length (never calls an LLM).
  static int estimateTokensFromText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;
    return math.max(1, (trimmed.length / 4).ceil());
  }

  static bool isProviderLocal(ProviderKind kind) =>
      kind == ProviderKind.ollama ||
      kind == ProviderKind.lmStudio ||
      kind == ProviderKind.comfyUi ||
      kind == ProviderKind.anticManagedRuntime;

  /// True when [url] points to a local machine or private LAN self-hosted host
  /// (`localhost`, `127.*`, `::1`, `10.*`, `192.168.*`, `172.16-31.*`, `*.local`).
  static bool isLocalOrSelfHostedEndpoint(String url) {
    final trimmed = url.trim().toLowerCase();
    if (trimmed.isEmpty) return true;
    final host = Uri.tryParse(trimmed)?.host.toLowerCase() ?? '';
    if (host.isEmpty ||
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '0.0.0.0' ||
        host.endsWith('.local') ||
        host.startsWith('10.') ||
        host.startsWith('192.168.')) {
      return true;
    }
    final m172 = RegExp(r'^172\.(\d+)\.').firstMatch(host);
    if (m172 != null) {
      final second = int.tryParse(m172.group(1)!) ?? 0;
      if (second >= 16 && second <= 31) return true;
    }
    return false;
  }

  /// True for local runtimes AND self-hosted endpoints where the user pays $0
  /// per API token (excluded from paid Model Costs totals, charts, and badges).
  static bool isProviderUnbilled(ProviderConnection provider) =>
      isProviderLocal(provider.kind) ||
      isLocalOrSelfHostedEndpoint(provider.endpointUrl);

  /// Syncs live provider billing (OpenRouter `/credits`, DeepSeek `/user/balance`,
  /// OpenAI `/organization/costs`, Anthropic `/organizations/cost_report`) and
  /// live provider-published model pricing rates directly from provider APIs.
  Future<List<ProviderBillingSnapshot>> syncWorkspaceProviderBilling({
    required String workspaceId,
    required ModelProviderGateway gateway,
    String? pricingCatalogUrlOverride,
  }) async {
    final providers = modelRepo == null
        ? const <ProviderConnection>[]
        : await modelRepo!.listProviders(workspaceId);
    final paidProviders = providers
        .where((p) => !isProviderUnbilled(p))
        .toList(growable: false);
    if (paidProviders.isEmpty) return const [];

    // Pull live model pricing rates from provider catalog so token-only
    // providers reflect current provider-side pricing instead of stale defaults.
    var syncedRatesCount = 0;
    try {
      final orProv = paidProviders
          .where(
            (p) =>
                p.kind == ProviderKind.openRouter ||
                p.endpointUrl.toLowerCase().contains('openrouter.ai'),
          )
          .firstOrNull;
      final liveRates = await gateway.fetchLiveModelPricingCatalog(
        openRouterProvider: orProv,
        catalogUrlOverride: pricingCatalogUrlOverride,
      );
      for (final rate in liveRates) {
        await usageRepo.savePricingRate(rate);
      }
      syncedRatesCount = liveRates.length;
    } catch (_) {}

    final snapshots = <ProviderBillingSnapshot>[];
    for (final p in paidProviders) {
      final snap = await gateway.fetchProviderBilling(p);
      snapshots.add(
        ProviderBillingSnapshot(
          providerId: snap.providerId,
          providerName: snap.providerName,
          providerKind: snap.providerKind,
          endpointUrl: snap.endpointUrl,
          syncedAt: snap.syncedAt,
          billingSource: snap.billingSource,
          isSelfHostedFree: snap.isSelfHostedFree,
          accountSpendUsd: snap.accountSpendUsd,
          accountCreditsUsd: snap.accountCreditsUsd,
          accountRemainingUsd: snap.accountRemainingUsd,
          currency: snap.currency,
          statusMessage: snap.statusMessage,
          syncedLivePricingCount: syncedRatesCount,
        ),
      );
    }
    return snapshots;
  }

  /// Evaluates ALL active Global, Model, Agent, and Task budget limits in the
  /// backend BEFORE issuing a model request.
  Future<BudgetEnforcementDecision> evaluateBudgetBeforeRequest({
    required String workspaceId,
    required String modelId,
    required bool isCurrentlyLocal,
    String? agentId,
    String? taskId,
  }) async {
    final rules = await usageRepo.listBudgetRules(workspaceId: workspaceId);
    final active = rules.where((r) => r.enabled && r.limitUsd > 0).toList();
    if (active.isEmpty) {
      return const BudgetEnforcementDecision(
        action: BudgetEnforcementAction.allow,
      );
    }

    final now = _clock();
    final startOfDay = DateTime(now.year, now.month, now.day);
    final startOfMonth = DateTime(now.year, now.month, 1);

    for (final rule in active) {
      final matchesScope = switch (rule.scope) {
        BudgetScope.global => true,
        BudgetScope.model =>
          rule.targetId == '*' || rule.targetId == modelId,
        BudgetScope.agent =>
          agentId != null && (rule.targetId == '*' || rule.targetId == agentId),
        BudgetScope.task =>
          taskId != null && (rule.targetId == '*' || rule.targetId == taskId),
      };
      if (!matchesScope) continue;

      final DateTime? from = switch (rule.period) {
        BudgetPeriod.daily => startOfDay,
        BudgetPeriod.monthly => startOfMonth,
        BudgetPeriod.perTask => null,
      };
      final records = await usageRepo.listUsageRecords(
        workspaceId: rule.workspaceId == '*' ? null : rule.workspaceId,
        modelId: rule.scope == BudgetScope.model && rule.targetId != '*'
            ? rule.targetId
            : null,
        agentId: rule.scope == BudgetScope.agent && rule.targetId != '*'
            ? rule.targetId
            : null,
        taskId: rule.scope == BudgetScope.task
            ? (rule.targetId == '*' ? taskId : rule.targetId)
            : (rule.period == BudgetPeriod.perTask ? taskId : null),
        from: from,
        to: now,
      );

      final spend = records.fold<double>(0.0, (sum, r) => sum + r.totalCostUsd);
      if (spend < rule.limitUsd) continue;

      // Limit reached! Apply configured enforcement policy.
      switch (rule.policy) {
        case BudgetPolicy.switchCheaperModel:
          final alt = await _resolveCheaperFallbackModelId(
            workspaceId: workspaceId,
            preferredFallbackModelId: rule.fallbackModelId,
            excludeModelId: modelId,
          );
          if (alt != null && alt != modelId) {
            return BudgetEnforcementDecision(
              action: BudgetEnforcementAction.rerouteModel,
              triggeredRule: rule,
              currentSpendUsd: spend,
              fallbackModelId: alt,
              reason:
                  '${rule.scope.label} ${rule.period.label} budget (\$${rule.limitUsd.toStringAsFixed(2)}) reached (\$${spend.toStringAsFixed(4)}); switching to approved cheaper model.',
            );
          }
          // If already on the fallback model or none configured, fall through to block.
          return BudgetEnforcementDecision(
            action: BudgetEnforcementAction.block,
            triggeredRule: rule,
            currentSpendUsd: spend,
            reason:
                '${rule.scope.label} ${rule.period.label} budget (\$${rule.limitUsd.toStringAsFixed(2)}) reached (\$${spend.toStringAsFixed(4)}) and no approved cheaper fallback model is available.',
          );

        case BudgetPolicy.fallbackLocal:
          if (isCurrentlyLocal) {
            return const BudgetEnforcementDecision(
              action: BudgetEnforcementAction.allow,
            );
          }
          final localId = await _resolveLocalFallbackModelId(
            workspaceId: workspaceId,
            preferredFallbackModelId: rule.fallbackModelId,
          );
          if (localId != null) {
            return BudgetEnforcementDecision(
              action: BudgetEnforcementAction.fallbackLocal,
              triggeredRule: rule,
              currentSpendUsd: spend,
              fallbackModelId: localId,
              reason:
                  '${rule.scope.label} ${rule.period.label} budget (\$${rule.limitUsd.toStringAsFixed(2)}) reached (\$${spend.toStringAsFixed(4)}); falling back to local inference.',
            );
          }
          return BudgetEnforcementDecision(
            action: BudgetEnforcementAction.block,
            triggeredRule: rule,
            currentSpendUsd: spend,
            reason:
                '${rule.scope.label} ${rule.period.label} budget (\$${rule.limitUsd.toStringAsFixed(2)}) reached (\$${spend.toStringAsFixed(4)}) and no local model is ready.',
          );

        case BudgetPolicy.pauseAndNotify:
          return BudgetEnforcementDecision(
            action: BudgetEnforcementAction.block,
            triggeredRule: rule,
            currentSpendUsd: spend,
            reason:
                '${rule.scope.label} ${rule.period.label} spending limit (\$${rule.limitUsd.toStringAsFixed(2)}) reached (\$${spend.toStringAsFixed(4)}). Execution paused by backend budget policy.',
          );
      }
    }

    return const BudgetEnforcementDecision(
      action: BudgetEnforcementAction.allow,
    );
  }

  Future<String?> _resolveCheaperFallbackModelId({
    required String workspaceId,
    String? preferredFallbackModelId,
    required String excludeModelId,
  }) async {
    if (modelRepo == null) return preferredFallbackModelId;
    final models = await modelRepo!.listModels(workspaceId);
    if (preferredFallbackModelId != null &&
        preferredFallbackModelId.trim().isNotEmpty) {
      final explicit = models
          .where((m) => m.id == preferredFallbackModelId)
          .firstOrNull;
      if (explicit != null) return explicit.id;
    }
    final providers = await modelRepo!.listProviders(workspaceId);
    final provById = {for (final p in providers) p.id: p};
    WorkspaceModel? cheapest;
    double cheapestScore = double.infinity;
    for (final m in models) {
      if (m.id == excludeModelId) continue;
      final prov =
          m.providerConnectionId == null ? null : provById[m.providerConnectionId!];
      if (prov == null) continue;
      final rate = await resolvePricingRate(
        providerKind: prov.kind.wireName,
        modelIdentifier: m.modelIdentifier,
      );
      final score = rate == null
          ? 999.0
          : (rate.inputPer1MTokensUsd + rate.outputPer1MTokensUsd);
      if (score < cheapestScore) {
        cheapestScore = score;
        cheapest = m;
      }
    }
    return cheapest?.id;
  }

  Future<String?> _resolveLocalFallbackModelId({
    required String workspaceId,
    String? preferredFallbackModelId,
  }) async {
    if (modelRepo == null) return preferredFallbackModelId;
    final models = await modelRepo!.listModels(workspaceId);
    final providers = await modelRepo!.listProviders(workspaceId);
    final provById = {for (final p in providers) p.id: p};
    if (preferredFallbackModelId != null &&
        preferredFallbackModelId.trim().isNotEmpty) {
      final explicit = models
          .where((m) => m.id == preferredFallbackModelId)
          .firstOrNull;
      if (explicit != null) return explicit.id;
    }
    for (final m in models) {
      final prov =
          m.providerConnectionId == null ? null : provById[m.providerConnectionId!];
      if (prov != null && isProviderLocal(prov.kind)) {
        return m.id;
      }
    }
    return null;
  }

  /// Records ONE individual model request (iteration) into `AiUsageRecords`
  /// with frozen pricing snapshot and accurate cost/usage classification.
  Future<AiUsageRecord> recordRequestUsage({
    required String workspaceId,
    String? agentId,
    String agentName = '',
    required String taskId,
    String taskTitle = '',
    String taskCategory = 'agent_chat',
    String? messageId,
    required WorkspaceModel model,
    required ProviderConnection provider,
    required int iterationNumber,
    required AnticTokenUsage rawUsage,
    String? fallbackPromptText,
    String? fallbackOutputText,
    List<String> toolNames = const [],
    double explicitToolCostUsd = 0.0,
    required int durationMs,
    UsageRequestStatus status = UsageRequestStatus.completed,
    String? errorMessage,
  }) async {
    final now = _clock();
    final isLocal = isProviderUnbilled(provider);

    var inputTokens = rawUsage.inputTokens;
    var outputTokens = rawUsage.outputTokens;
    final reasoningTokens = rawUsage.reasoningTokens;
    final cachedTokens = rawUsage.cachedTokens;
    final imageCount = rawUsage.imageCount;
    final audioSeconds = rawUsage.audioSeconds;
    final videoSeconds = rawUsage.videoSeconds;

    UsageMetricSource usageSource;
    if (rawUsage.providerReported && rawUsage.hasAnyMetrics) {
      usageSource = UsageMetricSource.providerReported;
    } else if (rawUsage.hasAnyMetrics) {
      usageSource = UsageMetricSource.providerReported;
    } else if ((fallbackPromptText ?? '').trim().isNotEmpty ||
        (fallbackOutputText ?? '').trim().isNotEmpty) {
      inputTokens = estimateTokensFromText(fallbackPromptText ?? '');
      outputTokens = estimateTokensFromText(fallbackOutputText ?? '');
      usageSource = UsageMetricSource.estimated;
    } else {
      usageSource = UsageMetricSource.unknown;
    }

    final rate = isLocal
        ? null
        : await resolvePricingRate(
            providerKind: provider.kind.wireName,
            modelIdentifier: model.modelIdentifier,
            at: now,
          );

    double apiCost = 0.0;
    double toolCost = explicitToolCostUsd;
    UsageCostSource costSource;

    if (isLocal) {
      // Local & self-hosted models ALWAYS cost $0.00 (never invent fake fees).
      apiCost = 0.0;
      toolCost = 0.0;
      costSource = UsageCostSource.estimatedLocal;
    } else if (rawUsage.providerReportedCostUsd != null) {
      // Priority 1: Exact USD reported directly by the provider (OpenRouter
      // `usage.cost`, LiteLLM / proxy `x-cost-usd`, etc.).
      apiCost = rawUsage.providerReportedCostUsd!;
      costSource = UsageCostSource.actualApi;
    } else if (rate != null && usageSource != UsageMetricSource.unknown) {
      // Priority 2: Provider-reported token counts × live-synced / configured rate.
      if (toolCost == 0.0 && toolNames.isNotEmpty && rate.toolCallCostUsd > 0) {
        toolCost = toolNames.length * rate.toolCallCostUsd;
      }
      final billableInput = math.max(0, inputTokens - cachedTokens);
      final tokenCost =
          (billableInput / 1000000.0) * rate.inputPer1MTokensUsd +
          (cachedTokens / 1000000.0) * rate.cachedInputPer1MTokensUsd +
          (outputTokens / 1000000.0) * rate.outputPer1MTokensUsd +
          (reasoningTokens / 1000000.0) *
              (rate.reasoningPer1MTokensUsd > 0
                  ? rate.reasoningPer1MTokensUsd
                  : rate.outputPer1MTokensUsd);
      final mediaCost =
          imageCount * rate.imageCostUsd +
          (audioSeconds / 60.0) * rate.audioPerMinuteUsd +
          videoSeconds * rate.videoPerSecondUsd;
      apiCost = tokenCost + mediaCost;
      final isLiveSynced = rate.id.startsWith('live-sync-');
      costSource = (usageSource == UsageMetricSource.providerReported &&
              (isLiveSynced || !rate.id.startsWith('rate-')))
          ? UsageCostSource.actualApi
          : (usageSource == UsageMetricSource.providerReported
                ? UsageCostSource.actualApi
                : UsageCostSource.estimatedApi);
    } else {
      costSource = usageSource == UsageMetricSource.providerReported
          ? UsageCostSource.providerTokensOnly
          : UsageCostSource.unknown;
    }

    final totalCost = apiCost + toolCost;
    final record = AiUsageRecord(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      agentId: agentId,
      agentName: agentName,
      taskId: taskId,
      taskTitle: taskTitle,
      taskCategory: taskCategory,
      messageId: messageId,
      modelId: model.id,
      modelName: model.name,
      modelIdentifier: model.modelIdentifier,
      providerId: provider.id,
      providerName: provider.name,
      providerKind: provider.kind.wireName,
      isLocal: isLocal,
      iterationNumber: iterationNumber,
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      reasoningTokens: reasoningTokens,
      cachedTokens: cachedTokens,
      imageCount: imageCount,
      audioSeconds: audioSeconds,
      videoSeconds: videoSeconds,
      toolCallsCount: toolNames.length,
      toolNames: toolNames,
      toolCostUsd: toolCost,
      apiCostUsd: apiCost,
      totalCostUsd: totalCost,
      costSource: costSource,
      usageSource: usageSource,
      pricingSnapshotJson: rate != null ? jsonEncode(rate.toJson()) : '{}',
      durationMs: durationMs,
      status: status,
      errorMessage: errorMessage,
      createdAt: now,
    );
    await usageRepo.saveUsageRecord(record);
    return record;
  }

  /// Records usage for a TTS or STT speech request in the exact same
  /// `AiUsageRecords` ledger as LLMs.
  /// Local & self-hosted endpoints (OS Native, Local Whisper, Local Piper,
  /// loopback/LAN) always record `$0.00` (`isLocal: true`) and never pollute
  /// paid spend KPIs or charts.
  Future<AiUsageRecord> recordSpeechUsage({
    required String workspaceId,
    required String providerId,
    required String providerName,
    required String providerKind,
    required String endpointUrl,
    required bool isLocalKind,
    required bool isTts,
    String? agentId,
    String? messageId,
    String modelHint = '',
    int characterCount = 0,
    double audioSeconds = 0.0,
    double? providerReportedCostUsd,
    required int durationMs,
    UsageRequestStatus status = UsageRequestStatus.completed,
    String? errorMessage,
  }) async {
    final now = _clock();
    final isLocal =
        isLocalKind ||
        endpointUrl.startsWith('native://') ||
        endpointUrl.startsWith('cli://') ||
        isLocalOrSelfHostedEndpoint(endpointUrl);
    final capLabel = isTts ? 'TTS' : 'STT';
    final effectiveModel = modelHint.trim().isNotEmpty
        ? '$providerName · ${modelHint.trim()} ($capLabel)'
        : '$providerName ($capLabel)';
    final modelId = 'speech:$providerId:${isTts ? 'tts' : 'stt'}';

    double apiCost = 0.0;
    UsageCostSource costSource;
    if (isLocal) {
      apiCost = 0.0;
      costSource = UsageCostSource.estimatedLocal;
    } else if (providerReportedCostUsd != null && providerReportedCostUsd >= 0) {
      apiCost = providerReportedCostUsd;
      costSource = UsageCostSource.actualApi;
    } else {
      final rate = await resolvePricingRate(
        providerKind: providerKind,
        modelIdentifier: modelHint.isNotEmpty ? modelHint : providerKind,
        at: now,
      );
      if (rate != null && rate.audioPerMinuteUsd > 0 && audioSeconds > 0) {
        apiCost = (audioSeconds / 60.0) * rate.audioPerMinuteUsd;
        costSource = UsageCostSource.estimatedApi;
      } else {
        apiCost = 0.0;
        costSource = UsageCostSource.providerTokensOnly;
      }
    }

    final record = AiUsageRecord(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      agentId: agentId,
      agentName: isTts ? 'Speech TTS' : 'Speech STT',
      taskId: 'speech:$workspaceId:${isTts ? 'tts' : 'stt'}',
      taskTitle: effectiveModel,
      taskCategory: isTts ? 'speech_tts' : 'speech_stt',
      messageId: messageId,
      modelId: modelId,
      modelName: effectiveModel,
      modelIdentifier: modelHint.isNotEmpty ? modelHint : providerKind,
      providerId: providerId,
      providerName: providerName,
      providerKind: providerKind,
      isLocal: isLocal,
      iterationNumber: 1,
      inputTokens: isTts ? characterCount : 0,
      outputTokens: 0,
      audioSeconds: audioSeconds,
      apiCostUsd: apiCost,
      totalCostUsd: apiCost,
      costSource: costSource,
      usageSource: UsageMetricSource.providerReported,
      durationMs: durationMs,
      status: status,
      errorMessage: errorMessage,
      createdAt: now,
    );
    await usageRepo.saveUsageRecord(record);
    return record;
  }

  Future<void> linkRecordsToMessage({
    required List<String> recordIds,
    required String messageId,
    String? taskTitle,
  }) => usageRepo.linkRecordsToMessage(
    recordIds: recordIds,
    messageId: messageId,
    taskTitle: taskTitle,
  );

  // ── ANALYTICS SUMMARIES (Per-Message, Per-Task, Per-Model, Global) ──────────

  static TaskUsageSummary summarizeRecordsForTask({
    required String taskId,
    required List<AiUsageRecord> records,
    String fallbackTitle = '',
  }) {
    final sorted = List<AiUsageRecord>.from(records)
      ..sort((a, b) {
        final ts = a.createdAt.compareTo(b.createdAt);
        if (ts != 0) return ts;
        return a.iterationNumber.compareTo(b.iterationNumber);
      });
    var cumCost = 0.0;
    var apiCost = 0.0;
    var toolCost = 0.0;
    var inTok = 0;
    var outTok = 0;
    var reasTok = 0;
    var cacheTok = 0;
    final byModel = <String, _MutableAcc>{};

    for (final r in sorted) {
      cumCost += r.totalCostUsd;
      apiCost += r.apiCostUsd;
      toolCost += r.toolCostUsd;
      inTok += r.inputTokens;
      outTok += r.outputTokens;
      reasTok += r.reasoningTokens;
      cacheTok += r.cachedTokens;
      final key = '${r.providerName}::${r.modelName}';
      byModel.putIfAbsent(
        key,
        () => _MutableAcc(
          key: key,
          label: r.modelName,
          sublabel: r.providerName,
        ),
      ).add(r);
    }

    final title = sorted
            .map((r) => r.taskTitle.trim())
            .where((t) => t.isNotEmpty)
            .lastOrNull ??
        fallbackTitle;

    return TaskUsageSummary(
      taskId: taskId,
      taskTitle: title,
      records: sorted,
      cumulativeCostUsd: cumCost,
      apiCostUsd: apiCost,
      toolCostUsd: toolCost,
      totalInputTokens: inTok,
      totalOutputTokens: outTok,
      totalReasoningTokens: reasTok,
      totalCachedTokens: cacheTok,
      requestCount: sorted.length,
      refinementRounds: math.max(0, sorted.length - 1),
      modelBreakdown: _sortedBreakdown(byModel),
    );
  }

  Future<TaskUsageSummary> summarizeTask(String taskId, {String fallbackTitle = ''}) async {
    final records = await usageRepo.listUsageRecords(taskId: taskId);
    return summarizeRecordsForTask(
      taskId: taskId,
      records: records,
      fallbackTitle: fallbackTitle,
    );
  }

  Future<ModelUsageSummary> summarizeModel({
    required String workspaceId,
    required String modelId,
    required String modelName,
    required UsageDateRange range,
  }) async {
    final records = await usageRepo.listUsageRecords(
      workspaceId: workspaceId,
      modelId: modelId,
      isLocal: false,
      from: range.start,
      to: range.end,
    );
    var inTok = 0;
    var outTok = 0;
    var cacheTok = 0;
    var reasTok = 0;
    var spend = 0.0;
    var latencySum = 0;
    DateTime? lastUsed;
    final byAgent = <String, _MutableAcc>{};
    final byTask = <String, _MutableAcc>{};
    final byCategory = <String, _MutableAcc>{};
    final byDay = <String, _ChartAcc>{};
    final byMonth = <String, _ChartAcc>{};

    for (final r in records) {
      inTok += r.inputTokens;
      outTok += r.outputTokens;
      cacheTok += r.cachedTokens;
      reasTok += r.reasoningTokens;
      spend += r.totalCostUsd;
      latencySum += r.durationMs;
      if (lastUsed == null || r.createdAt.isAfter(lastUsed)) {
        lastUsed = r.createdAt;
      }

      final aKey = (r.agentId?.isNotEmpty == true) ? r.agentId! : 'playground';
      final aLabel =
          r.agentName.trim().isNotEmpty ? r.agentName.trim() : 'Model Playground';
      byAgent.putIfAbsent(aKey, () => _MutableAcc(key: aKey, label: aLabel)).add(r);

      final cKey = r.taskCategory.trim().isEmpty ? 'general' : r.taskCategory;
      byTask
          .putIfAbsent(
            r.taskId,
            () => _MutableAcc(
              key: r.taskId,
              label: r.taskTitle.trim().isNotEmpty
                  ? r.taskTitle.trim()
                  : 'Task ${r.taskId.substring(0, math.min(8, r.taskId.length))}',
              sublabel: _prettyCategory(cKey),
            ),
          )
          .add(r);
      byCategory
          .putIfAbsent(cKey, () => _MutableAcc(key: cKey, label: _prettyCategory(cKey)))
          .add(r);

      final dayKey = _dayKey(r.createdAt);
      byDay.putIfAbsent(dayKey, () => _ChartAcc(dayKey)).add(r);
      final monthKey = _monthKey(r.createdAt);
      byMonth.putIfAbsent(monthKey, () => _ChartAcc(monthKey)).add(r);
    }

    final totalReqs = records.length;
    return ModelUsageSummary(
      modelId: modelId,
      modelName: modelName,
      range: range,
      totalRequests: totalReqs,
      inputTokens: inTok,
      outputTokens: outTok,
      cachedTokens: cacheTok,
      reasoningTokens: reasTok,
      totalSpendUsd: spend,
      avgCostPerRequestUsd: totalReqs > 0 ? spend / totalReqs : 0.0,
      avgLatencyMs: totalReqs > 0 ? latencySum / totalReqs : 0.0,
      lastUsedAt: lastUsed,
      byAgent: _sortedBreakdown(byAgent),
      byTask: _sortedBreakdown(byTask),
      byTaskCategory: _sortedBreakdown(byCategory),
      dailySeries: _sortedChart(byDay),
      monthlySeries: _sortedChart(byMonth),
      recentHistory: records.take(25).toList(growable: false),
    );
  }

  Future<GlobalUsageSummary> summarizeGlobal({
    String? workspaceId,
    required UsageDateRange range,
    String? providerId,
    String? modelId,
  }) async {
    final now = _clock();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfMonth = DateTime(now.year, now.month, 1);

    final allRangeRaw = await usageRepo.listUsageRecords(
      workspaceId: workspaceId,
      modelId: modelId,
      from: range.start,
      to: range.end,
    );
    final monthRecordsRaw = await usageRepo.listUsageRecords(
      workspaceId: workspaceId,
      modelId: modelId,
      from: startOfMonth,
      to: now,
    );
    final budgetRules = await usageRepo.listBudgetRules(workspaceId: workspaceId);

    bool matchesScope(AiUsageRecord r) {
      if (r.isLocal) return false;
      if (providerId != null && providerId.isNotEmpty && r.providerId != providerId) {
        return false;
      }
      return true;
    }

    // Paid third-party API spend ONLY (local & self-hosted models are $0.00
    // and never pollute paid spending totals, daily charts, or breakdowns).
    double monthlyApiSpend = 0.0;
    double todaySpend = 0.0;
    for (final r in monthRecordsRaw) {
      if (!matchesScope(r)) continue;
      monthlyApiSpend += r.totalCostUsd;
      if (!r.createdAt.isBefore(startOfToday)) {
        todaySpend += r.totalCostUsd;
      }
    }

    final globalMonthlyRule = budgetRules
        .where(
          (b) =>
              b.enabled &&
              b.scope == BudgetScope.global &&
              b.period == BudgetPeriod.monthly,
        )
        .firstOrNull;
    final budgetLimit = globalMonthlyRule?.limitUsd;
    final remainingBudget =
        budgetLimit != null ? math.max(0.0, budgetLimit - monthlyApiSpend) : null;

    var inTok = 0;
    var outTok = 0;
    var cacheTok = 0;
    var reasTok = 0;
    var localReqs = 0;
    var cloudReqs = 0;
    var localTok = 0;
    var cloudTok = 0;
    var cloudCost = 0.0;

    final byProvider = <String, _MutableAcc>{};
    final byModel = <String, _MutableAcc>{};
    final byAgent = <String, _MutableAcc>{};
    final byCategory = <String, _MutableAcc>{};
    final byTask = <String, _MutableAcc>{};
    final byDay = <String, _ChartAcc>{};

    for (final r in allRangeRaw) {
      if (r.isLocal) {
        localReqs++;
        localTok += r.totalTokens;
        continue;
      }
      if (providerId != null && providerId.isNotEmpty && r.providerId != providerId) {
        continue;
      }
      inTok += r.inputTokens;
      outTok += r.outputTokens;
      cacheTok += r.cachedTokens;
      reasTok += r.reasoningTokens;
      cloudReqs++;
      cloudTok += r.totalTokens;
      cloudCost += r.totalCostUsd;

      byProvider
          .putIfAbsent(
            r.providerId.isNotEmpty ? r.providerId : r.providerName,
            () => _MutableAcc(
              key: r.providerId.isNotEmpty ? r.providerId : r.providerName,
              label: r.providerName,
              sublabel: 'Paid API',
            ),
          )
          .add(r);
      byModel
          .putIfAbsent(
            r.modelId,
            () => _MutableAcc(
              key: r.modelId,
              label: r.modelName,
              sublabel: r.providerName,
            ),
          )
          .add(r);
      final aKey = (r.agentId?.isNotEmpty == true) ? r.agentId! : 'playground';
      final aLabel =
          r.agentName.trim().isNotEmpty ? r.agentName.trim() : 'Model Playground';
      byAgent.putIfAbsent(aKey, () => _MutableAcc(key: aKey, label: aLabel)).add(r);
      final cKey = r.taskCategory.trim().isEmpty ? 'general' : r.taskCategory;
      byCategory
          .putIfAbsent(cKey, () => _MutableAcc(key: cKey, label: _prettyCategory(cKey)))
          .add(r);
      byTask
          .putIfAbsent(
            r.taskId,
            () => _MutableAcc(
              key: r.taskId,
              label: r.taskTitle.trim().isNotEmpty
                  ? r.taskTitle.trim()
                  : 'Task ${r.taskId.substring(0, math.min(8, r.taskId.length))}',
              sublabel: _prettyCategory(cKey),
            ),
          )
          .add(r);
      final dk = _dayKey(r.createdAt);
      byDay.putIfAbsent(dk, () => _ChartAcc(dk)).add(r);
    }

    return GlobalUsageSummary(
      range: range,
      monthlyApiSpendUsd: monthlyApiSpend,
      todaySpendUsd: todaySpend,
      monthlyBudgetLimitUsd: budgetLimit,
      remainingBudgetUsd: remainingBudget,
      totalInputTokens: inTok,
      totalOutputTokens: outTok,
      totalCachedTokens: cacheTok,
      totalReasoningTokens: reasTok,
      localRequests: localReqs,
      cloudRequests: cloudReqs,
      localTokens: localTok,
      cloudTokens: cloudTok,
      localEstimatedCostUsd: 0.0,
      cloudActualCostUsd: cloudCost,
      byProvider: _sortedBreakdown(byProvider),
      byModel: _sortedBreakdown(byModel),
      byAgent: _sortedBreakdown(byAgent),
      byTaskCategory: _sortedBreakdown(byCategory),
      dailySpendSeries: _sortedChart(byDay),
      mostExpensiveTasks: _sortedBreakdown(byTask).take(10).toList(),
    );
  }

  static String formatCost(double usd) {
    if (usd == 0) return r'$0.00';
    if (usd < 0.0001) return '<\$0.0001';
    if (usd < 0.01) return '\$${usd.toStringAsFixed(4)}';
    return '\$${usd.toStringAsFixed(2)}';
  }

  static String formatTokens(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(2)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }

  static String _dayKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  static String _monthKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}';

  static String _prettyCategory(String raw) => switch (raw.toLowerCase()) {
    'agent_chat' => 'Agent Chat',
    'playground' => 'Model Playground',
    'delegation' => 'Agent Delegation',
    'trigger' => 'Scheduled / Event Trigger',
    'media_generation' => 'Media Generation',
    'welcome_greeting' => 'Welcome Greeting',
    _ => raw,
  };

  static List<UsageBreakdownRow> _sortedBreakdown(Map<String, _MutableAcc> m) {
    final list = [for (final a in m.values) a.toRow()];
    list.sort((a, b) {
      final c = b.costUsd.compareTo(a.costUsd);
      if (c != 0) return c;
      return b.requests.compareTo(a.requests);
    });
    return list;
  }

  static List<UsageChartPoint> _sortedChart(Map<String, _ChartAcc> m) {
    final keys = m.keys.toList()..sort();
    return [for (final k in keys) m[k]!.toPoint()];
  }
}

class _MutableAcc {
  _MutableAcc({
    required this.key,
    required this.label,
    this.sublabel = '',
  });
  final String key;
  final String label;
  final String sublabel;
  int requests = 0;
  int inputTokens = 0;
  int outputTokens = 0;
  double costUsd = 0.0;

  void add(AiUsageRecord r) {
    requests++;
    inputTokens += r.inputTokens;
    outputTokens += r.outputTokens;
    costUsd += r.totalCostUsd;
  }

  UsageBreakdownRow toRow() => UsageBreakdownRow(
    key: key,
    label: label,
    sublabel: sublabel,
    requests: requests,
    inputTokens: inputTokens,
    outputTokens: outputTokens,
    costUsd: costUsd,
  );
}

class _ChartAcc {
  _ChartAcc(this.label);
  final String label;
  double costUsd = 0.0;
  int requests = 0;
  int tokens = 0;

  void add(AiUsageRecord r) {
    costUsd += r.totalCostUsd;
    requests++;
    tokens += r.totalTokens;
  }

  UsageChartPoint toPoint() => UsageChartPoint(
    label: label,
    costUsd: costUsd,
    requests: requests,
    tokens: tokens,
  );
}
