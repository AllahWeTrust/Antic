import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../application/server/host_panel_sync_controller.dart';
import '../../../application/workspace/workspace_service.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';
import '../../auth/web_auth_gate.dart';
import 'onboarding_form.dart';

/// Edits an existing workspace using only the fields matching its deployment:
/// - Local workspace  -> Name, Folder, Description.
/// - Remote workspace -> Name, Server URL, API key (optional), Description.
class EditWorkspaceForm extends ConsumerStatefulWidget {
  const EditWorkspaceForm({
    super.key,
    required this.workspace,
    required this.onSaved,
    required this.onDeleteRequested,
  });

  final Workspace workspace;
  final ValueChanged<Workspace> onSaved;
  final VoidCallback onDeleteRequested;

  @override
  ConsumerState<EditWorkspaceForm> createState() => _EditWorkspaceFormState();
}

class _EditWorkspaceFormState extends ConsumerState<EditWorkspaceForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _location;
  late final TextEditingController _serverUrl;
  final _serverApiKey = TextEditingController();

  late bool _showDescription;
  bool _busy = false;
  String? _error;

  WorkspaceService get _service => ref.read(workspaceServiceProvider);
  bool get _isLocal => widget.workspace.deployment == DeploymentType.local;

  @override
  void initState() {
    super.initState();
    final ws = widget.workspace;
    _name = TextEditingController(text: ws.name);
    _description = TextEditingController(text: ws.description ?? '');
    _showDescription =
        ws.description != null && ws.description!.trim().isNotEmpty;
    _location = TextEditingController(text: _isLocal ? ws.location : '');
    _serverUrl = TextEditingController(text: _isLocal ? '' : ws.location);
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

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = ref.read(webAuthSessionProvider);
      final hostSync = ref.read(hostPanelSyncProvider);
      final Workspace updated;
      if (kIsWeb &&
          auth.serverBacked &&
          hostSync.isHostOriginWorkspace(widget.workspace)) {
        updated = await hostSync.updateHostWorkspace(
          existing: widget.workspace,
          name: _name.text,
          description: _description.text,
        );
      } else {
        updated = await _service.update(
          UpdateWorkspaceRequest(
            id: widget.workspace.id,
            name: _name.text,
            description: _description.text,
            localLocation: _isLocal && _service.supportsCustomLocalPath
                ? _location.text
                : null,
            serverAddress: _isLocal ? null : _serverUrl.text,
          ),
        );
      }
      if (!_isLocal) {
        final prefs = ref.read(appPrefsStoreProvider);
        var tok = _serverApiKey.text.trim();
        if (tok.isEmpty) {
          // Preserve existing workspace/origin token when only the URL changed
          tok = (await prefs.read('remote_token_ws_${updated.id}'))?.trim() ?? '';
          if (tok.isEmpty) {
            try {
              final oldOrigin = parseServerAddress(widget.workspace.location).origin;
              tok = (await prefs.read('remote_token_$oldOrigin'))?.trim() ?? '';
            } catch (_) {}
          }
        }
        if (tok.isNotEmpty) {
          await prefs.write('remote_token_ws_${updated.id}', tok);
          try {
            final newOrigin = parseServerAddress(updated.location).origin;
            await prefs.write('remote_token_$newOrigin', tok);
          } catch (_) {}
        }
      }
      if (mounted) widget.onSaved(updated);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ws = widget.workspace;
    final customPath = _service.supportsCustomLocalPath;

    return Form(
      key: _formKey,
      child: OnboardingFormLayout(
        title: _isLocal ? 'Edit Local Workspace' : 'Edit Remote Workspace',
        subtitle: _isLocal
            ? 'Update this local workspace’s name, folder and description.'
            : 'Update this remote workspace’s name, server URL and credentials.',
        fields: [
          Row(
            children: [
              DeploymentBadge(ws.deployment),
              const SizedBox(width: Gap.md),
              ConnectionIndicator(ws.status),
            ],
          ),
          AnticTextField(
            key: const ValueKey('edit-name'),
            controller: _name,
            label: 'Workspace name',
            icon: Icons.view_in_ar_outlined,
            autofocus: true,
            maxLength: WorkspaceService.maxNameLength,
            onSubmitted: (_) => _submit(),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Enter a workspace name.'
                : null,
          ),
          if (_isLocal) ...[
            if (customPath)
              AnticTextField(
                key: const ValueKey('edit-location'),
                controller: _location,
                label: 'Folder',
                icon: Icons.folder_outlined,
                helper:
                    'Workspace database and files stay on this computer. No account needed.',
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Choose a folder.' : null,
              )
            else
              const InlineMessage.info(
                'Workspace database and files stay on this device.',
              ),
          ] else ...[
            AnticTextField(
              key: const ValueKey('edit-server'),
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
              key: const ValueKey('edit-server-api-key'),
              controller: _serverApiKey,
              label: 'Server API key (optional)',
              icon: Icons.key_outlined,
              obscure: true,
              helper: 'Leave empty to keep the existing credential.',
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
          ],
          if (_showDescription)
            AnticTextField(
              key: const ValueKey('edit-description'),
              controller: _description,
              label: 'Description (optional)',
              icon: Icons.notes_rounded,
              maxLength: 500,
            )
          else
            RevealLink(
              key: const ValueKey('edit-add-description'),
              label: 'Add description',
              onTap: () => setState(() => _showDescription = true),
            ),
          if (_error != null) InlineMessage.error(_error!),
        ],
        actions: [
          TextButton.icon(
            key: const ValueKey('edit-delete'),
            onPressed: _busy ? null : widget.onDeleteRequested,
            style: TextButton.styleFrom(
              foregroundColor: AnticColors.danger,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: Gap.md),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Delete'),
          ),
          AnticButton(
            key: const ValueKey('edit-submit'),
            label: 'Save Changes',
            icon: Icons.check_rounded,
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
