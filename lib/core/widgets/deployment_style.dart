import 'package:material_ui/material_ui.dart';

import '../../domain/workspace/deployment.dart';
import '../theme/antic_colors.dart';
import '../theme/antic_theme.dart';

/// Visual vocabulary for deployment types.
extension DeploymentStyle on DeploymentType {
  String get label => switch (this) {
    DeploymentType.local => 'Local',
    DeploymentType.cloud => 'Cloud',
    DeploymentType.custom => 'Connected',
  };

  IconData get icon => switch (this) {
    DeploymentType.local => Icons.desktop_windows_outlined,
    DeploymentType.cloud => Icons.cloud_outlined,
    DeploymentType.custom => Icons.link_rounded,
  };

  /// Icon for the workspace avatar in lists.
  IconData get avatarIcon => switch (this) {
    DeploymentType.local => Icons.view_in_ar_outlined,
    DeploymentType.cloud => Icons.cloud_outlined,
    DeploymentType.custom => Icons.link_rounded,
  };

  Color get accent => switch (this) {
    DeploymentType.local => AnticColors.softEmerald,
    DeploymentType.cloud => AnticColors.steelBright,
    DeploymentType.custom => AnticColors.heritageGold,
  };

  Color get baseAccent => switch (this) {
    DeploymentType.local => AnticColors.deepEmerald,
    DeploymentType.cloud => AnticColors.steel,
    DeploymentType.custom => AnticColors.heritageBronze,
  };
}

extension ConnectionStatusStyle on ConnectionStatus {
  String get label => switch (this) {
    ConnectionStatus.ready => 'Ready',
    ConnectionStatus.missing => 'Folder missing',
    ConnectionStatus.notVerified => 'Not verified',
    ConnectionStatus.online => 'Online',
    ConnectionStatus.unreachable => 'Unreachable',
    ConnectionStatus.unauthorized => 'Sign-in required',
  };

  Color get color => switch (this) {
    ConnectionStatus.ready ||
    ConnectionStatus.online => AnticColors.heritageGold,
    ConnectionStatus.notVerified => AnticColors.textMuted,
    ConnectionStatus.missing ||
    ConnectionStatus.unreachable ||
    ConnectionStatus.unauthorized => AnticColors.danger,
  };
}

/// Rounded pill showing a deployment type.
class DeploymentBadge extends StatelessWidget {
  const DeploymentBadge(this.type, {super.key});

  final DeploymentType type;

  @override
  Widget build(BuildContext context) {
    final c = type.accent;
    final base = type.baseAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: base.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: base.withValues(alpha: 0.65)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: 13, color: c),
          const SizedBox(width: 6),
          Text(
            type.label,
            style: TextStyle(
              fontSize: 12,
              color: c,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dot + label connection indicator.
class ConnectionIndicator extends StatelessWidget {
  const ConnectionIndicator(this.status, {super.key, this.compact = false});

  final ConnectionStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: status.color, shape: BoxShape.circle),
    );
    if (compact) {
      return Tooltip(
        message: status.label,
        child: Semantics(label: status.label, child: dot),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        const SizedBox(width: 6),
        Text(
          status.label,
          style: TextStyle(fontSize: 12, color: status.color),
        ),
      ],
    );
  }
}

