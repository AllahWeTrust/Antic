import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../domain/workspace/remote_workspace_gateway.dart';
import '../../../domain/workspace/workspace.dart';
import 'onboarding_form.dart';

/// Unified Connect to Workspace flow:
/// 1. Authenticate using Server URL + API access token (or invitation URL/code).
/// 2. Retrieve available workspaces from the server.
/// 3. Select a workspace and connect, persisting connection metadata.
class ConnectWorkspaceForm extends ConsumerStatefulWidget {
  const ConnectWorkspaceForm({super.key, required this.onConnected});

  final ValueChanged<Workspace> onConnected;

  @override
  ConsumerState<ConnectWorkspaceForm> createState() =>
      _ConnectWorkspaceFormState();
}

enum _ConnectPhase { idle, authenticating, ready, connecting }

class _ConnectWorkspaceFormState extends ConsumerState<ConnectWorkspaceForm> {
  final _formKey = GlobalKey<FormState>();
  final _serverOrInvite = TextEditingController();
  final _credential = TextEditingController();

  _ConnectPhase _phase = _ConnectPhase.idle;
  List<RemoteWorkspaceInfo> _available = const [];
  String? _selectedId;
  String? _error;

  @override
  void dispose() {
    _serverOrInvite.dispose();
    _credential.dispose();
    super.dispose();
  }

  /// Editing the server or credential invalidates previously fetched workspaces.
  void _invalidate(String _) {
    if (_available.isNotEmpty || _error != null) {
      setState(() {
        _available = const [];
        _selectedId = null;
        _error = null;
        _phase = _ConnectPhase.idle;
      });
    }
  }

  Future<void> _authenticate() async {
    if (_phase == _ConnectPhase.authenticating ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _phase = _ConnectPhase.authenticating;
      _error = null;
      _available = const [];
      _selectedId = null;
    });
    try {
      final list = await ref
          .read(workspaceServiceProvider)
          .discoverRemoteWorkspaces(
            serverOrInvitation: _serverOrInvite.text,
            credential: _credential.text,
          );
      if (!mounted) return;
      if (list.isEmpty) {
        setState(() {
          _phase = _ConnectPhase.idle;
          _error =
              'Authenticated, but no workspaces are accessible with this credential.';
        });
        return;
      }
      if (list.isNotEmpty && _credential.text.trim().isNotEmpty) {
        final tok = _credential.text.trim();
        final prefs = ref.read(appPrefsStoreProvider);
        final origin = list.first.endpoint.origin;
        await prefs.write('remote_token_$origin', tok);
        for (final info in list) {
          await prefs.write('remote_token_ws_${info.id}', tok);
        }
      }
      setState(() {
        _available = list;
        _selectedId = list.first.id;
        _phase = _ConnectPhase.ready;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeError(e);
        _phase = _ConnectPhase.idle;
      });
    }
  }

  Future<void> _connectSelected() async {
    final target = _available.where((w) => w.id == _selectedId).firstOrNull;
    if (target == null || _phase == _ConnectPhase.connecting) return;
    setState(() {
      _phase = _ConnectPhase.connecting;
      _error = null;
    });
    try {
      final ws = await ref
          .read(workspaceServiceProvider)
          .connectSelectedWorkspace(target);
      if (mounted) widget.onConnected(ws);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeError(e);
        _phase = _ConnectPhase.ready;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSelection =
        _available.isNotEmpty &&
        _available.any((w) => w.id == _selectedId);

    return Form(
      key: _formKey,
      child: OnboardingFormLayout(
        title: 'Connect to Workspace',
        subtitle:
            'Authenticate with an existing ANTIC server using an API access '
            'token or invitation URL.',
        fields: [
          AnticTextField(
            key: const ValueKey('connect-address'),
            controller: _serverOrInvite,
            label: 'Server URL or invitation URL',
            hint: 'https://antic.example.com or …/invite/<code>',
            icon: Icons.dns_outlined,
            autofocus: true,
            keyboardType: TextInputType.url,
            onChanged: _invalidate,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Enter a server URL or invitation URL.'
                : null,
          ),
          AnticTextField(
            key: const ValueKey('connect-token'),
            controller: _credential,
            label: 'API access token or invitation credential',
            icon: Icons.key_outlined,
            obscure: true,
            textInputAction: TextInputAction.done,
            onChanged: _invalidate,
            onSubmitted: (_) =>
                hasSelection ? _connectSelected() : _authenticate(),
          ),
          if (_available.isNotEmpty) _SelectableWorkspaceList(
            workspaces: _available,
            selectedId: _selectedId,
            onSelect: (id) => setState(() => _selectedId = id),
          ),
          if (_error != null) InlineMessage.error(_error!),
        ],
        actions: [
          AnticButton(
            key: const ValueKey('connect-verify'),
            label: _available.isEmpty ? 'Authenticate' : 'Refresh list',
            icon: Icons.verified_user_outlined,
            variant: AnticButtonVariant.outline,
            busy: _phase == _ConnectPhase.authenticating,
            onPressed: _phase == _ConnectPhase.connecting
                ? null
                : _authenticate,
          ),
          AnticButton(
            key: const ValueKey('connect-submit'),
            label: 'Connect to Workspace',
            icon: Icons.link_rounded,
            busy: _phase == _ConnectPhase.connecting,
            onPressed: hasSelection ? _connectSelected : null,
          ),
        ],
      ),
    );
  }
}

class _SelectableWorkspaceList extends StatelessWidget {
  const _SelectableWorkspaceList({
    required this.workspaces,
    required this.selectedId,
    required this.onSelect,
  });

  final List<RemoteWorkspaceInfo> workspaces;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Select a workspace (${workspaces.length} available)',
          style: TextStyle(
            fontSize: 12.5,
            color: AnticColors.gold,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: Gap.sm),
        for (final ws in workspaces)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: InkWell(
              key: ValueKey('connect-option-${ws.id}'),
              onTap: () => onSelect(ws.id),
              borderRadius: BorderRadius.circular(AnticRadii.control),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Gap.md,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AnticRadii.control),
                  color: ws.id == selectedId
                      ? AnticColors.gold.withValues(alpha: 0.12)
                      : AnticColors.canvasBlack.withValues(alpha: 0.55),
                  border: Border.all(
                    color: ws.id == selectedId
                        ? AnticColors.goldLine
                        : AnticColors.hairline,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      ws.id == selectedId
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 18,
                      color: ws.id == selectedId
                          ? AnticColors.gold
                          : AnticColors.textMuted,
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ws.name,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.marble,
                            ),
                          ),
                          if (ws.description != null &&
                              ws.description!.isNotEmpty)
                            Text(
                              ws.description!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: AnticColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      'API v${ws.apiVersion}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
