import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../domain/workspace/remote_workspace_gateway.dart';
import '../../../domain/workspace/workspace.dart';
import 'onboarding_form.dart';

class JoinWorkspaceForm extends ConsumerStatefulWidget {
  const JoinWorkspaceForm({super.key, required this.onJoined});

  final ValueChanged<Workspace> onJoined;

  @override
  ConsumerState<JoinWorkspaceForm> createState() => _JoinWorkspaceFormState();
}

class _JoinWorkspaceFormState extends ConsumerState<JoinWorkspaceForm> {
  final _formKey = GlobalKey<FormState>();
  final _invitation = TextEditingController();
  final _token = TextEditingController();

  /// Authentication fields appear only when needed or requested.
  bool _showAuth = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _invitation.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ws = await ref
          .read(workspaceServiceProvider)
          .join(_invitation.text, accessToken: _token.text);
      if (mounted) widget.onJoined(ws);
    } on RemoteWorkspaceException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        if (e.requiresAuthentication) _showAuth = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: OnboardingFormLayout(
        title: 'Join a workspace',
        subtitle: 'Use an invitation you received from a workspace owner.',
        fields: [
          AnticTextField(
            key: const ValueKey('join-invitation'),
            controller: _invitation,
            label: 'Invitation code or URL',
            hint: 'https://server.example.com/invite/…',
            icon: Icons.mail_outline_rounded,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction:
                _showAuth ? TextInputAction.next : TextInputAction.done,
            onSubmitted: (_) => _showAuth ? null : _submit(),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Enter an invitation code or URL.'
                : null,
          ),
          if (_showAuth)
            AnticTextField(
              key: const ValueKey('join-token'),
              controller: _token,
              label: 'Access token',
              icon: Icons.key_outlined,
              obscure: true,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            )
          else
            RevealLink(
              key: const ValueKey('join-add-token'),
              label: 'I have an access token',
              onTap: () => setState(() => _showAuth = true),
            ),
          if (_error != null) InlineMessage.error(_error!),
        ],
        actions: [
          AnticButton(
            key: const ValueKey('join-submit'),
            label: 'Join Workspace',
            icon: Icons.group_add_outlined,
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
