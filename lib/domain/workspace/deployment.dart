/// Where a workspace's authoritative data and agent runtime live.
///
/// One workspace has exactly one deployment location (no hybrid placement).
enum DeploymentType {
  /// Database and files on this device, local runtime.
  local('local'),

  /// Hosted remotely; the app talks to it through the ANTIC API.
  cloud('cloud'),

  /// An existing ANTIC installation or a user-operated server.
  custom('custom');

  const DeploymentType(this.wireName);

  /// Stable identifier used in persistence and the portable export format.
  /// Never rename: stored data depends on it.
  final String wireName;

  static DeploymentType fromWire(String value) => DeploymentType.values
      .firstWhere((e) => e.wireName == value, orElse: () => DeploymentType.local);
}

/// Last known reachability of a workspace.
///
/// Remote workspaces are never reported as [online] without a successful
/// verification round-trip.
enum ConnectionStatus {
  /// Local workspace folder exists and is readable.
  ready('ready'),

  /// Local workspace folder is missing or inaccessible.
  missing('missing'),

  /// Remote workspace registered but not verified in this session.
  notVerified('not_verified'),

  /// Remote workspace answered a verification request.
  online('online'),

  /// Remote workspace could not be reached.
  unreachable('unreachable'),

  /// Remote workspace rejected the credentials.
  unauthorized('unauthorized');

  const ConnectionStatus(this.wireName);

  final String wireName;

  static ConnectionStatus fromWire(String value) =>
      ConnectionStatus.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => ConnectionStatus.notVerified,
      );
}

/// List filter shown on the onboarding screen.
enum WorkspaceFilter {
  all(null),
  local(DeploymentType.local),
  cloud(DeploymentType.cloud),

  /// Workspaces connected to an existing / user-operated server.
  connected(DeploymentType.custom);

  const WorkspaceFilter(this.deployment);

  /// `null` means no deployment restriction.
  final DeploymentType? deployment;
}

