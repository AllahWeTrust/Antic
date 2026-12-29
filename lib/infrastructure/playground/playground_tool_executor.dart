import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../application/agent/tool_action_classifier.dart';
import '../../application/chat/antic_platform_tools.dart';
import '../../application/chat/change_diff_engine.dart';
import '../../application/chat/context_compactor.dart';
import '../../application/security/prompt_injection_guard.dart';
import '../../application/usage/ai_usage_service.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/playground/playground_tools.dart';
import '../../domain/usage/usage_entities.dart';
import '../model/model_provider_gateway.dart';
import 'conversation_retrieval_service.dart';

class _ManagedProcess {
  _ManagedProcess({
    required this.id,
    required this.command,
    required this.process,
    required this.startedAt,
  });

  final String id;
  final String command;
  final Process process;
  final DateTime startedAt;
  final StringBuffer stdoutBuf = StringBuffer();
  final StringBuffer stderrBuf = StringBuffer();
  int? exitCode;
  bool get isRunning => exitCode == null;
}

typedef ToolApprovalCallback = Future<bool> Function(ToolApprovalRequest req);

/// Provider-independent built-in tool executor for Agentic Mode:
/// - Workspace-jailed Filesystem operations
/// - Terminal command & managed process execution
/// - Development helpers (inspect structure, run tests, run build)
/// - Explicit Conversation Recall tools
/// - Optional Web Search
/// Enforces [PlaygroundToolPermissionPolicy] and explicit user approval.
class PlaygroundToolExecutor {
  PlaygroundToolExecutor({
    required this.workspaceId,
    required this.workspaceRootPath,
    required this.retrievalService,
    this.platformBridge,
    this.onSetConversationTitle,
    this.remoteHostResolver,
    Dio? dio,
  }) : _dio = dio ?? Dio();

  final String workspaceId;
  final String workspaceRootPath;
  final ConversationRetrievalService retrievalService;
  final AnticPlatformToolBridge? platformBridge;
  final Future<void> Function(String newTitle)? onSetConversationTitle;
  final Future<({String origin, String token})?> Function()? remoteHostResolver;
  final Dio _dio;
  static const _uuid = Uuid();
  final Map<String, _ManagedProcess> _processes = {};

