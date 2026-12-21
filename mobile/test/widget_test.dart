import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dialogue_mobile/draft_store.dart';
import 'package:dialogue_mobile/i18n.dart';
import 'package:dialogue_mobile/models.dart';
import 'package:dialogue_mobile/rust_bridge.dart';
import 'package:dialogue_mobile/screens/character_form_screen.dart';
import 'package:dialogue_mobile/screens/chat_screen.dart';
import 'package:dialogue_mobile/screens/group_form_screen.dart';
import 'package:dialogue_mobile/screens/home_screen.dart';
import 'package:dialogue_mobile/screens/settings_screen.dart';
import 'package:dialogue_mobile/updater.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    RustBridge.useSyncInTests = true;
    tempDir = Directory.systemTemp.createTempSync('dialogue_flutter_test_');
    await RustBridge.initWithDir(tempDir.path);
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('i18n returns English and Portuguese strings', () {
    expect(tr('en', 'you'), 'You');
    expect(tr('pt', 'you'), 'Você');
    expect(tr('en', 'unknown_key'), 'unknown_key');
  });

  test('models deserialize from Rust core JSON', () {
    final ch = Character.fromJson({
      'id': 'c1',
      'name': 'Alice',
      'description': 'Bio',
      'avatar_path': null,
      'bubble_color': '#EC4899',
      'created_at': 1000,
      'updated_at': 1000,
    });
    expect(ch.name, 'Alice');
    expect(ch.bubbleColor, '#EC4899');

    final peer = DiscoveredPeer.fromJson({
      'device_id': 'd1',
      'device_name': 'Desktop',
      'host': '192.168.1.10',
      'port': 5000,
      'is_paired': true,
    });
    expect(peer.isPaired, isTrue);

    final report = SyncReport.fromJson({
      'characters_merged': 1,
      'conversations_merged': 2,
      'members_merged': 3,
      'messages_merged': 4,
      'media_downloaded': 0,
    });
    expect(report.messagesMerged, 4);
  });

  test('RustBridge FFI full CRUD, groups, messages, and backup', () async {
    final settings = await RustBridge.getSettings();
    expect(settings.theme, 'dark');
    expect(settings.language, 'en');

    final updated = await RustBridge.updateSettings(deviceName: 'Test Phone');
    expect(updated.deviceName, 'Test Phone');

    final ch = await RustBridge.createCharacter(
      name: 'FFI Alice',
      description: 'Test bio',
      bubbleColor: '#EC4899',
    );
    expect(ch.name, 'FFI Alice');

    final editedCh = await RustBridge.updateCharacter(
      id: ch.id,
      name: 'FFI Alice 2',
      description: 'Updated bio',
      bubbleColor: '#6366F1',
    );
    expect(editedCh.name, 'FFI Alice 2');

    final convs = await RustBridge.listConversations();
    final direct = convs.firstWhere((c) => c.character?.id == ch.id);

    final m1 = await RustBridge.sendMessage(
      conversationId: direct.conversation.id,
      authorKind: 'user',
      content: 'Hello',
    );
    final m2 = await RustBridge.sendMessage(
      conversationId: direct.conversation.id,
      authorKind: 'character',
      authorCharacterId: ch.id,
      content: 'Hi there, how are you doing today?',
      replyToMessageId: m1.id,
    );
    expect(m2.replyToMessageId, m1.id);

    final editedMsg = await RustBridge.editMessage(m1.id, 'Hello edited');
    expect(editedMsg.editedAt, isNotNull);

    await RustBridge.deleteMessage(m1.id);
    final msgs = await RustBridge.listMessages(direct.conversation.id);
    expect(msgs.length, 1);

    final grp = await RustBridge.createGroup(
      name: 'FFI Group',
      description: 'Group desc',
      memberCharacterIds: [ch.id],
    );
    expect(grp.memberIds, [ch.id]);

    final updatedGrp = await RustBridge.updateGroup(
      id: grp.conversation.id,
      name: 'FFI Group 2',
      memberCharacterIds: [],
    );
    expect(updatedGrp.conversation.name, 'FFI Group 2');

    final backupPath = '${tempDir.path}${Platform.pathSeparator}test_backup.zip';
    await RustBridge.exportBackup(backupPath);
    expect(File(backupPath).existsSync(), isTrue);
    final impReport = await RustBridge.importBackup(backupPath);
    expect(impReport.charactersMerged, 0); // already up-to-date

    await RustBridge.deleteGroup(grp.conversation.id);
    await RustBridge.deleteCharacter(ch.id);
  });

  testWidgets('HomeScreen creates character via CharacterFormScreen and opens ChatScreen',
      (tester) async {
    final settings = await RustBridge.getSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          settings: settings,
          onSettingsChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open New Character
    await tester.tap(find.byIcon(Icons.person_add_outlined));
    await tester.pumpAndSettle();

    // Empty name shows validation SnackBar
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(CharacterFormScreen)))
        .clearSnackBars();
    await tester.pumpAndSettle();

    // Fill name and create
    await tester.enterText(find.byType(TextField).first, 'Widget Bob');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    // Appears in HomeScreen list
    expect(find.text('Widget Bob'), findsOneWidget);

    // Tap to open ChatScreen
    await tester.tap(find.text('Widget Bob'));
    await tester.pumpAndSettle();

    // Send a short message as You
    await tester.enterText(find.byType(TextField), 'Oi!');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.text('Oi!'), findsOneWidget);

    // Toggle to character and send a longer message
    await tester.tap(find.byKey(const Key('author_selector_button')));
    await tester.pump();
    await tester.enterText(
      find.byType(TextField),
      'This is a much longer message from Widget Bob to test stacked timestamp.',
    );
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(
      find.text(
          'This is a much longer message from Widget Bob to test stacked timestamp.'),
      findsOneWidget,
    );

    // Long press first message -> Edit
    await tester.longPress(find.text('Oi!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Oi editado');
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();
    expect(find.text('Oi editado'), findsOneWidget);

    // Cleanup character
    final chars = await RustBridge.listCharacters();
    for (final c in chars) {
      await RustBridge.deleteCharacter(c.id);
    }
  });

  testWidgets('ChatScreen groups consecutive group messages and colors only author name',
      (tester) async {
    final alice = Character(
      id: 'c1',
      name: 'Alice',
      description: '',
      bubbleColor: '#EC4899',
      createdAt: 1,
      updatedAt: 1,
    );
    final summary = ConversationSummary(
      conversation: Conversation(
        id: 'g1',
        kind: 'group',
        name: 'Team',
        description: '',
        createdAt: 1,
        updatedAt: 1,
      ),
      memberIds: ['c1'],
    );
    final messages = [
      Message(
        id: 'm1',
        conversationId: 'g1',
        authorKind: 'character',
        authorCharacterId: 'c1',
        authorNameSnapshot: 'Alice',
        content: 'Short 1',
        createdAt: 1700000000000,
        updatedAt: 1700000000000,
      ),
      Message(
        id: 'm2',
        conversationId: 'g1',
        authorKind: 'character',
        authorCharacterId: 'c1',
        authorNameSnapshot: 'Alice',
        content: 'Short 2',
        createdAt: 1700000060000,
        updatedAt: 1700000060000,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          lang: 'en',
          summary: summary,
          characters: [alice],
          initialMessages: messages,
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Alice'),
      ),
      findsOneWidget,
    );
    expect(find.text('Short 1'), findsOneWidget);
    expect(find.text('Short 2'), findsOneWidget);

    // Swipe right on "Short 1" to mark as reply
    await tester.drag(find.text('Short 1'), const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('Replying to:'), findsOneWidget);
  });

  test('isNewerVersion compares semver correctly', () {
    expect(isNewerVersion('0.1.3', '0.1.2'), isTrue);
    expect(isNewerVersion('0.2.0', '0.1.9'), isTrue);
    expect(isNewerVersion('0.1.2', '0.1.2'), isFalse);
    expect(isNewerVersion('0.1.1', '0.1.2'), isFalse);
  });

  testWidgets('GroupFormScreen & SettingsScreen render and update settings',
      (tester) async {
    var settings = await RustBridge.getSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          settings: settings,
          onSettingsChanged: (s) => settings = s,
          onDataChanged: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(settings.theme, 'light');

    await tester.tap(find.text('Português'));
    await tester.pumpAndSettle();
    expect(settings.language, 'pt');

    // Reset back to defaults
    await RustBridge.updateSettings(theme: 'dark', language: 'en');

    // Test GroupFormScreen render
    await tester.pumpWidget(
      const MaterialApp(
        home: GroupFormScreen(lang: 'en', characters: []),
      ),
    );
    expect(find.text('New Group'), findsOneWidget);
  });

  testWidgets('HomeScreen filters conversations and shows author prefix',
      (tester) async {
    final c = await RustBridge.createCharacter(
      name: 'Aria',
      description: 'Direct test',
      bubbleColor: '#6366F1',
    );
    final convs = await RustBridge.listConversations();
    final directConv = convs.firstWhere((e) => e.character?.id == c.id);
    await RustBridge.sendMessage(
      conversationId: directConv.conversation.id,
      authorKind: 'user',
      content: 'Hi Aria',
    );
    await RustBridge.createGroup(
      name: 'Squad',
      description: 'Group test',
      memberCharacterIds: [c.id],
    );

    final settings = await RustBridge.getSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          settings: settings,
          onSettingsChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('You: Hi Aria'), findsOneWidget);
    expect(find.text('Aria'), findsOneWidget);
    expect(find.text('Squad'), findsOneWidget);

    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    expect(find.text('Squad'), findsOneWidget);
    expect(find.text('Aria'), findsNothing);

    await tester.tap(find.text('Direct'));
    await tester.pumpAndSettle();
    expect(find.text('Aria'), findsOneWidget);
    expect(find.text('Squad'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Aria'), findsOneWidget);
    expect(find.text('Squad'), findsOneWidget);
  });

  testWidgets(
      'ChatScreen shows date pills, breaks group >5min, shows reply author and copy',
      (tester) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final alice = Character(
      id: 'c1',
      name: 'Alice',
      description: '',
      bubbleColor: '#EC4899',
      createdAt: nowMs - 700000,
      updatedAt: nowMs - 700000,
    );
    final summary = ConversationSummary(
      conversation: Conversation(
        id: 'g2',
        kind: 'group',
        name: 'Team',
        description: '',
        createdAt: nowMs - 700000,
        updatedAt: nowMs - 700000,
      ),
      memberIds: ['c1'],
    );
    final messages = [
      Message(
        id: 'm10',
        conversationId: 'g2',
        authorKind: 'character',
        authorCharacterId: 'c1',
        authorNameSnapshot: 'Alice',
        content: 'Earlier message',
        createdAt: nowMs - 10 * 60 * 1000,
        updatedAt: nowMs - 10 * 60 * 1000,
      ),
      Message(
        id: 'm11',
        conversationId: 'g2',
        authorKind: 'character',
        authorCharacterId: 'c1',
        authorNameSnapshot: 'Alice',
        content: 'Later message after a longer pause in conversation',
        replyToMessageId: 'm10',
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          lang: 'en',
          summary: summary,
          characters: [alice],
          initialMessages: messages,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Today date pill
    expect(find.text('Today'), findsOneWidget);
    // Grouping breaks after 5 min + quoted reply author name: 'Alice' appears
    // as header for m10, header for m11, and author inside m11's quote block.
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Alice'),
      ),
      findsNWidgets(3),
    );

    // Tap quoted message to highlight and trigger scroll
    await tester.tap(find.text('Earlier message').last);
    await tester.pump(const Duration(milliseconds: 300));
    // Advance past highlight clear timer
    await tester.pump(const Duration(milliseconds: 1500));

    // Long press opens Copy option
    await tester.longPress(find.text('Earlier message').first);
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
  });

  testWidgets('Drafts persist, emoji picker inserts, delete confirms',
      (tester) async {
    DraftStore.clearAll();
    final c = await RustBridge.createCharacter(
      name: 'Clara',
      description: 'Draft & confirm test',
      bubbleColor: '#10B981',
    );
    final convs = await RustBridge.listConversations();
    final summary = convs.firstWhere((e) => e.character?.id == c.id);
    await RustBridge.sendMessage(
      conversationId: summary.conversation.id,
      authorKind: 'user',
      content: 'First msg',
    );

    final settings = await RustBridge.getSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          settings: settings,
          onSettingsChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Clara's chat
    await tester.tap(find.text('Clara'));
    await tester.pumpAndSettle();

    // Delete confirmation: Cancel keeps message, Delete removes it
    await tester.longPress(find.text('First msg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Message'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('First msg'), findsOneWidget);

    await tester.longPress(find.text('First msg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('First msg'), findsNothing);

    // Open emoji picker and insert emoji + text as draft
    await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('😀').first);
    await tester.pumpAndSettle();
    expect(find.text('😀'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField), 'Hey 🔥');
    await tester.pumpAndSettle();

    // Navigate back -> HomeScreen shows Draft preview
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hey 🔥'), findsOneWidget);

    // Clean up
    DraftStore.clearAll();
    await RustBridge.deleteCharacter(c.id);
  });

  testWidgets(
      'HomeScreen FAB, in-chat search, multi-select, formatting, and profile work',
      (tester) async {
    final c = await RustBridge.createCharacter(
      name: 'Dana',
      description: 'Test bio description',
      bubbleColor: '#3B82F6',
    );
    final convs = await RustBridge.listConversations();
    final summary = convs.firstWhere((e) => e.character?.id == c.id);
    await RustBridge.sendMessage(
      conversationId: summary.conversation.id,
      authorKind: 'user',
      content: 'Check *bold* and https://example.com',
    );
    await RustBridge.sendMessage(
      conversationId: summary.conversation.id,
      authorKind: 'character',
      authorCharacterId: c.id,
      content: 'Second searchable needle',
    );

    final settings = await RustBridge.getSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          settings: settings,
          onSettingsChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap FAB -> shows New Character and New Group
    await tester.tap(find.byKey(const Key('home_fab')));
    await tester.pumpAndSettle();
    expect(find.text('New Character'), findsOneWidget);
    expect(find.text('New Group'), findsOneWidget);
    // Dismiss bottom sheet
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Open Dana's chat
    await tester.tap(find.text('Dana'));
    await tester.pumpAndSettle();

    // Formatted message is rendered
    expect(find.textContaining('bold', findRichText: true), findsOneWidget);

    // Search in chat
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'needle');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1/1'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    // Multi-select mode
    await tester.longPress(find.text('Second searchable needle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select messages'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    // Tap header -> ProfileScreen
    await tester.tap(find.text('Dana').first);
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Test bio description'), findsOneWidget);

    // Cleanup
    await RustBridge.deleteCharacter(c.id);
  });

  testWidgets(
      'HomeScreen supports Pin, Archive, and global message search jump',
      (tester) async {
    final elena = await RustBridge.createCharacter(
      name: 'Elena',
      description: '',
      bubbleColor: '#EC4899',
    );
    final marcus = await RustBridge.createCharacter(
      name: 'Marcus',
      description: '',
      bubbleColor: '#10B981',
    );
    final convs = await RustBridge.listConversations();
    final elenaConv = convs.firstWhere((e) => e.character?.id == elena.id);
    await RustBridge.sendMessage(
      conversationId: elenaConv.conversation.id,
      authorKind: 'character',
      authorCharacterId: elena.id,
      content: 'Secret banana recipe',
    );

    final settings = await RustBridge.getSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          settings: settings,
          onSettingsChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Pin Elena
    await tester.longPress(find.text('Elena'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin chat'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.push_pin), findsOneWidget);

    // Archive Marcus -> moves into Archived filter
    await tester.longPress(find.text('Marcus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive chat'));
    await tester.pumpAndSettle();
    expect(find.text('Marcus'), findsNothing);
    expect(find.text('Archived (1)'), findsOneWidget);

    await tester.tap(find.text('Archived (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Marcus'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();

    // Global message search -> displays Messages section & jumps to ChatScreen
    await tester.enterText(find.byType(TextField).first, 'banana');
    await tester.pumpAndSettle();
    expect(find.text('MESSAGES'), findsOneWidget);
    await tester.tap(find.textContaining('Secret banana recipe').last);
    await tester.pumpAndSettle();
    expect(find.text('Secret banana recipe'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));

    await RustBridge.deleteCharacter(elena.id);
    await RustBridge.deleteCharacter(marcus.id);
  });

  testWidgets(
      'ChatScreen supports emoji reactions, pinned banner, wallpaper, and ticks',
      (tester) async {
    final nina = await RustBridge.createCharacter(
      name: 'Nina',
      description: '',
      bubbleColor: '#8B5CF6',
    );
    final convs = await RustBridge.listConversations();
    final summary = convs.firstWhere((e) => e.character?.id == nina.id);
    await RustBridge.sendMessage(
      conversationId: summary.conversation.id,
      authorKind: 'user',
      content: 'Hello Nina!',
    );
    final msgs = await RustBridge.listMessages(summary.conversation.id);

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          lang: 'en',
          summary: summary,
          characters: [nina],
          initialMessages: msgs,
          globalWallpaper: 'indigo',
          showTicks: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Ticks visible for user message
    expect(find.byIcon(Icons.done_all), findsOneWidget);

    // React with ❤️
    await tester.longPress(find.text('Hello Nina!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('❤️').first);
    await tester.pumpAndSettle();
    expect(find.text('❤️'), findsOneWidget);

    // Pin message -> top banner appears, then unpin removes it
    await tester.longPress(find.text('Hello Nina!'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin message'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsOneWidget);
    await tester.tap(find.byTooltip('Unpin message'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned message'), findsNothing);

    await RustBridge.deleteCharacter(nina.id);
  });

  testWidgets(
      'Group speaker selector keeps TextField focused when switching character',
      (tester) async {
    final alice = await RustBridge.createCharacter(
      name: 'Alice',
      description: '',
      bubbleColor: '#EC4899',
    );
    final bob = await RustBridge.createCharacter(
      name: 'Bob',
      description: '',
      bubbleColor: '#10B981',
    );
    final group = await RustBridge.createGroup(
      name: 'Squad',
      description: '',
      memberCharacterIds: [alice.id, bob.id],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          lang: 'en',
          summary: group,
          characters: [alice, bob],
          initialMessages: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final textFieldFinder = find.byType(TextField);
    await tester.tap(textFieldFinder);
    await tester.pumpAndSettle();
    TextField field() => tester.widget<TextField>(textFieldFinder);
    expect(field().focusNode?.hasFocus, isTrue);

    // Open inline group speaker picker
    await tester.tap(find.byKey(const Key('author_selector_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group_author_picker')), findsOneWidget);
    expect(field().focusNode?.hasFocus, isTrue);

    // Select Bob -> closes picker, keeps focus
    await tester.tap(find.descendant(
      of: find.byKey(const Key('group_author_picker')),
      matching: find.text('Bob'),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group_author_picker')), findsNothing);
    expect(field().focusNode?.hasFocus, isTrue);

    // Cleanup
    await RustBridge.deleteGroup(group.conversation.id);
    await RustBridge.deleteCharacter(alice.id);
    await RustBridge.deleteCharacter(bob.id);
  });
}
