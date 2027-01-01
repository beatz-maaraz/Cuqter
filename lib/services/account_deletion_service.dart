import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/services/session_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart' show FirebaseDatabase;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Permanently deletes all Firestore, Realtime Database, local cache, and
/// Firebase Auth data belonging to the signed-in user.
class AccountDeletionService {
  AccountDeletionService._();

  static const List<String> _userSubcollections = [
    'call_history',
    'devices',
    'sessions',
    'contacts',
    'blocked',
    'blocked_users',
    'friend_requests',
    'notifications',
    'userNotifications',
  ];

  /// Deletes all data owned by [user] across Firestore, Realtime Database,
  /// local storage, and Firebase Auth.
  ///
  /// Throws [FirebaseAuthException] (e.g. `requires-recent-login`) if the
  /// Auth account cannot be deleted without fresh credentials.
  static Future<void> deleteAllUserData(User user) async {
    final uid = user.uid;
    final firestore = FirebaseFirestore.instance;
    final rtdb = FirebaseDatabase.instance;

    // 1. Read username before deleting the user document so we can free it.
    String? username;
    try {
      final userSnap = await firestore.collection('users').doc(uid).get();
      final data = userSnap.data();
      final rawUsername = (data?['username'] ?? '').toString().trim();
      if (rawUsername.isNotEmpty) {
        username = rawUsername.toLowerCase();
      }
    } catch (e) {
      debugPrint('[AccountDeletion] Could not read user doc: $e');
    }

    // 2. Delete all user subcollections in batches.
    for (final sub in _userSubcollections) {
      await _deleteCollection(
        firestore.collection('users').doc(uid).collection(sub),
      );
    }

    // 3. Delete statuses posted by this user.
    await _deleteByQuery(
      firestore.collection('statuses').where('uid', isEqualTo: uid),
    );
    await _deleteByQuery(
      firestore.collection('statuses').where('userId', isEqualTo: uid),
    );

    // 4. Delete top-level chats containing this user (and their messages).
    try {
      final chatsSnap = await firestore
          .collection('chats')
          .where('participants', arrayContains: uid)
          .get();
      for (final chatDoc in chatsSnap.docs) {
        await _deleteCollection(chatDoc.reference.collection('messages'));
        await _safeDelete(chatDoc.reference);
      }
    } catch (e) {
      debugPrint('[AccountDeletion] Error deleting chats: $e');
    }

    // 5. Remove user from any groups they belong to.
    try {
      final groupsSnap = await firestore
          .collection('groups')
          .where('memberIds', arrayContains: uid)
          .get();
      for (final groupDoc in groupsSnap.docs) {
        try {
          await groupDoc.reference.update({
            'memberIds': FieldValue.arrayRemove([uid]),
            'roles.$uid': FieldValue.delete(),
          });
        } catch (e) {
          debugPrint(
            '[AccountDeletion] Could not update group ${groupDoc.id}: $e',
          );
        }
      }
    } catch (e) {
      debugPrint('[AccountDeletion] Error updating groups: $e');
    }

    // 6. Delete username reservation document if present.
    if (username != null && username.isNotEmpty) {
      await _safeDelete(firestore.collection('usernames').doc(username));
    }

    // 7. Delete top-level notifications targeting this user.
    await _deleteByQuery(
      firestore.collection('notifications').where('receiverId', isEqualTo: uid),
    );

    // 8. Clean up Realtime Database incoming call and presence entries.
    for (final path in ['incoming_calls/$uid', 'status/$uid']) {
      try {
        await rtdb.ref(path).remove();
      } catch (e) {
        debugPrint('[AccountDeletion] RTDB cleanup skipped ($path): $e');
      }
    }

    // 9. Delete the main user profile document (including virtualPhoneNumber).
    await _safeDelete(firestore.collection('users').doc(uid));

    // 10. Delete the Firebase Auth user account.
    await user.delete();

    // 11. Wipe local session & cached preferences.
    await SessionService().clearLocalSession();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (e) {
      debugPrint('[AccountDeletion] SharedPreferences clear error: $e');
    }
  }

  static Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> ref,
  ) async {
    try {
      while (true) {
        final snap = await ref.limit(200).get();
        if (snap.docs.isEmpty) break;
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (snap.docs.length < 200) break;
      }
    } catch (e) {
      debugPrint(
        '[AccountDeletion] Subcollection delete skipped (${ref.path}): $e',
      );
    }
  }

  static Future<void> _deleteByQuery(Query<Map<String, dynamic>> query) async {
    try {
      final snap = await query.get();
      if (snap.docs.isEmpty) return;
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (e) {
      debugPrint('[AccountDeletion] Query delete skipped: $e');
    }
  }

  static Future<void> _safeDelete(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    try {
      await ref.delete();
    } catch (e) {
      debugPrint('[AccountDeletion] Doc delete skipped (${ref.path}): $e');
    }
  }
}