  /// Returns the list of tool definitions permitted by [policy].
  List<AnticToolDefinition> availableTools(
    PlaygroundToolPermissionPolicy policy,
  ) {
    final tools = <AnticToolDefinition>[];
    // Expose live ANTIC platform discovery & configuration tools first so
    // models discover ANTIC's real APIs, agents, models, and settings directly.
    if (platformBridge != null) {
      tools.addAll(AnticPlatformToolBridge.toolDefinitions());
    }
    // Place conversation recall tools next so smaller models (e.g. 3B) see
    // them immediately when asked about previous chats instead of misusing run_command.
    if (policy.allowConversationRecall) {
      tools.addAll(ConversationRetrievalService.toolDefinitions);
    }
    final pathScopeHint = policy.allowOutsideWorkspaceAccess
        ? 'Relative path inside workspace or any full absolute path on this machine (e.g. Desktop, Documents)'
        : 'Relative path inside workspace (default ".")';
    final scopeNoun = policy.allowOutsideWorkspaceAccess
        ? 'in the workspace or at any absolute path on this machine'
        : 'inside the workspace';

    final hasHostOsAccess = !kIsWeb || remoteHostResolver != null;

    if (hasHostOsAccess && policy.allowFilesystemRead) {
      tools.addAll([
        AnticToolDefinition(
          name: 'list_workspace_files',
          description: 'List files and directories $scopeNoun.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'path': {
                'type': 'string',
                'description': pathScopeHint,
              },
            },
          },
        ),
        AnticToolDefinition(
          name: 'read_file',
          description: 'Read text contents of a file $scopeNoun.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'path': {
                'type': 'string',
                'description': pathScopeHint,
              },
            },
            'required': ['path'],
          },
        ),
        AnticToolDefinition(
          name: 'search_files',
          description:
              'Search text files $scopeNoun for a case-insensitive substring.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'query': {'type': 'string'},
              'path': {
                'type': 'string',
                'description': pathScopeHint,
              },
            },
            'required': ['query'],
          },
        ),
      ]);
    }
    if (hasHostOsAccess && policy.allowFilesystemWrite) {
      tools.addAll([
        AnticToolDefinition(
          name: 'write_file',
          description: 'Create or overwrite a text file $scopeNoun.',
          requiresWrite: true,
          parametersSchema: {
            'type': 'object',
            'properties': {
              'path': {
                'type': 'string',
                'description': pathScopeHint,
              },
              'content': {'type': 'string'},
            },
            'required': ['path', 'content'],
          },
        ),
        AnticToolDefinition(
          name: 'edit_file',
          description:
              'Replace an exact target string in an existing file $scopeNoun.',
          requiresWrite: true,
          parametersSchema: {
            'type': 'object',
            'properties': {
              'path': {
                'type': 'string',
                'description': pathScopeHint,
              },
              'target': {'type': 'string'},
              'replacement': {'type': 'string'},
            },
            'required': ['path', 'target', 'replacement'],
          },
        ),
        AnticToolDefinition(
          name: 'move_file',
          description: 'Move or rename a file $scopeNoun.',
          requiresWrite: true,
          parametersSchema: {
            'type': 'object',
            'properties': {
              'from': {'type': 'string', 'description': pathScopeHint},
              'to': {'type': 'string', 'description': pathScopeHint},
            },
            'required': ['from', 'to'],
          },
        ),
      ]);
    }
    if (hasHostOsAccess && policy.allowFilesystemDelete) {
      tools.add(
        AnticToolDefinition(
          name: 'delete_file',
          description:
              'Delete a file $scopeNoun (requires explicit user confirmation).',
          requiresDelete: true,
          parametersSchema: {
            'type': 'object',
            'properties': {
              'path': {'type': 'string', 'description': pathScopeHint},
            },
            'required': ['path'],
          },
        ),
      );
    }
    if (hasHostOsAccess && policy.allowTerminal) {
      tools.addAll(const [
        AnticToolDefinition(
          name: 'run_command',
          description:
              'Execute a shell command inside the workspace directory and return stdout, stderr, and exit code.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'command': {'type': 'string'},
              'background': {
                'type': 'boolean',
                'description': 'Run as a managed background process',
              },
            },
            'required': ['command'],
          },
        ),
        AnticToolDefinition(
          name: 'list_processes',
          description: 'List managed background processes started in this session.',
          parametersSchema: {'type': 'object', 'properties': {}},
        ),
        AnticToolDefinition(
          name: 'inspect_process',
          description: 'Inspect output and exit status of a managed process.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'process_id': {'type': 'string'},
            },
            'required': ['process_id'],
          },
        ),
        AnticToolDefinition(
          name: 'stop_process',
          description: 'Terminate a running managed process.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'process_id': {'type': 'string'},
            },
            'required': ['process_id'],
          },
        ),
      ]);
    }
    if (hasHostOsAccess && policy.allowDevTools) {
      tools.addAll(const [
        AnticToolDefinition(
          name: 'inspect_project_structure',
          description: 'Inspect top-level files and folders in the workspace.',
          parametersSchema: {'type': 'object', 'properties': {}},
        ),
        AnticToolDefinition(
          name: 'run_tests',
          description: 'Run the workspace test command.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'command': {
                'type': 'string',
                'description': 'Optional explicit test command',
              },
            },
          },
        ),
        AnticToolDefinition(
          name: 'run_build',
          description: 'Run the workspace build command.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'command': {'type': 'string'},
            },
            'required': ['command'],
          },
        ),
      ]);
    }
    if (onSetConversationTitle != null) {
      tools.add(
        const AnticToolDefinition(
          name: 'set_conversation_title',
          description:
              'Set or update the current conversation title (2-5 concise words) whenever a new topic starts or shifts.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'title': {
                'type': 'string',
                'description': 'Short 2-5 word title summarizing the conversation',
              },
            },
            'required': ['title'],
          },
        ),
      );
    }
    if (policy.allowWebSearch) {
      tools.add(
        const AnticToolDefinition(
          name: 'web_search',
          description: 'Query a web search endpoint (requires network permission).',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'query': {'type': 'string'},
            },
            'required': ['query'],
          },
        ),
      );
      tools.add(
        const AnticToolDefinition(
          name: 'fetch_url',
          description:
              'Fetch a public HTTP/HTTPS webpage or JSON endpoint and return clean readable text.',
          parametersSchema: {
            'type': 'object',
            'properties': {
              'url': {
                'type': 'string',
                'description': 'Full http:// or https:// URL.',
              },
            },
            'required': ['url'],
          },
        ),
      );
    }
    return tools;
  }

  /// Resolves symlinks on [path] (including dangling symlinks or nearest
  /// existing ancestors) so symlinked paths cannot escape [workspaceRootPath].
  String _resolveRealPath(String path, {int depth = 0}) {
    final canonical = p.canonicalize(path);
    if (depth > 16) return canonical;
    try {
      final type = FileSystemEntity.typeSync(canonical, followLinks: false);
      if (type == FileSystemEntityType.link) {
        try {
          return p.canonicalize(File(canonical).resolveSymbolicLinksSync());
        } catch (_) {
          // Dangling symlink: resolve its raw target so it cannot point outside.
          final target = Link(canonical).targetSync();
          final resolvedTarget = p.isAbsolute(target)
              ? target
              : p.join(p.dirname(canonical), target);
          return _resolveRealPath(resolvedTarget, depth: depth + 1);
        }
      }
      if (type != FileSystemEntityType.notFound) {
        return p.canonicalize(File(canonical).resolveSymbolicLinksSync());
      }
      var current = p.dirname(canonical);
      final trailing = <String>[p.basename(canonical)];
      while (current.isNotEmpty && current != p.dirname(current)) {
        final ancestorType = FileSystemEntity.typeSync(
          current,
          followLinks: false,
        );
        if (ancestorType != FileSystemEntityType.notFound) {
          final realParent = _resolveRealPath(current, depth: depth + 1);
          return p.canonicalize(p.joinAll([realParent, ...trailing.reversed]));
        }
        trailing.add(p.basename(current));
        current = p.dirname(current);
      }
    } catch (_) {}
    return canonical;
  }

  static bool _isAbsoluteOsPath(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return false;
    if (s.startsWith('/') || s.startsWith(r'\\')) return true;
    return RegExp(r'^[A-Za-z]:[/\\]').hasMatch(s);
  }

  /// Resolves [relativePath] strictly within [workspaceRootPath].
  bool _isOutsideWorkspace(String rawPath) {
    final raw = rawPath.trim().isEmpty ? '.' : rawPath.trim();
    if (kIsWeb) {
      if (_isAbsoluteOsPath(raw)) {
        if (workspaceRootPath.trim().isEmpty) return true;
        final normRoot = workspaceRootPath.trim().replaceAll('\\', '/').toLowerCase();
        final normRaw = raw.replaceAll('\\', '/').toLowerCase();
        return normRaw != normRoot && !normRaw.startsWith('$normRoot/');
      }
      return raw.split(RegExp(r'[/\\]')).contains('..');
    }
    final root = _resolveRealPath(workspaceRootPath);
    final candidate = _resolveRealPath(
      p.isAbsolute(raw) ? raw : p.join(root, raw),
    );
    return candidate != root && !p.isWithin(root, candidate);
  }

  /// Resolves [relativePath] relative to the workspace root, or allows
  /// absolute paths outside the workspace when [allowOutsideWorkspace] is true.
  String _resolveWorkspacePath(
    String relativePath, {
    bool allowOutsideWorkspace = false,
  }) {
    final root = _resolveRealPath(workspaceRootPath);
    final raw = relativePath.trim().isEmpty ? '.' : relativePath.trim();
    final candidate = _resolveRealPath(
      p.isAbsolute(raw) ? raw : p.join(root, raw),
    );
    if (candidate != root && !p.isWithin(root, candidate)) {
      if (!allowOutsideWorkspace) {
        throw Exception(
          'Access denied: "$relativePath" is outside the workspace directory.',
        );
      }
    }
    return candidate;
  }

  /// Rewrites bash-style `&&` outside single/double quotes into PowerShell
  /// `; if ($?) { ... }` (or `; `) without mutating quoted string literals.
  String _normalizeWindowsChaining(String command) {
    final out = StringBuffer();
    var inSingle = false;
    var inDouble = false;
    for (var i = 0; i < command.length; i++) {
      final ch = command[i];
      if (inDouble && (ch == '`' || ch == r'\') && i + 1 < command.length) {
        out.write(ch);
        out.write(command[++i]);
        continue;
      }
      if (ch == "'" && !inDouble) {
        inSingle = !inSingle;
        out.write(ch);
      } else if (ch == '"' && !inSingle) {
        inDouble = !inDouble;
        out.write(ch);
      } else if (!inSingle &&
          !inDouble &&
          ch == '&' &&
          i + 1 < command.length &&
          command[i + 1] == '&') {
        out.write('; ');
        i++;
      } else {
        out.write(ch);
      }
    }
    return out.toString();
  }

  ToolApprovalRequest? _checkApprovalNeeded(
    AnticToolCall call,
    PlaygroundToolPermissionPolicy policy,
  ) {
    if (AnticPlatformToolBridge.handles(call.name) &&
        AnticPlatformToolBridge.isDeleteCall(call) &&
        policy.requireApprovalForDestructive) {
      return ToolApprovalRequest(
        id: _uuid.v4(),
        toolName: call.name,
        summary: 'Destructive ANTIC configuration change requires approval',
        detail: '${call.name}(${jsonEncode(call.arguments)})',
        riskLevel: ToolRiskLevel.destructive,
      );
    }
    if (call.name == 'delete_file') {
      final pathArg = call.arguments['path']?.toString() ?? '';
      return ToolApprovalRequest(
        id: _uuid.v4(),
        toolName: call.name,
        summary: _isOutsideWorkspace(pathArg)
            ? 'Delete file outside the workspace'
            : 'Delete workspace file',
        detail: 'Path: $pathArg',
        riskLevel: ToolRiskLevel.destructive,
      );
    }
    if (const {
      'list_workspace_files',
      'read_file',
      'write_file',
      'edit_file',
      'move_file',
      'search_files',
    }.contains(call.name)) {
      final pathArgs = <String>[
        if (call.arguments['path'] != null) call.arguments['path'].toString(),
        if (call.arguments['from'] != null) call.arguments['from'].toString(),
        if (call.arguments['to'] != null) call.arguments['to'].toString(),
      ];
      final outsidePaths = pathArgs.where(_isOutsideWorkspace).toList();
      if (outsidePaths.isNotEmpty) {
        if (!policy.allowOutsideWorkspaceAccess) {
          return null; // Will be blocked cleanly in _resolveWorkspacePath.
        }
        if (policy.requireApprovalForOutsideWorkspace) {
          final isWrite = const {'write_file', 'edit_file', 'move_file'}
              .contains(call.name);
          return ToolApprovalRequest(
            id: _uuid.v4(),
            toolName: call.name,
            summary: isWrite
                ? 'Write/modify file outside the workspace'
                : 'Read file outside the workspace',
            detail: 'Path: ${outsidePaths.join(" → ")}',
            riskLevel:
                isWrite ? ToolRiskLevel.sensitive : ToolRiskLevel.readOnly,
          );
        }
      }
    }
    if (call.name == 'run_command' ||
        call.name == 'run_tests' ||
        call.name == 'run_build') {
      final cmd = call.arguments['command']?.toString() ?? '';
      final cls = ToolActionClassifier.classifyShellCommand(cmd);
      if (cls.isExternalNetwork) {
        final leak = PromptInjectionGuard.detectSecretExfiltration(cmd);
        if (leak.detected) {
          return ToolApprovalRequest(
            id: _uuid.v4(),
            toolName: call.name,
            summary:
                'Potential secret exfiltration (${leak.findings.join(", ")}) requires approval',
            detail: cmd,
            riskLevel: ToolRiskLevel.destructive,
          );
        }
      }
      if (cls.riskLevel == ToolRiskLevel.destructive &&
          policy.requireApprovalForDestructive) {
        return ToolApprovalRequest(
          id: _uuid.v4(),
          toolName: call.name,
          summary: cls.summary ?? 'Destructive command requires approval',
          detail: cmd,
          riskLevel: ToolRiskLevel.destructive,
        );
      }
      if (cls.riskLevel == ToolRiskLevel.sensitive) {
        if (cls.isInstallOrPrivileged) {
          if (policy.requireApprovalForInstallOrPrivileged) {
            return ToolApprovalRequest(
              id: _uuid.v4(),
              toolName: call.name,
              summary: cls.summary ??
                  'Install or privileged command requires approval',
              detail: cmd,
              riskLevel: ToolRiskLevel.sensitive,
            );
          }
        } else {
          // External mutations (POST/PUT/DELETE), publishing, git push, SSH,
          // and external communications ALWAYS require approval even when
          // routine external read access (`allowExternalNetwork`) is granted.
          return ToolApprovalRequest(
            id: _uuid.v4(),
            toolName: call.name,
            summary: cls.summary ?? 'Sensitive command requires approval',
            detail: cmd,
            riskLevel: ToolRiskLevel.sensitive,
          );
        }
      }
      // External read-only HTTP GET only prompts when network approval is
      // enabled AND web/external access was not already granted.
      if (cls.riskLevel == ToolRiskLevel.readOnly &&
          cls.isExternalNetwork &&
          policy.requireApprovalForNetwork &&
          !policy.allowWebSearch) {
        return ToolApprovalRequest(
          id: _uuid.v4(),
          toolName: call.name,
          summary: 'External network read requires approval',
          detail: cmd,
          riskLevel: ToolRiskLevel.readOnly,
        );
      }
    }
    if ((call.name == 'web_search' || call.name == 'fetch_url') &&
        policy.requireApprovalForNetwork &&
        !policy.allowWebSearch) {
      return ToolApprovalRequest(
        id: _uuid.v4(),
        toolName: call.name,
        summary: 'External web access requires approval',
        detail: call.name == 'fetch_url'
            ? 'URL: ${call.arguments['url']}'
            : 'Query: ${call.arguments['query']}',
        riskLevel: ToolRiskLevel.readOnly,
      );
    }
    return null;
  }

  void _checkAllowedByPolicy(
    String toolName,
    PlaygroundToolPermissionPolicy policy,
  ) {
    if (const {'list_workspace_files', 'read_file', 'search_files'}
            .contains(toolName) &&
        !policy.allowFilesystemRead) {
      throw Exception('Filesystem read is disabled in Tool Permissions.');
    }
    if (const {'write_file', 'edit_file', 'move_file'}.contains(toolName) &&
        !policy.allowFilesystemWrite) {
      throw Exception('Filesystem write is disabled in Tool Permissions.');
    }
    if (toolName == 'delete_file' && !policy.allowFilesystemDelete) {
      throw Exception('Filesystem delete is disabled in Tool Permissions.');
    }
    if (const {'run_command', 'list_processes', 'inspect_process', 'stop_process'}
            .contains(toolName) &&
        !policy.allowTerminal) {
      throw Exception('Terminal execution is disabled in Tool Permissions.');
    }
    if (const {'inspect_project_structure', 'run_tests', 'run_build'}
            .contains(toolName) &&
        !policy.allowDevTools) {
      throw Exception('Development tools are disabled in Tool Permissions.');
    }
    if (retrievalService.handles(toolName) && !policy.allowConversationRecall) {
      throw Exception('Conversation recall is disabled in Tool Permissions.');
    }
    if ((toolName == 'web_search' || toolName == 'fetch_url') &&
        !policy.allowWebSearch) {
      throw Exception('Web access is disabled in Tool Permissions.');
    }
  }

  Future<PlaygroundToolExecutionRecord> executeCall({
    required AnticToolCall call,
    required PlaygroundToolPermissionPolicy policy,
    ToolApprovalCallback? onApprovalRequired,
    CancelToken? cancelToken,
  }) async {
    final sw = Stopwatch()..start();
    final recordId = _uuid.v4();
    final startedAt = DateTime.now();

    try {
      _checkAllowedByPolicy(call.name, policy);
      if (cancelToken?.isCancelled == true) {
        return PlaygroundToolExecutionRecord(
          id: recordId,
          toolName: call.name,
          arguments: call.arguments,
          output: 'Cancelled before execution.',
          status: ToolExecutionStatus.cancelled,
          durationMs: sw.elapsedMilliseconds,
          timestamp: startedAt,
        );
      }

      final approvalReq = _checkApprovalNeeded(call, policy);
      if (approvalReq != null) {
        final approved = onApprovalRequired != null
            ? await onApprovalRequired(approvalReq)
            : false;
        if (!approved) {
          return PlaygroundToolExecutionRecord(
            id: recordId,
            toolName: call.name,
            arguments: call.arguments,
            output: 'Denied by user approval policy (${approvalReq.summary}).',
            status: ToolExecutionStatus.denied,
            durationMs: sw.elapsedMilliseconds,
            timestamp: startedAt,
          );
        }
      }

      final (output, exitCode, diff) = await _dispatch(
        call,
        policy: policy,
        cancelToken: cancelToken,
      );
      sw.stop();
      return PlaygroundToolExecutionRecord(
        id: recordId,
        toolName: call.name,
        arguments: call.arguments,
        output: output,
        exitCode: exitCode,
        status: (exitCode != null && exitCode != 0)
            ? ToolExecutionStatus.failed
            : ToolExecutionStatus.completed,
        durationMs: sw.elapsedMilliseconds,
        timestamp: startedAt,
        diff: diff,
      );
    } catch (e) {
      sw.stop();
      return PlaygroundToolExecutionRecord(
        id: recordId,
        toolName: call.name,
        arguments: call.arguments,
        output: e.toString().replaceFirst('Exception: ', ''),
        status: cancelToken?.isCancelled == true
            ? ToolExecutionStatus.cancelled
            : ToolExecutionStatus.failed,
        durationMs: sw.elapsedMilliseconds,
        timestamp: startedAt,
      );
    }
  }

  Future<(String, int?, AnticChangeDiff?)> _dispatch(
    AnticToolCall call, {
    required PlaygroundToolPermissionPolicy policy,
    CancelToken? cancelToken,
  }) async {
    final allowOutside = policy.allowOutsideWorkspaceAccess;
    if (platformBridge != null && AnticPlatformToolBridge.handles(call.name)) {
      final res = await platformBridge!.executeWithDiff(call);
      return (res.output, null, res.diff);
    }
    if (retrievalService.handles(call.name)) {
      final out = await retrievalService.execute(
        workspaceId: workspaceId,
        toolName: call.name,
        args: call.arguments,
      );
      return (out, null, null);
    }

    const hostOsTools = <String>{
      'list_workspace_files',
      'inspect_project_structure',
      'read_file',
      'write_file',
      'edit_file',
      'delete_file',
      'move_file',
      'search_files',
      'run_command',
      'run_tests',
      'run_build',
    };
    if (kIsWeb && hostOsTools.contains(call.name)) {
      final host = await remoteHostResolver?.call();
      if (host == null || host.origin.trim().isEmpty) {
        throw Exception(
          'No connected ANTIC host server available to run "${call.name}" from Web.',
        );
      }
      final resp = await _dio.post<dynamic>(
        '${host.origin}/api/v1/host/tools/execute',
        data: {
          'workspaceId': workspaceId,
          'workspaceRootPath': workspaceRootPath,
          'toolName': call.name,
          'arguments': call.arguments,
          'allowOutsideWorkspace': allowOutside,
          'allowTerminal': policy.allowTerminal,
        },
        options: Options(
          receiveTimeout: const Duration(minutes: 2),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            if (host.token.isNotEmpty) 'Authorization': 'Bearer ${host.token}',
          },
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      if (resp.statusCode != 200 || resp.data is! Map) {
        final err = resp.data is Map
            ? (resp.data as Map)['error']?.toString()
            : null;
        throw Exception(
          err ?? 'Host tool "${call.name}" failed (HTTP ${resp.statusCode}).',
        );
      }
      final body = Map<String, dynamic>.from(resp.data as Map);
      final outStr = body['output']?.toString() ?? '';
      final exitCode = (body['exitCode'] as num?)?.toInt();
      AnticChangeDiff? remoteDiff;
      if (body['diff'] is Map) {
        final dm = Map<String, dynamic>.from(body['diff'] as Map);
        remoteDiff = AnticChangeDiffEngine.buildDiff(
          id: _uuid.v4(),
          targetPath: dm['targetPath']?.toString() ?? call.name,
          title: dm['title']?.toString() ?? call.name,
          kind: 'file',
          beforeText: dm['beforeText']?.toString() ?? '',
          afterText: dm['afterText']?.toString() ?? '',
        );
      }
      return (outStr, exitCode, remoteDiff);
    }

    switch (call.name) {
      case 'set_conversation_title':
        final title = (call.arguments['title']?.toString() ?? '')
            .replaceAll(RegExp(r'["\n\r]'), ' ')
            .trim();
        if (title.isEmpty) {
          throw Exception('set_conversation_title requires a non-empty "title".');
        }
        await onSetConversationTitle?.call(title);
        return (jsonEncode({'updatedTitle': title}), null, null);

      case 'list_workspace_files':
        if (kIsWeb) {
          throw Exception(
            'Direct OS filesystem access requires ANTIC Desktop. Use antic_discover_platform and antic_manage_* tools from Web.',
          );
        }
        final target = _resolveWorkspacePath(
          call.arguments['path']?.toString() ?? '.',
          allowOutsideWorkspace: allowOutside,
        );
        final dir = Directory(target);
        if (!await dir.exists()) {
          throw Exception('Directory not found: $target');
        }
        final entries = <Map<String, dynamic>>[];
        await for (final entity in dir.list(followLinks: false)) {
          final rel = p.relative(entity.path, from: workspaceRootPath);
          final stat = await entity.stat();
          entries.add({
            'path': rel,
            'type': stat.type == FileSystemEntityType.directory
                ? 'dir'
                : 'file',
            'sizeBytes': stat.size,
          });
          if (entries.length >= 200) break;
        }
        return (jsonEncode({'entries': entries}), null, null);

      case 'read_file':
        final target = _resolveWorkspacePath(
          call.arguments['path']?.toString() ?? '',
          allowOutsideWorkspace: allowOutside,
        );
        final file = File(target);
        if (!await file.exists()) throw Exception('File not found: $target');
        final content = await file.readAsString();
        final clipped = content.length > 24000
            ? '${content.substring(0, 24000)}\n...[truncated]'
            : content;
        return (clipped, null, null);

      case 'write_file':
        final target = _resolveWorkspacePath(
          call.arguments['path']?.toString() ?? '',
          allowOutsideWorkspace: allowOutside,
        );
        final content = call.arguments['content']?.toString() ?? '';
        final file = File(target);
        var beforeText = '';
        if (await file.exists()) {
          try {
            beforeText = await file.readAsString();
          } catch (_) {}
        }
        await file.parent.create(recursive: true);
        await file.writeAsString(content);
        final rel = p.relative(target, from: workspaceRootPath).replaceAll('\\', '/');
        final diff = AnticChangeDiffEngine.buildDiff(
          id: _uuid.v4(),
          targetPath: rel,
          title: p.basename(target),
          kind: 'file',
          beforeText: beforeText,
          afterText: content,
        );
        return (
          jsonEncode({
            'written': rel,
            'bytes': utf8.encode(content).length,
            'addedLines': diff.addedLines,
            'removedLines': diff.removedLines,
          }),
          null,
          diff,
        );

      case 'edit_file':
        final target = _resolveWorkspacePath(
          call.arguments['path']?.toString() ?? '',
          allowOutsideWorkspace: allowOutside,
        );
        final needle = call.arguments['target']?.toString() ?? '';
        final replacement = call.arguments['replacement']?.toString() ?? '';
        final file = File(target);
        if (!await file.exists()) throw Exception('File not found: $target');
        final cur = await file.readAsString();
        if (!cur.contains(needle)) {
          throw Exception('Target text not found in file.');
        }
        final next = cur.replaceFirst(needle, replacement);
        await file.writeAsString(next);
        final rel = p.relative(target, from: workspaceRootPath).replaceAll('\\', '/');
        final diff = AnticChangeDiffEngine.buildDiff(
          id: _uuid.v4(),
          targetPath: rel,
          title: p.basename(target),
          kind: 'file',
          beforeText: cur,
          afterText: next,
        );
        return (
          jsonEncode({
            'edited': rel,
            'addedLines': diff.addedLines,
            'removedLines': diff.removedLines,
          }),
          null,
          diff,
        );

      case 'move_file':
        final from = _resolveWorkspacePath(
          call.arguments['from']?.toString() ?? '',
          allowOutsideWorkspace: allowOutside,
        );
        final to = _resolveWorkspacePath(
          call.arguments['to']?.toString() ?? '',
          allowOutsideWorkspace: allowOutside,
        );
        final src = File(from);
        if (!await src.exists()) throw Exception('Source file not found: $from');
        await File(to).parent.create(recursive: true);
        await src.rename(to);
        return (
          jsonEncode({
            'movedFrom': p.relative(from, from: workspaceRootPath),
            'movedTo': p.relative(to, from: workspaceRootPath),
          }),
          null,
          null,
        );

      case 'delete_file':
        final target = _resolveWorkspacePath(
          call.arguments['path']?.toString() ?? '',
          allowOutsideWorkspace: allowOutside,
        );
        final file = File(target);
        if (!await file.exists()) throw Exception('File not found: $target');
        var beforeText = '';
        try {
          beforeText = await file.readAsString();
        } catch (_) {}
        await file.delete();
        final rel = p.relative(target, from: workspaceRootPath).replaceAll('\\', '/');
        final diff = AnticChangeDiffEngine.buildDiff(
          id: _uuid.v4(),
          targetPath: rel,
          title: p.basename(target),
          kind: 'file',
          beforeText: beforeText,
          afterText: '',
        );
        return (
          jsonEncode({
            'deleted': rel,
            'removedLines': diff.removedLines,
          }),
          null,
          diff,
        );

      case 'search_files':
        final query = (call.arguments['query']?.toString() ?? '').toLowerCase();
        if (query.isEmpty) throw Exception('search_files requires "query".');
        final rootDir = Directory(
          _resolveWorkspacePath(
            call.arguments['path']?.toString() ?? '.',
            allowOutsideWorkspace: allowOutside,
          ),
        );
        final hits = <Map<String, dynamic>>[];
        const excludedDirs = <String>{
          '.git',
          'build',
          '.dart_tool',
          'node_modules',
          '.venv',
          'venv',
          'runtimes',
          '__pycache__',
        };
        const binaryExts = <String>{
          '.png',
          '.jpg',
          '.jpeg',
          '.gif',
          '.webp',
          '.ico',
          '.exe',
          '.dll',
          '.so',
          '.dylib',
          '.onnx',
          '.bin',
          '.safetensors',
          '.gguf',
          '.zip',
          '.gz',
          '.tar',
          '.7z',
          '.pdf',
          '.wav',
          '.mp3',
          '.mp4',
          '.m4a',
          '.db',
          '.sqlite',
        };
        final sep = Platform.pathSeparator;
        final deadline = DateTime.now().add(const Duration(seconds: 8));
        var scannedFiles = 0;
        var truncated = false;
        if (await rootDir.exists()) {
          await for (final ent in rootDir.list(recursive: true, followLinks: false)) {
            if (DateTime.now().isAfter(deadline) || scannedFiles >= 3000) {
              truncated = true;
              break;
            }
            if (ent is! File) continue;
            final lowerPath = ent.path.toLowerCase();
            final parts = lowerPath.split(sep);
            if (parts.any(excludedDirs.contains)) continue;
            final ext = p.extension(lowerPath);
            if (binaryExts.contains(ext)) continue;
            scannedFiles++;
            final stat = await ent.stat();
            if (stat.size > 512 * 1024) continue;
            try {
              final lines = await ent.readAsLines();
              for (var i = 0; i < lines.length; i++) {
                if (lines[i].toLowerCase().contains(query)) {
                  hits.add({
                    'file': p.relative(ent.path, from: workspaceRootPath),
                    'line': i + 1,
                    'text': lines[i].trim(),
                  });
                  if (hits.length >= 40) break;
                }
              }
            } catch (_) {}
            if (hits.length >= 40) break;
          }
        }
        return (
          jsonEncode({
            'matches': hits,
            if (truncated) 'truncated': true,
          }),
          null,
          null,
        );

      case 'inspect_project_structure':
        final dir = Directory(_resolveWorkspacePath('.'));
        if (!await dir.exists()) {
          return (jsonEncode({'exists': false, 'entries': const []}), null, null);
        }
        final top = <String>[];
        await for (final e in dir.list(followLinks: false)) {
          top.add(p.basename(e.path));
        }
        top.sort();
        return (
          jsonEncode({'workspaceRoot': workspaceRootPath, 'entries': top}),
          null,
          null,
        );

      case 'run_tests':
        final cmd = (call.arguments['command']?.toString() ?? '').trim();
        final resolved = cmd.isNotEmpty ? cmd : 'flutter test';
        final r = await _runShellCommand(resolved, background: false, cancelToken: cancelToken);
        return (r.$1, r.$2, null);

      case 'run_build':
        final cmd = (call.arguments['command']?.toString() ?? '').trim();
        if (cmd.isEmpty) throw Exception('run_build requires "command".');
        final r = await _runShellCommand(cmd, background: false, cancelToken: cancelToken);
        return (r.$1, r.$2, null);

      case 'run_command':
        final cmd = (call.arguments['command']?.toString() ?? '').trim();
        if (cmd.isEmpty) throw Exception('run_command requires "command".');
        final bg = call.arguments['background'] == true;
        final r = await _runShellCommand(cmd, background: bg, cancelToken: cancelToken);
        return (r.$1, r.$2, null);

      case 'list_processes':
        return (
          jsonEncode([
            for (final mp in _processes.values)
              {
                'processId': mp.id,
                'command': mp.command,
                'running': mp.isRunning,
                'exitCode': mp.exitCode,
              },
          ]),
          null,
          null,
        );

      case 'inspect_process':
        final pid = call.arguments['process_id']?.toString() ?? '';
        final mp = _processes[pid];
        if (mp == null) throw Exception('Unknown process_id: $pid');
        return (
          jsonEncode({
            'processId': mp.id,
            'command': mp.command,
            'running': mp.isRunning,
            'exitCode': mp.exitCode,
            'stdout': mp.stdoutBuf.toString(),
            'stderr': mp.stderrBuf.toString(),
          }),
          mp.exitCode,
          null,
        );

      case 'stop_process':
        final pid = call.arguments['process_id']?.toString() ?? '';
        final mp = _processes[pid];
        if (mp == null) throw Exception('Unknown process_id: $pid');
        mp.process.kill();
        return (jsonEncode({'stopped': true, 'processId': pid}), null, null);

      case 'web_search':
        final q = (call.arguments['query']?.toString() ?? '').trim();
        if (q.isEmpty) throw Exception('web_search requires "query".');
        final res = await _dio.get<dynamic>(
          'https://api.duckduckgo.com/',
          queryParameters: {'q': q, 'format': 'json', 'no_html': '1'},
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.plain,
            receiveTimeout: const Duration(seconds: 15),
          ),
        );
        Map<String, dynamic> ddg = const {};
        if (res.data is Map) {
          ddg = Map<String, dynamic>.from(res.data as Map);
        } else if (res.data is String && (res.data as String).trim().isNotEmpty) {
          final decoded = jsonDecode(res.data as String);
          if (decoded is Map) {
            ddg = Map<String, dynamic>.from(decoded);
          }
        }
        final topics = <String>[];
        final rawTopics = ddg['RelatedTopics'] as List<dynamic>? ?? const [];
        for (final t in rawTopics.take(5)) {
          if (t is Map && t['Text'] != null && t['Text'].toString().isNotEmpty) {
            topics.add(t['Text'].toString());
          }
        }
        final rawSearchPayload = jsonEncode({
          'query': q,
          'heading': ddg['Heading'] ?? '',
          'abstract': ddg['AbstractText'] ?? '',
          'url': ddg['AbstractURL'] ?? '',
          if (topics.isNotEmpty) 'relatedTopics': topics,
        });
        final guarded = PromptInjectionGuard.wrapUntrustedPayload(
          source: 'web_search:$q',
          content: rawSearchPayload,
        );
        return (guarded.wrapped, null, null);

      case 'fetch_url':
        final rawUrl = (call.arguments['url']?.toString() ?? '').trim();
        final uri = Uri.tryParse(rawUrl);
        if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
          throw Exception('fetch_url requires a valid http:// or https:// URL.');
        }
        final res = await _dio.get<ResponseBody>(
          rawUrl,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            receiveTimeout: const Duration(seconds: 20),
            headers: const {'User-Agent': 'ANTIC-Agent/1.0'},
          ),
        );
        const maxFetchBytes = 512 * 1024;
        final rawBytes = <int>[];
        final bodyStream = res.data?.stream;
        if (bodyStream != null) {
          await for (final chunk in bodyStream) {
            final remaining = maxFetchBytes - rawBytes.length;
            if (remaining <= 0) break;
            if (chunk.length <= remaining) {
              rawBytes.addAll(chunk);
            } else {
              rawBytes.addAll(chunk.sublist(0, remaining));
              break;
            }
          }
        }
        final body = utf8.decode(rawBytes, allowMalformed: true);
        final titleMatch = RegExp(
          r'<title[^>]*>([\s\S]*?)</title>',
          caseSensitive: false,
        ).firstMatch(body);
        final title =
            titleMatch?.group(1)?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
        final cleaned = PromptInjectionGuard.extractAndCleanHtml(body);
        final excerpt = cleaned.visibleText.length > 10000
            ? '${cleaned.visibleText.substring(0, 10000)}…'
            : cleaned.visibleText;
        final rawWebPayload = jsonEncode({
          'url': rawUrl,
          'status': res.statusCode,
          'title': title,
          'text': excerpt,
        });
        final guarded = PromptInjectionGuard.wrapUntrustedPayload(
          source: 'web:$rawUrl',
          content: rawWebPayload,
          hiddenHtmlText: cleaned.hiddenText,
        );
        return (guarded.wrapped, null, null);

      default:
        throw Exception('Unknown tool: "${call.name}".');
    }
  }

  Future<(String, int?)> _runShellCommand(
    String command, {
    required bool background,
    CancelToken? cancelToken,
  }) async {
    var workDir = Directory(workspaceRootPath);
    if (!await workDir.exists()) {
      try {
        await workDir.create(recursive: true);
      } catch (_) {
        workDir = Directory.systemTemp;
      }
    }
    final exe = Platform.isWindows ? 'powershell.exe' : '/bin/sh';
    final List<String> args;
    if (Platform.isWindows) {
      // Normalize bash-style `&&` chaining outside quotes for Windows PowerShell 5.1
      // so smaller local models don't hit ParserError on `cd X && dir`.
      final normalizedCmd = _normalizeWindowsChaining(command);
      final fullScript =
          "\$ProgressPreference = 'SilentlyContinue'\n"
          '[Console]::OutputEncoding = [System.Text.Encoding]::UTF8\n'
          '$normalizedCmd';
      final units = fullScript.codeUnits;
      final bytes = <int>[];
      for (final u in units) {
        bytes.add(u & 0xFF);
        bytes.add((u >> 8) & 0xFF);
      }
      args = [
        '-NoProfile',
        '-NonInteractive',
        '-InputFormat',
        'None',
        '-OutputFormat',
        'Text',
        '-WindowStyle',
        'Hidden',
        '-EncodedCommand',
        base64Encode(bytes),
      ];
    } else {
      args = ['-c', command];
    }

    final proc = await Process.start(exe, args, workingDirectory: workDir.path);
    // Close stdin immediately so commands never block waiting for interactive input.
    unawaited(proc.stdin.close().catchError((_) {}));
    final mp = _ManagedProcess(
      id: _uuid.v4().substring(0, 8),
      command: command,
      process: proc,
      startedAt: DateTime.now(),
    );
    _processes[mp.id] = mp;

    const maxCapturedChars = 24000;
    void appendCapped(StringBuffer buf, String chunk) {
      if (buf.length >= maxCapturedChars) return;
      final remaining = maxCapturedChars - buf.length;
      if (chunk.length <= remaining) {
        buf.write(chunk);
      } else {
        buf.write(chunk.substring(0, remaining));
        buf.write('\n...[output truncated]');
      }
    }

    final outDone = proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (chunk) => appendCapped(mp.stdoutBuf, chunk),
          onError: (_) {},
        )
        .asFuture<void>()
        .catchError((_) {});
    final errDone = proc.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (chunk) => appendCapped(mp.stderrBuf, chunk),
          onError: (_) {},
        )
        .asFuture<void>()
        .catchError((_) {});

    unawaited(
      proc.exitCode.then((code) {
        mp.exitCode = code;
      }),
    );

    if (background) {
      return (
        jsonEncode({
          'started': true,
          'processId': mp.id,
          'command': command,
        }),
        null,
      );
    }

    if (cancelToken != null) {
      unawaited(
        cancelToken.whenCancel.then((_) {
          if (mp.isRunning) proc.kill();
        }),
      );
    }

    final code = await proc.exitCode.timeout(
      const Duration(seconds: 25),
      onTimeout: () {
        proc.kill();
        throw Exception('Command timed out after 25s: $command');
      },
    );
    await Future.wait([outDone, errDone]).timeout(
      const Duration(seconds: 3),
      onTimeout: () => const [],
    );
    mp.exitCode = code;

    final outStr = mp.stdoutBuf.toString().trim();
    final errStr = mp.stderrBuf.toString().trim();
    final combined = [
      if (outStr.isNotEmpty) outStr,
      if (errStr.isNotEmpty) '[stderr]\n$errStr',
    ].join('\n');
    return (combined.isEmpty ? '(no output)' : combined, code);
  }

  void disposeAllProcesses() {
    for (final mp in _processes.values) {
      if (mp.isRunning) mp.process.kill();
    }
    _processes.clear();
  }
}

