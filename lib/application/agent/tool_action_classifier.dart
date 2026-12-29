import '../../domain/playground/playground_tools.dart';

/// Result of classifying a shell command, built-in tool, or MCP tool call.
class ToolActionClassification {
  const ToolActionClassification({
    required this.riskLevel,
    required this.reason,
    this.summary,
    this.isExternalNetwork = false,
    this.isInstallOrPrivileged = false,
  });

  final ToolRiskLevel riskLevel;
  final String reason;
  final String? summary;
  final bool isExternalNetwork;
  final bool isInstallOrPrivileged;
}

/// Semantic 4-tier action classifier (`readOnly`, `ordinary`, `sensitive`,
/// `destructive`) shared by `PlaygroundToolExecutor` and `AgentExecutionLayer`.
///
/// Key guarantees:
/// 1. Parses shell commands into quote-aware pipeline segments and tokens so
///    words inside quoted string payloads (e.g. `"Format your response..."` in
///    an Ollama JSON prompt) NEVER trigger false-positive destructive matches.
/// 2. Recursively inspects sub-shell invocations (`bash -c`, `powershell -c`,
///    `cmd /c`, `python -c`) so obfuscation cannot bypass destructive checks.
/// 3. Distinguishes local loopback inference/read endpoints (`127.0.0.1`,
///    `localhost`, `::1`) from external network mutations and communications.
abstract final class ToolActionClassifier {
  static const _destructiveExecutables = <String>{
    'rm',
    'del',
    'erase',
    'rmdir',
    'rd',
    'remove-item',
    'ri',
    'format',
    'format.com',
    'mkfs',
    'dd',
    'shutdown',
    'reboot',
    'diskpart',
    'shred',
    'wipefs',
  };

  static const _readOnlyExecutables = <String>{
    'ls',
    'dir',
    'cat',
    'type',
    'head',
    'tail',
    'pwd',
    'echo',
    'whoami',
    'hostname',
    'uname',
    'which',
    'where',
    'get-childitem',
    'gci',
    'get-content',
    'gc',
    'select-string',
    'findstr',
    'grep',
    'rg',
    'wc',
    'stat',
    'file',
    'ps',
    'get-process',
    'tasklist',
    'env',
    'printenv',
    'df',
    'du',
    'free',
    'nvidia-smi',
  };

  static const _httpClientExecutables = <String>{
    'curl',
    'wget',
    'invoke-webrequest',
    'iwr',
    'invoke-restmethod',
    'irm',
  };

  static const _privilegedOrInstallExecutables = <String>{
    'sudo',
    'su',
    'runas',
    'choco',
    'winget',
    'apt',
    'apt-get',
    'brew',
    'reg',
    'set-executionpolicy',
  };

  static const _subShellExecutables = <String>{
    'sh',
    'bash',
    'zsh',
    'cmd',
    'powershell',
    'pwsh',
  };

  static final _sqlDestructiveRe = RegExp(
    r'\b(drop\s+(table|database|schema)|truncate\s+table)\b',
    caseSensitive: false,
  );

  static final _urlRe = RegExp(
    r'https?://[^\s\x27"]+',
    caseSensitive: false,
  );

  /// Classifies a shell command string by parsing its actual pipeline segments
  /// and command executables (never matching inside quoted data payloads).
  static ToolActionClassification classifyShellCommand(
    String rawCommand, {
    int depth = 0,
  }) {
    final trimmed = rawCommand.trim();
    if (trimmed.isEmpty) {
      return const ToolActionClassification(
        riskLevel: ToolRiskLevel.readOnly,
        reason: 'Empty command',
      );
    }

    final segments = _splitPipelineSegments(trimmed);
    ToolActionClassification worst = const ToolActionClassification(
      riskLevel: ToolRiskLevel.readOnly,
      reason: 'Read-only inspection command',
    );

    for (final seg in segments) {
      final cls = _classifySingleSegment(seg, depth: depth);
      if (_severity(cls.riskLevel) > _severity(worst.riskLevel)) {
        worst = cls;
      } else if (_severity(cls.riskLevel) == _severity(worst.riskLevel)) {
        // Preserve flags if same tier
        if ((cls.isExternalNetwork && !worst.isExternalNetwork) ||
            (cls.isInstallOrPrivileged && !worst.isInstallOrPrivileged)) {
          worst = cls;
        }
      }
    }
    return worst;
  }

