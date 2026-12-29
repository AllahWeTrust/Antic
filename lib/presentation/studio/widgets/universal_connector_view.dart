import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../domain/model/interaction_contract.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/model/universal_connector.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/model/model_provider_gateway.dart';

enum _WireProtocolMode {
  auto('Auto'),
  openai('OpenAI-Compatible'),
  anthropic('Anthropic'),
  gemini('Gemini'),
  custom('Custom');

  const _WireProtocolMode(this.label);
  final String label;
}

/// Surgical, passe-partout Cloud AI API Connector.
///
/// Paste any endpoint URL + API key + model ID: ANTIC automatically forms the
/// right wire request for OpenAI-compatible providers (OpenAI, OpenRouter,
/// Groq, DeepSeek, Mistral, Together, xAI, vLLM, LiteLLM, etc.), Anthropic
/// Messages, Google Gemini, or any custom HTTP/JSON/SSE endpoint via the
/// optional Advanced override drawer.
class UniversalConnectorView extends ConsumerStatefulWidget {
  const UniversalConnectorView({
    super.key,
    required this.workspace,
    required this.hub,
    required this.controller,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;

  @override
  ConsumerState<UniversalConnectorView> createState() =>
      _UniversalConnectorViewState();
}

class _UniversalConnectorViewState
    extends ConsumerState<UniversalConnectorView> {
  String? _editingConnId;
  _WireProtocolMode _protocolMode = _WireProtocolMode.auto;
  bool _showAdvanced = false;
  bool _obscureKey = true;

  // Core passe-partout fields
  final _urlCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _modelIdCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  // Advanced overrides (auto-populated from detected protocol)
  UniversalConnectorDefinition _def = const UniversalConnectorDefinition();
  final _pathCtrl = TextEditingController(text: '/chat/completions');
  final _authFieldCtrl = TextEditingController(text: 'Authorization');
  final _headersCtrl = TextEditingController(
    text: 'Content-Type: application/json',
  );
  final _queryCtrl = TextEditingController();
  final _bodyTemplateCtrl = TextEditingController();
  final _textPathCtrl = TextEditingController();
  final _reasoningPathCtrl = TextEditingController();
  final _streamDeltaCtrl = TextEditingController();
  final _modelsPathCtrl = TextEditingController();

  List<String> _discoveredModels = const [];
  bool _discovering = false;
  bool _testing = false;
  ConnectorDiagnosticResult? _diag;
  String? _notice;
  bool _noticeIsError = false;

  @override
  void initState() {
    super.initState();
    _applyProtocolTemplate(_WireProtocolMode.openai, overwriteUrl: false);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelIdCtrl.dispose();
    _nameCtrl.dispose();
    _pathCtrl.dispose();
    _authFieldCtrl.dispose();
    _headersCtrl.dispose();
    _queryCtrl.dispose();
    _bodyTemplateCtrl.dispose();
    _textPathCtrl.dispose();
    _reasoningPathCtrl.dispose();
    _streamDeltaCtrl.dispose();
    _modelsPathCtrl.dispose();
    super.dispose();
  }

  /// Auto-detects the wire protocol from any pasted URL without requiring a
  /// hardcoded list of every provider on earth.
  _WireProtocolMode _detectProtocolFromUrl(String rawUrl) {
    final lower = rawUrl.trim().toLowerCase();
    if (lower.contains('anthropic.com') || lower.endsWith('/messages')) {
      return _WireProtocolMode.anthropic;
    }
    if (lower.contains('generativelanguage.googleapis.com') ||
        lower.contains(':generatecontent')) {
      return _WireProtocolMode.gemini;
    }
    return _WireProtocolMode.openai;
  }

  /// Splits a pasted URL if the user included an explicit path like
  /// `/chat/completions` or `/messages`.
  (String baseUrl, String? explicitPath) _splitUrl(String raw) {
    final s = raw.trim().replaceAll(RegExp(r'/+$'), '');
    for (final suffix in ['/chat/completions', '/messages', '/responses']) {
      if (s.toLowerCase().endsWith(suffix)) {
        return (
          s.substring(0, s.length - suffix.length),
          suffix,
        );
      }
    }
    return (s, null);
  }

  String _inferNameFromUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    final host = (uri?.host ?? '').toLowerCase();
    if (host.isEmpty) return 'Cloud API';
    if (host.contains('openai.com')) return 'OpenAI';
    if (host.contains('anthropic.com')) return 'Anthropic';
    if (host.contains('googleapis.com')) return 'Google Gemini';
    if (host.contains('openrouter.ai')) return 'OpenRouter';
    if (host.contains('groq.com')) return 'Groq';
    if (host.contains('deepseek.com')) return 'DeepSeek';
    if (host.contains('mistral.ai')) return 'Mistral';
    if (host.contains('x.ai')) return 'xAI';
    if (host.contains('together.')) return 'Together AI';
    if (host.contains('fireworks.ai')) return 'Fireworks AI';
    if (host.contains('perplexity.ai')) return 'Perplexity';
    final clean = host.replaceFirst(RegExp(r'^(api|www)\.'), '');
    final first = clean.split('.').first;
    return first.isEmpty
        ? host
        : '${first[0].toUpperCase()}${first.substring(1)}';
  }

  UniversalConnectorDefinition _templateForMode(_WireProtocolMode mode) {
    return switch (mode) {
      _WireProtocolMode.anthropic =>
        UniversalConnectorBlueprints.all['Messages API (x-api-key)']!,
      _WireProtocolMode.gemini =>
        UniversalConnectorBlueprints.all['GenerateContent API (?key=)']!,
      _WireProtocolMode.openai ||
      _WireProtocolMode.auto ||
      _WireProtocolMode.custom =>
        UniversalConnectorBlueprints.all['Chat Completions (JSON / SSE)']!,
    };
  }

  void _applyProtocolTemplate(
    _WireProtocolMode mode, {
    bool overwriteUrl = false,
  }) {
    final tpl = _templateForMode(mode);
    _def = tpl.copyWith(
      baseUrl: overwriteUrl ? tpl.baseUrl : _urlCtrl.text.trim(),
      name: _nameCtrl.text.trim().isNotEmpty
          ? _nameCtrl.text.trim()
          : _inferNameFromUrl(_urlCtrl.text),
    );
    _syncAdvancedControllersFromDef(_def);
  }

  void _syncAdvancedControllersFromDef(UniversalConnectorDefinition d) {
    _pathCtrl.text = d.endpointPath;
    _authFieldCtrl.text = d.authFieldName;
    _headersCtrl.text = d.headers.entries
        .map((e) => '${e.key}: ${e.value}')
        .join('\n');
    _queryCtrl.text = d.queryParams.entries
        .map((e) => '${e.key}=${e.value}')
        .join('\n');
    _bodyTemplateCtrl.text = d.bodyTemplateJson;
    _textPathCtrl.text = d.textPath;
    _reasoningPathCtrl.text = d.reasoningPath;
    _streamDeltaCtrl.text = d.streamTextDeltaPath;
    _modelsPathCtrl.text = d.modelsDiscoveryPath;
  }

  _WireProtocolMode? _lastDetectedMode;

  void _onUrlChanged(String val) {
    if (_protocolMode == _WireProtocolMode.auto) {
      final detected = _detectProtocolFromUrl(val);
      final (base, explicitPath) = _splitUrl(val);
      final modeChanged = _lastDetectedMode != detected;
      _lastDetectedMode = detected;
      if (modeChanged) {
        final tpl = _templateForMode(detected);
        _def = tpl.copyWith(
          baseUrl: base,
          endpointPath: explicitPath ?? tpl.endpointPath,
        );
        _syncAdvancedControllersFromDef(_def);
      } else {
        _def = _def.copyWith(baseUrl: base);
      }
    }
    setState(() {});
  }

  Map<String, String> _parseKv(String raw, String sep) {
    final out = <String, String>{};
    for (final line in raw.split('\n')) {
      final idx = line.indexOf(sep);
      if (idx <= 0) continue;
      final k = line.substring(0, idx).trim();
      final v = line.substring(idx + 1).trim();
      if (k.isNotEmpty) out[k] = v;
    }
    return out;
  }

  UniversalConnectorDefinition _buildCurrentDef() {
    final (baseUrl, explicitPath) = _splitUrl(_urlCtrl.text);
    final resolvedName = _nameCtrl.text.trim().isNotEmpty
        ? _nameCtrl.text.trim()
        : _inferNameFromUrl(baseUrl);
    final effectivePath = _pathCtrl.text.trim().isNotEmpty
        ? _pathCtrl.text.trim()
        : (explicitPath ?? _def.endpointPath);
    return _def.copyWith(
      name: resolvedName,
      baseUrl: baseUrl,
      endpointPath: effectivePath,
      authFieldName: _authFieldCtrl.text.trim(),
      headers: _parseKv(_headersCtrl.text, ':'),
      queryParams: _parseKv(_queryCtrl.text, '='),
      bodyTemplateJson: _bodyTemplateCtrl.text,
      textPath: _textPathCtrl.text.trim(),
      reasoningPath: _reasoningPathCtrl.text.trim(),
      streamTextDeltaPath: _streamDeltaCtrl.text.trim(),
      modelsDiscoveryPath: _modelsPathCtrl.text.trim(),
    );
  }

  ProviderConnection _previewConnection(UniversalConnectorDefinition d) =>
      ProviderConnection(
        id: _editingConnId ?? 'preview',
        workspaceId: widget.workspace.id,
        kind: ProviderKind.customEndpoint,
        name: d.name,
        endpointUrl: d.baseUrl,
        apiKey: _apiKeyCtrl.text.trim(),
        requestTemplate: ProviderRequestTemplateKind.customTemplate,
        templateConfigJson: jsonEncode(d.toJson()),
      );

  Future<ProviderConnection?> _saveConnector({bool registerModel = true}) async {
    final d = _buildCurrentDef();
    if (d.baseUrl.isEmpty) {
      setState(() {
        _noticeIsError = true;
        _notice = 'Enter an endpoint URL first (e.g. https://api.openai.com/v1).';
      });
      return null;
    }
    try {
      jsonDecode(d.bodyTemplateJson);
    } catch (e) {
      setState(() {
        _noticeIsError = true;
        _notice = 'Invalid Request Body JSON in Advanced: $e';
      });
      return null;
    }

    final saved = await widget.controller.saveProvider(
      existingId: _editingConnId,
      kind: ProviderKind.customEndpoint,
      name: d.name,
      endpointUrl: d.baseUrl,
      apiKey: _apiKeyCtrl.text.trim(),
      requestTemplate: ProviderRequestTemplateKind.customTemplate,
      templateConfigJson: jsonEncode(d.toJson()),
    );

    final modelId = _modelIdCtrl.text.trim();
    if (registerModel && modelId.isNotEmpty) {
      await widget.controller.registerRemoteModel(
        provider: saved,
        modelIdentifier: modelId,
        displayName: modelId,
      );
    }

    if (!mounted) return saved;
    setState(() {
      _editingConnId = saved.id;
      _def = d;
      _noticeIsError = false;
      _notice = registerModel && modelId.isNotEmpty
          ? 'Connected "${saved.name}" and registered model "$modelId".'
          : 'Connected "${saved.name}".';
    });
    return saved;
  }

  Future<void> _fetchModels() async {
    final saved = await _saveConnector(registerModel: false);
    if (saved == null || !mounted) return;
    setState(() => _discovering = true);
    try {
      final res = await widget.controller.verifyProvider(saved);
      if (!mounted) return;
      setState(() {
        _discoveredModels = res.discoveredModels;
        _noticeIsError = !res.ok;
        _notice = res.ok
            ? (res.discoveredModels.isEmpty
                ? 'Connected to "${saved.name}" (endpoint did not list models; type a Model ID manually).'
                : 'Fetched ${res.discoveredModels.length} model(s) from "${saved.name}". Click any chip to add it.')
            : res.message;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _noticeIsError = true;
          _notice = 'Failed to fetch models: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _discovering = false);
    }
  }

  Future<void> _runLiveTest() async {
    final d = _buildCurrentDef();
    if (d.baseUrl.isEmpty) {
      setState(() {
        _noticeIsError = true;
        _notice = 'Enter an endpoint URL first.';
      });
      return;
    }
    final modelId = _modelIdCtrl.text.trim();
    if (modelId.isEmpty) {
      setState(() {
        _noticeIsError = true;
        _notice = 'Enter or select a Model ID to test the request.';
      });
      return;
    }
    setState(() {
      _testing = true;
      _diag = null;
      _notice = null;
    });
    try {
      final res = await ref.read(modelProviderGatewayProvider).runConnectorTest(
            connection: _previewConnection(d),
            def: d,
            modelIdentifier: modelId,
            prompt: 'Reply with OK.',
            stream: false,
          );
      if (!mounted) return;
      setState(() => _diag = res);
    } catch (e) {
      if (mounted) {
        setState(() {
          _noticeIsError = true;
          _notice = 'Test failed: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _loadConnectionForEdit(ProviderConnection conn) {
    final parsed =
        UniversalConnectorDefinition.tryParse(conn.templateConfigJson) ??
        UniversalConnectorDefinition(
          name: conn.name,
          baseUrl: conn.endpointUrl,
        );
    setState(() {
      _editingConnId = conn.id;
      _protocolMode = _WireProtocolMode.custom;
      _def = parsed.copyWith(name: conn.name, baseUrl: conn.endpointUrl);
      _urlCtrl.text = conn.endpointUrl;
      _apiKeyCtrl.text = conn.apiKey;
      _nameCtrl.text = conn.name;
      _syncAdvancedControllersFromDef(_def);
      _discoveredModels = const [];
      _diag = null;
      _notice = null;
    });
  }

  void _resetForm() {
    setState(() {
      _editingConnId = null;
      _protocolMode = _WireProtocolMode.auto;
      _urlCtrl.clear();
      _apiKeyCtrl.clear();
      _modelIdCtrl.clear();
      _nameCtrl.clear();
      _discoveredModels = const [];
      _diag = null;
      _notice = null;
      _applyProtocolTemplate(_WireProtocolMode.openai, overwriteUrl: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final apiConnections = widget.hub.providers
        .where(
          (p) =>
              p.kind != ProviderKind.ollama &&
              p.kind != ProviderKind.lmStudio &&
              p.kind != ProviderKind.anticManagedRuntime &&
              p.kind != ProviderKind.comfyUi,
        )
        .toList(growable: false);

    final effectiveMode = _protocolMode == _WireProtocolMode.auto
        ? _detectProtocolFromUrl(_urlCtrl.text)
        : _protocolMode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Compact header + wire format badge
        Row(
          children: [
            Expanded(
              child: Text(
                'Connect any cloud or remote AI API — OpenAI, Anthropic, Gemini, OpenRouter, Groq, DeepSeek, or custom HTTP.',
                style: TextStyle(
                  fontSize: 12,
                  color: AnticColors.textSecondary,
                ),
              ),
            ),
            if (_editingConnId != null)
              TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 15),
                label: const Text('New', style: TextStyle(fontSize: 12)),
                onPressed: _resetForm,
              ),
          ],
        ),
        const SizedBox(height: Gap.sm),

        // 1. Endpoint URL + Protocol Auto-Detect
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                key: const ValueKey('cloud-connector-url'),
                controller: _urlCtrl,
                onChanged: _onUrlChanged,
                decoration: const InputDecoration(
                  labelText: 'API Endpoint URL',
                  hintText:
                      'https://api.openai.com/v1 · api.anthropic.com/v1 · generativelanguage.googleapis.com/v1beta',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            SizedBox(
              width: 175,
              child: DropdownButtonFormField<_WireProtocolMode>(
                key: const ValueKey('cloud-connector-protocol'),
                initialValue: _protocolMode,
                isExpanded: true,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(
                  labelText: 'Request Format',
                  isDense: true,
                ),
                items: [
                  for (final m in _WireProtocolMode.values)
                    DropdownMenuItem(
                      value: m,
                      child: Text(
                        m == _WireProtocolMode.auto
                            ? 'Auto (${effectiveMode.label})'
                            : m.label,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _protocolMode = v;
                    if (v != _WireProtocolMode.custom) {
                      final target = v == _WireProtocolMode.auto
                          ? _detectProtocolFromUrl(_urlCtrl.text)
                          : v;
                      _applyProtocolTemplate(target, overwriteUrl: false);
                    } else {
                      _showAdvanced = true;
                    }
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),

        // 2. API Key + Provider Name (optional)
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                key: const ValueKey('cloud-connector-key'),
                controller: _apiKeyCtrl,
                obscureText: _obscureKey,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  hintText: 'sk-… / sk-ant-… / AIza… (optional if keyless)',
                  isDense: true,
                  suffixIcon: IconButton(
                    tooltip: _obscureKey ? 'Show key' : 'Hide key',
                    icon: Icon(
                      _obscureKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 16,
                      color: AnticColors.textMuted,
                    ),
                    onPressed: () =>
                        setState(() => _obscureKey = !_obscureKey),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              flex: 2,
              child: TextField(
                key: const ValueKey('cloud-connector-name'),
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Display Name (optional)',
                  hintText: _inferNameFromUrl(_urlCtrl.text),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),

        // 3. Model ID + Fetch Models
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('cloud-connector-model'),
                controller: _modelIdCtrl,
                decoration: const InputDecoration(
                  labelText: 'Model ID',
                  hintText: 'gpt-4o · claude-sonnet-4-20250514 · gemini-2.5-pro',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            AnticButton(
              key: const ValueKey('cloud-connector-fetch-models'),
              label: _discovering ? 'Fetching…' : 'Fetch Models',
              icon: Icons.cloud_download_outlined,
              variant: AnticButtonVariant.outline,
              onPressed: _discovering ? null : _fetchModels,
            ),
          ],
        ),

        // Discovered models chips (click to select + register)
        if (_discoveredModels.isNotEmpty) ...[
          const SizedBox(height: Gap.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 110),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final id in _discoveredModels.take(60))
                    ActionChip(
                      label: Text(id, style: const TextStyle(fontSize: 11)),
                      onPressed: () async {
                        setState(() => _modelIdCtrl.text = id);
                        final conn = await _saveConnector(registerModel: true);
                        if (conn != null && mounted) {
                          setState(() {
                            _noticeIsError = false;
                            _notice = 'Added "$id" to Workspace Model Registry.';
                          });
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
        ],

        // Action Bar + Advanced toggle
        const SizedBox(height: Gap.md),
        Row(
          children: [
            InkWell(
              key: const ValueKey('cloud-connector-advanced-toggle'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => setState(() => _showAdvanced = !_showAdvanced),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showAdvanced
                          ? Icons.expand_less_rounded
                          : Icons.tune_rounded,
                      size: 15,
                      color: AnticColors.textSecondary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _showAdvanced
                          ? 'Hide Advanced Mapping'
                          : 'Advanced Request / Response',
                      style: TextStyle(
                        fontSize: 12,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            AnticButton(
              key: const ValueKey('cloud-connector-test'),
              label: _testing ? 'Testing…' : 'Test Request',
              icon: Icons.play_arrow_rounded,
              variant: AnticButtonVariant.outline,
              onPressed: _testing ? null : _runLiveTest,
            ),
            const SizedBox(width: Gap.sm),
            AnticButton(
              key: const ValueKey('cloud-connector-save'),
              label: _editingConnId == null
                  ? 'Connect & Save'
                  : 'Update Connector',
              icon: Icons.check_rounded,
              onPressed: () => _saveConnector(registerModel: true),
            ),
          ],
        ),

        // Live test result
        if (_diag != null) ...[
          const SizedBox(height: Gap.sm),
          Builder(
            builder: (context) {
              final d = _diag!;
              final isOk = d.error == null &&
                  (d.statusCode ?? 0) >= 200 &&
                  (d.statusCode ?? 0) < 300;
              final replyText = d.parsedResponse?.text ?? '';
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (isOk ? AnticColors.emerald : AnticColors.danger)
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: (isOk ? AnticColors.emerald : AnticColors.danger)
                        .withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOk
                          ? 'Success · HTTP ${d.statusCode} · ${d.durationMs} ms'
                          : 'Failed · HTTP ${d.statusCode ?? '—'} · ${d.error ?? 'Request error'}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isOk ? AnticColors.emerald : AnticColors.danger,
                      ),
                    ),
                    if (replyText.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        replyText,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],

        if (_notice != null) ...[
          const SizedBox(height: Gap.sm),
          _noticeIsError
              ? InlineMessage.error(_notice!)
              : InlineMessage.info(_notice!),
        ],

        // Collapsible Advanced Override Panel (for non-standard custom APIs)
        if (_showAdvanced) ...[
          const SizedBox(height: Gap.md),
          Container(
            padding: const EdgeInsets.all(Gap.md),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'CUSTOM REQUEST & RESPONSE MAPPING',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: AnticColors.textMuted,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        final raw = const JsonEncoder.withIndent(
                          '  ',
                        ).convert(_buildCurrentDef().toJson());
                        Clipboard.setData(ClipboardData(text: raw));
                        setState(() {
                          _noticeIsError = false;
                          _notice = 'Copied connector JSON to clipboard.';
                        });
                      },
                      child: const Text(
                        'Copy JSON',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Row(
                  children: [
                    SizedBox(
                      width: 100,
                      child: DropdownButtonFormField<String>(
                        initialValue: const {'POST', 'PUT', 'GET'}
                                .contains(_def.httpMethod.toUpperCase())
                            ? _def.httpMethod.toUpperCase()
                            : 'POST',
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Method',
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'POST', child: Text('POST')),
                          DropdownMenuItem(value: 'PUT', child: Text('PUT')),
                          DropdownMenuItem(value: 'GET', child: Text('GET')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _def = _def.copyWith(httpMethod: v));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: TextField(
                        controller: _pathCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Endpoint Path',
                          hintText: '/chat/completions',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: DropdownButtonFormField<AuthPlacement>(
                        initialValue: _def.authPlacement,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Auth Style',
                          isDense: true,
                        ),
                        items: [
                          for (final a in AuthPlacement.values)
                            DropdownMenuItem(
                              value: a,
                              child: Text(
                                a.label,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(
                              () => _def = _def.copyWith(authPlacement: v),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    SizedBox(
                      width: 130,
                      child: TextField(
                        controller: _authFieldCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Auth Field',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textPathCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Response Text Path',
                          hintText: 'choices[0].message.content',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: TextField(
                        controller: _streamDeltaCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Stream Delta Path',
                          hintText: 'choices[0].delta.content',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: TextField(
                        controller: _modelsPathCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Models Path',
                          hintText: '/models',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _headersCtrl,
                        maxLines: 2,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Headers (Key: Value)',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: TextField(
                        controller: _queryCtrl,
                        maxLines: 2,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Query Params (k=v)',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                TextField(
                  controller: _bodyTemplateCtrl,
                  maxLines: 5,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                  ),
                  decoration: const InputDecoration(
                    labelText:
                        'Request JSON Template ({{model}}, {{messages}}, {{temperature}}, {{stream}})',
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ],

        // Saved Cloud Connectors
        if (apiConnections.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Text(
            'SAVED CLOUD CONNECTORS (${formatCompactCount(apiConnections.length)})',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: AnticColors.textMuted,
            ),
          ),
          const SizedBox(height: Gap.xs),
          AnticBoundedListContainer(
            itemCount: apiConnections.length,
            estimatedItemHeight: 68.0,
            maxHeight: 320.0,
            itemBuilder: (context, idx) {
              final conn = apiConnections[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _editingConnId == conn.id
                        ? AnticColors.emerald
                        : AnticColors.hairline,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_done_outlined,
                      size: 16,
                      color: conn.isConnected
                          ? AnticColors.emerald
                          : AnticColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            conn.name,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            conn.endpointUrl,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Edit connector',
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 15,
                        color: AnticColors.textSecondary,
                      ),
                      onPressed: () => _loadConnectionForEdit(conn),
                    ),
                    IconButton(
                      tooltip: 'Delete connector',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 15,
                        color: AnticColors.danger,
                      ),
                      onPressed: () async {
                        final ok = await confirmAnticDelete(
                          context,
                          title: 'Delete Connector?',
                          message:
                              'Remove "${conn.name}" (${conn.endpointUrl})?',
                          confirmLabel: 'Delete',
                        );
                        if (ok) {
                          await widget.controller.deleteProvider(conn.id);
                          if (_editingConnId == conn.id && mounted) {
                            _resetForm();
                          }
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