class PlaygroundAgenticRunResult {
  const PlaygroundAgenticRunResult({
    required this.finalText,
    required this.reasoningText,
    required this.toolRecords,
    required this.usedStructuredFallback,
    this.generatedImages = const [],
    this.recordedUsageIds = const [],
  });

  final String finalText;
  final String reasoningText;
  final List<PlaygroundToolExecutionRecord> toolRecords;
  final bool usedStructuredFallback;
  final List<AnticGeneratedImage> generatedImages;
  final List<String> recordedUsageIds;
}

/// Multi-step Agentic Mode execution loop for Model Playground.
/// Uses native tool calling when supported by the model, and an explicitly
/// disclosed structured JSON fallback only when the model lacks native tools
/// and the user has enabled fallback in permissions.
class PlaygroundAgenticRunner {
  const PlaygroundAgenticRunner({
    required this.gateway,
    required this.executor,
  });

  final ModelProviderGateway gateway;
  final PlaygroundToolExecutor executor;

  Future<PlaygroundAgenticRunResult> run({
    required ProviderConnection provider,
    required AnticInteractionRequest baseRequest,
    required bool supportsNativeTools,
    required PlaygroundToolPermissionPolicy policy,
    required void Function(List<PlaygroundToolExecutionRecord> records)
        onTimelineUpdate,
    required void Function(String textDelta) onTextDelta,
    void Function(String reasoningText)? onReasoningDelta,
    void Function(String? status, String? partialBase64)? onMediaGenerating,
    Future<List<String>> Function()? drainSteeredMessages,
    ToolApprovalCallback? onApprovalRequired,
    CancelToken? cancelToken,
    int maxIterations = 28,
    int? maxContextTokens,
    AiUsageService? usageService,
    String? workspaceId,
    String? taskId,
    String? taskTitle,
    WorkspaceModel? model,
    List<WorkspaceModel> availableModels = const [],
    List<ProviderConnection> availableProviders = const [],
  }) async {
    final tools = executor.availableTools(policy);
    final useFallback =
        !supportsNativeTools && policy.enableStructuredToolFallback && tools.isNotEmpty;
    final timeline = <PlaygroundToolExecutionRecord>[];
    final workingMessages = List<AnticInteractionMessage>.from(
      baseRequest.messages,
    );

    var sysInstructions = baseRequest.systemInstructions.trim();
    if (useFallback) {
      final toolList = tools
          .map((t) => '- ${t.name}: ${t.description} (schema: ${jsonEncode(t.parametersSchema)})')
          .join('\n');
      sysInstructions = [
        if (sysInstructions.isNotEmpty) sysInstructions,
        'You have access to workspace tools. To invoke a tool, reply ONLY with a JSON object:\n'
            '{"tool_call":{"name":"<tool_name>","arguments":{...}}}\n'
            'Available tools:\n$toolList\n'
            'When you have enough information, reply normally with your final answer.',
      ].join('\n\n');
    }

    String finalText = '';
    String finalPhaseReasoning = '';
    final reasoningBuf = StringBuffer();
    final collectedImages = <AnticGeneratedImage>[];
    final recordedUsageIds = <String>[];
    var activeModel = model;
    var activeProvider = provider;
    var emptyContinuationRetries = 0;
    final seenExactNoopCalls = <String, int>{};

    for (var step = 0; step < maxIterations; step++) {
      if (cancelToken?.isCancelled == true) break;
      final stepStartedAt = DateTime.now();
      var reroutedByBudget = false;

      if (usageService != null &&
          workspaceId != null &&
          activeModel != null &&
          taskId != null) {
        final decision = await usageService.evaluateBudgetBeforeRequest(
          workspaceId: workspaceId,
          modelId: activeModel.id,
          isCurrentlyLocal: AiUsageService.isProviderLocal(activeProvider.kind),
          taskId: taskId,
        );
        if (decision.action == BudgetEnforcementAction.block) {
          final rec = await usageService.recordRequestUsage(
            workspaceId: workspaceId,
            taskId: taskId,
            taskTitle: taskTitle ?? 'Model Playground',
            taskCategory: 'playground',
            model: activeModel,
            provider: activeProvider,
            iterationNumber: step + 1,
            rawUsage: const AnticTokenUsage(),
            durationMs: 0,
            status: UsageRequestStatus.budgetBlocked,
            errorMessage: decision.reason,
          );
          recordedUsageIds.add(rec.id);
          throw BudgetExceededException(
            decision.reason,
            rule: decision.triggeredRule,
            currentSpendUsd: decision.currentSpendUsd,
          );
        } else if ((decision.action == BudgetEnforcementAction.rerouteModel ||
                decision.action == BudgetEnforcementAction.fallbackLocal) &&
            decision.fallbackModelId != null) {
          final nextMod = availableModels
              .where((m) => m.id == decision.fallbackModelId)
              .firstOrNull;
          final nextProv = nextMod?.providerConnectionId == null
              ? null
              : availableProviders
                  .where((p) => p.id == nextMod!.providerConnectionId)
                  .firstOrNull;
          if (nextMod != null && nextProv != null) {
            activeModel = nextMod;
            activeProvider = nextProv;
            reroutedByBudget = true;
          }
        }
      }

      final stepTools = supportsNativeTools ? tools : const <AnticToolDefinition>[];
      final stepToolSchemaChars =
          AnticContextCompactor.estimateToolSchemaChars(stepTools);
      final effectiveCtx = maxContextTokens ?? baseRequest.maxContextTokens;
      final stepMaxTokens =
          (effectiveCtx != null &&
              effectiveCtx > 0 &&
              baseRequest.maxTokens > effectiveCtx ~/ 2)
          ? (effectiveCtx ~/ 3).clamp(256, baseRequest.maxTokens)
          : baseRequest.maxTokens;
      final stepSys = AnticContextCompactor.compactSystemInstructions(
        sysInstructions,
        maxContextTokens: effectiveCtx,
        toolSchemaChars: stepToolSchemaChars,
      );
      final compactRes = AnticContextCompactor.compact(
        workingMessages,
        policy: 'Adaptive',
        maxContextTokens: effectiveCtx,
        systemPromptChars: stepSys.length,
        toolSchemaChars: stepToolSchemaChars,
        maxOutputTokens: stepMaxTokens,
      );
      if (compactRes.wasCompacted) {
        workingMessages
          ..clear()
          ..addAll(compactRes.messages);
        final ctxLabel = effectiveCtx != null ? ' ($effectiveCtx ctx)' : '';
        final note = '${compactRes.humanSummary}$ctxLabel';
        timeline.add(
          PlaygroundToolExecutionRecord(
            id: 'compact-pg-${step + 1}-${stepStartedAt.millisecondsSinceEpoch}',
            toolName: '_context_compacted',
            arguments: {'summary': note},
            status: ToolExecutionStatus.completed,
            output: 'Compacted playground context: $note',
            durationMs: 0,
            timestamp: stepStartedAt,
          ),
        );
        onTimelineUpdate(List.unmodifiable(timeline));
      }

      final req = AnticInteractionRequest(
        modelIdentifier: activeModel?.modelIdentifier ?? baseRequest.modelIdentifier,
        systemInstructions: stepSys,
        messages: List.unmodifiable(workingMessages),
        tools: stepTools,
        reasoning: baseRequest.reasoning,
        temperature: baseRequest.temperature,
        topP: baseRequest.topP,
        maxTokens: stepMaxTokens,
        maxContextTokens: effectiveCtx,
        stream: baseRequest.stream,
      );

      final stepStreamText = StringBuffer();
      final stepStreamReason = StringBuffer();
      void handleStream(AnticStreamEvent ev) {
        if (ev.type == AnticStreamEventType.mediaGenerating) {
          onMediaGenerating?.call(
            ev.text.isNotEmpty ? ev.text : 'Generating image…',
            ev.mediaImage?.base64Data,
          );
        } else if (ev.type == AnticStreamEventType.mediaGenerated) {
          onMediaGenerating?.call(null, null);
        } else if (ev.type == AnticStreamEventType.reasoningDelta &&
            ev.text.isNotEmpty) {
          stepStreamReason.write(ev.text);
          onReasoningDelta?.call(stepStreamReason.toString());
        } else if (ev.type == AnticStreamEventType.textDelta &&
            ev.text.isNotEmpty) {
          stepStreamText.write(ev.text);
          final raw = stepStreamText.toString();
          final split = _splitLiveThink(raw);
          final combinedThink = [
            if (stepStreamReason.isNotEmpty)
              stepStreamReason.toString(),
            if (split.thinking.isNotEmpty) split.thinking,
          ].join('\n').trim();
          if (combinedThink.isNotEmpty) {
            onReasoningDelta?.call(combinedThink);
          }
          if (split.body.isNotEmpty &&
              !split.body.trimLeft().startsWith('{')) {
            onTextDelta(split.body);
          }
        }
      }

      AnticInteractionResponse response;
      try {
        response = await gateway.executeInteraction(
          provider: activeProvider,
          request: req,
          cancelToken: cancelToken,
          onStreamEvent: baseRequest.stream ? handleStream : null,
        );
      } catch (e) {
        if (cancelToken?.isCancelled == true ||
            stepStreamText.isNotEmpty ||
            !AnticContextCompactor.isContextOverflowError(e)) {
          rethrow;
        }
        final aggrSys = AnticContextCompactor.compactSystemInstructions(
          sysInstructions,
          maxContextTokens: effectiveCtx,
          toolSchemaChars: stepToolSchemaChars,
          aggressive: true,
        );
        final aggrCompact = AnticContextCompactor.compact(
          workingMessages,
          policy: 'Adaptive',
          maxContextTokens: effectiveCtx,
          systemPromptChars: aggrSys.length,
          toolSchemaChars: stepToolSchemaChars,
          maxOutputTokens: stepMaxTokens,
          aggressive: true,
        );
        workingMessages
          ..clear()
          ..addAll(aggrCompact.messages);
        final ovfNote = 'Overflow recovery: ${aggrCompact.humanSummary}';
        timeline.add(
          PlaygroundToolExecutionRecord(
            id: 'compact-pg-ovf-${step + 1}-${DateTime.now().millisecondsSinceEpoch}',
            toolName: '_context_compacted',
            arguments: {'summary': ovfNote},
            status: ToolExecutionStatus.completed,
            output: ovfNote,
            durationMs: 0,
            timestamp: DateTime.now(),
          ),
        );
        onTimelineUpdate(List.unmodifiable(timeline));
        response = await gateway.executeInteraction(
          provider: activeProvider,
          request: req.copyWith(
            systemInstructions: aggrSys,
            messages: List.unmodifiable(workingMessages),
          ),
          cancelToken: cancelToken,
          onStreamEvent: baseRequest.stream ? handleStream : null,
        );
      }
      if (response.generatedImages.isNotEmpty) {
        collectedImages.addAll(response.generatedImages);
        onMediaGenerating?.call(null, null);
      }
      if (usageService != null &&
          workspaceId != null &&
          activeModel != null &&
          taskId != null) {
        try {
          final fallbackIn =
              '$sysInstructions\n${workingMessages.map((m) => m.plainText).join('\n')}';
          final rec = await usageService.recordRequestUsage(
            workspaceId: workspaceId,
            taskId: taskId,
            taskTitle: taskTitle ?? 'Model Playground',
            taskCategory: 'playground',
            model: activeModel,
            provider: activeProvider,
            iterationNumber: step + 1,
            rawUsage: response.usage,
            fallbackPromptText: fallbackIn,
            fallbackOutputText: '${response.reasoningText}\n${response.text}',
            toolNames: response.toolCalls.map((c) => c.name).toList(growable: false),
            durationMs: DateTime.now().difference(stepStartedAt).inMilliseconds,
            status: reroutedByBudget
                ? UsageRequestStatus.budgetRerouted
                : UsageRequestStatus.completed,
          );
          recordedUsageIds.add(rec.id);
        } catch (_) {}
      }
      final stepRawReason = [
        if (response.reasoningText.trim().isNotEmpty)
          response.reasoningText.trim(),
        if (_splitLiveThink(response.text).thinking.trim().isNotEmpty &&
            _splitLiveThink(response.text).thinking.trim() !=
                response.reasoningText.trim())
          _splitLiveThink(response.text).thinking.trim(),
      ].join('\n\n').trim();
      if (stepRawReason.isNotEmpty) {
        if (reasoningBuf.isNotEmpty) reasoningBuf.writeln('\n');
        reasoningBuf.write(stepRawReason);
      }

      List<AnticToolCall> calls = response.toolCalls;
      if (calls.isEmpty && (useFallback || supportsNativeTools)) {
        final knownNames = {for (final t in tools) t.name};
        final fallbackCall = _tryParseFallbackToolCall(
          response.text,
          allowedToolNames: knownNames,
        );
        if (fallbackCall != null) {
          calls = [fallbackCall];
        }
      }

      if (calls.isEmpty) {
        final steered = drainSteeredMessages != null
            ? await drainSteeredMessages()
            : const <String>[];
        if (steered.isNotEmpty && cancelToken?.isCancelled != true) {
          if (response.text.trim().isNotEmpty ||
              response.reasoningText.trim().isNotEmpty) {
            workingMessages.add(
              AnticInteractionMessage.agent(
                response.text,
                reasoningText: response.reasoningText,
              ),
            );
          }
          for (final msg in steered) {
            workingMessages.add(AnticInteractionMessage.human(msg));
          }
          onTextDelta('');
          continue;
        }
        final splitFinal = _splitLiveThink(response.text);
        if (stepRawReason.isNotEmpty) {
          onReasoningDelta?.call(stepRawReason);
        }
        if (splitFinal.body.trim().isEmpty &&
            timeline.isNotEmpty &&
            emptyContinuationRetries < 2 &&
            cancelToken?.isCancelled != true) {
          emptyContinuationRetries++;
          workingMessages.add(
            AnticInteractionMessage.human(
              'You ended the previous step with an empty response while your plan/task is still incomplete. '
              'Keep reasoning brief, execute the remaining tool calls directly now, and reply concisely when finished.',
            ),
          );
          onTextDelta('');
          continue;
        }
        finalText = response.text;
        finalPhaseReasoning = stepRawReason;
        if (splitFinal.body.isNotEmpty) onTextDelta(splitFinal.body);
        break;
      }

      // Commit this step's reasoning as its own chronological thinking phase
      // right before the tools it invoked, then reset the live accordion so
      // the next step starts cleanly below these tool edits.
      if (stepRawReason.isNotEmpty) {
        final stepMs = DateTime.now().difference(stepStartedAt).inMilliseconds;
        final stepSecs = (stepMs / 1000).round().clamp(1, 86400);
        timeline.add(
          PlaygroundToolExecutionRecord(
            id: 'think-${step + 1}-${stepStartedAt.millisecondsSinceEpoch}',
            toolName: '_thinking_phase',
            arguments: {'step': step + 1, 'elapsedSeconds': stepSecs},
            status: ToolExecutionStatus.completed,
            output: stepRawReason,
            durationMs: stepMs,
            timestamp: stepStartedAt,
          ),
        );
        onTimelineUpdate(List.unmodifiable(timeline));
      }
      onReasoningDelta?.call('');

      workingMessages.add(
        AnticInteractionMessage.agent(
          response.text,
          toolCalls: supportsNativeTools ? calls : const [],
          reasoningText: response.reasoningText,
        ),
      );

      for (final call in calls) {
        final callSig = '${call.name}:${jsonEncode(call.arguments)}';
        final targetSig =
            '${call.name}:${call.arguments['action'] ?? ''}:${call.arguments['target'] ?? ''}:${call.arguments['scope'] ?? ''}';
        if ((seenExactNoopCalls[callSig] ?? 0) >= 2 ||
            (seenExactNoopCalls[targetSig] ?? 0) >= 3) {
          final loopMsg =
              'ALREADY_APPLIED: "${call.name}" already returned 0 diff or failed repeatedly on this target. Do NOT repeat it — move immediately to the next uncompleted step or summarize your work.';
          if (supportsNativeTools) {
            workingMessages.add(
              AnticInteractionMessage.toolResult(
                AnticToolResult(
                  toolCallId: call.id,
                  toolName: call.name,
                  output: loopMsg,
                ),
              ),
            );
          } else {
            workingMessages.add(AnticInteractionMessage.human(loopMsg));
          }
          continue;
        }

        final runningPlaceholder = PlaygroundToolExecutionRecord(
          id: call.id,
          toolName: call.name,
          arguments: call.arguments,
          status: ToolExecutionStatus.running,
          timestamp: DateTime.now(),
        );
        timeline.add(runningPlaceholder);
        onTimelineUpdate(List.unmodifiable(timeline));

        final isMediaGenCall =
            (call.name == 'antic_manage_models_and_runtime' ||
                call.name == 'antic_manage_models') &&
            (call.arguments['action']?.toString().trim().toLowerCase() ==
                'generate_media');
        if (isMediaGenCall) {
          onMediaGenerating?.call('Generating image…', null);
        }

        final resultRecord = await executor.executeCall(
          call: call,
          policy: policy,
          onApprovalRequired: onApprovalRequired,
          cancelToken: cancelToken,
        );
        if (isMediaGenCall) {
          onMediaGenerating?.call(null, null);
          final parsedImg = _extractToolGeneratedImage(resultRecord.output);
          if (parsedImg != null) collectedImages.add(parsedImg);
        }
        final isZeroDiffNoop = resultRecord.diff != null &&
            resultRecord.diff!.addedLines == 0 &&
            resultRecord.diff!.removedLines == 0;
        if (isZeroDiffNoop) {
          seenExactNoopCalls[callSig] = (seenExactNoopCalls[callSig] ?? 0) + 1;
          seenExactNoopCalls[targetSig] =
              (seenExactNoopCalls[targetSig] ?? 0) + 1;
        } else if (resultRecord.status == ToolExecutionStatus.failed) {
          seenExactNoopCalls[callSig] = (seenExactNoopCalls[callSig] ?? 0) + 1;
        }
        timeline[timeline.length - 1] = resultRecord;
        onTimelineUpdate(List.unmodifiable(timeline));

        if (supportsNativeTools) {
          workingMessages.add(
            AnticInteractionMessage.toolResult(
              AnticToolResult(
                toolCallId: call.id,
                toolName: call.name,
                output: resultRecord.output,
                isError: resultRecord.status == ToolExecutionStatus.failed ||
                    resultRecord.status == ToolExecutionStatus.denied,
              ),
            ),
          );
        } else {
          workingMessages.add(
            AnticInteractionMessage.human(
              'Tool "${call.name}" (${resultRecord.status.label}):\n${resultRecord.output}',
            ),
          );
        }
      }

      if (drainSteeredMessages != null && cancelToken?.isCancelled != true) {
        final steeredAfterTools = await drainSteeredMessages();
        if (steeredAfterTools.isNotEmpty) {
          for (final msg in steeredAfterTools) {
            workingMessages.add(AnticInteractionMessage.human(msg));
          }
          onTextDelta('');
        }
      }
      // Reset the next thinking phase timer after tools / approvals complete.
      onReasoningDelta?.call('');
    }

    // If the model exhausted maxIterations calling tools without producing a
    // final text answer, run one final no-tools turn so it summarizes results
    // for the user instead of falling back to "Completed N tool operation(s)."
    if (finalText.trim().isEmpty &&
        timeline.isNotEmpty &&
        cancelToken?.isCancelled != true) {
      try {
        final summaryMessages = [
          ...workingMessages,
          AnticInteractionMessage.human(
            'Provide a concise final response to the user summarizing the tool results above.',
          ),
        ];
        final summaryReq = AnticInteractionRequest(
          modelIdentifier: baseRequest.modelIdentifier,
          systemInstructions: sysInstructions,
          messages: summaryMessages,
          tools: const [],
          reasoning: baseRequest.reasoning,
          temperature: baseRequest.temperature,
          topP: baseRequest.topP,
          maxTokens: baseRequest.maxTokens,
          stream: baseRequest.stream,
        );
        final summaryBuf = StringBuffer();
        final summaryRes = await gateway.executeInteraction(
          provider: provider,
          request: summaryReq,
          cancelToken: cancelToken,
          onStreamEvent: (ev) {
            if (ev.type == AnticStreamEventType.textDelta && ev.text.isNotEmpty) {
              summaryBuf.write(ev.text);
              final split = _splitLiveThink(summaryBuf.toString());
              onTextDelta(split.body);
            }
          },
        );
        finalText = summaryRes.text.isNotEmpty
            ? summaryRes.text
            : summaryBuf.toString().trim();
      } catch (_) {}
    }

    final hasChronologicalPhases =
        timeline.any((r) => r.toolName == '_thinking_phase');
    final enrichedText = AnticGeneratedImage.appendBlocks(
      finalText,
      collectedImages,
    );
    return PlaygroundAgenticRunResult(
      finalText: enrichedText,
      reasoningText: hasChronologicalPhases
          ? finalPhaseReasoning
          : reasoningBuf.toString().trim(),
      toolRecords: List.unmodifiable(timeline),
      usedStructuredFallback: useFallback,
      generatedImages: List.unmodifiable(collectedImages),
      recordedUsageIds: List.unmodifiable(recordedUsageIds),
    );
  }

