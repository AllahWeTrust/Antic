import 'package:antic/presentation/studio/widgets/rich_message_renderer.dart';
import 'package:antic/presentation/studio/widgets/shared_chat_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('antic-action renders editable draft card and emits callback', (
    tester,
  ) async {
    AnticChatActionEvent? received;

    const reply = '''
<think>Drafting a LinkedIn post for the launch.</think>
Here is your draft post:

```antic-action
{
  "id": "post_1",
  "badge": "SOCIAL DRAFT",
  "title": "LinkedIn Announcement",
  "subtitle": "Scheduled for 9:00 AM UTC",
  "fields": [
    {"label": "Channel", "value": "LinkedIn"},
    {"label": "Audience", "value": "Public"}
  ],
  "checkboxes": [
    {"id": "hashtags", "label": "Include hashtags", "checked": false}
  ],
  "toggles": [
    {"id": "notify", "label": "Notify team", "value": true}
  ],
  "selects": [
    {"id": "tone", "label": "Tone", "options": ["Casual", "Formal"], "value": "Casual"}
  ],
  "editable": true,
  "body": "ANTIC 1.0 is live!",
  "actions": [
    {"id": "publish", "label": "Publish Post", "style": "primary", "payload": {"channel": "linkedin"}},
    {"id": "revise", "label": "Revise", "style": "outline"}
  ]
}
```
''';

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: AnticAssistantReplyBody(
              content: reply,
              onAction: (ev) => received = ev,
            ),
          ),
        ),
      ),
    );

    expect(find.text('SOCIAL DRAFT'), findsOneWidget);
    expect(find.text('LinkedIn Announcement'), findsOneWidget);
    expect(find.text('Publish Post'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    await tester.tap(find.text('Include hashtags'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'ANTIC 1.0 is live with interactive agents!',
    );
    await tester.tap(find.text('Publish Post'));
    await tester.pumpAndSettle();

    expect(received, isNotNull);
    expect(received!.cardTitle, 'LinkedIn Announcement');
    expect(received!.actionId, 'publish');
    expect(received!.label, 'Publish Post');
    expect(received!.editedBody, 'ANTIC 1.0 is live with interactive agents!');
    expect(received!.values['hashtags'], isTrue);
    expect(received!.values['notify'], isTrue);
    expect(received!.values['tone'], 'Casual');
    expect(received!.payload['channel'], 'linkedin');
    expect(received!.toFollowUpMessage(), contains('Publish Post'));
    expect(received!.toFollowUpMessage(), contains('hashtags'));
    expect(find.text('Sent: Publish Post'), findsOneWidget);
  });
}
