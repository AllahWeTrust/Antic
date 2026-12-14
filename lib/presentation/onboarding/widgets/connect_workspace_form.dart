import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../domain/workspace/remote_workspace_gateway.dart';
import '../../../domain/workspace/workspace.dart';
import 'onboarding_form.dart';

class ConnectWorkspaceForm extends ConsumerStatefulWidget {
  const ConnectWorkspaceForm({super.key, required this.onConnected});

  final ValueChanged<Workspace> onConnected;

  @override
  ConsumerState<ConnectWorkspaceForm> createState() =>
      _ConnectWorkspaceFormState();
}

enum _Phase { idle, verifying, verified, connecting }

class _ConnectWorkspaceFormState extends ConsumerState<ConnectWorkspaceForm> {
  final _formKey = GlobalKey<FormState>();
  final _address = TextEditingController();
  final _token = TextEditingController();

  _Phase _phase = _Phase.idle;
  RemoteWorkspaceInfo? _verified;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _token.dispose();
    super.dispose();
  }

  /// Any edit invalidates a previous verification.
  void _invalidate(String _) {
    if (_verified != null || _error != null) {
      setState(() {
        _verified = null;
        _error = null;
        _phase = _Phase.idle;
      });
    }
  }

  Future<void> _verify() async {
    if (_phase == _Phase.verifying ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _phase = _Phase.verifying;
      _error = null;
      _verified = null;
    });
    try {
      final info = await ref
          .read(workspaceServiceProvider)
          .verifyServer(_address.text, accessToken: _token.text);
      if (!mounted) return;
      setState(() {
        _verified = info;
        _phase = _Phase.verified;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeError(e);
        _phase = _Phase.idle;
      });
    }
  }

  Future<void> _connect() async {
    if (_verified == null) return;
    setState(() => _phase = _Phase.connecting);
    try {
      final ws = await ref
          .read(workspaceServiceProvider)
          .connect(_address.text, accessToken: _token.text);
      if (mounted) widget.onConnected(ws);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeError(e);
        _verified = null;
        _phase = _Phase.idle;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = _verified;
    return Form(
      key: _formKey,
      child: OnboardingFormLayout(
        title: 'Connect a workspace',
        subtitle:
            'Connect to an existing ANTIC installation or your own server.',
        fields: [
          AnticTextField(
            key: const ValueKey('connect-address'),
            controller: _address,
            label: 'Server address',
            hint: '192.168.1.20:8080 or https://antic.example.com',
            icon: Icons.dns_outlined,
            autofocus: true,
            keyboardType: TextInputType.url,
            onChanged: _invalidate,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Enter a server address.'
                : null,
          ),
          AnticTextField(
            key: const ValueKey('connect-token'),
            controller: _token,
            label: 'Access token (if required)',
            icon: Icons.key_outlined,
            obscure: true,
            textInputAction: TextInputAction.done,
            onChanged: _invalidate,
            onSubmitted: (_) => verified == null ? _verify() : _connect(),
          ),
          if (verified != null)
            InlineMessage.success(
              'Verified: “${verified.name}” · ANTIC API v${verified.apiVersion}',
            ),
          if (_error != null) InlineMessage.error(_error!),
        ],
        actions: [
          AnticButton(
            key: const ValueKey('connect-verify'),
            label: 'Verify connection',
            icon: Icons.wifi_tethering_rounded,
            variant: AnticButtonVariant.outline,
            busy: _phase == _Phase.verifying,
            onPressed: _phase == _Phase.connecting ? null : _verify,
          ),
          AnticButton(
            key: const ValueKey('connect-submit'),
            label: 'Connect Workspace',
            icon: Icons.link_rounded,
            busy: _phase == _Phase.connecting,
            onPressed: verified == null ? null : _connect,
          ),
        ],
      ),
    );
  }
}
