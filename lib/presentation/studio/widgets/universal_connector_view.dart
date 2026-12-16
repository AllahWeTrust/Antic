import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../domain/model/interaction_contract.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/model/universal_connector.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/model/model_provider_gateway.dart';
import '../../../infrastructure/model/provider_request_templates.dart';
import '../../../infrastructure/model/universal_connector_engine.dart';

enum _ConnectorTab { connection, request, response, models, test }

/// Provider-independent Universal AI API Connector workspace.
/// Replaces hardcoded provider-button catalogs with one minimal, configurable
/// 5-tab connector: Connection | Request | Response | Models | Test.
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
  _ConnectorTab _tab = _ConnectorTab.connection;
  String? _editingConnId;
  UniversalConnectorDefinition _def = const UniversalConnectorDefinition();

  // Connection tab
  final _nameCtrl = TextEditingController();
  final _baseUrlCtrl = TextEditingController();
  final _pathCtrl = TextEditingController(text: '/chat/completions');
  final _authFieldCtrl = TextEditingController(text: 'Authorization');
  final _apiKeyCtrl = TextEditingController();
  final _headersCtrl = TextEditingController(
    text: 'Content-Type: application/json',
  );
  final _queryCtrl = TextEditingController();

  // Request tab
  final _bodyTemplateCtrl = TextEditingController();
  final _humanRoleCtrl = TextEditingController(text: 'user');
  final _agentRoleCtrl = TextEditingController(text: 'assistant');
  final _systemRoleCtrl = TextEditingController(text: 'system');

  // Response tab
  final _textPathCtrl = TextEditingController();
  final _reasoningPathCtrl = TextEditingController();
  final _toolCallsPathCtrl = TextEditingController();
  final _finishPathCtrl = TextEditingController();
  final _errorPathCtrl = TextEditingController();
  final _inTokPathCtrl = TextEditingController();
  final _outTokPathCtrl = TextEditingController();
  final _streamDeltaCtrl = TextEditingController();
  final _streamDoneCtrl = TextEditingController();

  // Models tab
  final _modelsPathCtrl = TextEditingController();
  final _modelsListPathCtrl = TextEditingController();
  final _modelIdFieldCtrl = TextEditingController();
  final _manualModelCtrl = TextEditingController();
  List<String> _discoveredModels = const [];
  bool _discovering = false;

  // Test tab
  final _testModelCtrl = TextEditingController();
  final _testPromptCtrl = TextEditingController(text: 'Reply with OK.');
  bool _testStream = false;
  bool _testing = false;
  ConnectorDiagnosticResult? _diag;

  String? _notice;
  bool _noticeIsError = false;

  @override
  void initState() {
    super.initState();
    _syncControllersFromDef(_def);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _pathCtrl.dispose();
    _authFieldCtrl.dispose();
    _apiKeyCtrl.dispose();
    _headersCtrl.dispose();
    _queryCtrl.dispose();
    _bodyTemplateCtrl.dispose();
    _humanRoleCtrl.dispose();
    _agentRoleCtrl.dispose();
    _systemRoleCtrl.dispose();
    _textPathCtrl.dispose();
    _reasoningPathCtrl.dispose();
    _toolCallsPathCtrl.dispose();
    _finishPathCtrl.dispose();
    _errorPathCtrl.dispose();
    _inTokPathCtrl.dispose();
    _outTokPathCtrl.dispose();
    _streamDeltaCtrl.dispose();
    _streamDoneCtrl.dispose();
    _modelsPathCtrl.dispose();
    _modelsListPathCtrl.dispose();
    _modelIdFieldCtrl.dispose();
    _manualModelCtrl.dispose();
    _testModelCtrl.dispose();
    _testPromptCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromDef(UniversalConnectorDefinition d) {
    _nameCtrl.text = d.name;
    _baseUrlCtrl.text = d.baseUrl;
    _pathCtrl.text = d.endpointPath;
    _authFieldCtrl.text = d.authFieldName;
    _headersCtrl.text = d.headers.entries
        .map((e) => '${e.key}: ${e.value}')
        .join('\n');
    _queryCtrl.text = d.queryParams.entries
        .map((e) => '${e.key}=${e.value}')
        .join('\n');
    _bodyTemplateCtrl.text = d.bodyTemplateJson;
    _humanRoleCtrl.text = d.humanRole;
    _agentRoleCtrl.text = d.agentRole;
    _systemRoleCtrl.text = d.systemRole;
    _textPathCtrl.text = d.textPath;
    _reasoningPathCtrl.text = d.reasoningPath;
    _toolCallsPathCtrl.text = d.toolCallsPath;
    _finishPathCtrl.text = d.finishReasonPath;
    _errorPathCtrl.text = d.errorPath;
    _inTokPathCtrl.text = d.inputTokensPath;
    _outTokPathCtrl.text = d.outputTokensPath;
    _streamDeltaCtrl.text = d.streamTextDeltaPath;
    _streamDoneCtrl.text = d.streamDoneSentinel;
    _modelsPathCtrl.text = d.modelsDiscoveryPath;
    _modelsListPathCtrl.text = d.modelsListPath;
    _modelIdFieldCtrl.text = d.modelIdField;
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

  UniversalConnectorDefinition _buildCurrentDef() => _def.copyWith(
    name: _nameCtrl.text.trim().isEmpty
        ? 'API Connector'
        : _nameCtrl.text.trim(),
    baseUrl: _baseUrlCtrl.text.trim(),
    endpointPath: _pathCtrl.text.trim(),
    authFieldName: _authFieldCtrl.text.trim(),
    headers: _parseKv(_headersCtrl.text, ':'),
    queryParams: _parseKv(_queryCtrl.text, '='),
    bodyTemplateJson: _bodyTemplateCtrl.text,
    humanRole: _humanRoleCtrl.text.trim().isEmpty
        ? 'user'
        : _humanRoleCtrl.text.trim(),
    agentRole: _agentRoleCtrl.text.trim().isEmpty
        ? 'assistant'
        : _agentRoleCtrl.text.trim(),
    systemRole: _systemRoleCtrl.text.trim().isEmpty
        ? 'system'
        : _systemRoleCtrl.text.trim(),
    textPath: _textPathCtrl.text.trim(),
    reasoningPath: _reasoningPathCtrl.text.trim(),
    toolCallsPath: _toolCallsPathCtrl.text.trim(),
    finishReasonPath: _finishPathCtrl.text.trim(),
    errorPath: _errorPathCtrl.text.trim(),
    inputTokensPath: _inTokPathCtrl.text.trim(),
    outputTokensPath: _outTokPathCtrl.text.trim(),
    streamTextDeltaPath: _streamDeltaCtrl.text.trim(),
    streamDoneSentinel: _streamDoneCtrl.text.trim(),
    modelsDiscoveryPath: _modelsPathCtrl.text.trim(),
    modelsListPath: _modelsListPathCtrl.text.trim(),
    modelIdField: _modelIdFieldCtrl.text.trim().isEmpty
        ? 'id'
        : _modelIdFieldCtrl.text.trim(),
  );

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

  Future<ProviderConnection?> _saveConnector() async {
    final d = _buildCurrentDef();
    if (d.baseUrl.isEmpty) {
      setState(() {
        _noticeIsError = true;
        _notice = 'Base URL is required.';
      });
      return null;
    }
    try {
      jsonDecode(d.bodyTemplateJson);
    } catch (e) {
      setState(() {
        _noticeIsError = true;
        _notice = 'Invalid Request Body JSON: $e';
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
    if (!mounted) return saved;
    setState(() {
      _editingConnId = saved.id;
      _def = d;
      _noticeIsError = false;
      _notice = 'Connector "${saved.name}" saved.';
    });
    return saved;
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
      _def = parsed.copyWith(name: conn.name, baseUrl: conn.endpointUrl);
      _apiKeyCtrl.text = conn.apiKey;
      _syncControllersFromDef(_def);
      _discoveredModels = const [];
      _diag = null;
      _notice = null;
    });
  }

  Future<void> _duplicateConnection(ProviderConnection conn) async {
    final parsed =
        UniversalConnectorDefinition.tryParse(conn.templateConfigJson) ??
        UniversalConnectorDefinition(
          name: conn.name,
          baseUrl: conn.endpointUrl,
        );
    final dup = parsed.copyWith(name: '${conn.name} (Copy)');
    await widget.controller.saveProvider(
      kind: ProviderKind.customEndpoint,
      name: dup.name,
      endpointUrl: conn.endpointUrl,
      apiKey: conn.apiKey,
      requestTemplate: ProviderRequestTemplateKind.customTemplate,
      templateConfigJson: jsonEncode(dup.toJson()),
    );
    if (mounted) {
      setState(() {
        _noticeIsError = false;
        _notice = 'Duplicated "${conn.name}".';
      });
    }
  }

  Future<void> _openImportDialog() async {
    final ctrl = TextEditingController();
    String? err;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          backgroundColor: AnticColors.obsidian,
          title: const Text('Import Connector JSON or OpenAPI Spec'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: ctrl,
                  maxLines: 10,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                  decoration: const InputDecoration(
                    hintText:
                        'Paste an exported ANTIC Connector JSON or OpenAPI 3.x JSON…',
                  ),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  InlineMessage.error(err!),
                ],
              ],
            ),
          ),
          actions: [
            AnticButton(
              label: 'Cancel',
              variant: AnticButtonVariant.ghost,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AnticButton(
              label: 'Import',
              onPressed: () {
                try {
                  final imported = UniversalConnectorImporter.importJson(
                    ctrl.text,
                  );
                  setState(() {
                    _editingConnId = null;
                    _def = imported;
                    _syncControllersFromDef(imported);
                    _noticeIsError = false;
                    _notice = 'Imported "${imported.name}". Review and Save.';
                  });
                  Navigator.of(ctx).pop();
                } catch (e) {
                  setModal(
                    () => err = e.toString().replaceFirst('Exception: ', ''),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _discoverModels() async {
    final saved = await _saveConnector();
    if (saved == null) return;
    setState(() => _discovering = true);
    final res = await widget.controller.verifyProvider(saved);
    if (!mounted) return;
    setState(() {
      _discovering = false;
      _discoveredModels = res.discoveredModels;
      _noticeIsError = !res.ok;
      _notice = res.message;
    });
  }

  Future<void> _runLiveTest() async {
    final d = _buildCurrentDef();
    if (d.baseUrl.isEmpty) {
      setState(() {
        _noticeIsError = true;
        _notice = 'Enter a Base URL in Connection first.';
      });
      return;
    }
    setState(() {
      _testing = true;
      _diag = null;
    });
    final res = await ref.read(modelProviderGatewayProvider).runConnectorTest(
          connection: _previewConnection(d),
          def: d,
          modelIdentifier: _testModelCtrl.text.trim().isEmpty
              ? 'default-model'
              : _testModelCtrl.text.trim(),
          prompt: _testPromptCtrl.text.trim().isEmpty
              ? 'Reply with OK.'
              : _testPromptCtrl.text.trim(),
          stream: _testStream,
        );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _diag = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final apiConnections = widget.hub.providers
        .where(
          (p) =>
              p.kind != ProviderKind.ollama &&
              p.kind != ProviderKind.lmStudio,
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top minimal toolbar (NO provider buttons — optional blueprints + Import/Export)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PopupMenuButton<String>(
              tooltip: 'Load optional reusable blueprint',
              color: AnticColors.obsidian,
              onSelected: (key) {
                final bp = UniversalConnectorBlueprints.all[key];
                if (bp == null) return;
                setState(() {
                  _editingConnId = null;
                  _def = bp;
                  _syncControllersFromDef(bp);
                  _noticeIsError = false;
                  _notice = 'Loaded blueprint "$key".';
                });
              },
              itemBuilder: (_) => [
                for (final k in UniversalConnectorBlueprints.all.keys)
                  PopupMenuItem<String>(
                    value: k,
                    child: Text(k, style: const TextStyle(fontSize: 12)),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: AnticColors.surfaceInput,
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_fix_high_outlined,
                      size: 14,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Load Blueprint',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 16,
                      color: AnticColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            AnticButton(
              label: 'Import JSON / OpenAPI',
              icon: Icons.upload_rounded,
              variant: AnticButtonVariant.outline,
              onPressed: _openImportDialog,
            ),
            AnticButton(
              label: 'Export JSON',
              icon: Icons.download_rounded,
              variant: AnticButtonVariant.outline,
              onPressed: () async {
                final jsonStr = _buildCurrentDef().toPrettyJson();
                await Clipboard.setData(ClipboardData(text: jsonStr));
                if (mounted) {
                  setState(() {
                    _noticeIsError = false;
                    _notice = 'Connector JSON copied to clipboard.';
                  });
                }
              },
            ),
            AnticButton(
              label: 'New',
              icon: Icons.add_rounded,
              variant: AnticButtonVariant.ghost,
              onPressed: () => setState(() {
                _editingConnId = null;
                _def = const UniversalConnectorDefinition();
                _apiKeyCtrl.clear();
                _syncControllersFromDef(_def);
                _diag = null;
                _notice = null;
              }),
            ),
          ],
        ),
        const SizedBox(height: Gap.md),

        // 5-Tab Connector Workspace: Connection | Request | Response | Models | Test
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (t, label, icon) in const [
              (_ConnectorTab.connection, 'Connection', Icons.link_rounded),
              (_ConnectorTab.request, 'Request', Icons.code_rounded),
              (_ConnectorTab.response, 'Response', Icons.data_object_rounded),
              (_ConnectorTab.models, 'Models', Icons.memory_rounded),
              (_ConnectorTab.test, 'Test', Icons.play_arrow_rounded),
            ])
              ChoiceChip(
                key: ValueKey('connector-tab-${t.name}'),
                avatar: Icon(icon, size: 14),
                label: Text(label, style: const TextStyle(fontSize: 11.5)),
                selected: _tab == t,
                onSelected: (_) => setState(() => _tab = t),
              ),
          ],
        ),
        const SizedBox(height: Gap.md),

        if (_notice != null) ...[
          _noticeIsError
              ? InlineMessage.error(_notice!)
              : InlineMessage.info(_notice!),
          const SizedBox(height: Gap.sm),
        ],

        // Active Tab Body
        switch (_tab) {
          _ConnectorTab.connection => _buildConnectionTab(),
          _ConnectorTab.request => _buildRequestTab(),
          _ConnectorTab.response => _buildResponseTab(),
          _ConnectorTab.models => _buildModelsTab(),
          _ConnectorTab.test => _buildTestTab(),
        },

        // Saved API Connectors list
        if (apiConnections.isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          const Divider(height: 1),
          const SizedBox(height: Gap.md),
          const Text(
            'Saved API Connectors',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: Gap.sm),
          for (final c in apiConnections)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _editingConnId == c.id
                    ? AnticColors.mutedEmerald.withValues(alpha: 0.25)
                    : AnticColors.surfaceInput,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _editingConnId == c.id
                      ? AnticColors.emeraldLine
                      : AnticColors.hairline,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          c.endpointUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _loadConnectionForEdit(c),
                    child: const Text('Edit'),
                  ),
                  IconButton(
                    tooltip: 'Duplicate connector',
                    icon: Icon(
                      Icons.copy_outlined,
                      size: 16,
                      color: AnticColors.textSecondary,
                    ),
                    onPressed: () => _duplicateConnection(c),
                  ),
                  IconButton(
                    tooltip: 'Delete connector',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 17,
                      color: AnticColors.danger,
                    ),
                    onPressed: () async {
                      final ok = await confirmAnticDelete(
                        context,
                        title: 'Delete API Connector?',
                        message:
                            'Delete connector "${c.name}" (${c.endpointUrl})? Models referencing it will need another engine.',
                      );
                      if (!ok) return;
                      if (_editingConnId == c.id && mounted) {
                        setState(() => _editingConnId = null);
                      }
                      await widget.controller.deleteProvider(c.id);
                    },
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildConnectionTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Connection name'),
              ),
            ),
            const SizedBox(width: Gap.sm),
            SizedBox(
              width: 105,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _def.httpMethod,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(labelText: 'Method'),
                items: const [
                  DropdownMenuItem(value: 'POST', child: Text('POST')),
                  DropdownMenuItem(value: 'PUT', child: Text('PUT')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _def = _def.copyWith(httpMethod: v));
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                controller: _baseUrlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  hintText: 'https://api.example.com/v1',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _pathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Endpoint path',
                  hintText: '/chat/completions or /models/{{model}}:generate',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<AuthPlacement>(
                isExpanded: true,
                initialValue: _def.authPlacement,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(labelText: 'Authentication'),
                items: [
                  for (final a in AuthPlacement.values)
                    DropdownMenuItem(value: a, child: Text(a.label)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _def = _def.copyWith(authPlacement: v));
                  }
                },
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _authFieldCtrl,
                decoration: const InputDecoration(
                  labelText: 'Header / query key name',
                  hintText: 'Authorization / x-api-key / key',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _apiKeyCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'API Key / Credential (stored securely, never logged)',
          ),
        ),
        const SizedBox(height: Gap.sm),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _headersCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Custom headers (Key: Value per line)',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _queryCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Query parameters (key=value per line)',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        Align(
          alignment: Alignment.centerRight,
          child: AnticButton(
            key: const ValueKey('connector-save-btn'),
            label: _editingConnId == null ? 'Save Connector' : 'Update Connector',
            onPressed: _saveConnector,
          ),
        ),
      ],
    );
  }

  Widget _buildRequestTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<ConnectorMessageFormat>(
                isExpanded: true,
                initialValue: _def.messageFormat,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(
                  labelText: 'Message serialization format',
                ),
                items: [
                  for (final f in ConnectorMessageFormat.values)
                    DropdownMenuItem(value: f, child: Text(f.label)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _def = _def.copyWith(messageFormat: v));
                  }
                },
              ),
            ),
            const SizedBox(width: Gap.sm),
            SizedBox(
              width: 90,
              child: TextField(
                controller: _humanRoleCtrl,
                decoration: const InputDecoration(labelText: 'Human role'),
              ),
            ),
            const SizedBox(width: Gap.xs),
            SizedBox(
              width: 95,
              child: TextField(
                controller: _agentRoleCtrl,
                decoration: const InputDecoration(labelText: 'Agent role'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Include system instruction inside messages array',
            style: TextStyle(fontSize: 12),
          ),
          value: _def.includeSystemInMessages,
          onChanged: (v) =>
              setState(() => _def = _def.copyWith(includeSystemInMessages: v)),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final v in const [
              '{{model}}',
              '{{system}}',
              '{{messages}}',
              '{{prompt}}',
              '{{temperature}}',
              '{{max_tokens}}',
              '{{stream}}',
              '{{tools}}',
              '{{reasoning_effort}}',
            ])
              ActionChip(
                label: Text(
                  v,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5),
                ),
                onPressed: () {
                  _bodyTemplateCtrl.text = '${_bodyTemplateCtrl.text}\n$v';
                },
              ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _bodyTemplateCtrl,
          maxLines: 8,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
          decoration: const InputDecoration(
            labelText: 'Request Body JSON Template',
          ),
        ),
        const SizedBox(height: Gap.sm),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilterChip(
              label: const Text('Vision', style: TextStyle(fontSize: 11)),
              selected: _def.supportsVision,
              onSelected: (v) =>
                  setState(() => _def = _def.copyWith(supportsVision: v)),
            ),
            FilterChip(
              label: const Text('Tools', style: TextStyle(fontSize: 11)),
              selected: _def.supportsTools,
              onSelected: (v) =>
                  setState(() => _def = _def.copyWith(supportsTools: v)),
            ),
            FilterChip(
              label: const Text('Streaming', style: TextStyle(fontSize: 11)),
              selected: _def.supportsStreaming,
              onSelected: (v) =>
                  setState(() => _def = _def.copyWith(supportsStreaming: v)),
            ),
            FilterChip(
              label: const Text('Reasoning', style: TextStyle(fontSize: 11)),
              selected: _def.supportsReasoning,
              onSelected: (v) =>
                  setState(() => _def = _def.copyWith(supportsReasoning: v)),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Align(
          alignment: Alignment.centerRight,
          child: AnticButton(label: 'Save Request Config', onPressed: _saveConnector),
        ),
      ],
    );
  }

  Widget _buildResponseTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _textPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Assistant text JSON path',
                  hintText: 'choices[0].message.content',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _reasoningPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Reasoning path (optional)',
                  hintText: 'choices[0].message.reasoning_content',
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
                controller: _toolCallsPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tool calls path (optional)',
                  hintText: 'choices[0].message.tool_calls',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _errorPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Error path',
                  hintText: 'error.message',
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
                controller: _inTokPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Input tokens path',
                  hintText: 'usage.prompt_tokens',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _outTokPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Output tokens path',
                  hintText: 'usage.completion_tokens',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<ConnectorStreamFormat>(
                isExpanded: true,
                initialValue: _def.streamFormat,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(labelText: 'Streaming format'),
                items: [
                  for (final f in ConnectorStreamFormat.values)
                    DropdownMenuItem(value: f, child: Text(f.label)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _def = _def.copyWith(streamFormat: v));
                  }
                },
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _streamDeltaCtrl,
                decoration: const InputDecoration(
                  labelText: 'Stream text delta path',
                  hintText: 'choices[0].delta.content',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        Align(
          alignment: Alignment.centerRight,
          child: AnticButton(
            label: 'Save Response Config',
            onPressed: _saveConnector,
          ),
        ),
      ],
    );
  }

  Widget _buildModelsTab() {
    final activeConn = _editingConnId == null
        ? null
        : widget.hub.providers
            .where((p) => p.id == _editingConnId)
            .firstOrNull;
    final linkedModels = activeConn == null
        ? const <WorkspaceModel>[]
        : widget.hub.models
            .where((m) => m.providerConnectionId == activeConn.id)
            .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                controller: _modelsPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'Discovery endpoint path (optional)',
                  hintText: '/models or /api/tags',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _modelsListPathCtrl,
                decoration: const InputDecoration(
                  labelText: 'List path',
                  hintText: 'data',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _modelIdFieldCtrl,
                decoration: const InputDecoration(
                  labelText: 'ID field',
                  hintText: 'id',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            AnticButton(
              label: 'Discover',
              variant: AnticButtonVariant.outline,
              busy: _discovering,
              onPressed: _discovering ? null : _discoverModels,
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _manualModelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Register model ID on this connector',
                  hintText: 'Enter any model identifier',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            AnticButton(
              label: 'Register Model',
              onPressed: () async {
                final modelId = _manualModelCtrl.text.trim();
                if (modelId.isEmpty) return;
                final conn = activeConn ?? await _saveConnector();
                if (conn == null) return;
                await widget.controller.registerRemoteModel(
                  provider: conn,
                  modelIdentifier: modelId,
                );
                _manualModelCtrl.clear();
              },
            ),
          ],
        ),
        if (_discoveredModels.isNotEmpty) ...[
          const SizedBox(height: Gap.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final id in _discoveredModels.take(18))
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 14),
                  label: Text(id, style: const TextStyle(fontSize: 11)),
                  onPressed: () async {
                    final conn = activeConn ?? await _saveConnector();
                    if (conn == null) return;
                    await widget.controller.registerRemoteModel(
                      provider: conn,
                      modelIdentifier: id,
                    );
                  },
                ),
            ],
          ),
        ],
        if (linkedModels.isNotEmpty) ...[
          const SizedBox(height: Gap.sm),
          Text(
            'Registered on this connector (${linkedModels.length}): '
            '${linkedModels.map((m) => m.modelIdentifier).join(', ')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _buildTestTab() {
    final d = _buildCurrentDef();
    PreparedHttpRequest? preview;
    String? buildErr;
    try {
      preview = UniversalConnectorEngine.buildRequest(
        request: AnticInteractionRequest(
          modelIdentifier: _testModelCtrl.text.trim().isEmpty
              ? 'test-model'
              : _testModelCtrl.text.trim(),
          messages: [
            AnticInteractionMessage.human(
              _testPromptCtrl.text.trim().isEmpty
                  ? 'Reply with OK.'
                  : _testPromptCtrl.text.trim(),
            ),
          ],
          stream: _testStream,
        ),
        connection: _previewConnection(d),
        def: d,
      );
    } catch (e) {
      buildErr = e.toString().replaceFirst('Exception: ', '');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _testModelCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Test model ID',
                  hintText: 'model-id',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _testPromptCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Test prompt'),
              ),
            ),
            const SizedBox(width: Gap.sm),
            AnticButton(
              label: 'Run Test',
              icon: Icons.play_arrow_rounded,
              busy: _testing,
              onPressed: _testing ? null : _runLiveTest,
            ),
          ],
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Test streaming mode', style: TextStyle(fontSize: 12)),
          value: _testStream,
          onChanged: (v) => setState(() => _testStream = v),
        ),
        if (buildErr != null) InlineMessage.error(buildErr),
        if (preview != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AnticColors.obsidian,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${preview.method} ${RequestInspectionRecord.sanitizeUrl(preview.url, preview.queryParameters)}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    color: AnticColors.emerald,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  'HEADERS (sanitized):\n'
                  '${const JsonEncoder.withIndent('  ').convert(RequestInspectionRecord.sanitizeHeaders(preview.headers))}\n\n'
                  'REQUEST BODY:\n'
                  '${const JsonEncoder.withIndent('  ').convert(preview.body)}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: AnticColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_diag != null) ...[
          const SizedBox(height: Gap.sm),
          if (_diag!.error != null) InlineMessage.error(_diag!.error!),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AnticColors.emeraldLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'HTTP ${_diag!.statusCode ?? 'ERR'} · ${_diag!.durationMs} ms',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _diag!.error == null
                        ? AnticColors.emerald
                        : AnticColors.danger,
                  ),
                ),
                if (_diag!.parsedResponse != null) ...[
                  const SizedBox(height: 4),
                  SelectableText(
                    'Parsed response: ${_diag!.parsedResponse!.text}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
                if (_diag!.streamEvents.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Stream events (${_diag!.streamEvents.length}): ${_diag!.streamEvents.take(6).join(' | ')}',
                    style: TextStyle(fontSize: 10.5, color: AnticColors.textMuted),
                  ),
                ],
                if (_diag!.rawResponse.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        _diag!.rawResponse,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
