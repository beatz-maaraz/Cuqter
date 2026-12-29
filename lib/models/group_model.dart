import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// Role assigned to a user inside a group's `roles` map.
enum GroupRole {
  admin,
  member;

  String get value => name;

  String get label => switch (this) {
    GroupRole.admin => 'Admin',
    GroupRole.member => 'Member',
  };

  static GroupRole fromValue(Object? raw) {
    final normalized = raw?.toString().trim().toLowerCase();
    return normalized == 'admin' ? GroupRole.admin : GroupRole.member;
  }
}

/// Curated local avatar color palette (stored in Firestore as `#RRGGBB` hex).
/// Requires zero cloud storage or image uploads.
const List<String> kGroupAvatarColors = [
  '#2563EB', // Royal Blue
  '#0D9488', // Teal
  '#7C3AED', // Violet
  '#DB2777', // Pink
  '#EA580C', // Orange
  '#16A34A', // Green
  '#4F46E5', // Indigo
  '#DC2626', // Crimson
  '#0891B2', // Cyan
  '#52525B', // Graphite
];

/// Parses a `#RRGGBB` or `RRGGBB` hex string into a [Color].
Color parseGroupAvatarColor(String? hex) {
  final raw = (hex ?? '').trim().replaceAll('#', '');
  if (raw.length == 6) {
    final parsed = int.tryParse('FF$raw', radix: 16);
    if (parsed != null) return Color(parsed);
  }
  if (raw.length == 8) {
    final parsed = int.tryParse(raw, radix: 16);
    if (parsed != null) return Color(parsed);
  }
  return const Color(0xFF2563EB);
}

/// Extracts up to 2 uppercase initials from a group name.
String groupInitialsFromName(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'G';
  if (parts.length == 1) {
    final word = parts.first;
    return word.substring(0, word.length >= 2 ? 2 : 1).toUpperCase();
  }
  return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
}

/// Summary of the most recent message stored directly on `groups/{groupId}`.
class GroupLastMessage {
  final String text;
  final String senderId;
  final String senderName;
  final DateTime? sentAt;

  const GroupLastMessage({
    required this.text,
    required this.senderId,
    required this.senderName,
    this.sentAt,
  });

  factory GroupLastMessage.fromMap(Map<String, dynamic> map) {
    final rawTime = map['sentAt'];
    DateTime? sentAt;
    if (rawTime is Timestamp) {
      sentAt = rawTime.toDate();
    } else if (rawTime is DateTime) {
      sentAt = rawTime;
    }
    return GroupLastMessage(
      text: (map['text'] ?? '').toString(),
      senderId: (map['senderId'] ?? '').toString(),
      senderName: (map['senderName'] ?? '').toString(),
      sentAt: sentAt,
    );
  }

  Map<String, dynamic> toMap({bool useServerTimestamp = false}) => {
    'text': text,
    'senderId': senderId,
    'senderName': senderName,
    'sentAt': useServerTimestamp
        ? FieldValue.serverTimestamp()
        : (sentAt != null ? Timestamp.fromDate(sentAt!) : null),
  };
}

/// Resolved group member combining a UID, [GroupRole], and profile details
/// loaded from `users/{uid}`.
class GroupMember {
  final String uid;
  final String displayName;
  final String email;
  final String username;
  final GroupRole role;
  final bool isMissingProfile;

  const GroupMember({
    required this.uid,
    required this.displayName,
    required this.email,
    required this.username,
    required this.role,
    this.isMissingProfile = false,
  });

  factory GroupMember.fromUserMap({
    required String uid,
    required GroupRole role,
    Map<String, dynamic>? userMap,
  }) {
    if (userMap == null) {
      return GroupMember(
        uid: uid,
        displayName: 'Unknown User',
        email: '',
        username: '',
        role: role,
        isMissingProfile: true,
      );
    }

    final rawName = (userMap['name'] ?? userMap['displayName'] ?? '')
        .toString()
        .trim();
    final rawUsername = (userMap['username'] ?? '').toString().trim();
    final rawEmail = (userMap['email'] ?? '').toString().trim();

    return GroupMember(
      uid: uid,
      displayName: rawName.isNotEmpty
          ? rawName
          : (rawUsername.isNotEmpty ? rawUsername : 'Unknown User'),
      email: rawEmail,
      username: rawUsername,
      role: role,
      isMissingProfile: false,
    );
  }

