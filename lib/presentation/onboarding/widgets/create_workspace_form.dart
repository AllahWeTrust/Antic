import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/server/host_panel_sync_controller.dart';
import '../../../application/workspace/workspace_service.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';
import '../../auth/web_auth_gate.dart';
import 'onboarding_form.dart';

class CreateWorkspaceForm extends ConsumerStatefulWidget {
  const CreateWorkspaceForm({super.key, required this.onCreated});

  final ValueChanged<Workspace> onCreated;

  @override
  ConsumerState<CreateWorkspaceForm> createState() =>
      _CreateWorkspaceFormState();
}

class _CreateWorkspaceFormState extends ConsumerState<CreateWorkspaceForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _location = TextEditingController();

  // Your Server — Running ANTIC Server
  final _serverUrl = TextEditingController();
  final _serverApiKey = TextEditingController();

  DeploymentType _deployment = DeploymentType.local;
  bool _showDescription = false;
  bool _locationEdited = false;
  bool _busy = false;
  String? _error;

  WorkspaceService get _service => ref.read(workspaceServiceProvider);

  @override
  void initState() {
    super.initState();
    _suggestLocation();
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _description,
      _location,
      _serverUrl,
      _serverApiKey,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _suggestLocation() async {
    if (_locationEdited) return;
    final name = _name.text.trim().isEmpty ? 'New Workspace' : _name.text;
    final suggestion = await _service.suggestLocalLocation(name);
    if (mounted && !_locationEdited) _location.text = suggestion;
  }

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = ref.read(webAuthSessionProvider);
      final Workspace ws;
      if (kIsWeb && auth.serverBacked && _deployment == DeploymentType.local) {
        ws = await ref.read(hostPanelSyncProvider).createHostWorkspace(
              name: _name.text,
              description: _description.text,
            );
      } else {
        ws = await _service.create(
          CreateWorkspaceRequest(
            name: _name.text,
            deployment: _deployment,
            description: _description.text,
            localLocation: _service.supportsCustomLocalPath
                ? _location.text
                : null,
            serverAddress: _serverUrl.text,
            apiKey: _serverApiKey.text,
          ),
        );
      }
      if (_deployment == DeploymentType.custom &&
          _serverApiKey.text.trim().isNotEmpty) {
        final tok = _serverApiKey.text.trim();
        final prefs = ref.read(appPrefsStoreProvider);
        await prefs.write('remote_token_ws_${ws.id}', tok);
        try {
          final origin = parseServerAddress(ws.location).origin;
          await prefs.write('remote_token_$origin', tok);
        } catch (_) {}
      }
      if (mounted) widget.onCreated(ws);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customPath = _service.supportsCustomLocalPath;

    return Form(
      key: _formKey,
      child: OnboardingFormLayout(
        title: 'Create Workspace',
        subtitle:
            'A workspace holds your agents, memories, tools and knowledge.',
        fields: [
          AnticSegmented<DeploymentType>(
            keyPrefix: 'create-deployment',
            semanticLabel: 'Deployment target',
            expand: true,
            selected: _deployment,
            onChanged: (d) => setState(() {
              _deployment = d;
              _error = null;
            }),
            segments: [
              AnticSegment(
                value: DeploymentType.local,
                label: 'Local',
                icon: DeploymentType.local.icon,
              ),
              const AnticSegment(
                value: DeploymentType.custom,
                label: 'Your Server',
                icon: Icons.dns_outlined,
              ),
            ],
          ),
          AnticTextField(
            key: const ValueKey('create-name'),
            controller: _name,
            label: 'Workspace name',
            icon: Icons.view_in_ar_outlined,
            autofocus: true,
            maxLength: WorkspaceService.maxNameLength,
            onChanged: (_) => _suggestLocation(),
            onSubmitted: (_) => _submit(),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Enter a workspace name.'
                : null,
          ),
          ..._deploymentFields(customPath),
          if (_showDescription)
            AnticTextField(
              key: const ValueKey('create-description'),
              controller: _description,
              label: 'Description (optional)',
              icon: Icons.notes_rounded,
              maxLength: 500,
              autofocus: true,
            )
          else
            RevealLink(
              key: const ValueKey('create-add-description'),
              label: 'Add description',
              onTap: () => setState(() => _showDescription = true),
            ),
          if (_error != null) InlineMessage.error(_error!),
        ],
        actions: [
          AnticButton(
            key: const ValueKey('create-submit'),
            label: 'Create Workspace',
            icon: Icons.add_rounded,
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }

  List<Widget> _deploymentFields(bool customPath) {
    switch (_deployment) {
      case DeploymentType.local:
        return [
          if (customPath)
            AnticTextField(
              key: const ValueKey('create-location'),
              controller: _location,
              label: 'Folder',
              icon: Icons.folder_outlined,
              helper:
                  'Workspace database and files stay on this computer. No account needed.',
              onChanged: (_) => _locationEdited = true,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Choose a folder.' : null,
            )
          else
            const InlineMessage.info(
              'Workspace database and files stay on this device. No account needed.',
            ),
        ];

      case DeploymentType.cloud:
      case DeploymentType.custom:
        return [
          AnticTextField(
            key: const ValueKey('create-server-url'),
            controller: _serverUrl,
            label: 'Server URL',
            hint: 'https://antic.my-server.com or https://xxx.trycloudflare.com',
            icon: Icons.dns_outlined,
            keyboardType: TextInputType.url,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Enter the ANTIC server URL.'
                : null,
          ),
          AnticTextField(
            key: const ValueKey('create-server-api-key'),
            controller: _serverApiKey,
            label: 'Access Token / API Key',
            icon: Icons.key_outlined,
            obscure: true,
            helper:
                'Creates a new workspace inside your running ANTIC server or exposed local instance.',
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Enter the server Access Token.'
                : null,
          ),
        ];
    }
  }
}
