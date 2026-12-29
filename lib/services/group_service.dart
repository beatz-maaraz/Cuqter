import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/models/group_model.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Firestore repository/service for Cuqter Groups.
///
/// Uses zero cloud storage — all group avatars are deterministic initials/icons
/// tinted with `avatarColor`.
class GroupService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  GroupService({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _groupsRef =>
      _firestore.collection('groups');

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection('users');

  /// Atomically creates a new group document and writes the initial system
  /// message (`"<Creator> created group '<Group Name>'"`).
  Future<GroupModel> createGroup({
    required String name,
    String description = '',
    required String avatarColor,
    required List<String> selectedMemberIds,
  }) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) {
      throw StateError('You must be signed in to create a group.');
    }

    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Group name cannot be empty.');
    }
    if (trimmedName.length > 50) {
      throw ArgumentError('Group name must be 50 characters or fewer.');
    }

    final trimmedDescription = description.trim();
    if (trimmedDescription.length > 150) {
      throw ArgumentError('Description must be 150 characters or fewer.');
    }

    final otherIds = selectedMemberIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty && id != currentUser.uid)
        .toSet();
    if (otherIds.isEmpty) {
      throw ArgumentError('Select at least one other member.');
    }

    // Resolve creator display name for the initial system message.
    String creatorName = currentUser.displayName?.trim() ?? '';
    try {
      final creatorDoc = await _usersRef.doc(currentUser.uid).get();
      final data = creatorDoc.data();
      final rawName = (data?['name'] ?? data?['displayName'] ?? '')
          .toString()
          .trim();
      final rawUsername = (data?['username'] ?? '').toString().trim();
      if (rawName.isNotEmpty) {
        creatorName = rawName;
      } else if (rawUsername.isNotEmpty) {
        creatorName = rawUsername;
      }
    } catch (_) {}
    if (creatorName.isEmpty) {
      creatorName = 'Someone';
    }

    final memberIds = <String>[currentUser.uid, ...otherIds];
    final roles = <String, String>{
      currentUser.uid: GroupRole.admin.value,
      for (final uid in otherIds) uid: GroupRole.member.value,
    };

    final groupDoc = _groupsRef.doc();
    final systemMsgDoc = groupDoc.collection('messages').doc();
    final systemText = "$creatorName created group '$trimmedName'";

    final batch = _firestore.batch();
    batch.set(groupDoc, {
      'name': trimmedName,
      'description': trimmedDescription,
      'avatarColor': avatarColor,
      'createdBy': currentUser.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'memberIds': memberIds,
      'roles': roles,
      'lastMessage': {
        'text': systemText,
        'senderId': currentUser.uid,
        'senderName': creatorName,
        'sentAt': FieldValue.serverTimestamp(),
      },
    });

    batch.set(systemMsgDoc, {
      'senderId': currentUser.uid,
      'senderName': creatorName,
      'text': systemText,
      'type': 'system',
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    return GroupModel(
      id: groupDoc.id,
      name: trimmedName,
      description: trimmedDescription,
      avatarColor: avatarColor,
      createdBy: currentUser.uid,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      memberIds: memberIds,
      roles: {
        currentUser.uid: GroupRole.admin,
        for (final uid in otherIds) uid: GroupRole.member,
      },
      lastMessage: GroupLastMessage(
        text: systemText,
        senderId: currentUser.uid,
        senderName: creatorName,
        sentAt: DateTime.now(),
      ),
    );
  }

  /// Streams all groups that contain [uid] in `memberIds`, sorted by most
  /// recent activity (`updatedAt` descending).
  Stream<List<GroupModel>> getUserGroups(String uid) {
    if (uid.isEmpty) return Stream.value(const []);
    return _groupsRef.where('memberIds', arrayContains: uid).snapshots().map((
      snapshot,
    ) {
      final groups = snapshot.docs.map(GroupModel.fromDoc).toList();
      groups.sort((a, b) {
        final timeA = a.lastMessage?.sentAt ?? a.updatedAt ?? a.createdAt;
        final timeB = b.lastMessage?.sentAt ?? b.updatedAt ?? b.createdAt;
        if (timeA == null && timeB == null) return a.name.compareTo(b.name);
        if (timeA == null) return 1;
        if (timeB == null) return -1;
        return timeB.compareTo(timeA);
      });
      return groups;
    });
  }

  /// Fetches a single group document once. Returns `null` if it does not exist.
  Future<GroupModel?> getGroupDetails(String groupId) async {
    final doc = await _groupsRef.doc(groupId).get();
    if (!doc.exists) return null;
    return GroupModel.fromDoc(doc);
  }

  /// Live stream for a single group document.
  Stream<GroupModel?> streamGroupDetails(String groupId) {
    return _groupsRef.doc(groupId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return GroupModel.fromDoc(doc);
    });
  }

  /// Resolves every UID in [group.memberIds] from `users/{uid}`, attaches the
  /// corresponding [GroupRole], and sorts **admins first**, then alphabetically
  /// by display name. Missing/deleted profiles resolve safely to `Unknown User`.
  Future<List<GroupMember>> getGroupMembers(GroupModel group) async {
    final futures = group.memberIds.map((uid) async {
      final role = group.roleOf(uid);
      try {
        final doc = await _usersRef.doc(uid).get();
        return GroupMember.fromUserMap(
          uid: uid,
          role: role,
          userMap: doc.exists ? doc.data() : null,
        );
      } catch (_) {
        return GroupMember.fromUserMap(uid: uid, role: role, userMap: null);
      }
    });

    final members = await Future.wait(futures);
    members.sort(GroupMember.compareAdminsFirst);
    return members;
  }

  /// Appends a `system` message to `groups/{groupId}/messages` and updates
  /// the parent group's `lastMessage` and `updatedAt`.
  Future<void> sendSystemMessage({
    required String groupId,
    required String text,
    String? senderId,
    String senderName = 'System',
  }) async {
    final uid = senderId ?? _auth.currentUser?.uid ?? 'system';
    final groupDoc = _groupsRef.doc(groupId);
    final msgDoc = groupDoc.collection('messages').doc();

    final batch = _firestore.batch();
    batch.set(msgDoc, {
      'senderId': uid,
      'senderName': senderName,
      'text': text.trim(),
      'type': 'system',
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(groupDoc, {
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': {
        'text': text.trim(),
        'senderId': uid,
        'senderName': senderName,
        'sentAt': FieldValue.serverTimestamp(),
      },
    });
    await batch.commit();
  }

  Future<String> _resolveCurrentSenderName(User user) async {
    String senderName = user.displayName?.trim() ?? '';
    if (senderName.isEmpty) {
      try {
        final doc = await _usersRef.doc(user.uid).get();
        final data = doc.data();
        senderName = (data?['name'] ?? data?['username'] ?? 'User')
            .toString()
            .trim();
      } catch (_) {
        senderName = 'User';
      }
    }
    return senderName.isEmpty ? 'User' : senderName;
  }

  /// Sends a `text` message (with optional reply metadata) to
  /// `groups/{groupId}/messages` and updates `lastMessage` and `updatedAt`.
  Future<void> sendTextMessage({
    required String groupId,
    required String text,
    String type = 'text',
    String? replyToId,
    String? replyToText,
    String? replyToSenderName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in.');
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final senderName = await _resolveCurrentSenderName(user);
    final groupDoc = _groupsRef.doc(groupId);
    final msgDoc = groupDoc.collection('messages').doc();
    final batch = _firestore.batch();
    batch.set(msgDoc, {
      'senderId': user.uid,
      'senderName': senderName,
      'text': trimmed,
      'type': type,
      'createdAt': FieldValue.serverTimestamp(),
      if (replyToId != null) 'replyToId': replyToId,
      if (replyToText != null) 'replyToText': replyToText,
      if (replyToSenderName != null) 'replyToSenderName': replyToSenderName,
    });
    batch.update(groupDoc, {
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': {
        'text': trimmed,
        'senderId': user.uid,
        'senderName': senderName,
        'sentAt': FieldValue.serverTimestamp(),
      },
    });
    await batch.commit();
  }

  /// Sends a media message (image / video / audio / document) whose file has
  /// already been uploaded to Cloudinary.
  Future<void> sendMediaMessage({
    required String groupId,
    required String type,
    required String mediaUrl,
    required String previewText,
    String? fileName,
    String? replyToId,
    String? replyToText,
    String? replyToSenderName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in.');

    final senderName = await _resolveCurrentSenderName(user);
    final groupDoc = _groupsRef.doc(groupId);
    final msgDoc = groupDoc.collection('messages').doc();
    final batch = _firestore.batch();
    batch.set(msgDoc, {
      'senderId': user.uid,
      'senderName': senderName,
      'text': previewText,
      'type': type,
      'mediaUrl': mediaUrl,
      if (fileName != null && fileName.isNotEmpty) 'fileName': fileName,
      'createdAt': FieldValue.serverTimestamp(),
      if (replyToId != null) 'replyToId': replyToId,
      if (replyToText != null) 'replyToText': replyToText,
      if (replyToSenderName != null) 'replyToSenderName': replyToSenderName,
    });
    batch.update(groupDoc, {
      'updatedAt': FieldValue.serverTimestamp(),
      'lastMessage': {
        'text': previewText,
        'senderId': user.uid,
        'senderName': senderName,
        'sentAt': FieldValue.serverTimestamp(),
      },
    });
    await batch.commit();
  }

  /// Toggles the current user's emoji reaction on a group message.
  Future<void> toggleReaction({
    required String groupId,
    required String messageId,
    required String emoji,
    String? currentEmoji,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final msgRef = _groupsRef
        .doc(groupId)
        .collection('messages')
        .doc(messageId);
    if (currentEmoji == emoji) {
      await msgRef.update({'reactions.$uid': FieldValue.delete()});
    } else {
      await msgRef.update({'reactions.$uid': emoji});
    }
  }

  /// Deletes a message document from `groups/{groupId}/messages`.
  Future<void> deleteMessage({
    required String groupId,
    required String messageId,
  }) async {
    await _groupsRef
        .doc(groupId)
        .collection('messages')
        .doc(messageId)
        .delete();
  }

  /// Streams messages inside a group ordered oldest → newest.
  Stream<List<GroupMessageModel>> streamMessages(String groupId) {
    return _groupsRef
        .doc(groupId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map(GroupMessageModel.fromDoc).toList());
  }

  /// Fetches all existing app users excluding the currently signed-in user,
  /// sorted alphabetically by display name.
  Future<List<GroupMember>> fetchSelectableUsers() async {
    final currentUid = _auth.currentUser?.uid;
    final snap = await _usersRef.get();
    final users = <GroupMember>[];
    for (final doc in snap.docs) {
      if (doc.id == currentUid) continue;
      users.add(
        GroupMember.fromUserMap(
          uid: doc.id,
          role: GroupRole.member,
          userMap: doc.data(),
        ),
      );
    }
    users.sort(GroupMember.compareAdminsFirst);
    return users;
  }
}