  static AnticGeneratedImage? _extractToolGeneratedImage(String output) {
    try {
      final decoded = jsonDecode(output.trim());
      if (decoded is Map<String, dynamic> && decoded['generated'] == true) {
        final img = AnticGeneratedImage(
          base64Data: decoded['base64Data']?.toString(),
          filePath: decoded['filePath']?.toString(),
          mimeType: decoded['mimeType']?.toString() ?? 'image/png',
          modelName: decoded['model']?.toString() ?? '',
          width: (decoded['width'] as num?)?.toInt(),
          height: (decoded['height'] as num?)?.toInt(),
        );
        if (img.hasRenderableSource) return img;
      }
    } catch (_) {}
    return null;
  }

  static final RegExp _liveThinkTagRe = RegExp(
    r'<think>([\s\S]*?)</think>',
    caseSensitive: false,
  );

  static ({String thinking, String body}) _splitLiveThink(String raw) {
    if (!raw.contains('<')) return (thinking: '', body: raw);
    final matches = _liveThinkTagRe.allMatches(raw);
    if (matches.isEmpty) {
      final openIdx = raw.toLowerCase().indexOf('<think>');
      if (openIdx != -1) {
        return (
          thinking: raw.substring(openIdx + 7).trim(),
          body: raw.substring(0, openIdx).trim(),
        );
      }
      return (thinking: '', body: raw);
    }
    final buf = StringBuffer();
    for (final m in matches) {
      final t = m.group(1)?.trim() ?? '';
      if (t.isNotEmpty) {
        if (buf.isNotEmpty) buf.writeln('\n');
        buf.write(t);
      }
    }
    final body = raw.replaceAll(_liveThinkTagRe, '').trim();
    return (thinking: buf.toString(), body: body);
  }

