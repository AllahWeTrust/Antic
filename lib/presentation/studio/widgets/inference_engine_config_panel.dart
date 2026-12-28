import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_secret_field.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../domain/model/inference_compatibility.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/model/universal_connector.dart';

/// Explicit color token mapping for [InferenceConfigStatus] using dynamic
/// [AnticColors] palette (zero hardcoded colors).
Color inferenceStatusColor(InferenceConfigStatus status) => switch (status) {
  InferenceConfigStatus.ready => AnticColors.emerald,
  InferenceConfigStatus.testing ||
  InferenceConfigStatus.loading => AnticColors.softEmerald,
  InferenceConfigStatus.configurationRequired => AnticColors.heritageGold,
  InferenceConfigStatus.notConfigured => AnticColors.textMuted,
  InferenceConfigStatus.unavailable => AnticColors.danger,
  InferenceConfigStatus.incompatible => AnticColors.danger,
};

/// Compact badge showing the model's explicit inference readiness status.
class InferenceStatusBadge extends StatelessWidget {
  const InferenceStatusBadge({super.key, required this.status});

  final InferenceConfigStatus status;

  @override
  Widget build(BuildContext context) {
    final color = inferenceStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == InferenceConfigStatus.testing ||
              status == InferenceConfigStatus.loading) ...[
            SizedBox(
              width: 9,
              height: 9,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
            ),
            const SizedBox(width: 4),
          ] else ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            status.label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable Inference Engine Configuration panel used in:
/// 1. Post-acquisition workflow banner
/// 2. Model Details dialog
/// 3. Direct Workspace Model Registry "Configure Engine" dialog
class InferenceEngineConfigPanel extends StatefulWidget {
  const InferenceEngineConfigPanel({
    super.key,
    required this.model,
    required this.providers,
    required this.controller,
    this.isPostAcquisition = false,
    this.onDismiss,
  });

  final WorkspaceModel model;
  final List<ProviderConnection> providers;
  final ModelHubController controller;
  final bool isPostAcquisition;
  final VoidCallback? onDismiss;

  @override
  State<InferenceEngineConfigPanel> createState() =>
      _InferenceEngineConfigPanelState();
}

class _InferenceEngineConfigPanelState
    extends State<InferenceEngineConfigPanel> {
  late ProviderKind _selectedKind;
  late TextEditingController _endpointCtrl;
  late TextEditingController _modelIdCtrl;
  late TextEditingController _apiKeyCtrl;
  bool _showInlineConnect = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final report = InferenceCompatibilityAnalyzer.analyze(widget.model);
    _selectedKind = report.recommendedKind ?? ProviderKind.ollama;
    _endpointCtrl = TextEditingController(text: _selectedKind.defaultEndpoint);
    _modelIdCtrl = TextEditingController(text: widget.model.modelIdentifier);
    _apiKeyCtrl = TextEditingController();

    final hasCompatible = _compatibleProviders(report).isNotEmpty;
    _showInlineConnect =
        widget.model.format != ModelFormat.remoteApi && !hasCompatible;
  }

