import 'dart:async';

import 'package:cuqter/Screen/groups/group_chat_screen.dart';
import 'package:cuqter/Screen/groups/group_profile_screen.dart';
import 'package:cuqter/models/group_model.dart';
import 'package:cuqter/services/group_service.dart';
import 'package:cuqter/widgets/animated_send_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGroupService implements GroupService {
  final GroupModel group;
  final List<GroupMember> members;
  final StreamController<GroupModel?> _groupController =
      StreamController<GroupModel?>.broadcast();
  final StreamController<List<GroupMessageModel>> _messagesController =
      StreamController<List<GroupMessageModel>>.broadcast();
  final List<GroupMessageModel> messages = [];
  final List<String> sentTexts = [];
  String? lastReplyToId;
  final String _uid;

  _FakeGroupService({
    required this.group,
    required this.members,
    required String uid,
    List<GroupMessageModel> initialMessages = const [],
  }) : _uid = uid {
    messages.addAll(initialMessages);
  }

  void emitMessages() => _messagesController.add(List.unmodifiable(messages));

  void dispose() {
    _groupController.close();
    _messagesController.close();
  }

  @override
  String? get currentUserId => _uid;

  @override
  Stream<GroupModel?> streamGroupDetails(String groupId) async* {
    yield group;
    yield* _groupController.stream;
  }

  @override
  Future<GroupModel?> getGroupDetails(String groupId) async => group;

  @override
  Future<List<GroupMember>> getGroupMembers(GroupModel group) async => members;

  @override
  Stream<List<GroupMessageModel>> streamMessages(String groupId) async* {
    yield List.unmodifiable(messages);
    yield* _messagesController.stream;
  }

  @override
  Future<void> sendTextMessage({
    required String groupId,
    required String text,
    String type = 'text',
    String? replyToId,
    String? replyToText,
    String? replyToSenderName,
  }) async {
    sentTexts.add(text);
    lastReplyToId = replyToId;
    messages.add(
      GroupMessageModel(
        id: 'm_${messages.length + 1}',
        senderId: _uid,
        senderName: 'Alice',
        text: text,
        type: type,
        createdAt: DateTime(2026, 12, 29, 10, 5),
        replyToId: replyToId,
        replyToText: replyToText,
        replyToSenderName: replyToSenderName,
      ),
    );
    emitMessages();
  }

  @override
  Future<void> sendMediaMessage({
    required String groupId,
    required String type,
    required String mediaUrl,
    required String previewText,
    String? fileName,
    String? replyToId,
    String? replyToText,
    String? replyToSenderName,
  }) async {}

  @override
  Future<void> sendSystemMessage({
    required String groupId,
    required String text,
    String? senderId,
    String senderName = 'System',
  }) async {}

  @override
  Future<void> toggleReaction({
    required String groupId,
    required String messageId,
    required String emoji,
    String? currentEmoji,
  }) async {}

  @override
  Future<void> deleteMessage({
    required String groupId,
    required String messageId,
  }) async {
    messages.removeWhere((m) => m.id == messageId);
    emitMessages();
  }

  @override
  Future<void> deleteMessages({
    required String groupId,
    required Iterable<String> messageIds,
  }) async {
    final ids = messageIds.toSet();
    messages.removeWhere((m) => ids.contains(m.id));
    emitMessages();
  }

  @override
  Future<void> clearAllMessages(String groupId) async {
    messages.clear();
    emitMessages();
  }

  @override
  Future<void> leaveGroup(String groupId) async {}

  @override
  Future<void> deleteGroup(String groupId) async {}

  @override
  Future<GroupModel> createGroup({
    required String name,
    String description = '',
    required String avatarColor,
    required List<String> selectedMemberIds,
  }) => throw UnimplementedError();

  @override
  Future<List<GroupMember>> fetchSelectableUsers() =>
      throw UnimplementedError();

  @override
  Stream<List<GroupModel>> getUserGroups(String uid) =>
      throw UnimplementedError();
}

void main() {
  testWidgets(
    'GroupChatScreen renders group header, messages, sends message, and opens Group Info',
    (tester) async {
      final group = GroupModel(
        id: 'g1',
        name: 'Weekend Plans',
        description: 'Trip planning',
        avatarColor: '#2563EB',
        createdBy: 'u1',
        createdAt: DateTime(2026, 12, 20),
        memberIds: const ['u1', 'u2'],
        roles: const {'u1': GroupRole.admin, 'u2': GroupRole.member},
      );
      const members = [
        GroupMember(
          uid: 'u1',
          displayName: 'Alice',
          email: 'alice@example.com',
          username: 'alice',
          role: GroupRole.admin,
        ),
        GroupMember(
          uid: 'u2',
          displayName: 'Bob',
          email: 'bob@example.com',
          username: 'bob',
          role: GroupRole.member,
        ),
      ];
      final fakeService = _FakeGroupService(
        group: group,
        members: members,
        uid: 'u1',
        initialMessages: [
          GroupMessageModel(
            id: 'sys1',
            senderId: 'u1',
            senderName: 'Alice',
            text: "Alice created group 'Weekend Plans'",
            type: 'system',
            createdAt: DateTime(2026, 12, 29, 9, 0),
          ),
          GroupMessageModel(
            id: 'm1',
            senderId: 'u2',
            senderName: 'Bob',
            text: 'Hey everyone!',
            type: 'text',
            createdAt: DateTime(2026, 12, 29, 9, 5),
          ),
        ],
      );
      addTearDown(fakeService.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: GroupChatScreen(
            groupId: 'g1',
            initialGroup: group,
            groupService: fakeService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header and initial messages rendered.
      expect(find.text('Weekend Plans'), findsOneWidget);
      expect(find.text("Alice created group 'Weekend Plans'"), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('Hey everyone!'), findsOneWidget);

      // Sending a message invokes GroupService.sendTextMessage and updates UI.
      await tester.enterText(find.byType(TextField), 'See you Saturday!');
      await tester.pump();
      await tester.tap(find.byType(AnimatedSendButton));
      await tester.pumpAndSettle();

      expect(fakeService.sentTexts, ['See you Saturday!']);
      expect(find.text('See you Saturday!'), findsOneWidget);

      // Tapping Group Info inside the More options menu opens GroupProfileScreen.
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Group Info'));
      await tester.pumpAndSettle();

      expect(find.byType(GroupProfileScreen), findsOneWidget);
      expect(find.text('Group Info'), findsOneWidget);
      expect(find.text('Trip planning'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('(You)'), findsOneWidget);
    },
  );
}
