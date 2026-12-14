import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers.dart';
import '../../../application/workspace/workspace_service.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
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
  final _server = TextEditingController();
  final _token = TextEditingController();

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
    for (final c in [_name, _description, _location, _server, _token]) {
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
      final ws = await _service.create(
        CreateWorkspaceRequest(
          name: _name.text,
          deployment: _deployment,
          description: _description.text,
          localLocation: _service.supportsCustomLocalPath ? _location.text : null,
          serverAddress: _server.text,
          accessToken: _token.text,
        ),
      );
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
        title: 'Create a workspace',
        subtitle: 'A workspace holds your agents, memories, tools and knowledge.',
        fields: [
          AnticTextField(
            key: const ValueKey('create-name'),
            controller: _name,
            label: 'Workspace name',
            icon: Icons.view_in_ar_outlined,
            autofocus: true,
            maxLength: WorkspaceService.maxNameLength,
            onChanged: (_) => _suggestLocation(),
            onSubmitted: (_) => _submit(),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter a workspace name.' : null,
          ),
          AnticSegmented<DeploymentType>(
            keyPrefix: 'create-deployment',
            semanticLabel: 'Deployment location',
            expand: true,
            selected: _deployment,
            onChanged: (d) => setState(() {
              _deployment = d;
              _error = null;
            }),
            segments: [
              for (final d in DeploymentType.values)
                AnticSegment(
                  value: d,
                  label: d == DeploymentType.custom ? 'Custom' : d.label,
                  icon: d.icon,
                ),
            ],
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
                  'Database and files stay on this device. No account needed.',
              onChanged: (_) => _locationEdited = true,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Choose a folder.' : null,
            )
          else
            const InlineMessage.info(
              'Stored privately on this device. No account needed.',
            ),
        ];
      case DeploymentType.cloud:
        return [
          const InlineMessage.info(
            'Managed ANTIC Cloud hosting is not available yet. Enter the '
            'address of an ANTIC host that can provision workspaces.',
          ),
          ..._serverFields('Cloud host address', 'https://host.example.com'),
        ];
      case DeploymentType.custom:
        return _serverFields('Server address', 'https://antic.my-server.net');
    }
  }

  List<Widget> _serverFields(String label, String hint) => [
    AnticTextField(
      key: const ValueKey('create-server'),
      controller: _server,
      label: label,
      hint: hint,
      icon: Icons.dns_outlined,
      keyboardType: TextInputType.url,
      validator: (v) =>
          (v == null || v.trim().isEmpty) ? 'Enter a server address.' : null,
    ),
    AnticTextField(
      key: const ValueKey('create-token'),
      controller: _token,
      label: 'Access token',
      icon: Icons.key_outlined,
      obscure: true,
      helper: 'Used for this request only; not stored yet.',
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _submit(),
    ),
  ];
}
