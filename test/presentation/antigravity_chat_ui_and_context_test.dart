import 'dart:convert';
import 'dart:typed_data';

import 'package:antic/application/chat/antic_platform_tools.dart';
import 'package:antic/application/chat/context_compactor.dart';
import 'package:antic/domain/model/interaction_contract.dart';
import 'package:antic/domain/model/model_capabilities.dart';
import 'package:antic/domain/model/model_entities.dart';
import 'package:antic/domain/model/model_types.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Valid 1x1 transparent PNG
const _kTinyPngB64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

void main() {
  test('1. qwen3.5:4b gets full 262k context and NEVER compacts short multi-turn chats with full tool schemas', () {
    const ollama = ProviderConnection(
      id: 'p-ollama',
      workspaceId: 'ws-1',
      name: 'Local Ollama',
      kind: ProviderKind.ollama,
      endpointUrl: 'http://127.0.0.1:11434',
    );
    final qwen = WorkspaceModel(
      id: 'm-qwen35',
      workspaceId: 'ws-1',
      name: 'qwen3.5:4b',
      modelIdentifier: 'qwen3.5:4b',
      category: ModelCategory.endpointExposed,
      source: ModelAcquisitionSource.ollamaLibrary,
      format: ModelFormat.ollamaBlob,
      providerConnectionId: ollama.id,
      inferenceStatus: InferenceConfigStatus.ready,
      createdAt: DateTime(2026),
    );

    final caps = ModelCapabilitiesResolver.resolve(qwen, connection: ollama);
    expect(caps.maxContextTokens, 262144);
    expect(caps.supportedReasoningEfforts, isNot(contains('Off')));
    expect(caps.supportedReasoningEfforts, ['Auto', 'Low', 'Medium', 'High']);

    final toolSchemaChars = AnticContextCompactor.estimateToolSchemaChars(
      AnticPlatformToolBridge.toolDefinitions(),
    );
    // Exact scenario that previously failed: Abdullah brain.maxTokens=4096 + 5 messages + 9.3k tool output
    final messages = <AnticInteractionMessage>[
      AnticInteractionMessage.human('What can ANTIC do?'),
      AnticInteractionMessage.agent('Let me inspect your configuration.'),
      AnticInteractionMessage.human('Show every setting you can edit.'),
      AnticInteractionMessage.agent(
        '',
        toolCalls: const [
          AnticToolCall(id: 'tc-1', name: 'inspect_self_config', arguments: {}),
        ],
      ),
      AnticInteractionMessage.toolResult(
        AnticToolResult(
          toolCallId: 'tc-1',
          toolName: 'inspect_self_config',
          output: 'X' * 9300,
        ),
      ),
    ];

    final res = AnticContextCompactor.compact(
      messages,
      policy: 'Adaptive',
      maxContextTokens: caps.maxContextTokens,
      systemPromptChars: 4500,
      toolSchemaChars: toolSchemaChars,
      maxOutputTokens: 4096,
    );
    expect(res.wasCompacted, isFalse);
    expect(res.messages.length, messages.length);
  });

  testWidgets(
    '2. AnticThinkingEffortMenu renders Antigravity popover without Off and updates selection',
    (tester) async {
      String selected = 'Medium';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setSt) => Center(
                child: AnticThinkingEffortMenu(
                  options: const ['Auto', 'Low', 'Medium', 'High'],
                  selectedOption: selected,
                  onSelected: (v) => setSt(() => selected = v),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thinking effort'), findsOneWidget);
      expect(find.text('Off'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('effort-option-high')));
      await tester.pumpAndSettle();
      expect(selected, 'High');
    },
  );

  testWidgets(
    '3. Antigravity image attachment thumbnail in composer & sent message opens zoomable fullscreen lightbox (- / 100% / +)',
    (tester) async {
      final pngBytes = Uint8List.fromList(base64Decode(_kTinyPngB64));
      final imgAtt = PlaygroundAttachment(
        id: 'att-img-1',
        name: 'screenshot.png',
        path: 'data:image/png;base64,$_kTinyPngB64',
        mimeType: 'image/png',
        kind: PlaygroundAttachmentKind.image,
        sizeBytes: pngBytes.length,
      );
      var removed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AnticAttachmentChip(
                  attachment: imgAtt,
                  onRemove: () => removed = true,
                ),
                const SizedBox(height: 16),
                AnticMessageAttachmentsStrip(attachments: [imgAtt]),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Composer image uses compact square thumbnail (no bulky text next to it)
      expect(find.text('screenshot.png'), findsNothing);

      // Tap the sent-message thumbnail -> opens fullscreen zoom lightbox at 100%
      await tester.tap(find.byType(AnticMessageAttachmentsStrip));
      await tester.pumpAndSettle();

      expect(find.text('100%'), findsOneWidget);
      expect(find.byKey(const ValueKey('attachment-lightbox-zoom-in')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('attachment-lightbox-zoom-in')));
      await tester.pumpAndSettle();
      expect(find.text('125%'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('attachment-lightbox-zoom-reset')));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('attachment-lightbox-close')));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsNothing);

      // Corner remove button works on composer thumbnail
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(removed, isTrue);
    },
  );
}
