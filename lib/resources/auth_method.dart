import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/modules/user.dart' as model;
import 'package:cuqter/services/session_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthMethod {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<String> signUpUser({
    required String name,
    required String username,
    required String email,
    required String password,
    String profilepic = '',
    String? cloudinaryPublicId,
  }) async {
    String res = "Some error occurred";
    try {
      if (name.isNotEmpty &&
          username.isNotEmpty &&
          email.isNotEmpty &&
          password.isNotEmpty) {
        // Check if username is already taken
        final QuerySnapshot usernameResult = await _firestore
            .collection('users')
            .where('username', isEqualTo: username.trim().toLowerCase())
            .get();
        if (usernameResult.docs.isNotEmpty) {
          return "Username is already taken.";
        }

        // Check if email is already in use
        final QuerySnapshot emailResult = await _firestore
            .collection('users')
            .where('email', isEqualTo: email.trim().toLowerCase())
            .get();
        if (emailResult.docs.isNotEmpty) {
          return "Email is already in use.";
        }

        UserCredential cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );

        model.AppUser user = model.AppUser(
          name: name.trim(),
          email: email.trim().toLowerCase(),
          password: password,
          uid: cred.user!.uid,
          username: username.trim().toLowerCase(),
          profilepic: profilepic,
        );

        Map<String, dynamic> userData = user.toJson();
        if (cloudinaryPublicId != null) {
          userData['cloudinary_public_id'] = cloudinaryPublicId;
        }

        await _firestore.collection('users').doc(cred.user!.uid).set(userData);
        await _saveUsernameLookup(
          username: user.username,
          email: user.email,
          uid: cred.user!.uid,
        );
        res = "success";
      } else {
        res = "Please enter all the fields";
      }
    } on FirebaseAuthException catch (err) {
      if (err.code == 'invalid-email') {
        res = 'The email is badly formatted.';
      } else if (err.code == 'weak-password') {
        res = 'Password should be at least 6 characters.';
      } else if (err.code == 'email-already-in-use') {
        res = 'The account already exists for that email.';
      } else {
        res = err.message ?? "An error occurred";
      }
      if (kDebugMode) {
        print(err.toString());
      }
    } catch (err) {
      res = err.toString();
      if (kDebugMode) {
        print(err.toString());
      }
    }
    return res;
  }

  Future<void> _saveUsernameLookup({
    required String username,
    required String email,
    required String uid,
  }) async {
    final normalized = username.trim().toLowerCase();
    final normalizedEmail = email.trim().toLowerCase();
    if (normalized.isEmpty || normalizedEmail.isEmpty) return;
    try {
      await _firestore.collection('usernames').doc(normalized).set({
        'email': normalizedEmail,
        'uid': uid,
      }, SetOptions(merge: true));
    } catch (_) {
      // Best-effort index write; never block auth if rules aren't deployed yet.
    }
  }

  Future<String> loginuser({
    required String emailOrUsername,
    required String password,
  }) async {
    String res = "Some error occurred";
    try {
      final String input = emailOrUsername.trim();
      final String cleanPassword = password.trim();
      if (input.isNotEmpty && cleanPassword.isNotEmpty) {
        String email = input;

        // Treat inputs with leading '@' (e.g. '@alice') or no '@' as usernames.
        final bool isUsername = !input.contains('@') || input.startsWith('@');
        if (isUsername) {
          final String normalizedUsername = input
              .replaceFirst(RegExp(r'^@+'), '')
              .trim()
              .toLowerCase();
          if (normalizedUsername.isEmpty) {
            return "Please enter a valid email or username.";
          }

          String resolvedEmail = '';
          bool permissionDenied = false;

          // 1) Try public username lookup document first (works pre-auth).
          try {
            final DocumentSnapshot lookupDoc = await _firestore
                .collection('usernames')
                .doc(normalizedUsername)
                .get()
                .timeout(const Duration(seconds: 8));
            if (lookupDoc.exists) {
              final data = lookupDoc.data() as Map<String, dynamic>?;
              resolvedEmail = (data?['email'] ?? '').toString().trim();
            }
          } on FirebaseException catch (err) {
            if (err.code == 'permission-denied') {
              permissionDenied = true;
            }
          }

          // 2) Fallback to querying the users collection by username.
          if (resolvedEmail.isEmpty) {
            try {
              final QuerySnapshot result = await _firestore
                  .collection('users')
                  .where('username', isEqualTo: normalizedUsername)
                  .limit(1)
                  .get()
                  .timeout(const Duration(seconds: 10));
              if (result.docs.isEmpty) {
                return "Username not found.";
              }
              resolvedEmail =
                  ((result.docs.first.data() as Map<String, dynamic>)['email'] ??
                          '')
                      .toString()
                      .trim();
            } on FirebaseException catch (err) {
              if (err.code == 'permission-denied' || permissionDenied) {
                return "Username sign-in is unavailable right now. Please sign in with your email address.";
              }
              return err.message ?? "Unable to look up username.";
            }
          }

          if (resolvedEmail.isEmpty) {
            return "No email linked to this username.";
          }
          email = resolvedEmail;
        }

        await _auth
            .signInWithEmailAndPassword(
              email: email.trim().toLowerCase(),
              password: cleanPassword,
            )
            .timeout(const Duration(seconds: 15));
        res = "success";
      } else {
        res = "Please enter all the fields";
      }
    } on FirebaseAuthException catch (err) {
      if (err.code == 'user-not-found') {
        res = "No user found for that email.";
      } else if (err.code == 'wrong-password') {
        res = "Wrong password provided.";
      } else if (err.code == 'invalid-credential') {
        res = "Wrong email or password provided.";
      } else if (err.code == 'invalid-email') {
        res = "Please enter a valid email address.";
      } else if (err.code == 'user-disabled') {
        res = "This account has been disabled.";
      } else if (err.code == 'too-many-requests') {
        res = "Too many attempts. Please try again later.";
      } else if (err.code == 'network-request-failed') {
        res = "Network error. Please check your internet connection.";
      } else {
        res = err.message ?? "Unable to sign in. Please try again.";
      }
      if (kDebugMode) {
        print(err.toString());
      }
    } on TimeoutException {
      res = "Sign-in timed out. Please check your internet connection.";
    } catch (err) {
      res = "Unable to sign in. Please try again.";
      if (kDebugMode) {
        print(err.toString());
      }
    }
    return res;
  }

  Future<String> resetPassword({required String email}) async {
    String res = "Some error occurred";
    try {
      if (email.isNotEmpty) {
        final QuerySnapshot emailResult = await _firestore
            .collection('users')
            .where('email', isEqualTo: email.trim().toLowerCase())
            .get();

        if (emailResult.docs.isEmpty) {
          return "This email is not registered.";
        }

        await _auth.sendPasswordResetEmail(email: email.trim());
        res = "success";
      } else {
        res = "Please enter your email.";
      }
    } on FirebaseAuthException catch (err) {
      if (err.code == 'user-not-found') {
        res = "No user found for that email.";
      } else if (err.code == 'invalid-email') {
        res = "The email is badly formatted.";
      } else {
        res = err.message ?? "An error occurred";
      }
      if (kDebugMode) {
        print(err.toString());
      }
    } catch (err) {
      res = err.toString();
      if (kDebugMode) {
        print(err.toString());
      }
    }
    return res;
  }

  Future<String> signInWithGoogle() async {
    String res = "Some error occurred";
    try {
      UserCredential cred;

      if (kIsWeb) {
        GoogleAuthProvider googleProvider = GoogleAuthProvider();
        cred = await _auth.signInWithPopup(googleProvider);
      } else {
        final GoogleSignIn googleSignIn = GoogleSignIn(
          serverClientId:
              '921725231252-gtmrmn6jmlt4m9p64n9n2m8th5ue6sqg.apps.googleusercontent.com',
        );
        final GoogleSignInAccount? googleUser = await googleSignIn.signIn();

        if (googleUser == null) {
          return "cancelled";
        }

        final GoogleSignInAuthentication googleAuth =
            await googleUser.authentication;
        if (googleAuth.accessToken == null && googleAuth.idToken == null) {
          return "Could not retrieve Google authentication tokens. Please try again.";
        }
        final AuthCredential credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        cred = await _auth.signInWithCredential(credential);
      }

      User? user = cred.user;

      if (user != null) {
        DocumentSnapshot userDoc = await _firestore
            .collection('users')
            .doc(user.uid)
            .get();

        String name = user.displayName ?? "User";
        String email = (user.email ?? "").trim().toLowerCase();
        String profilePic = user.photoURL ?? "";

        if (!userDoc.exists) {
          // Generate unique lowercase username from email prefix or name
          final String uidSuffix = user.uid.length >= 5
              ? user.uid.substring(0, 5)
              : user.uid;
          String baseUsername = (email.contains('@')
                  ? email.split('@')[0].replaceAll(RegExp(r'[^a-zA-Z0-9._]'), '')
                  : name.replaceAll(RegExp(r'[^a-zA-Z0-9._]'), ''))
              .toLowerCase();
          if (baseUsername.isEmpty) {
            baseUsername = "user_$uidSuffix";
          }

          String username = baseUsername;
          int count = 1;
          while (true) {
            final QuerySnapshot usernameCheck = await _firestore
                .collection('users')
                .where('username', isEqualTo: username)
                .limit(1)
                .get();
            if (usernameCheck.docs.isEmpty) break;
            username = "${baseUsername}_$count";
            count++;
          }

          model.AppUser newUser = model.AppUser(
            name: name,
            email: email,
            password: "",
            uid: user.uid,
            username: username,
            profilepic: profilePic,
          );

          await _firestore
              .collection('users')
              .doc(user.uid)
              .set(newUser.toJson());
          await _saveUsernameLookup(
            username: username,
            email: email,
            uid: user.uid,
          );

          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('cached_profile_name', name);
            await prefs.setString('cached_profile_username', username);
            await prefs.setString('cached_profile_bio', '');
            await prefs.setString('cached_profile_pic', profilePic);
          } catch (e) {
            if (kDebugMode) print('Error caching details: $e');
          }
        } else {
          Map<String, dynamic>? data = userDoc.data() as Map<String, dynamic>?;
          if (data != null) {
            final existingUsername = (data['username'] ?? '').toString();
            if (existingUsername.isNotEmpty) {
              await _saveUsernameLookup(
                username: existingUsername,
                email: (data['email'] ?? email).toString(),
                uid: user.uid,
              );
            }
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString(
                'cached_profile_name',
                data['name'] ?? name,
              );
              await prefs.setString(
                'cached_profile_username',
                existingUsername,
              );
              await prefs.setString('cached_profile_bio', data['bio'] ?? '');
              await prefs.setString(
                'cached_profile_pic',
                data['profilepic'] ?? profilePic,
              );
            } catch (e) {
              if (kDebugMode) print('Error caching details: $e');
            }
          }
        }
        res = "success";
      }
    } on FirebaseAuthException catch (err) {
      if (err.code == 'popup-closed-by-user' ||
          err.code == 'canceled' ||
          err.code == 'cancelled') {
        return "cancelled";
      }
      if (err.code == 'network-request-failed') {
        return "Network error. Please check your internet connection.";
      }
      res = err.message ?? "Google sign-in failed (${err.code}).";
      if (kDebugMode) {
        print(err.toString());
      }
    } on PlatformException catch (err) {
      if (err.code == 'sign_in_canceled' || err.code == 'canceled') {
        return "cancelled";
      }
      if (err.code == 'network_error') {
        return "Network error. Please check your internet connection.";
      }
      final msg = (err.message ?? '').toLowerCase();
      if (msg.contains('10') || msg.contains('developer_error')) {
        return "Google sign-in configuration error (SHA-1 mismatch). Please contact support.";
      }
      res = err.message?.isNotEmpty == true
          ? "Google sign-in failed: ${err.message}"
          : "Google sign-in failed (${err.code}).";
      if (kDebugMode) {
        print(err.toString());
      }
    } catch (err) {
      res = "Google sign-in failed. Please try again.";
      if (kDebugMode) {
        print(err.toString());
      }
    }
    return res;
  }

  Future<void> signOut() async {
    SessionService.isLocalSignOutInProgress = true;
    try {
      try {
        await SessionService().removeCurrentSession().timeout(
          const Duration(seconds: 2),
        );
      } catch (_) {}
      try {
        await SessionService().clearLocalSession();
      } catch (_) {}
      try {
        if (!kIsWeb) {
          await GoogleSignIn().signOut().timeout(const Duration(seconds: 2));
        }
      } catch (_) {}
      await _auth.signOut();
    } finally {
      SessionService.isLocalSignOutInProgress = false;
    }
  }

  Future<DocumentSnapshot> getUserDetails() async {
    User currentUser = _auth.currentUser!;
    DocumentSnapshot snap = await _firestore
        .collection('users')
        .doc(currentUser.uid)
        .get();
    return snap;
  }
}
