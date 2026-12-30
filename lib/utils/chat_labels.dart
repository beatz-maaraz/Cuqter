import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Built-in label presets available for every user profile and chat filter.
const List<String> kDefaultChatLabels = <String>[
  'Favorites',
  'Groups',
  'Friends',
  'Family',
  'Work',
];

/// Normalizes a user-entered label string (trimmed, single spaces).
String normalizeChatLabel(String raw) {
  return raw.trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// Parses the `chat_labels` map (`peerId -> [labelNames]`) from a user doc.
Map<String, List<String>> parseChatLabelsMap(Map<String, dynamic>? userData) {
  final rawMap = userData?['chat_labels'];
  if (rawMap is! Map) return <String, List<String>>{};

  final result = <String, List<String>>{};
  rawMap.forEach((key, value) {
    final peerId = key.toString();
    if (value is List) {
      final labels = value
          .map((e) => normalizeChatLabel(e.toString()))
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
      if (labels.isNotEmpty) {
        result[peerId] = labels;
      }
    }
  });
  return result;
}

/// Parses `custom_labels` list from a user doc.
List<String> parseCustomLabels(Map<String, dynamic>? userData) {
  final rawList = userData?['custom_labels'];
  if (rawList is! List) return <String>[];

  final seen = <String>{};
  final result = <String>[];
  for (final item in rawList) {
    final normalized = normalizeChatLabel(item.toString());
    if (normalized.isEmpty) continue;
    final lower = normalized.toLowerCase();
    if (seen.add(lower)) {
      result.add(normalized);
    }
  }
  return result;
}

/// Parses `favorite_contacts` list from a user doc.
List<String> parseFavoriteContacts(Map<String, dynamic>? userData) {
  final rawList = userData?['favorite_contacts'];
  if (rawList is! List) return <String>[];
  return rawList.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
}

/// Returns all unique labels assigned to [peerId], keeping `'Favorites'` in
/// sync with the legacy `favorite_contacts` array.
List<String> parseUserLabels(Map<String, dynamic>? userData, String peerId) {
  final labelsMap = parseChatLabelsMap(userData);
  final labels = List<String>.from(labelsMap[peerId] ?? const <String>[]);
  final favorites = parseFavoriteContacts(userData);

  final hasFavoriteLabel = labels.any((l) => l.toLowerCase() == 'favorites');
  if (favorites.contains(peerId) && !hasFavoriteLabel) {
    labels.insert(0, 'Favorites');
  }
  return labels;
}

/// Returns true if [peerId] has [label] (case-insensitive).
bool userHasLabel(Map<String, dynamic>? userData, String peerId, String label) {
  final target = label.toLowerCase();
  return parseUserLabels(
    userData,
    peerId,
  ).any((existing) => existing.toLowerCase() == target);
}

/// Parses `label_order` list from a user doc.
List<String> parseLabelOrder(Map<String, dynamic>? userData) {
  final rawList = userData?['label_order'];
  if (rawList is! List) return <String>[];

  final seen = <String>{};
  final result = <String>[];
  for (final item in rawList) {
    final normalized = normalizeChatLabel(item.toString());
    if (normalized.isEmpty) continue;
    final lower = normalized.toLowerCase();
    if (seen.add(lower)) {
      result.add(normalized);
    }
  }
  return result;
}

/// Parses `hidden_labels` list (deleted default labels) from a user doc.
List<String> parseHiddenLabels(Map<String, dynamic>? userData) {
  final rawList = userData?['hidden_labels'];
  if (rawList is! List) return <String>[];
  return rawList
      .map((e) => normalizeChatLabel(e.toString()).toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet()
      .toList();
}

/// Returns all selectable labels (defaults + user custom + any assigned),
/// ordered according to `label_order` when present, excluding `hidden_labels`.
List<String> collectAvailableLabels(Map<String, dynamic>? userData) {
  final seen = <String>{};
  final hidden = parseHiddenLabels(userData).toSet();
  final result = <String>[];

  void addUnique(String value) {
    final normalized = normalizeChatLabel(value);
    if (normalized.isEmpty) return;
    final lower = normalized.toLowerCase();
    if (hidden.contains(lower)) return;
    if (seen.add(lower)) {
      result.add(normalized);
    }
  }

  for (final ordered in parseLabelOrder(userData)) {
    addUnique(ordered);
  }
  for (final preset in kDefaultChatLabels) {
    addUnique(preset);
  }
  for (final custom in parseCustomLabels(userData)) {
    addUnique(custom);
  }
  for (final assigned in parseChatLabelsMap(userData).values) {
    for (final label in assigned) {
      addUnique(label);
    }
  }
  return result;
}

/// Returns labels that should appear as extra filter pills in the chat list
/// (excludes `'Favorites'` because it is already a dedicated filter chip).
List<String> collectFilterableCustomLabels(Map<String, dynamic>? userData) {
  return collectAvailableLabels(
    userData,
  ).where((l) => l.toLowerCase() != 'favorites').toList();
}

/// Curated set of selectable icons for chat labels (key -> IconData).
const List<({String key, IconData icon, String label})> kChatLabelIconOptions =
    [
      (key: 'label', icon: Icons.label_rounded, label: 'Label'),
      (key: 'favorite', icon: Icons.favorite_rounded, label: 'Favorites'),
      (key: 'people', icon: Icons.people_rounded, label: 'Friends'),
      (key: 'home', icon: Icons.home_rounded, label: 'Family'),
      (key: 'work', icon: Icons.work_rounded, label: 'Work'),
      (key: 'group', icon: Icons.group_rounded, label: 'Group'),
      (key: 'school', icon: Icons.school_rounded, label: 'College'),
      (key: 'star', icon: Icons.star_rounded, label: 'VIP'),
      (key: 'bolt', icon: Icons.bolt_rounded, label: 'Urgent'),
      (key: 'folder', icon: Icons.folder_rounded, label: 'Folder'),
      (key: 'bookmark', icon: Icons.bookmark_rounded, label: 'Saved'),
      (key: 'music', icon: Icons.music_note_rounded, label: 'Music'),
      (key: 'gaming', icon: Icons.sports_esports_rounded, label: 'Gaming'),
      (key: 'shop', icon: Icons.shopping_bag_rounded, label: 'Shop'),
      (key: 'travel', icon: Icons.flight_rounded, label: 'Travel'),
    ];

/// Parses the `label_icons` map (`lowercaseLabel -> iconKey`) from a user doc.
Map<String, String> parseLabelIcons(Map<String, dynamic>? userData) {
  final raw = userData?['label_icons'];
  if (raw is! Map) return <String, String>{};
  final result = <String, String>{};
  raw.forEach((key, value) {
    final k = normalizeChatLabel(key.toString()).toLowerCase();
    final v = value?.toString().trim() ?? '';
    if (k.isNotEmpty && v.isNotEmpty) {
      result[k] = v;
    }
  });
  return result;
}

/// Resolves a [HugeIcons] vector icon for a saved [iconKey], falling back to
/// `strokeRoundedTag01`.
List<List<dynamic>> hugeIconForLabelKey(String? iconKey) {
  switch ((iconKey ?? '').trim().toLowerCase()) {
    case 'favorite':
      return huge.HugeIcons.strokeRoundedFavourite;
    case 'people':
      return huge.HugeIcons.strokeRoundedUserMultiple;
    case 'home':
      return huge.HugeIcons.strokeRoundedHome01;
    case 'work':
      return huge.HugeIcons.strokeRoundedBriefcase01;
    case 'group':
      return huge.HugeIcons.strokeRoundedUserGroup;
    case 'school':
      return huge.HugeIcons.strokeRoundedMortarboard01;
    case 'star':
      return huge.HugeIcons.strokeRoundedStar;
    case 'bolt':
      return huge.HugeIcons.strokeRoundedFlash;
    case 'folder':
      return huge.HugeIcons.strokeRoundedFolder01;
    case 'bookmark':
      return huge.HugeIcons.strokeRoundedBookmark01;
    case 'music':
      return huge.HugeIcons.strokeRoundedMusicNote01;
    case 'gaming':
      return huge.HugeIcons.strokeRoundedGameController01;
    case 'shop':
      return huge.HugeIcons.strokeRoundedShoppingBag01;
    case 'travel':
      return huge.HugeIcons.strokeRoundedAirplane01;
    case 'label':
    default:
      return huge.HugeIcons.strokeRoundedTag01;
  }
}

/// Returns the best matching [HugeIcons] vector icon for a chat/profile label.
List<List<dynamic>> hugeIconForChatLabel(
  String label, {
  Map<String, String>? customIcons,
}) {
  final lower = label.toLowerCase();
  final customKey = customIcons?[lower];
  if (customKey != null && customKey.isNotEmpty) {
    return hugeIconForLabelKey(customKey);
  }
  switch (lower) {
    case 'favorites':
      return huge.HugeIcons.strokeRoundedFavourite;
    case 'friends':
      return huge.HugeIcons.strokeRoundedUserMultiple;
    case 'family':
      return huge.HugeIcons.strokeRoundedHome01;
    case 'work':
      return huge.HugeIcons.strokeRoundedBriefcase01;
    case 'groups':
    case 'group':
      return huge.HugeIcons.strokeRoundedUserGroup;
    default:
      return huge.HugeIcons.strokeRoundedTag01;
  }
}

/// Resolves an [IconData] for a saved [iconKey], falling back to a tag icon.
IconData iconDataForLabelKey(String? iconKey) {
  if (iconKey == null || iconKey.isEmpty) return Icons.label_rounded;
  for (final option in kChatLabelIconOptions) {
    if (option.key == iconKey) return option.icon;
  }
  return Icons.label_rounded;
}

/// Returns the best matching icon for a chat/profile label.
IconData iconForChatLabel(
  String label, {
  bool selected = false,
  Map<String, String>? customIcons,
}) {
  final lower = label.toLowerCase();
  final customKey = customIcons?[lower];
  if (customKey != null && customKey.isNotEmpty) {
    return iconDataForLabelKey(customKey);
  }
  switch (lower) {
    case 'favorites':
      return selected ? Icons.favorite_rounded : Icons.favorite_border_rounded;
    case 'friends':
      return selected ? Icons.people_rounded : Icons.people_outline_rounded;
    case 'family':
      return selected ? Icons.home_rounded : Icons.home_outlined;
    case 'work':
      return selected ? Icons.work_rounded : Icons.work_outline_rounded;
    case 'groups':
    case 'group':
      return selected ? Icons.group_rounded : Icons.group_outlined;
    default:
      return selected ? Icons.label_rounded : Icons.label_outline_rounded;
  }
}

/// Firestore helper for mutating `chat_labels`, `custom_labels`, and
/// `favorite_contacts` on the signed-in user's document.
class ChatLabelRepository {
  final FirebaseFirestore _firestore;

  ChatLabelRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  /// Toggles [label] for [peerId] on [currentUserId]'s document.
  /// Returns `true` if the label is now assigned, `false` if removed.
  Future<bool> toggleLabel({
    required String currentUserId,
    required String peerId,
    required String label,
  }) async {
    final normalized = normalizeChatLabel(label);
    if (normalized.isEmpty) return false;

    final userRef = _firestore.collection('users').doc(currentUserId);
    final snapshot = await userRef.get();
    final data = snapshot.data();

    final currentLabels = parseUserLabels(data, peerId);
    final targetLower = normalized.toLowerCase();
    final wasAssigned = currentLabels.any(
      (l) => l.toLowerCase() == targetLower,
    );

    if (wasAssigned) {
      currentLabels.removeWhere((l) => l.toLowerCase() == targetLower);
    } else {
      currentLabels.add(normalized);
    }

    final updates = <String, dynamic>{
      'chat_labels.$peerId': currentLabels.isEmpty
          ? FieldValue.delete()
          : currentLabels,
    };

    if (targetLower == 'favorites') {
      updates['favorite_contacts'] = wasAssigned
          ? FieldValue.arrayRemove([peerId])
          : FieldValue.arrayUnion([peerId]);
    }

    await userRef.update(updates);
    return !wasAssigned;
  }

  /// Creates a custom label and immediately assigns it to [peerId] if given.
  Future<String> createCustomLabel({
    required String currentUserId,
    required String rawLabel,
    String? assignToPeerId,
    String? iconKey,
  }) async {
    final normalized = normalizeChatLabel(rawLabel);
    if (normalized.isEmpty) {
      throw ArgumentError('Label name cannot be empty.');
    }
    if (normalized.length > 24) {
      throw ArgumentError('Label name must be 24 characters or fewer.');
    }

    final userRef = _firestore.collection('users').doc(currentUserId);
    final snapshot = await userRef.get();
    final data = snapshot.data();

    final existingAll = collectAvailableLabels(data);
    final match = existingAll.cast<String?>().firstWhere(
      (l) => l != null && l.toLowerCase() == normalized.toLowerCase(),
      orElse: () => null,
    );
    final resolvedLabel = match ?? normalized;

    final updates = <String, dynamic>{};
    final hiddenLabels = parseHiddenLabels(data);
    if (hiddenLabels.contains(normalized.toLowerCase())) {
      updates['hidden_labels'] = FieldValue.arrayRemove([
        normalized.toLowerCase(),
        normalized,
      ]);
    }
    if (match == null) {
      updates['custom_labels'] = FieldValue.arrayUnion([resolvedLabel]);
    }
    if (iconKey != null && iconKey.trim().isNotEmpty) {
      updates['label_icons.${resolvedLabel.toLowerCase()}'] = iconKey.trim();
    }

    if (assignToPeerId != null && assignToPeerId.isNotEmpty) {
      final peerLabels = parseUserLabels(data, assignToPeerId);
      if (!peerLabels.any(
        (l) => l.toLowerCase() == resolvedLabel.toLowerCase(),
      )) {
        peerLabels.add(resolvedLabel);
        updates['chat_labels.$assignToPeerId'] = peerLabels;
      }
      if (resolvedLabel.toLowerCase() == 'favorites') {
        updates['favorite_contacts'] = FieldValue.arrayUnion([assignToPeerId]);
      }
    }

    if (updates.isNotEmpty) {
      await userRef.update(updates);
    }
    return resolvedLabel;
  }

  /// Deletes any label (custom or default). Default labels are recorded in
  /// `hidden_labels` so they stay removed, and the label is stripped from all
  /// chats and `label_order`.
  Future<void> deleteCustomLabel({
    required String currentUserId,
    required String label,
  }) async {
    final targetLower = normalizeChatLabel(label).toLowerCase();
    final isDefault = kDefaultChatLabels.any(
      (preset) => preset.toLowerCase() == targetLower,
    );

    final userRef = _firestore.collection('users').doc(currentUserId);
    final snapshot = await userRef.get();
    final data = snapshot.data();

    final customLabels = parseCustomLabels(data)
      ..removeWhere((l) => l.toLowerCase() == targetLower);
    final order = parseLabelOrder(data)
      ..removeWhere((l) => l.toLowerCase() == targetLower);

    final updates = <String, dynamic>{
      'custom_labels': customLabels,
      if (order.isNotEmpty) 'label_order': order,
    };

    if (isDefault) {
      updates['hidden_labels'] = FieldValue.arrayUnion([targetLower]);
    }
    if (targetLower == 'favorites') {
      updates['favorite_contacts'] = <String>[];
    }

    final labelsMap = parseChatLabelsMap(data);
    labelsMap.forEach((peerId, labels) {
      final filtered = labels
          .where((l) => l.toLowerCase() != targetLower)
          .toList();
      if (filtered.length != labels.length) {
        updates['chat_labels.$peerId'] = filtered.isEmpty
            ? FieldValue.delete()
            : filtered;
      }
    });

    await userRef.update(updates);
  }

  /// Renames a custom (non-default) label in `custom_labels`, `label_order`,
  /// and across every user entry in `chat_labels`.
  Future<String> renameCustomLabel({
    required String currentUserId,
    required String oldLabel,
    required String newLabel,
  }) async {
    final oldNormalized = normalizeChatLabel(oldLabel);
    final newNormalized = normalizeChatLabel(newLabel);
    if (newNormalized.isEmpty) {
      throw ArgumentError('Label name cannot be empty.');
    }
    if (newNormalized.length > 24) {
      throw ArgumentError('Label name must be 24 characters or fewer.');
    }

    final oldLower = oldNormalized.toLowerCase();
    final newLower = newNormalized.toLowerCase();
    final isDefault = kDefaultChatLabels.any(
      (preset) => preset.toLowerCase() == oldLower,
    );
    if (isDefault) return oldNormalized;

    final userRef = _firestore.collection('users').doc(currentUserId);
    final snapshot = await userRef.get();
    final data = snapshot.data();

    final available = collectAvailableLabels(data);
    final duplicate = available.any(
      (l) => l.toLowerCase() == newLower && l.toLowerCase() != oldLower,
    );
    if (duplicate) {
      throw ArgumentError('A label with that name already exists.');
    }

    final customLabels = parseCustomLabels(
      data,
    ).map((l) => l.toLowerCase() == oldLower ? newNormalized : l).toList();
    if (!customLabels.any((l) => l.toLowerCase() == newLower)) {
      customLabels.add(newNormalized);
    }

    final order = parseLabelOrder(
      data,
    ).map((l) => l.toLowerCase() == oldLower ? newNormalized : l).toList();

    final updates = <String, dynamic>{
      'custom_labels': customLabels,
      if (order.isNotEmpty) 'label_order': order,
    };

    final labelsMap = parseChatLabelsMap(data);
    labelsMap.forEach((peerId, labels) {
      bool changed = false;
      final updated = labels.map((l) {
        if (l.toLowerCase() == oldLower) {
          changed = true;
          return newNormalized;
        }
        return l;
      }).toList();
      if (changed) {
        updates['chat_labels.$peerId'] = updated.toSet().toList();
      }
    });

    await userRef.update(updates);
    return newNormalized;
  }

  /// Replaces the set of users assigned to [label] on [currentUserId]'s doc.
  /// Keeps `favorite_contacts` in sync when [label] is `'Favorites'`.
  Future<void> setLabelMembers({
    required String currentUserId,
    required String label,
    required Set<String> memberIds,
  }) async {
    final normalized = normalizeChatLabel(label);
    if (normalized.isEmpty) return;
    final targetLower = normalized.toLowerCase();

    final userRef = _firestore.collection('users').doc(currentUserId);
    final snapshot = await userRef.get();
    final data = snapshot.data();

    final labelsMap = parseChatLabelsMap(data);
    final allPeerIds = <String>{...labelsMap.keys, ...memberIds};
    final updates = <String, dynamic>{};

    for (final peerId in allPeerIds) {
      final current = List<String>.from(labelsMap[peerId] ?? const <String>[]);
      final hasIt = current.any((l) => l.toLowerCase() == targetLower);
      final shouldHave = memberIds.contains(peerId);

      if (shouldHave && !hasIt) {
        current.add(normalized);
        updates['chat_labels.$peerId'] = current;
      } else if (!shouldHave && hasIt) {
        current.removeWhere((l) => l.toLowerCase() == targetLower);
        updates['chat_labels.$peerId'] = current.isEmpty
            ? FieldValue.delete()
            : current;
      }
    }

    if (targetLower == 'favorites') {
      updates['favorite_contacts'] = memberIds.toList();
    }

    if (updates.isNotEmpty) {
      await userRef.update(updates);
    }
  }

  /// Persists the user's preferred label display order in `label_order`.
  Future<void> saveLabelOrder({
    required String currentUserId,
    required List<String> order,
  }) async {
    final seen = <String>{};
    final normalized = <String>[];
    for (final item in order) {
      final value = normalizeChatLabel(item);
      if (value.isEmpty) continue;
      if (seen.add(value.toLowerCase())) {
        normalized.add(value);
      }
    }
    await _firestore.collection('users').doc(currentUserId).update({
      'label_order': normalized,
    });
  }
}
