import 'package:material_ui/material_ui.dart';

/// DRY obscured input field with a built-in show/hide visibility eye toggle.
/// Used across all password, API key, access token, and credential fields so
/// no secret input ever lacks a consistent visibility toggle.
class AnticSecretField extends StatefulWidget {
  const AnticSecretField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.decoration,
    this.textInputAction,
    this.onSubmitted,
    this.onChanged,
    this.enabled = true,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final InputDecoration decoration;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  State<AnticSecretField> createState() => _AnticSecretFieldState();
}

class _AnticSecretFieldState extends State<AnticSecretField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: widget.fieldKey,
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _obscure,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      onChanged: widget.onChanged,
      decoration: widget.decoration.copyWith(
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Show secret' : 'Hide secret',
          icon: Icon(
            _obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 18,
          ),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
    );
  }
}