  static AnticToolCall? _tryParseFallbackToolCall(
    String raw, {
    required Set<String> allowedToolNames,
  }) {
    final trimmed = raw.trim();
    final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(trimmed);
    if (jsonMatch == null) return null;
    try {
      final decoded = jsonDecode(jsonMatch.group(0)!);
      if (decoded is! Map<String, dynamic>) return null;

      // Format 1: {"tool_call": {"name": "...", "arguments": {...}}}
      if (decoded['tool_call'] is Map) {
        final tc = Map<String, dynamic>.from(decoded['tool_call'] as Map);
        final name = tc['name']?.toString().trim() ?? '';
        if (name.isEmpty || !allowedToolNames.contains(name)) return null;
        final rawArgs = tc['arguments'] ?? tc['parameters'];
        final args = rawArgs is Map
            ? Map<String, dynamic>.from(rawArgs)
            : <String, dynamic>{};
        return AnticToolCall(
          id: 'fallback-${DateTime.now().millisecondsSinceEpoch}',
          name: name,
          arguments: args,
        );
      }

      // Format 2 (common on small local models like llama3.2:3b):
      // {"name": "run_command", "parameters": {"command": "..."}}
      final directName = decoded['name']?.toString().trim() ?? '';
      if (directName.isNotEmpty && allowedToolNames.contains(directName)) {
        final rawArgs = decoded['arguments'] ?? decoded['parameters'];
        final args = rawArgs is Map
            ? Map<String, dynamic>.from(rawArgs)
            : <String, dynamic>{};
        return AnticToolCall(
          id: 'fallback-${DateTime.now().millisecondsSinceEpoch}',
          name: directName,
          arguments: args,
        );
      }
    } catch (_) {}
    return null;
  }
}
