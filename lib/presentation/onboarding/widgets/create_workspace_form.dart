import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/workspace/workspace_service.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/ssh_workspace_provisioner.dart';
import '../../../domain/workspace/workspace.dart';
import 'onboarding_form.dart';

enum _ServerDeployMethod { api, ssh }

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

  // Your Server — API (Running ANTIC Server)
  final _serverUrl = TextEditingController();
  final _serverApiKey = TextEditingController();

  // Your Server — SSH (Fresh Server)
  final _sshHost = TextEditingController();
  final _sshPort = TextEditingController(text: '22');
  final _sshUser = TextEditingController(text: 'root');
  final _sshKeyPath = TextEditingController();
  SshAuthMethod _sshAuth = SshAuthMethod.privateKey;

  DeploymentType _deployment = DeploymentType.local;
  _ServerDeployMethod _serverMethod = _ServerDeployMethod.api;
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
      _sshHost,
      _sshPort,
      _sshUser,
      _sshKeyPath,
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
      final Workspace ws;
      if (_deployment == DeploymentType.custom &&
          _serverMethod == _ServerDeployMethod.ssh) {
        ws = await _service.provisionViaSsh(
          SshProvisionRequest(
            host: _sshHost.text,
            port: int.tryParse(_sshPort.text.trim()) ?? 22,
            username: _sshUser.text,
            authMethod: _sshAuth,
            privateKeyPath: _sshAuth == SshAuthMethod.privateKey
                ? _sshKeyPath.text
                : null,
            workspaceName: _name.text,
            description: _description.text,
          ),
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
            label: _deployment == DeploymentType.custom &&
                    _serverMethod == _ServerDeployMethod.ssh
                ? 'Deploy via SSH'
                : 'Create Workspace',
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
          AnticSegmented<_ServerDeployMethod>(
            keyPrefix: 'create-server-method',
            semanticLabel: 'Your Server deployment method',
            expand: true,
            selected: _serverMethod,
            onChanged: (m) => setState(() {
              _serverMethod = m;
              _error = null;
            }),
            segments: const [
              AnticSegment(
                value: _ServerDeployMethod.api,
                label: 'API — Running Server',
                icon: Icons.api_rounded,
              ),
              AnticSegment(
                value: _ServerDeployMethod.ssh,
                label: 'SSH — Fresh Server',
                icon: Icons.terminal_rounded,
              ),
            ],
          ),
          if (_serverMethod == _ServerDeployMethod.api) ...[
            AnticTextField(
              key: const ValueKey('create-server-url'),
              controller: _serverUrl,
              label: 'Server URL',
              hint: 'https://antic.my-server.com or 192.168.1.20:8080',
              icon: Icons.dns_outlined,
              keyboardType: TextInputType.url,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter the ANTIC server URL.'
                  : null,
            ),
            AnticTextField(
              key: const ValueKey('create-server-api-key'),
              controller: _serverApiKey,
              label: 'Server API key / provisioning credential',
              icon: Icons.key_outlined,
              obscure: true,
              helper:
                  'Creates a new workspace inside the already-running ANTIC server.',
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter the server API key.'
                  : null,
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: AnticTextField(
                    key: const ValueKey('create-ssh-host'),
                    controller: _sshHost,
                    label: 'Server IP or hostname',
                    hint: '203.0.113.10 or vps.example.com',
                    icon: Icons.dns_outlined,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter the server IP or hostname.'
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AnticTextField(
                    key: const ValueKey('create-ssh-port'),
                    controller: _sshPort,
                    label: 'SSH port',
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final p = int.tryParse((v ?? '').trim());
                      return (p == null || p < 1 || p > 65535)
                          ? 'Invalid'
                          : null;
                    },
                  ),
                ),
              ],
            ),
            AnticTextField(
              key: const ValueKey('create-ssh-user'),
              controller: _sshUser,
              label: 'SSH username',
              icon: Icons.person_outline_rounded,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter an SSH username.'
                  : null,
            ),
            AnticSegmented<SshAuthMethod>(
              keyPrefix: 'create-ssh-auth',
              semanticLabel: 'SSH authentication method',
              expand: true,
              selected: _sshAuth,
              onChanged: (a) => setState(() => _sshAuth = a),
              segments: const [
                AnticSegment(
                  value: SshAuthMethod.privateKey,
                  label: 'SSH Private Key',
                  icon: Icons.vpn_key_outlined,
                ),
                AnticSegment(
                  value: SshAuthMethod.sshAgent,
                  label: 'SSH Agent',
                  icon: Icons.shield_outlined,
                ),
              ],
            ),
            if (_sshAuth == SshAuthMethod.privateKey)
              AnticTextField(
                key: const ValueKey('create-ssh-key'),
                controller: _sshKeyPath,
                label: 'SSH private key path',
                hint: r'C:\Users\you\.ssh\id_ed25519',
                icon: Icons.vpn_key_outlined,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Provide your SSH private key path.'
                    : null,
              )
            else
              const InlineMessage.info(
                'Uses your local SSH agent to authenticate against the server.',
              ),
          ],
        ];
    }
  }
}
