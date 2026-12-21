import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../infrastructure/model/model_provider_gateway.dart';

/// Shared DRY AI conversation title generator used by both Model Playground
/// and Agent Studio Chat.
abstract final class ChatTitleGenerator {
  static bool isDefaultTitle(String title) {
    final t = title.trim().toLowerCase();
    return t.isEmpty ||
        t == 'new chat' ||
        t == 'untitled' ||
        t.startsWith('chat ');
  }

  /// Generates a concise 2–5 word conversation title from the recent exchange
  /// using the active [model] and [provider]. Returns `null` on failure.
  static Future<String?> generate({
    required ModelProviderGateway gateway,
    required ProviderConnection provider,
    required WorkspaceModel model,
    required List<({String role, String content})> recentMessages,
  }) async {
    try {
      final snippet = recentMessages
          .where((m) => m.role == 'user' || m.role == 'assistant')
          .take(6)
          .map(
            (m) =>
                '${m.role == 'user' ? 'User' : 'Assistant'}: ${m.content.length > 220 ? '${m.content.substring(0, 220)}…' : m.content}',
          )
          .join('\n');
      if (snippet.trim().isEmpty) return null;

      final res = await gateway.executeInteraction(
        provider: provider,
        request: AnticInteractionRequest(
          modelIdentifier: model.modelIdentifier,
          systemInstructions:
              'Generate a concise 2 to 5 word title for this conversation. '
              'If the user explicitly asked for a specific title, output that exact title. '
              'Reply with ONLY the title text — no quotes, no markdown, no prefixes, no trailing period.',
          messages: [AnticInteractionMessage.human(snippet)],
          reasoning: const AnticReasoningConfig(enabled: false, effort: 'Off'),
          temperature: 0.2,
          maxTokens: 48,
          stream: false,
        ),
      );
      final rawBody = res.text
          .replaceAll(
            RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false),
            '',
          )
          .trim();
      final firstLine = rawBody
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .firstWhere((l) => l.isNotEmpty, orElse: () => '');
      var cleaned = firstLine
          .replaceFirst(
            RegExp(r'^(title|chat title)\s*:\s*', caseSensitive: false),
            '',
          )
          .replaceAll(RegExp(r'^["\x27*#\-\s]+|["\x27*#.\s]+$'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleaned.length > 60) {
        cleaned = '${cleaned.substring(0, 57).trimRight()}…';
      }
      return cleaned.isEmpty ? null : cleaned;
    } catch (_) {
      return null;
    }
  }
}
