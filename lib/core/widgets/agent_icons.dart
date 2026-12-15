import 'package:material_ui/material_ui.dart';

class AgentIconDef {
  const AgentIconDef({
    required this.key,
    required this.label,
    required this.category,
    required this.icon,
  });

  final String key;
  final String label;
  final String category;
  final IconData icon;
}

/// Categorized vector icon catalog for agents (all 8 categories).
abstract final class AgentIconCatalog {
  static const List<String> categories = [
    'Intelligence',
    'Research',
    'Development',
    'Data',
    'Automation',
    'Communication',
    'General',
    'System',
  ];

  static const List<AgentIconDef> all = [
    // Intelligence
    AgentIconDef(key: 'intel.spark', label: 'Core Spark', category: 'Intelligence', icon: Icons.auto_awesome_rounded),
    AgentIconDef(key: 'intel.brain', label: 'Reasoning', category: 'Intelligence', icon: Icons.psychology_outlined),
    AgentIconDef(key: 'intel.memory', label: 'Memory', category: 'Intelligence', icon: Icons.layers_outlined),
    AgentIconDef(key: 'intel.hub', label: 'Orchestrator', category: 'Intelligence', icon: Icons.hub_outlined),
    AgentIconDef(key: 'intel.insight', label: 'Insight', category: 'Intelligence', icon: Icons.lightbulb_outline_rounded),
    // Research
    AgentIconDef(key: 'research.target', label: 'Research', category: 'Research', icon: Icons.track_changes_rounded),
    AgentIconDef(key: 'research.web', label: 'Web Search', category: 'Research', icon: Icons.language_rounded),
    AgentIconDef(key: 'research.book', label: 'Academic', category: 'Research', icon: Icons.menu_book_outlined),
    AgentIconDef(key: 'research.science', label: 'Discovery', category: 'Research', icon: Icons.biotech_outlined),
    AgentIconDef(key: 'research.search', label: 'Investigate', category: 'Research', icon: Icons.manage_search_rounded),
    // Development
    AgentIconDef(key: 'dev.code', label: 'Code', category: 'Development', icon: Icons.code_rounded),
    AgentIconDef(key: 'dev.terminal', label: 'Terminal', category: 'Development', icon: Icons.terminal_rounded),
    AgentIconDef(key: 'dev.bug', label: 'Debugger', category: 'Development', icon: Icons.bug_report_outlined),
    AgentIconDef(key: 'dev.build', label: 'Builder', category: 'Development', icon: Icons.construction_rounded),
    AgentIconDef(key: 'dev.api', label: 'API', category: 'Development', icon: Icons.api_rounded),
    // Data
    AgentIconDef(key: 'data.chart', label: 'Analysis', category: 'Data', icon: Icons.bar_chart_rounded),
    AgentIconDef(key: 'data.db', label: 'Extraction', category: 'Data', icon: Icons.storage_rounded),
    AgentIconDef(key: 'data.report', label: 'Report', category: 'Data', icon: Icons.description_outlined),
    AgentIconDef(key: 'data.query', label: 'Query', category: 'Data', icon: Icons.table_chart_outlined),
    AgentIconDef(key: 'data.timeline', label: 'Trends', category: 'Data', icon: Icons.show_chart_rounded),
    // Automation
    AgentIconDef(key: 'auto.bolt', label: 'Execution', category: 'Automation', icon: Icons.bolt_rounded),
    AgentIconDef(key: 'auto.play', label: 'Task Runner', category: 'Automation', icon: Icons.play_arrow_outlined),
    AgentIconDef(key: 'auto.gear', label: 'Automation', category: 'Automation', icon: Icons.settings_suggest_outlined),
    AgentIconDef(key: 'auto.link', label: 'Integrations', category: 'Automation', icon: Icons.link_rounded),
    AgentIconDef(key: 'auto.schedule', label: 'Scheduler', category: 'Automation', icon: Icons.schedule_rounded),
    // Communication
    AgentIconDef(key: 'comm.chat', label: 'Chat', category: 'Communication', icon: Icons.chat_bubble_outline_rounded),
    AgentIconDef(key: 'comm.edit', label: 'Creation', category: 'Communication', icon: Icons.edit_outlined),
    AgentIconDef(key: 'comm.write', label: 'Writer', category: 'Communication', icon: Icons.article_outlined),
    AgentIconDef(key: 'comm.media', label: 'Media', category: 'Communication', icon: Icons.image_outlined),
    AgentIconDef(key: 'comm.mail', label: 'Outreach', category: 'Communication', icon: Icons.mail_outline_rounded),
    // General
    AgentIconDef(key: 'gen.cube', label: 'Context', category: 'General', icon: Icons.view_in_ar_outlined),
    AgentIconDef(key: 'gen.folder', label: 'Knowledge', category: 'General', icon: Icons.folder_outlined),
    AgentIconDef(key: 'gen.star', label: 'Assistant', category: 'General', icon: Icons.star_outline_rounded),
    AgentIconDef(key: 'gen.copy', label: 'Optimizer', category: 'General', icon: Icons.tune_rounded),
    AgentIconDef(key: 'gen.compass', label: 'Navigator', category: 'General', icon: Icons.explore_outlined),
    // System
    AgentIconDef(key: 'sys.shield', label: 'Security', category: 'System', icon: Icons.shield_outlined),
    AgentIconDef(key: 'sys.dns', label: 'Server', category: 'System', icon: Icons.dns_outlined),
    AgentIconDef(key: 'sys.memory', label: 'Runtime', category: 'System', icon: Icons.memory_rounded),
    AgentIconDef(key: 'sys.key', label: 'Permissions', category: 'System', icon: Icons.vpn_key_outlined),
    AgentIconDef(key: 'sys.monitor', label: 'Telemetry', category: 'System', icon: Icons.monitor_heart_outlined),
  ];

  static final Map<String, IconData> _byKey = {
    for (final d in all) d.key: d.icon,
  };

  static IconData resolve(String key) =>
      _byKey[key] ?? Icons.auto_awesome_rounded;

  static List<AgentIconDef> byCategory(String category) =>
      all.where((d) => d.category == category).toList(growable: false);
}
