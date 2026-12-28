import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/agent_icons.dart';

/// Categorized vector icon picker (General, Research, Development, Data,
/// Automation, Communication, Intelligence, System).
Future<String?> showAgentIconPicker(
  BuildContext context, {
  required String currentIconKey,
}) => showDialog<String>(
  context: context,
  barrierColor: AnticColors.barrier,
  builder: (_) => _AgentIconPickerDialog(initialKey: currentIconKey),
);

class _AgentIconPickerDialog extends StatefulWidget {
  const _AgentIconPickerDialog({required this.initialKey});

  final String initialKey;

  @override
  State<_AgentIconPickerDialog> createState() => _AgentIconPickerDialogState();
}

class _AgentIconPickerDialogState extends State<_AgentIconPickerDialog> {
  String _category = AgentIconCatalog.categories.first;
  late String _selected = widget.initialKey;

  @override
  Widget build(BuildContext context) {
    final icons = AgentIconCatalog.byCategory(_category);

    return Dialog(
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        side: BorderSide(color: AnticColors.goldLine),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 460),
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Choose Agent Icon',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.marble,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 19),
                    color: AnticColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              DropdownButtonFormField<String>(
                key: const ValueKey('icon-category-dropdown'),
                initialValue: _category,
                isExpanded: true,
                menuMaxHeight: 280,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                items: [
                  for (final cat in AgentIconCatalog.categories)
                    DropdownMenuItem<String>(
                      key: ValueKey('icon-cat-$cat'),
                      value: cat,
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 13,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: Gap.md),
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1,
                  ),
                  itemCount: icons.length,
                  itemBuilder: (context, i) {
                    final def = icons[i];
                    final isSel = def.key == _selected;
                    return Tooltip(
                      message: def.label,
                      child: InkWell(
                        key: ValueKey('icon-opt-${def.key}'),
                        onTap: () {
                          setState(() => _selected = def.key);
                          Navigator.of(context).pop(def.key);
                        },
                        borderRadius: BorderRadius.circular(AnticRadii.control),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              AnticRadii.control,
                            ),
                            color: isSel
                                ? AnticColors.gold.withValues(alpha: 0.18)
                                : AnticColors.canvasBlack.withValues(
                                    alpha: 0.55,
                                  ),
                            border: Border.all(
                              color: isSel
                                  ? AnticColors.gold
                                  : AnticColors.hairline,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                def.icon,
                                size: 22,
                                color: isSel
                                    ? AnticColors.gold
                                    : AnticColors.marble,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                def.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: AnticColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
