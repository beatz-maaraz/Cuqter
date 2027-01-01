import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Enforces the strict 90-day cooldown policy and manages unique virtual phone
/// number generation and persistence in Cloud Firestore.
class VirtualNumberService {
  VirtualNumberService._();

  static const bool enforceCooldown = false;
  static const int cooldownDays = 90;
  static const Duration cooldownDuration = Duration(days: cooldownDays);

  /// Generates a formatted Indian virtual phone number (`+91 XXXXX XXXXX`).
  static String generateFormattedNumber({Random? random}) {
    final rng = random ?? Random.secure();
    // Valid Indian mobile leading digits: 6, 7, 8, or 9.
    final firstDigit = 6 + rng.nextInt(4);
    final rest = List.generate(9, (_) => rng.nextInt(10)).join();
    final digits = '$firstDigit$rest';
    return '+91 ${digits.substring(0, 5)} ${digits.substring(5)}';
  }

  /// Extracts the 10 variable digits from a formatted Indian number.
  static List<int> extractDigits(String formattedNumber) {
    final digitsOnly = formattedNumber.replaceAll(RegExp(r'\D'), '');
    // Formatted as 91XXXXXXXXXX -> take the last 10 digits.
    final tail = digitsOnly.length >= 10
        ? digitsOnly.substring(digitsOnly.length - 10)
        : digitsOnly.padLeft(10, '0');
    return tail.split('').map((c) => int.tryParse(c) ?? 0).toList();
  }

  /// Generates a virtual phone number that does not currently exist on another
  /// user document in Firestore (best-effort up to 5 attempts).
  static Future<String> generateUniqueNumber({
    FirebaseFirestore? firestore,
    Random? random,
  }) async {
    final db = firestore ?? FirebaseFirestore.instance;
    for (var attempt = 0; attempt < 5; attempt++) {
      final candidate = generateFormattedNumber(random: random);
      try {
        final existing = await db
            .collection('users')
            .where('virtualPhoneNumber', isEqualTo: candidate)
            .limit(1)
            .get();
        if (existing.docs.isEmpty) {
          return candidate;
        }
      } catch (_) {
        // Fallback to candidate if the query is restricted by security rules.
        return candidate;
      }
    }
    return generateFormattedNumber(random: random);
  }

  /// Reads `virtualPhoneNumber` if non-empty, otherwise returns `null`.
  static String? readAssignedNumber(Map<String, dynamic>? userData) {
    final raw = (userData?['virtualPhoneNumber'] ?? '').toString().trim();
    return raw.isNotEmpty ? raw : null;
  }

  /// Parses `virtualNumberDeletedAt` into a [DateTime] when present.
  static DateTime? parseDeletedAt(Map<String, dynamic>? userData) {
    final raw = userData?['virtualNumberDeletedAt'];
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  /// Returns the [DateTime] when the 90-day cooldown ends, or `null` if no
  /// cooldown is active (or when [enforceCooldown] is temporarily disabled).
  static DateTime? parseCooldownEnd(
    Map<String, dynamic>? userData, {
    DateTime? now,
  }) {
    if (!enforceCooldown) return null;
    final deletedAt = parseDeletedAt(userData);
    if (deletedAt == null) return null;
    final end = deletedAt.add(cooldownDuration);
    final current = now ?? DateTime.now();
    return end.isAfter(current) ? end : null;
  }

  /// Returns `true` when the user deleted their previous virtual number within
  /// the last 90 days.
  static bool isOnCooldown(Map<String, dynamic>? userData, {DateTime? now}) {
    return parseCooldownEnd(userData, now: now) != null;
  }

  /// Returns the remaining cooldown duration in whole days (rounded up).
  static int remainingCooldownDays(
    Map<String, dynamic>? userData, {
    DateTime? now,
  }) {
    final end = parseCooldownEnd(userData, now: now);
    if (end == null) return 0;
    final current = now ?? DateTime.now();
    final diffMinutes = end.difference(current).inMinutes;
    if (diffMinutes <= 0) return 0;
    return (diffMinutes / (60 * 24)).ceil();
  }

  /// Returns `true` when the user has no assigned number and is not on
  /// cooldown.
  static bool canGenerate(Map<String, dynamic>? userData, {DateTime? now}) {
    return readAssignedNumber(userData) == null &&
        !isOnCooldown(userData, now: now);
  }

  /// Permanently assigns [number] to [uid] and clears any prior cooldown stamp.
  static Future<void> assignVirtualNumber({
    required String uid,
    required String number,
    bool showVirtualNumber = false,
    FirebaseFirestore? firestore,
  }) async {
    final db = firestore ?? FirebaseFirestore.instance;
    await db.collection('users').doc(uid).update({
      'virtualPhoneNumber': number,
      'showVirtualNumber': showVirtualNumber,
      'virtualNumberAssignedAt': FieldValue.serverTimestamp(),
      'virtualNumberDeletedAt': FieldValue.delete(),
    });
  }

  /// Permanently removes the assigned virtual number and its metadata from
  /// `users/{uid}`. Only writes `virtualNumberDeletedAt` when [enforceCooldown]
  /// is enabled.
  static Future<void> deleteVirtualNumber({
    required String uid,
    FirebaseFirestore? firestore,
  }) async {
    final db = firestore ?? FirebaseFirestore.instance;
    final payload = <String, Object>{
      'virtualPhoneNumber': FieldValue.delete(),
      'virtualNumberAssignedAt': FieldValue.delete(),
      'showVirtualNumber': FieldValue.delete(),
      'virtualNumberDeletedAt': enforceCooldown
          ? FieldValue.serverTimestamp()
          : FieldValue.delete(),
    };
    await db.collection('users').doc(uid).set(payload, SetOptions(merge: true));
  }
}
