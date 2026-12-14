import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';

/// Shared layout for the in-panel Create / Join / Connect forms.
class OnboardingFormLayout extends StatelessWidget {
  const OnboardingFormLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.fields,
    required this.actions,
  });

  final String title;
  final String subtitle;
  final List<Widget> fields;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.xs),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 13, color: AnticColors.textSecondary),
          ),
          const SizedBox(height: Gap.lg),
          for (final (i, c) in fields.indexed) ...[
            if (i > 0) const SizedBox(height: Gap.md),
            c,
          ],
          const SizedBox(height: Gap.lg),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: actions,
          ),
        ],
      ),
    );
  }
}

/// Text field wrapper with consistent label + helper styling.
class AnticTextField extends StatelessWidget {
  const AnticTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.helper,
    this.icon,
    this.obscure = false,
    this.autofocus = false,
    this.enabled = true,
    this.maxLength,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helper;
  final IconData? icon;
  final bool obscure;
  final bool autofocus;
  final bool enabled;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      autofocus: autofocus,
      enabled: enabled,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      validator: validator,
      autofillHints: autofillHints,
      autocorrect: false,
      enableSuggestions: !obscure,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
        helperStyle: const TextStyle(color: AnticColors.textMuted, fontSize: 12),
        prefixIcon: icon == null ? null : Icon(icon, size: 19),
        counterText: '',
      ),
    );
  }
}

/// Small link-style toggle used to reveal optional fields.
class RevealLink extends StatelessWidget {
  const RevealLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: AnticColors.gold,
          padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
          minimumSize: const Size(0, 36),
        ),
        icon: const Icon(Icons.add_rounded, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}

String describeError(Object error) {
  final text = error.toString();
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}