  factory GroupMember.fromMap(Map<String, dynamic> map) {
    return GroupMember(
      uid: (map['uid'] ?? '').toString(),
      displayName: (map['displayName'] ?? map['name'] ?? 'Unknown User')
          .toString(),
      email: (map['email'] ?? '').toString(),
      username: (map['username'] ?? '').toString(),
      role: GroupRole.fromValue(map['role']),
      isMissingProfile: map['isMissingProfile'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'displayName': displayName,
    'email': email,
    'username': username,
    'role': role.value,
    'isMissingProfile': isMissingProfile,
  };

  /// Secondary label preferring `@username` and falling back to email.
  String get subtitle {
    if (username.isNotEmpty) return '@$username';
    if (email.isNotEmpty) return email;
    return isMissingProfile ? 'Deleted account' : '';
  }

  /// Comparator: admins first, then alphabetical by display name.
  static int compareAdminsFirst(GroupMember a, GroupMember b) {
    if (a.role != b.role) {
      return a.role == GroupRole.admin ? -1 : 1;
    }
    return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
  }
}

/// Core Firestore group model (`groups/{groupId}`).
class GroupModel {
  final String id;
  final String name;
  final String description;
  final String avatarColor;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<String> memberIds;
  final Map<String, GroupRole> roles;
  final GroupLastMessage? lastMessage;

  const GroupModel({
    required this.id,
    required this.name,
    required this.description,
    required this.avatarColor,
    required this.createdBy,
    this.createdAt,
    this.updatedAt,
    required this.memberIds,
    required this.roles,
    this.lastMessage,
  });

  GroupRole roleOf(String uid) => roles[uid] ?? GroupRole.member;

  bool isAdmin(String uid) => roleOf(uid) == GroupRole.admin;

  int get memberCount => memberIds.length;

  factory GroupModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return GroupModel.fromMap(doc.id, doc.data() ?? const {});
  }

  factory GroupModel.fromMap(String id, Map<String, dynamic> map) {
    final rawMemberIds = map['memberIds'];
    final memberIds = rawMemberIds is List
        ? rawMemberIds.map((e) => e.toString()).toList()
        : <String>[];

    final rawRoles = map['roles'];
    final roles = <String, GroupRole>{};
    if (rawRoles is Map) {
      rawRoles.forEach((key, value) {
        roles[key.toString()] = GroupRole.fromValue(value);
      });
    }

    final rawCreatedAt = map['createdAt'];
    final rawUpdatedAt = map['updatedAt'];
    final rawLast = map['lastMessage'];

    return GroupModel(
      id: id,
      name: (map['name'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      avatarColor: (map['avatarColor'] ?? kGroupAvatarColors.first).toString(),
      createdBy: (map['createdBy'] ?? '').toString(),
      createdAt: rawCreatedAt is Timestamp ? rawCreatedAt.toDate() : null,
      updatedAt: rawUpdatedAt is Timestamp ? rawUpdatedAt.toDate() : null,
      memberIds: memberIds,
      roles: roles,
      lastMessage: rawLast is Map<String, dynamic>
          ? GroupLastMessage.fromMap(rawLast)
          : (rawLast is Map
                ? GroupLastMessage.fromMap(Map<String, dynamic>.from(rawLast))
                : null),
    );
  }

  Map<String, dynamic> toMap({bool useServerTimestamps = false}) => {
    'name': name.trim(),
    'description': description.trim(),
    'avatarColor': avatarColor,
    'createdBy': createdBy,
    'createdAt': useServerTimestamps
        ? FieldValue.serverTimestamp()
        : (createdAt != null ? Timestamp.fromDate(createdAt!) : null),
    'updatedAt': useServerTimestamps
        ? FieldValue.serverTimestamp()
        : (updatedAt != null ? Timestamp.fromDate(updatedAt!) : null),
    'memberIds': memberIds,
    'roles': {for (final entry in roles.entries) entry.key: entry.value.value},
    'lastMessage': lastMessage?.toMap(useServerTimestamp: useServerTimestamps),
  };
}

/// Message stored inside `groups/{groupId}/messages/{messageId}`.
class GroupMessageModel {
  final String id;
  final String senderId;
  final String senderName;
  final String text;
  final String type; // "text" | "system" | "image" | "video" | "audio" | "document" | "location" | "contact"
  final DateTime? createdAt;
  final String? mediaUrl;
  final String? fileName;
  final String? replyToId;
  final String? replyToText;
  final String? replyToSenderName;
  final Map<String, String> reactions; // uid -> emoji

  const GroupMessageModel({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.type,
    this.createdAt,
    this.mediaUrl,
    this.fileName,
    this.replyToId,
    this.replyToText,
    this.replyToSenderName,
    this.reactions = const {},
  });

  bool get isSystem => type == 'system';
  bool get isImage => type == 'image' && (mediaUrl?.isNotEmpty ?? false);
  bool get isVideo => type == 'video' && (mediaUrl?.isNotEmpty ?? false);
  bool get isAudio => type == 'audio' && (mediaUrl?.isNotEmpty ?? false);
  bool get isDocument => type == 'document' && (mediaUrl?.isNotEmpty ?? false);

  factory GroupMessageModel.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return GroupMessageModel.fromMap(doc.id, doc.data() ?? const {});
  }

  factory GroupMessageModel.fromMap(String id, Map<String, dynamic> map) {
    final rawCreatedAt = map['createdAt'];
    final rawReactions = map['reactions'];
    final reactions = <String, String>{};
    if (rawReactions is Map) {
      rawReactions.forEach((k, v) {
        if (v != null && v.toString().isNotEmpty) {
          reactions[k.toString()] = v.toString();
        }
      });
    }

    return GroupMessageModel(
      id: id,
      senderId: (map['senderId'] ?? '').toString(),
      senderName: (map['senderName'] ?? '').toString(),
      text: (map['text'] ?? '').toString(),
      type: (map['type'] ?? 'text').toString(),
      createdAt: rawCreatedAt is Timestamp ? rawCreatedAt.toDate() : null,
      mediaUrl: map['mediaUrl']?.toString(),
      fileName: map['fileName']?.toString(),
      replyToId: map['replyToId']?.toString(),
      replyToText: map['replyToText']?.toString(),
      replyToSenderName: map['replyToSenderName']?.toString(),
      reactions: reactions,
    );
  }

  Map<String, dynamic> toMap({bool useServerTimestamp = true}) => {
    'senderId': senderId,
    'senderName': senderName,
    'text': text,
    'type': type,
    'createdAt': useServerTimestamp
        ? FieldValue.serverTimestamp()
        : (createdAt != null ? Timestamp.fromDate(createdAt!) : null),
    if (mediaUrl != null) 'mediaUrl': mediaUrl,
    if (fileName != null) 'fileName': fileName,
    if (replyToId != null) 'replyToId': replyToId,
    if (replyToText != null) 'replyToText': replyToText,
    if (replyToSenderName != null) 'replyToSenderName': replyToSenderName,
    if (reactions.isNotEmpty) 'reactions': reactions,
  };
}