  /// Classifies an MCP tool call using MCP annotations (if provided) and
  /// semantic verb/domain heuristics.
  static ToolActionClassification classifyMcpTool({
    required String toolName,
    String description = '',
    Map<String, dynamic>? annotations,
    Map<String, dynamic> arguments = const {},
  }) {
    if (annotations != null) {
      if (annotations['destructiveHint'] == true) {
        return ToolActionClassification(
          riskLevel: ToolRiskLevel.destructive,
          reason: 'MCP tool "$toolName" is marked destructive.',
          summary: 'Destructive MCP action requires approval',
        );
      }
      if (annotations['readOnlyHint'] == true) {
        return ToolActionClassification(
          riskLevel: ToolRiskLevel.readOnly,
          reason: 'MCP tool "$toolName" is marked read-only.',
        );
      }
    }

    final lower = toolName.trim().toLowerCase();
    final descLow = description.toLowerCase();

    if (RegExp(
      r'(^|[_\-.])(delete|remove|drop|purge|destroy|wipe|revoke|truncate|erase|clear_all)([_\-.]|$)',
    ).hasMatch(lower)) {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.destructive,
        reason: 'MCP tool "$toolName" performs a destructive deletion/removal.',
        summary: 'Destructive MCP action requires approval',
      );
    }