  @override
  void didUpdateWidget(covariant InferenceEngineConfigPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.model.id != widget.model.id) {
      final report = InferenceCompatibilityAnalyzer.analyze(widget.model);
      _selectedKind = report.recommendedKind ?? ProviderKind.ollama;
      _endpointCtrl.text = _selectedKind.defaultEndpoint;
      _modelIdCtrl.text = widget.model.modelIdentifier;
      _showInlineConnect =
          widget.model.format != ModelFormat.remoteApi &&
          _compatibleProviders(report).isEmpty;
    }
  }

  @override
  void dispose() {
    _endpointCtrl.dispose();
    _modelIdCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  List<ProviderConnection> _compatibleProviders(
    InferenceCompatibilityReport report,
  ) {
    if (widget.model.format == ModelFormat.remoteApi) {
      return widget.providers
          .where((p) => p.id == widget.model.providerConnectionId)
          .toList(growable: false);
    }
    return widget.providers
        .where(
          (p) =>
              report.isCompatibleWith(p.kind) ||
              UniversalConnectorDefinition.tryParse(p.templateConfigJson) !=
                  null,
        )
        .toList(growable: false);
  }

  Future<void> _saveAndTestInline() async {
    setState(() => _busy = true);
    try {
      await widget.controller.configureLocalInferenceEngine(
        model: widget.model,
        engineKind: _selectedKind,
        endpointUrl: _endpointCtrl.text,
        apiKey: _apiKeyCtrl.text,
        modelIdentifier: _modelIdCtrl.text,
        runTest: true,
      );
      if (mounted) setState(() => _showInlineConnect = false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runTest() async {
    setState(() => _busy = true);
    try {
      await widget.controller.testModelInference(widget.model);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final report = InferenceCompatibilityAnalyzer.analyze(model);
    final compatible = _compatibleProviders(report);
    final linked = widget.providers
        .where((p) => p.id == model.providerConnectionId)
        .firstOrNull;
    final isTesting =
        _busy ||
        model.inferenceStatus == InferenceConfigStatus.testing ||
        model.inferenceStatus == InferenceConfigStatus.loading;

    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: widget.isPostAcquisition
              ? AnticColors.emerald
              : AnticColors.emeraldLine,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 16, color: AnticColors.emerald),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.isPostAcquisition
                      ? 'Post-Acquisition Inference Setup — ${model.name}'
                      : 'Inference Engine Configuration',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InferenceStatusBadge(status: model.inferenceStatus),
              if (widget.onDismiss != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Dismiss setup banner',
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: AnticColors.textMuted,
                  ),
                  onPressed: widget.onDismiss,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Acquisition source: ${model.source.label} · Format: ${model.format.label}'
            '${model.architecture.isNotEmpty ? ' · Arch: ${model.architecture}' : ''}'
            ' · Platform: ${report.platformLabel}',
            style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
          ),
          const SizedBox(height: 8),

          // Recommendation & explanation
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AnticColors.surfaceRaised,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      report.autoPreselectedBySource
                          ? Icons.auto_awesome_rounded
                          : Icons.recommend_outlined,
                      size: 14,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      report.recommendedKind != null
                          ? 'Recommended Engine: ${report.recommendedKind!.label}'
                          : 'Remote Cloud Execution',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  report.recommendationReason,
                  style: TextStyle(
                    fontSize: 11,
                    color: AnticColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Currently linked engine details + Test Inference button
          if (linked != null) ...[
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AnticColors.emeraldLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ProviderLogo(kind: linked.kind, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${linked.name} (${linked.kind.label})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (isTesting) ...[
                        AnticButton(
                          label: 'Cancel',
                          icon: Icons.stop_rounded,
                          variant: AnticButtonVariant.outline,
                          onPressed: () =>
                              widget.controller.cancelInferenceTest(model),
                        ),
                        const SizedBox(width: 6),
                      ],
                      AnticButton(
                        key: ValueKey('test-inference-${model.id}'),
                        label: model.inferenceStatus ==
                                InferenceConfigStatus.loading
                            ? 'Loading…'
                            : isTesting
                            ? 'Testing…'
                            : model.inferenceStatus ==
                                      InferenceConfigStatus.unavailable ||
                                  model.inferenceStatus ==
                                      InferenceConfigStatus.configurationRequired
                            ? 'Retry Test'
                            : 'Test Inference',
                        icon: Icons.play_arrow_rounded,
                        busy: isTesting,
                        onPressed: isTesting ? null : _runTest,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Endpoint: ${linked.endpointUrl} · Model ID: ${model.modelIdentifier}',
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Inference status notes / error
          if (model.inferenceNotes.isNotEmpty) ...[
            if (model.inferenceStatus == InferenceConfigStatus.unavailable ||
                model.inferenceStatus == InferenceConfigStatus.incompatible)
              InlineMessage.error(model.inferenceNotes)
            else if (model.inferenceStatus == InferenceConfigStatus.ready)
              InlineMessage.info(model.inferenceNotes)
            else
              Text(
                model.inferenceNotes,
                style: TextStyle(
                  fontSize: 11,
                  color: AnticColors.textSecondary,
                ),
              ),
            const SizedBox(height: 8),
          ],

          // Engine selector (existing compatible engines + inline local connect)
          if (model.format != ModelFormat.remoteApi) ...[
            Row(
              children: [
                if (compatible.isNotEmpty)
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue:
                          compatible.any(
                            (p) => p.id == model.providerConnectionId,
                          )
                          ? model.providerConnectionId
                          : null,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(
                        labelText: 'Linked local engine',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Not configured'),
                        ),
                        for (final p in compatible)
                          DropdownMenuItem<String?>(
                            value: p.id,
                            child: Row(
                              children: [
                                ProviderLogo(kind: p.kind, size: 15),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    UniversalConnectorDefinition.tryParse(
                                              p.templateConfigJson,
                                            ) !=
                                            null
                                        ? '${p.name} (Universal Connector) — ${p.endpointUrl}'
                                        : '${p.name} — ${p.endpointUrl}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: isTesting
                          ? null
                          : (id) => widget.controller.assignInferenceEngine(
                              model: model,
                              providerConnectionId: id,
                            ),
                    ),
                  ),
                if (compatible.isNotEmpty) const SizedBox(width: Gap.sm),
                AnticButton(
                  label: _showInlineConnect ? 'Hide Setup' : 'Connect Engine',
                  icon: _showInlineConnect
                      ? Icons.expand_less_rounded
                      : Icons.add_link_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () =>
                      setState(() => _showInlineConnect = !_showInlineConnect),
                ),
              ],
            ),

            if (_showInlineConnect) ...[
              const SizedBox(height: Gap.sm),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final opt in report.options)
                    Tooltip(
                      message: opt.reason,
                      child: ChoiceChip(
                        avatar: ProviderLogo(kind: opt.kind, size: 14),
                        label: Text(
                          '${opt.kind.label}'
                          '${opt.recommended ? ' ★' : ''}'
                          '${opt.compatible ? '' : ' (Incompatible)'}',
                          style: TextStyle(
                            fontSize: 11,
                            color: opt.compatible
                                ? AnticColors.textPrimary
                                : AnticColors.textMuted,
                          ),
                        ),
                        selected: _selectedKind == opt.kind,
                        onSelected: opt.compatible
                            ? (_) => setState(() {
                                _selectedKind = opt.kind;
                                _endpointCtrl.text = opt.kind.defaultEndpoint;
                              })
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _endpointCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Engine endpoint URL',
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _modelIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Runtime model ID',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              Row(
                children: [
                  Expanded(
                    child: AnticSecretField(
                      controller: _apiKeyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'API key (optional for local servers)',
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  AnticButton(
                    key: ValueKey('connect-test-engine-${model.id}'),
                    label: 'Connect & Test',
                    icon: Icons.bolt_rounded,
                    busy: isTesting,
                    onPressed: isTesting ? null : _saveAndTestInline,
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Opens a standalone dialog for configuring a model's inference engine
/// directly from the Workspace Model Registry.
Future<void> showInferenceEngineConfigDialog({
  required BuildContext context,
  required String workspaceId,
  required String modelId,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AnticColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AnticColors.emeraldLine),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Consumer(
            builder: (ctx, ref, _) {
              final hub = ref.watch(modelHubControllerProvider(workspaceId));
              final ctrl = ref.read(
                modelHubControllerProvider(workspaceId).notifier,
              );
              final model = hub.models
                  .where((m) => m.id == modelId)
                  .firstOrNull;
              if (model == null) {
                return const SizedBox.shrink();
              }
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            model.name,
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    InferenceEngineConfigPanel(
                      model: model,
                      providers: hub.providers,
                      controller: ctrl,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
