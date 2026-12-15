/// Role of an agent inside the workspace hierarchy.
enum AgentType {
  rootOrchestrator('root_orchestrator', 'Root Orchestrator'),
  orchestrator('orchestrator', 'Orchestrator'),
  specialized('specialized', 'Agent');

  const AgentType(this.wireName, this.label);

  final String wireName;
  final String label;

  bool get isOrchestrator =>
      this == AgentType.rootOrchestrator || this == AgentType.orchestrator;

  static AgentType fromWire(String value) => AgentType.values.firstWhere(
    (e) => e.wireName == value,
    orElse: () => AgentType.specialized,
  );
}

enum AgentStatus {
  active('active', 'Active'),
  idle('idle', 'Idle'),
  paused('paused', 'Paused'),
  error('error', 'Error');

  const AgentStatus(this.wireName, this.label);

  final String wireName;
  final String label;

  static AgentStatus fromWire(String value) => AgentStatus.values.firstWhere(
    (e) => e.wireName == value,
    orElse: () => AgentStatus.idle,
  );
}

/// Non-hierarchical relationships visualized distinctly in Graph View.
///
/// Parent-child hierarchy is stored on `Agent.parentId` and does NOT
/// automatically grant communication permission.
enum RelationshipType {
  delegation('delegation', 'Delegation'),
  communication('communication', 'Communication'),
  dependency('dependency', 'Dependency'),
  sharedResource('shared_resource', 'Shared Resource');

  const RelationshipType(this.wireName, this.label);

  final String wireName;
  final String label;

  static RelationshipType fromWire(String value) =>
      RelationshipType.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => RelationshipType.communication,
      );
}

enum HierarchyViewMode {
  radial('radial', 'Radial'),
  tree('tree', 'Tree'),
  graph('graph', 'Graph');

  const HierarchyViewMode(this.wireName, this.label);

  final String wireName;
  final String label;

  static HierarchyViewMode fromWire(String value) =>
      HierarchyViewMode.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => HierarchyViewMode.radial,
      );
}

enum TreeOrientation { vertical, horizontal }

enum SidebarDockSide {
  left('left'),
  right('right'),
  top('top'),
  bottom('bottom');

  const SidebarDockSide(this.wireName);

  final String wireName;

  bool get isHorizontal =>
      this == SidebarDockSide.top || this == SidebarDockSide.bottom;

  static SidebarDockSide fromWire(String? value) =>
      SidebarDockSide.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => SidebarDockSide.left,
      );
}

enum StudioSection { agentStudio, models, workspace, settings }

/// Channel separating human-to-agent chats from agent-to-agent delegations.
enum ConversationChannel {
  human('human', 'Human'),
  agent('agent', 'Agent');

  const ConversationChannel(this.wireName, this.label);

  final String wireName;
  final String label;

  static ConversationChannel fromWire(String value) =>
      ConversationChannel.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => ConversationChannel.human,
      );
}

enum ConversationFilter {
  mixed('Mixed'),
  human('Human'),
  agent('Agent');

  const ConversationFilter(this.label);

  final String label;
}

enum ChatWindowDock { floating, left, right, bottom }

enum AgentPanelTab {
  chat('chat', 'Chat'),
  configure('configure', 'Configure');

  const AgentPanelTab(this.wireName, this.label);

  final String wireName;
  final String label;

  static AgentPanelTab fromWire(String? value) =>
      AgentPanelTab.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => AgentPanelTab.chat,
      );
}

enum AgentPanelDock {
  floating('floating'),
  left('left'),
  right('right'),
  bottom('bottom');

  const AgentPanelDock(this.wireName);

  final String wireName;

  static AgentPanelDock fromWire(String? value) =>
      AgentPanelDock.values.firstWhere(
        (e) => e.wireName == value,
        orElse: () => AgentPanelDock.floating,
      );
}