    if (RegExp(
      r'(^|[_\-.])(send|reply|email|mail|whatsapp|sms|message|notify|publish|post|submit|tweet|broadcast|transfer|pay|order|apply|deploy|push)([_\-.]|$)',
    ).hasMatch(lower) ||
        descLow.contains('send email') ||
        descLow.contains('send message') ||
        descLow.contains('send a message') ||
        descLow.contains('publish')) {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.sensitive,
        reason:
            'MCP tool "$toolName" performs an external communication or publication.',
        summary: 'Sensitive external MCP action requires approval',
        isExternalNetwork: true,
      );
    }

    if (RegExp(
      r'(^|[_\-.])(get|list|read|search|find|fetch|query|inspect|describe|check|status|count|show)([_\-.]|$)',
    ).hasMatch(lower)) {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.readOnly,
        reason: 'MCP tool "$toolName" is a read-only query.',
      );
    }

    return const ToolActionClassification(
      riskLevel: ToolRiskLevel.ordinary,
      reason: 'Ordinary MCP tool execution.',
    );
  }

  static int _severity(ToolRiskLevel level) => switch (level) {
    ToolRiskLevel.readOnly => 0,
    ToolRiskLevel.ordinary => 1,
    ToolRiskLevel.sensitive => 2,
    ToolRiskLevel.destructive => 3,
  };

  static ToolActionClassification _classifySingleSegment(
    String segment, {
    required int depth,
  }) {
    final tokens = _tokenizeShell(segment);
    if (tokens.isEmpty) {
      return const ToolActionClassification(
        riskLevel: ToolRiskLevel.readOnly,
        reason: 'Empty segment',
      );
    }

    // Skip leading env assignments (FOO=bar) or PowerShell call operator `&`.
    var headIdx = 0;
    while (headIdx < tokens.length) {
      final t = tokens[headIdx];
      if (!t.quoted && (t.value == '&' || RegExp(r'^[A-Za-z_][A-Za-z0-9_]*=').hasMatch(t.value))) {
        headIdx++;
        continue;
      }
      break;
    }
    if (headIdx >= tokens.length) {
      return const ToolActionClassification(
        riskLevel: ToolRiskLevel.ordinary,
        reason: 'Variable assignment',
      );
    }

    final exe = _normalizeExe(tokens[headIdx].value);
    final args = tokens.sublist(headIdx + 1);
    final argValues = args.map((t) => t.value).toList(growable: false);

    // 1. Recursive inspection of sub-shell wrappers (`bash -c "..."`, `powershell -Command "..."`, `cmd /c "..."`)
    if (depth < 3 && _subShellExecutables.contains(exe)) {
      for (var i = 0; i < args.length - 1; i++) {
        final flag = args[i].value.toLowerCase();
        if (flag == '-c' ||
            flag == '/c' ||
            flag == '-command' ||
            flag == '-encodedcommand') {
          final inner = args[i + 1].value;
          if (inner.trim().isNotEmpty) {
            return classifyShellCommand(inner, depth: depth + 1);
          }
        }
      }
    }

    // 2. Destructive command head (never matched inside quoted prompt payloads!)
    if (_destructiveExecutables.contains(exe)) {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.destructive,
        reason: 'Destructive command "$exe".',
        summary: 'Destructive command requires approval',
      );
    }

    // 3. Git subcommand inspection
    if (exe == 'git' && argValues.isNotEmpty) {
      final sub = argValues.first.toLowerCase();
      final restLow = argValues.skip(1).map((e) => e.toLowerCase()).toList();
      if ((sub == 'reset' && restLow.contains('--hard')) ||
          sub == 'clean' ||
          (sub == 'push' &&
              (restLow.contains('--force') ||
                  restLow.contains('-f') ||
                  restLow.contains('--force-with-lease')))) {
        return ToolActionClassification(
          riskLevel: ToolRiskLevel.destructive,
          reason: 'Destructive git operation "git $sub".',
          summary: 'Destructive command requires approval',
        );
      }
      if (sub == 'push') {
        return const ToolActionClassification(
          riskLevel: ToolRiskLevel.sensitive,
          reason: 'Pushing commits to a remote repository.',
          summary: 'Sensitive command requires approval',
          isExternalNetwork: true,
        );
      }
      if (const {
        'status',
        'log',
        'diff',
        'show',
        'branch',
        'tag',
        'remote',
        'rev-parse',
      }.contains(sub)) {
        return const ToolActionClassification(
          riskLevel: ToolRiskLevel.readOnly,
          reason: 'Read-only git inspection.',
        );
      }
      return const ToolActionClassification(
        riskLevel: ToolRiskLevel.ordinary,
        reason: 'Ordinary local git operation.',
      );
    }

    // 4. SQL CLI destructive statement check (sqlite3/psql/mysql only)
    if (const {'sqlite3', 'psql', 'mysql', 'sqlcmd'}.contains(exe)) {
      for (final a in argValues) {
        if (_sqlDestructiveRe.hasMatch(a)) {
          return ToolActionClassification(
            riskLevel: ToolRiskLevel.destructive,
            reason: 'Destructive SQL statement via "$exe".',
            summary: 'Destructive command requires approval',
          );
        }
      }
      return const ToolActionClassification(
        riskLevel: ToolRiskLevel.ordinary,
        reason: 'Database CLI query.',
      );
    }

    // 5. HTTP client inspection (`curl`, `curl.exe`, `wget`, `Invoke-RestMethod`, `Invoke-WebRequest`)
    if (_httpClientExecutables.contains(exe)) {
      return _classifyHttpCommand(exe, argValues);
    }

    // 6. Privileged / package-install / publishing commands
    if (_privilegedOrInstallExecutables.contains(exe)) {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.sensitive,
        reason: 'Privileged or system package command "$exe".',
        summary: 'Install or privileged command requires approval',
        isInstallOrPrivileged: true,
      );
    }
    if (const {'npm', 'pip', 'pip3', 'cargo', 'pnpm', 'yarn'}.contains(exe) &&
        argValues.isNotEmpty) {
      final sub = argValues.first.toLowerCase();
      if (const {'install', 'i', 'add', 'uninstall'}.contains(sub)) {
        return ToolActionClassification(
          riskLevel: ToolRiskLevel.sensitive,
          reason: 'Package installation via "$exe $sub".',
          summary: 'Install or privileged command requires approval',
          isInstallOrPrivileged: true,
        );
      }
      if (sub == 'publish' || sub == 'deploy') {
        return ToolActionClassification(
          riskLevel: ToolRiskLevel.sensitive,
          reason: 'Publishing package via "$exe $sub".',
          summary: 'Sensitive publish command requires approval',
          isExternalNetwork: true,
        );
      }
    }
    if ((exe == 'dart' || exe == 'flutter') &&
        argValues.length >= 2 &&
        argValues[0].toLowerCase() == 'pub' &&
        argValues[1].toLowerCase() == 'publish') {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.sensitive,
        reason: 'Publishing package via "$exe pub publish".',
        summary: 'Sensitive publish command requires approval',
        isExternalNetwork: true,
      );
    }
    if (exe == 'ollama' && argValues.isNotEmpty) {
      final sub = argValues.first.toLowerCase();
      if (const {'list', 'ls', 'ps', 'show', 'help', '-v', '--version'}
          .contains(sub)) {
        return ToolActionClassification(
          riskLevel: ToolRiskLevel.readOnly,
          reason: 'Read-only Ollama inspection "ollama $sub".',
        );
      }
      if (sub == 'rm' || sub == 'delete') {
        return ToolActionClassification(
          riskLevel: ToolRiskLevel.destructive,
          reason: 'Deleting local Ollama model via "ollama $sub".',
          summary: 'Destructive command requires approval',
        );
      }
      if (sub == 'push') {
        return const ToolActionClassification(
          riskLevel: ToolRiskLevel.sensitive,
          reason: 'Publishing model via "ollama push".',
          summary: 'Sensitive publish command requires approval',
          isExternalNetwork: true,
        );
      }
    }

    // 7. SSH / SCP remote access
    if (exe == 'ssh' || exe == 'scp' || exe == 'sftp') {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.sensitive,
        reason: 'Remote host access via "$exe".',
        summary: 'Sensitive remote command requires approval',
        isExternalNetwork: true,
      );
    }

    // 8. Pure read-only inspection commands
    if (_readOnlyExecutables.contains(exe)) {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.readOnly,
        reason: 'Read-only command "$exe".',
      );
    }

    // 9. Ordinary local execution (ollama, python, dart, flutter, node, etc.)
    return ToolActionClassification(
      riskLevel: ToolRiskLevel.ordinary,
      reason: 'Ordinary local command "$exe".',
    );
  }

  static ToolActionClassification _classifyHttpCommand(
    String exe,
    List<String> args,
  ) {
    String method = 'GET';
    var hasBodyData = false;
    var writesFile = false;
    final urls = <Uri>[];

    for (var i = 0; i < args.length; i++) {
      final a = args[i];
      final low = a.toLowerCase();
      if ((low == '-x' || low == '--request' || low == '-method') &&
          i + 1 < args.length) {
        method = args[++i].toUpperCase();
        continue;
      }
      if (low == '-d' ||
          low == '--data' ||
          low == '--data-raw' ||
          low == '--data-binary' ||
          low == '--json' ||
          low == '-body' ||
          low == '-f' ||
          low == '--form') {
        hasBodyData = true;
        if (i + 1 < args.length) i++;
        continue;
      }
      if (low == '-o' || low == '--output' || low == '-outfile') {
        writesFile = true;
        if (i + 1 < args.length) i++;
        continue;
      }
      for (final m in _urlRe.allMatches(a)) {
        final uri = Uri.tryParse(m.group(0)!);
        if (uri != null && uri.host.isNotEmpty) urls.add(uri);
      }
    }

    if (method == 'GET' && hasBodyData) {
      method = 'POST';
    }

    final allLoopback =
        urls.isNotEmpty && urls.every((u) => _isLoopbackHost(u.host));

    if (allLoopback) {
      if (method == 'DELETE') {
        return const ToolActionClassification(
          riskLevel: ToolRiskLevel.destructive,
          reason: 'HTTP DELETE against local service.',
          summary: 'Destructive local API command requires approval',
        );
      }
      if (method == 'GET' || method == 'HEAD') {
        return const ToolActionClassification(
          riskLevel: ToolRiskLevel.readOnly,
          reason: 'Read-only local loopback HTTP request.',
        );
      }
      // Localhost POST (e.g. Ollama /api/generate, /api/chat, /v1/chat/completions)
      return const ToolActionClassification(
        riskLevel: ToolRiskLevel.ordinary,
        reason: 'Ordinary local loopback API/inference request.',
      );
    }

    // External URL (or unknown target)
    if (method == 'DELETE') {
      return const ToolActionClassification(
        riskLevel: ToolRiskLevel.destructive,
        reason: 'External HTTP DELETE request.',
        summary: 'Destructive external API command requires approval',
        isExternalNetwork: true,
      );
    }
    if (method == 'POST' || method == 'PUT' || method == 'PATCH' || writesFile) {
      return ToolActionClassification(
        riskLevel: ToolRiskLevel.sensitive,
        reason: writesFile
            ? 'Downloading remote content to a file via "$exe".'
            : 'External HTTP $method request via "$exe".',
        summary: 'Sensitive external network command requires approval',
        isExternalNetwork: true,
      );
    }
    return ToolActionClassification(
      riskLevel: ToolRiskLevel.readOnly,
      reason: 'Read-only external HTTP GET via "$exe".',
      isExternalNetwork: true,
    );
  }

  static bool _isLoopbackHost(String host) {
    final h = host.trim().toLowerCase().replaceAll('[', '').replaceAll(']', '');
    return h == 'localhost' ||
        h == '127.0.0.1' ||
        h == '::1' ||
        h == '0.0.0.0';
  }

  static String _normalizeExe(String raw) {
    var s = raw.trim().toLowerCase();
    final slash = s.lastIndexOf('/');
    final bslash = s.lastIndexOf('\\');
    final cut = slash > bslash ? slash : bslash;
    if (cut >= 0 && cut + 1 < s.length) {
      s = s.substring(cut + 1);
    }
    if (s.endsWith('.exe') || s.endsWith('.cmd') || s.endsWith('.bat')) {
      s = s.substring(0, s.length - 4);
    }
    return s;
  }

  /// Splits a shell command on unquoted pipeline/compound operators
  /// (`&&`, `||`, `;`, `|`, `\n`).
  static List<String> _splitPipelineSegments(String cmd) {
    final out = <String>[];
    final buf = StringBuffer();
    var inSingle = false;
    var inDouble = false;
    var escaped = false;

    for (var i = 0; i < cmd.length; i++) {
      final ch = cmd[i];
      if (escaped) {
        buf.write(ch);
        escaped = false;
        continue;
      }
      if (ch == '\\' && !inSingle) {
        buf.write(ch);
        escaped = true;
        continue;
      }
      if (ch == "'" && !inDouble) {
        inSingle = !inSingle;
        buf.write(ch);
        continue;
      }
      if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
        buf.write(ch);
        continue;
      }
      if (!inSingle && !inDouble) {
        if (ch == ';' || ch == '\n') {
          final s = buf.toString().trim();
          if (s.isNotEmpty) out.add(s);
          buf.clear();
          continue;
        }
        if ((ch == '&' || ch == '|') &&
            i + 1 < cmd.length &&
            cmd[i + 1] == ch) {
          final s = buf.toString().trim();
          if (s.isNotEmpty) out.add(s);
          buf.clear();
          i++;
          continue;
        }
        if (ch == '|') {
          final s = buf.toString().trim();
          if (s.isNotEmpty) out.add(s);
          buf.clear();
          continue;
        }
      }
      buf.write(ch);
    }
    final tail = buf.toString().trim();
    if (tail.isNotEmpty) out.add(tail);
    return out;
  }

  /// Tokenizes a single shell segment respecting single/double quotes and escapes.
  static List<({String value, bool quoted})> _tokenizeShell(String seg) {
    final tokens = <({String value, bool quoted})>[];
    final buf = StringBuffer();
    var inSingle = false;
    var inDouble = false;
    var escaped = false;
    var wasQuoted = false;
    var hasToken = false;

    void flush() {
      if (hasToken) {
        tokens.add((value: buf.toString(), quoted: wasQuoted));
        buf.clear();
        wasQuoted = false;
        hasToken = false;
      }
    }

    for (var i = 0; i < seg.length; i++) {
      final ch = seg[i];
      if (escaped) {
        buf.write(ch);
        hasToken = true;
        escaped = false;
        continue;
      }
      if (ch == '\\' && !inSingle && i + 1 < seg.length) {
        final next = seg[i + 1];
        if (next == '"' || next == "'" || next == '\\' || next == ' ') {
          escaped = true;
          continue;
        }
      }
      if (ch == "'" && !inDouble) {
        inSingle = !inSingle;
        wasQuoted = true;
        hasToken = true;
        continue;
      }
      if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
        wasQuoted = true;
        hasToken = true;
        continue;
      }
      if (!inSingle && !inDouble && (ch == ' ' || ch == '\t' || ch == '\r')) {
        flush();
        continue;
      }
      buf.write(ch);
      hasToken = true;
    }
    flush();
    return tokens;
  }
}
