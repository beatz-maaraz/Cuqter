import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Screen/calls/call_screen.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/full_screen_profile_pic_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Monochrome user profile screen for viewing another Cuqter user, matching
/// [ProfileScreen]'s visual hierarchy with live status, copyable handle,
/// direct messaging/calling actions, favorites, and safety controls.
class UserProfilePage extends StatefulWidget {
  final String userId;
  final String name;
  final String username;
  final String bio;
  final String profilepic;
  final bool isFriend;
  final bool isRequested;

  const UserProfilePage({
    super.key,
    required this.userId,
    required this.name,
    required this.username,
    required this.bio,
    required this.profilepic,
    this.isFriend = false,
    this.isRequested = false,
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final MessageService _messageService = MessageService();

  bool _localIsRequested = false;
  bool _isUpdatingRelationship = false;
  Stream<DocumentSnapshot>? _targetUserStream;
  Stream<DocumentSnapshot>? _currentUserStream;
  Stream<DocumentSnapshot>? _friendRequestStream;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _localIsRequested = widget.isRequested;
    _currentUserId = FirebaseAuth.instance.currentUser?.uid;

    _targetUserStream = _firestore
        .collection('users')
        .doc(widget.userId)
        .snapshots();

    if (_currentUserId != null) {
      _currentUserStream = _firestore
          .collection('users')
          .doc(_currentUserId)
          .snapshots();
      _friendRequestStream = _firestore
          .collection('friend_requests')
          .doc('${_currentUserId}_${widget.userId}')
          .snapshots();
    }
  }

  String _chatIdWith(String otherUserId) {
    final myUid = _currentUserId ?? '';
    if (otherUserId.compareTo(myUid) > 0) {
      return '${otherUserId}_$myUid';
    }
    return '${myUid}_$otherUserId';
  }

  String _formatLastSeen(dynamic rawLastSeen) {
    DateTime? lastSeen;
    if (rawLastSeen is Timestamp) {
      lastSeen = rawLastSeen.toDate();
    } else if (rawLastSeen is DateTime) {
      lastSeen = rawLastSeen;
    }
    if (lastSeen == null) return '';

    final diff = DateTime.now().difference(lastSeen);
    if (diff.inMinutes < 1) return 'Active just now';
    if (diff.inMinutes < 60) return 'Active ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Active ${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Active yesterday';
    if (diff.inDays < 7) return 'Active ${diff.inDays}d ago';
    return 'Active ${lastSeen.day}/${lastSeen.month}/${lastSeen.year}';
  }

  void _copyToClipboard(String value, String label) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    Clipboard.setData(ClipboardData(text: trimmed));
    showCustomSnackBar(
      context,
      'Copied $label to clipboard',
      type: SnackBarType.info,
      duration: const Duration(seconds: 2),
    );
  }

  void _openChat({
    required String name,
    required String profilePic,
    required bool isOnline,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          receiverId: widget.userId,
          receiverName: name,
          receiverProfilePic: profilePic.isNotEmpty ? profilePic : null,
          receiverIsOnline: isOnline,
        ),
      ),
    );
  }

  void _startCall({
    required String peerName,
    required bool isVideo,
  }) {
    final myUid = _currentUserId;
    if (myUid == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CallScreen(
          isVideoCall: isVideo,
          receiverName: peerName,
          receiverId: widget.userId,
          onRoomCreated: (roomId) async {
            final chatId = _chatIdWith(widget.userId);
            await _messageService.sendMessage(
              chatId: chatId,
              senderId: myUid,
              receiverId: widget.userId,
              text: roomId,
              type: isVideo ? 'video_call' : 'voice_call',
            );
            await _messageService.logCall(
              currentUserId: myUid,
              peerId: widget.userId,
              type: isVideo ? 'video' : 'voice',
              status: 'outgoing',
              roomId: roomId,
            );
            await _messageService.logCall(
              currentUserId: widget.userId,
              peerId: myUid,
              type: isVideo ? 'video' : 'voice',
              status: 'incoming',
              roomId: roomId,
            );
          },
        ),
      ),
    );
  }

  Future<void> _toggleFriendRequest({required bool isRequested}) async {
    final myUid = _currentUserId;
    if (myUid == null || _isUpdatingRelationship) return;

    final requestId = '${myUid}_${widget.userId}';
    setState(() {
      _isUpdatingRelationship = true;
      _localIsRequested = !isRequested;
    });

    try {
      if (isRequested) {
        await _firestore.collection('friend_requests').doc(requestId).delete();
        await _firestore
            .collection('notifications')
            .doc('friend_request_$requestId')
            .delete();
        if (mounted) {
          showCustomSnackBar(
            context,
            'Friend request cancelled',
            type: SnackBarType.info,
          );
        }
      } else {
        final myDoc = await _firestore.collection('users').doc(myUid).get();
        final myData = myDoc.data();
        final myName = myData?['name']?.toString() ?? 'Unknown User';
        final myPic = myData?['profilepic']?.toString() ?? '';

        await _firestore.collection('friend_requests').doc(requestId).set({
          'senderId': myUid,
          'receiverId': widget.userId,
          'status': 'pending',
          'senderName': myName,
          'senderProfilePic': myPic,
          'timestamp': FieldValue.serverTimestamp(),
        });

        await _firestore
            .collection('notifications')
            .doc('friend_request_$requestId')
            .set({
              'notificationId': 'friend_request_$requestId',
              'type': 'friend_request',
              'requestId': requestId,
              'senderId': myUid,
              'receiverId': widget.userId,
              'senderName': myName,
              'senderProfilePic': myPic,
              'title': 'Friend Request',
              'body': '$myName sent you a friend request',
              'timestamp': FieldValue.serverTimestamp(),
              'isRead': false,
            });

        if (mounted) {
          showCustomSnackBar(
            context,
            'Friend request sent!',
            type: SnackBarType.success,
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _localIsRequested = isRequested;
        });
        showCustomSnackBar(
          context,
          isRequested ? 'Failed to cancel request' : 'Failed to send request',
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingRelationship = false;
        });
      }
    }
  }

  Future<void> _toggleFavorite({
    required bool isFavorite,
    required String displayName,
  }) async {
    final myUid = _currentUserId;
    if (myUid == null) return;

    try {
      await _firestore.collection('users').doc(myUid).update({
        'favorite_contacts': isFavorite
            ? FieldValue.arrayRemove([widget.userId])
            : FieldValue.arrayUnion([widget.userId]),
      });
      if (mounted) {
        showCustomSnackBar(
          context,
          isFavorite
              ? 'Removed $displayName from favorites'
              : 'Added $displayName to favorites',
          type: isFavorite ? SnackBarType.info : SnackBarType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(
          context,
          'Failed to update favorites: $e',
          type: SnackBarType.error,
        );
      }
    }
  }

  void _confirmAndRemoveFriend(BuildContext context, String displayName) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurface(isDark),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.dividerColor(isDark)),
                  ),
                  child: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedUserRemove01,
                    color: textMain,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Remove $displayName?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: textMain,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'They will be removed from your friends list. You can send a friend request again anytime.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, height: 1.45, color: textMuted),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: textMain,
                      foregroundColor: isDark
                          ? AppColors.darkBackground
                          : AppColors.lightBackground,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      Navigator.pop(dialogContext);
                      final myUid = _currentUserId;
                      if (myUid == null) return;
                      try {
                        await _firestore.collection('users').doc(myUid).update({
                          'contacts': FieldValue.arrayRemove([widget.userId]),
                          'favorite_contacts': FieldValue.arrayRemove([
                            widget.userId,
                          ]),
                        });
                        await _firestore
                            .collection('users')
                            .doc(widget.userId)
                            .update({
                              'contacts': FieldValue.arrayRemove([myUid]),
                            });
                        if (context.mounted) {
                          showCustomSnackBar(
                            context,
                            'Removed from friend list',
                            type: SnackBarType.info,
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          showCustomSnackBar(
                            context,
                            'Failed to remove friend',
                            type: SnackBarType.error,
                          );
                        }
                      }
                    },
                    child: const Text(
                      'Remove Friend',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: textMuted,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _confirmAndBlockUser(BuildContext context, String displayName) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.errorFailed.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedUserBlock01,
                    color: AppColors.errorFailed,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Block $displayName?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: textMain,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  'Blocked users will not be able to call you, send you messages, or see your profile. They will also be removed from your friends list.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: textMuted,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.errorFailed,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () async {
                      Navigator.pop(dialogContext);
                      final myUid = _currentUserId;
                      if (myUid == null) return;
                      try {
                        await _firestore
                            .collection('users')
                            .doc(myUid)
                            .collection('blocked_users')
                            .doc(widget.userId)
                            .set({
                              'peerId': widget.userId,
                              'blockedAt': FieldValue.serverTimestamp(),
                            });

                        await _firestore.collection('users').doc(myUid).update({
                          'contacts': FieldValue.arrayRemove([widget.userId]),
                          'favorite_contacts': FieldValue.arrayRemove([
                            widget.userId,
                          ]),
                        });
                        await _firestore
                            .collection('users')
                            .doc(widget.userId)
                            .update({
                              'contacts': FieldValue.arrayRemove([myUid]),
                            });

                        if (context.mounted) {
                          showCustomSnackBar(
                            context,
                            '$displayName has been blocked',
                            type: SnackBarType.info,
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showCustomSnackBar(
                            context,
                            'Failed to block user: $e',
                            type: SnackBarType.error,
                          );
                        }
                      }
                    },
                    child: const Text(
                      'Block User',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: textMuted,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  ImageProvider? _resolveImageProvider(String path) {
    if (path.isEmpty) return null;
    if (path.startsWith('http')) {
      return ResizeImage(
        CachedNetworkImageProvider(path),
        width: 256,
        height: 256,
      );
    }
    return AssetImage(path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final dividerColor = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return StreamBuilder<DocumentSnapshot>(
      stream: _targetUserStream,
      builder: (context, targetSnapshot) {
        var displayName = widget.name;
        var displayUsername = widget.username;
        var displayBio = widget.bio;
        var displayPic = widget.profilepic;
        var isOnline = false;
        var isPrivate = false;
        dynamic lastSeen;
        var targetContactsCount = 0;

        if (targetSnapshot.hasData && targetSnapshot.data?.exists == true) {
          final data = targetSnapshot.data!.data() as Map<String, dynamic>?;
          if (data != null) {
            final liveName = data['name']?.toString() ?? '';
            final liveUsername = data['username']?.toString() ?? '';
            final liveBio = data['bio']?.toString();
            final livePic = data['profilepic']?.toString();

            if (liveName.trim().isNotEmpty) displayName = liveName;
            if (liveUsername.trim().isNotEmpty) displayUsername = liveUsername;
            if (liveBio != null) displayBio = liveBio;
            if (livePic != null) displayPic = livePic;
            isOnline = data['isOnline'] == true;
            isPrivate =
                data['isPrivate'] == true || data['privacy_is_private'] == true;
            lastSeen = data['lastSeen'];
            final rawContacts = data['contacts'] as List<dynamic>? ?? [];
            targetContactsCount = rawContacts
                .whereType<String>()
                .where((id) => id.trim().isNotEmpty && id != widget.userId)
                .toSet()
                .length;
          }
        }

        final effectiveName = displayName.trim().isNotEmpty
            ? displayName.trim()
            : 'Cuqter User';
        final cleanUsername = displayUsername.trim();
        final initials = effectiveName[0].toUpperCase();
        final profileSlug = cleanUsername.isNotEmpty
            ? cleanUsername
            : widget.userId;
        final profileUrl = 'https://cuqter.com/$profileSlug';
        final lastSeenText = isOnline ? 'Online' : _formatLastSeen(lastSeen);

        return StreamBuilder<DocumentSnapshot>(
          stream: _currentUserStream,
          builder: (context, currentSnapshot) {
            var isFriend = widget.isFriend;
            var isFavorite = false;
            if (currentSnapshot.hasData &&
                currentSnapshot.data?.exists == true) {
              final myData =
                  currentSnapshot.data!.data() as Map<String, dynamic>?;
              if (myData != null) {
                final contacts = myData['contacts'] as List<dynamic>? ?? [];
                final favorites =
                    myData['favorite_contacts'] as List<dynamic>? ?? [];
                isFriend = contacts.contains(widget.userId);
                isFavorite = favorites.contains(widget.userId);
              }
            }

            return StreamBuilder<DocumentSnapshot>(
              stream: _friendRequestStream,
              builder: (context, requestSnapshot) {
                var isRequested = _localIsRequested;
                if (requestSnapshot.hasData &&
                    requestSnapshot.data?.exists == true) {
                  final reqData =
                      requestSnapshot.data!.data() as Map<String, dynamic>?;
                  isRequested = reqData != null && reqData['status'] == 'pending';
                }

                return Scaffold(
                  backgroundColor: theme.scaffoldBackgroundColor,
                  body: SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Column(
                          children: [
                            // Top Bar matching ProfileScreen
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                context.dp(16),
                                context.dp(10),
                                context.dp(16),
                                context.dp(4),
                              ),
                              child: Row(
                                children: [
                                  _ProfileHeaderButton(
                                    tooltip: 'Back',
                                    icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                                    onPressed: () =>
                                        Navigator.maybePop(context),
                                  ),
                                  SizedBox(width: context.dp(12)),
                                  Expanded(
                                    child: Text(
                                      cleanUsername.isNotEmpty
                                          ? '@$cleanUsername'
                                          : effectiveName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: context.sp(17),
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                        color: textMain,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: context.dp(8)),
                                  _ProfileOverflowButton(
                                    isDark: isDark,
                                    isFriend: isFriend,
                                    isFavorite: isFavorite,
                                    hasUsername: cleanUsername.isNotEmpty,
                                    onCopyUsername: () => _copyToClipboard(
                                      '@$cleanUsername',
                                      '@$cleanUsername',
                                    ),
                                    onCopyLink: () => _copyToClipboard(
                                      profileUrl,
                                      'profile link',
                                    ),
                                    onToggleFavorite: () => _toggleFavorite(
                                      isFavorite: isFavorite,
                                      displayName: effectiveName,
                                    ),
                                    onRemoveFriend: () =>
                                        _confirmAndRemoveFriend(
                                          context,
                                          effectiveName,
                                        ),
                                    onBlock: () => _confirmAndBlockUser(
                                      context,
                                      effectiveName,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Scrollable Profile Body
                            Expanded(
                              child: SingleChildScrollView(
                                padding: EdgeInsets.fromLTRB(
                                  context.dp(16),
                                  context.dp(10),
                                  context.dp(16),
                                  context.dp(28),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Hero Identity Card
                                    Container(
                                      padding: EdgeInsets.fromLTRB(
                                        context.dp(18),
                                        context.dp(22),
                                        context.dp(18),
                                        context.dp(18),
                                      ),
                                      decoration: BoxDecoration(
                                        color: cardBg,
                                        borderRadius: BorderRadius.circular(
                                          context.dp(22),
                                        ),
                                        border: Border.all(color: dividerColor),
                                      ),
                                      child: Column(
                                        children: [
                                          // Ringed Avatar + Online Indicator
                                          Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              Semantics(
                                                button: displayPic.isNotEmpty,
                                                label: displayPic.isNotEmpty
                                                    ? 'View profile photo'
                                                    : '$effectiveName avatar',
                                                child: GestureDetector(
                                                  onTap: displayPic.isNotEmpty
                                                      ? () {
                                                          Navigator.push(
                                                            context,
                                                            MaterialPageRoute(
                                                              builder: (context) =>
                                                                  FullScreenProfilePicPage(
                                                                    imageUrl:
                                                                        displayPic,
                                                                    heroTag:
                                                                        'profile_pic_hero_$cleanUsername',
                                                                  ),
                                                            ),
                                                          );
                                                        }
                                                      : null,
                                                  child: Container(
                                                    padding: EdgeInsets.all(
                                                      context.dp(3),
                                                    ),
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: isOnline
                                                            ? AppColors
                                                                  .onlineSuccess
                                                            : dividerColor,
                                                        width: isOnline
                                                            ? 2.0
                                                            : 1.5,
                                                      ),
                                                    ),
                                                    child: Hero(
                                                      tag:
                                                          'profile_pic_hero_$cleanUsername',
                                                      child: CircleAvatar(
                                                        radius: context.dp(44),
                                                        backgroundColor:
                                                            elevatedBg,
                                                        backgroundImage:
                                                            _resolveImageProvider(
                                                              displayPic,
                                                            ),
                                                        onBackgroundImageError:
                                                            displayPic
                                                                .isNotEmpty
                                                            ? (_, _) {}
                                                            : null,
                                                        child:
                                                            displayPic.isEmpty
                                                            ? Text(
                                                                initials,
                                                                style: TextStyle(
                                                                  fontSize:
                                                                      context
                                                                          .sp(
                                                                            28,
                                                                          ),
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800,
                                                                  color:
                                                                      textMain,
                                                                ),
                                                              )
                                                            : null,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (isOnline)
                                                Positioned(
                                                  bottom: 4,
                                                  right: 4,
                                                  child: Container(
                                                    width: context.dp(16),
                                                    height: context.dp(16),
                                                    decoration: BoxDecoration(
                                                      color: AppColors
                                                          .onlineSuccess,
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: cardBg,
                                                        width: 2.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          SizedBox(height: context.dp(14)),
                                          Text(
                                            effectiveName,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: context.sp(21),
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.4,
                                              color: textMain,
                                            ),
                                          ),
                                          if (cleanUsername.isNotEmpty ||
                                              isPrivate ||
                                              lastSeenText.isNotEmpty) ...[
                                            SizedBox(height: context.dp(8)),
                                            Wrap(
                                              alignment: WrapAlignment.center,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              spacing: context.dp(6),
                                              runSpacing: context.dp(6),
                                              children: [
                                                if (cleanUsername.isNotEmpty)
                                                  _StatusPill(
                                                    isDark: isDark,
                                                    label: '@$cleanUsername',
                                                    trailingIcon: huge
                                                        .HugeIcons
                                                        .strokeRoundedCopy01,
                                                    onTap: () =>
                                                        _copyToClipboard(
                                                          '@$cleanUsername',
                                                          '@$cleanUsername',
                                                        ),
                                                  ),
                                                if (isOnline)
                                                  _StatusPill(
                                                    isDark: isDark,
                                                    label: 'Online',
                                                    leadingDotColor:
                                                        AppColors.onlineSuccess,
                                                  )
                                                else if (lastSeenText
                                                    .isNotEmpty)
                                                  _StatusPill(
                                                    isDark: isDark,
                                                    label: lastSeenText,
                                                  ),
                                                if (isPrivate)
                                                  _StatusPill(
                                                    isDark: isDark,
                                                    label: 'Private',
                                                    leadingIcon: huge
                                                        .HugeIcons
                                                        .strokeRoundedLockPassword,
                                                  ),
                                              ],
                                            ),
                                          ],
                                          SizedBox(height: context.dp(12)),
                                          Text(
                                            displayBio.trim().isNotEmpty
                                                ? displayBio.trim()
                                                : 'No bio yet',
                                            textAlign: TextAlign.center,
                                            maxLines: 4,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: context.sp(13.5),
                                              height: 1.45,
                                              fontStyle:
                                                  displayBio.trim().isEmpty
                                                  ? FontStyle.italic
                                                  : FontStyle.normal,
                                              color:
                                                  displayBio.trim().isNotEmpty
                                                  ? textMain.withValues(
                                                      alpha: 0.86,
                                                    )
                                                  : textMuted,
                                            ),
                                          ),
                                          SizedBox(height: context.dp(18)),

                                          // Primary Action Bar (Message / Call / Friend)
                                          if (isFriend)
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: SizedBox(
                                                    height: context.dp(42),
                                                    child: FilledButton.icon(
                                                      style:
                                                          FilledButton.styleFrom(
                                                            backgroundColor:
                                                                textMain,
                                                            foregroundColor:
                                                                inverseFg,
                                                            elevation: 0,
                                                            shape: RoundedRectangleBorder(
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    context.dp(
                                                                      13,
                                                                    ),
                                                                  ),
                                                            ),
                                                          ),
                                                      onPressed: () =>
                                                          _openChat(
                                                            name: effectiveName,
                                                            profilePic:
                                                                displayPic,
                                                            isOnline: isOnline,
                                                          ),
                                                      icon: huge.HugeIcon(
                                                        icon: huge
                                                            .HugeIcons
                                                            .strokeRoundedChat01,
                                                        color: inverseFg,
                                                        size: context.dp(17),
                                                      ),
                                                      label: Text(
                                                        'Message',
                                                        style: TextStyle(
                                                          fontSize: context.sp(
                                                            13.5,
                                                          ),
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                SizedBox(width: context.dp(8)),
                                                _QuickActionSquareButton(
                                                  tooltip: 'Voice call',
                                                  icon: huge
                                                      .HugeIcons
                                                      .strokeRoundedCall,
                                                  isDark: isDark,
                                                  onPressed: () => _startCall(
                                                    peerName: effectiveName,
                                                    isVideo: false,
                                                  ),
                                                ),
                                                SizedBox(width: context.dp(8)),
                                                _QuickActionSquareButton(
                                                  tooltip: 'Video call',
                                                  icon: huge
                                                      .HugeIcons
                                                      .strokeRoundedVideo01,
                                                  isDark: isDark,
                                                  onPressed: () => _startCall(
                                                    peerName: effectiveName,
                                                    isVideo: true,
                                                  ),
                                                ),
                                                SizedBox(width: context.dp(8)),
                                                _QuickActionSquareButton(
                                                  tooltip: isFavorite
                                                      ? 'Remove favorite'
                                                      : 'Add favorite',
                                                  icon: huge
                                                      .HugeIcons
                                                      .strokeRoundedStar,
                                                  isDark: isDark,
                                                  isActive: isFavorite,
                                                  onPressed: () =>
                                                      _toggleFavorite(
                                                        isFavorite: isFavorite,
                                                        displayName:
                                                            effectiveName,
                                                      ),
                                                ),
                                              ],
                                            )
                                          else
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: SizedBox(
                                                    height: context.dp(42),
                                                    child: FilledButton.icon(
                                                      style: FilledButton.styleFrom(
                                                        backgroundColor:
                                                            isRequested
                                                            ? elevatedBg
                                                            : textMain,
                                                        foregroundColor:
                                                            isRequested
                                                            ? textMain
                                                            : inverseFg,
                                                        elevation: 0,
                                                        side: isRequested
                                                            ? BorderSide(
                                                                color:
                                                                    dividerColor,
                                                              )
                                                            : null,
                                                        shape: RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                context.dp(13),
                                                              ),
                                                        ),
                                                      ),
                                                      onPressed:
                                                          _isUpdatingRelationship
                                                          ? null
                                                          : () =>
                                                                _toggleFriendRequest(
                                                                  isRequested:
                                                                      isRequested,
                                                                ),
                                                      icon: Icon(
                                                        isRequested
                                                            ? Icons
                                                                  .schedule_rounded
                                                            : Icons
                                                                  .person_add_alt_1_rounded,
                                                        size: context.dp(17),
                                                      ),
                                                      label: Text(
                                                        isRequested
                                                            ? 'Requested'
                                                            : 'Add Friend',
                                                        style: TextStyle(
                                                          fontSize: context.sp(
                                                            13.5,
                                                          ),
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                SizedBox(width: context.dp(8)),
                                                _QuickActionSquareButton(
                                                  tooltip: 'Message',
                                                  icon: huge
                                                      .HugeIcons
                                                      .strokeRoundedChat01,
                                                  isDark: isDark,
                                                  onPressed: () => _openChat(
                                                    name: effectiveName,
                                                    profilePic: displayPic,
                                                    isOnline: isOnline,
                                                  ),
                                                ),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ),

                                    SizedBox(height: context.dp(14)),

                                    // Info & Actions Grouped Card
                                    _ProfileGroupedCard(
                                      isDark: isDark,
                                      children: [
                                        _ProfileInfoTile(
                                          isDark: isDark,
                                          icon: huge
                                              .HugeIcons
                                              .strokeRoundedUserGroup,
                                          title: isFriend
                                              ? 'Connected Friend'
                                              : (isRequested
                                                    ? 'Friend Request Pending'
                                                    : 'Connections'),
                                          subtitle: targetContactsCount == 1
                                              ? '1 friend on Cuqter'
                                              : '$targetContactsCount friends on Cuqter',
                                          trailingBadge: isFriend
                                              ? 'Friend'
                                              : null,
                                        ),
                                        Divider(
                                          height: 1,
                                          indent: context.dp(58),
                                          color: dividerColor,
                                        ),
                                        if (isFriend) ...[
                                          _ProfileInfoTile(
                                            isDark: isDark,
                                            icon: huge
                                                .HugeIcons
                                                .strokeRoundedStar,
                                            title: isFavorite
                                                ? 'Favorited Contact'
                                                : 'Add to Favorites',
                                            subtitle: isFavorite
                                                ? 'Pinned for quicker access'
                                                : 'Keep this friend easy to reach',
                                            trailingBadge: isFavorite
                                                ? 'Saved'
                                                : null,
                                            onTap: () => _toggleFavorite(
                                              isFavorite: isFavorite,
                                              displayName: effectiveName,
                                            ),
                                          ),
                                          Divider(
                                            height: 1,
                                            indent: context.dp(58),
                                            color: dividerColor,
                                          ),
                                        ],
                                        _ProfileInfoTile(
                                          isDark: isDark,
                                          icon: huge
                                              .HugeIcons
                                              .strokeRoundedLink01,
                                          title: 'Copy Profile Link',
                                          subtitle: 'cuqter.com/$profileSlug',
                                          onTap: () => _copyToClipboard(
                                            profileUrl,
                                            'profile link',
                                          ),
                                        ),
                                      ],
                                    ),

                                    SizedBox(height: context.dp(14)),

                                    // Safety Actions Card
                                    _ProfileGroupedCard(
                                      isDark: isDark,
                                      children: [
                                        if (isFriend) ...[
                                          _ProfileInfoTile(
                                            isDark: isDark,
                                            icon: huge
                                                .HugeIcons
                                                .strokeRoundedUserRemove01,
                                            title: 'Remove Friend',
                                            subtitle:
                                                'Remove from your friends list',
                                            onTap: () =>
                                                _confirmAndRemoveFriend(
                                                  context,
                                                  effectiveName,
                                                ),
                                          ),
                                          Divider(
                                            height: 1,
                                            indent: context.dp(58),
                                            color: dividerColor,
                                          ),
                                        ],
                                        _ProfileInfoTile(
                                          isDark: isDark,
                                          icon: huge
                                              .HugeIcons
                                              .strokeRoundedUserBlock01,
                                          title: 'Block $effectiveName',
                                          subtitle:
                                              'Stop messages, calls & profile access',
                                          isDestructive: true,
                                          onTap: () => _confirmAndBlockUser(
                                            context,
                                            effectiveName,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _ProfileHeaderButton extends StatelessWidget {
  final String tooltip;
  final dynamic icon;
  final VoidCallback onPressed;

  const _ProfileHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: AppColors.surfaceCard(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.dp(12)),
        side: BorderSide(color: AppColors.dividerColor(isDark)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(context.dp(12)),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: context.dp(38),
            height: context.dp(38),
            child: Center(
              child: huge.HugeIcon(
                icon: icon,
                color: AppColors.textMain(isDark),
                size: context.dp(18),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileOverflowButton extends StatelessWidget {
  final bool isDark;
  final bool isFriend;
  final bool isFavorite;
  final bool hasUsername;
  final VoidCallback onCopyUsername;
  final VoidCallback onCopyLink;
  final VoidCallback onToggleFavorite;
  final VoidCallback onRemoveFriend;
  final VoidCallback onBlock;

  const _ProfileOverflowButton({
    required this.isDark,
    required this.isFriend,
    required this.isFavorite,
    required this.hasUsername,
    required this.onCopyUsername,
    required this.onCopyLink,
    required this.onToggleFavorite,
    required this.onRemoveFriend,
    required this.onBlock,
  });

  @override
  Widget build(BuildContext context) {
    final textMain = AppColors.textMain(isDark);

    return PopupMenuButton<String>(
      tooltip: 'More options',
      color: AppColors.modalSurface(isDark),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      onSelected: (value) {
        switch (value) {
          case 'copy_username':
            onCopyUsername();
            break;
          case 'copy_link':
            onCopyLink();
            break;
          case 'favorite':
            onToggleFavorite();
            break;
          case 'remove':
            onRemoveFriend();
            break;
          case 'block':
            onBlock();
            break;
        }
      },
      itemBuilder: (context) => [
        if (hasUsername)
          PopupMenuItem(
            value: 'copy_username',
            child: Row(
              children: [
                huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedCopy01,
                  color: textMain,
                  size: 18,
                ),
                const SizedBox(width: 12),
                Text('Copy username', style: TextStyle(color: textMain)),
              ],
            ),
          ),
        PopupMenuItem(
          value: 'copy_link',
          child: Row(
            children: [
              huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedLink01,
                color: textMain,
                size: 18,
              ),
              const SizedBox(width: 12),
              Text('Copy profile link', style: TextStyle(color: textMain)),
            ],
          ),
        ),
        if (isFriend) ...[
          PopupMenuItem(
            value: 'favorite',
            child: Row(
              children: [
                huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedStar,
                  color: textMain,
                  size: 18,
                ),
                const SizedBox(width: 12),
                Text(
                  isFavorite ? 'Remove favorite' : 'Add to favorites',
                  style: TextStyle(color: textMain),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'remove',
            child: Row(
              children: [
                huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedUserRemove01,
                  color: textMain,
                  size: 18,
                ),
                const SizedBox(width: 12),
                Text('Remove friend', style: TextStyle(color: textMain)),
              ],
            ),
          ),
        ],
        const PopupMenuDivider(height: 1),
        const PopupMenuItem(
          value: 'block',
          child: Row(
            children: [
              huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedUserBlock01,
                color: AppColors.errorFailed,
                size: 18,
              ),
              SizedBox(width: 12),
              Text(
                'Block user',
                style: TextStyle(
                  color: AppColors.errorFailed,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: context.dp(38),
        height: context.dp(38),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard(isDark),
          borderRadius: BorderRadius.circular(context.dp(12)),
          border: Border.all(color: AppColors.dividerColor(isDark)),
        ),
        child: Center(
          child: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedMoreVertical,
            color: textMain,
            size: context.dp(18),
          ),
        ),
      ),
    );
  }
}

class _QuickActionSquareButton extends StatelessWidget {
  final String tooltip;
  final dynamic icon;
  final bool isDark;
  final bool isActive;
  final VoidCallback onPressed;

  const _QuickActionSquareButton({
    required this.tooltip,
    required this.icon,
    required this.isDark,
    this.isActive = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isActive
        ? AppColors.textMain(isDark)
        : AppColors.elevatedSurface(isDark);
    final fg = isActive
        ? (isDark ? AppColors.darkBackground : AppColors.lightBackground)
        : AppColors.textMain(isDark);

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(13)),
          side: BorderSide(
            color: isActive ? bg : AppColors.dividerColor(isDark),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(context.dp(13)),
          onTap: onPressed,
          child: SizedBox(
            width: context.dp(42),
            height: context.dp(42),
            child: Center(
              child: huge.HugeIcon(
                icon: icon,
                color: fg,
                size: context.dp(18),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final bool isDark;
  final String label;
  final Color? leadingDotColor;
  final dynamic leadingIcon;
  final dynamic trailingIcon;
  final VoidCallback? onTap;

  const _StatusPill({
    required this.isDark,
    required this.label,
    this.leadingDotColor,
    this.leadingIcon,
    this.trailingIcon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textMuted = AppColors.textMuted(isDark);
    final textMain = AppColors.textMain(isDark);
    final pill = Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(10),
        vertical: context.dp(4.5),
      ),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurface(isDark),
        borderRadius: BorderRadius.circular(context.dp(20)),
        border: Border.all(color: AppColors.dividerColor(isDark)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingDotColor != null) ...[
            Container(
              width: context.dp(7),
              height: context.dp(7),
              decoration: BoxDecoration(
                color: leadingDotColor,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: context.dp(5)),
          ],
          if (leadingIcon != null) ...[
            huge.HugeIcon(
              icon: leadingIcon,
              color: textMain,
              size: context.dp(12),
            ),
            SizedBox(width: context.dp(4)),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: context.sp(11.5),
                fontWeight: FontWeight.w600,
                color: leadingDotColor != null || leadingIcon != null
                    ? textMain
                    : textMuted,
              ),
            ),
          ),
          if (trailingIcon != null) ...[
            SizedBox(width: context.dp(5)),
            huge.HugeIcon(
              icon: trailingIcon,
              color: textMuted,
              size: context.dp(12),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return pill;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(context.dp(20)),
      child: pill,
    );
  }
}

class _ProfileGroupedCard extends StatelessWidget {
  final bool isDark;
  final List<Widget> children;

  const _ProfileGroupedCard({
    required this.isDark,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(color: AppColors.dividerColor(isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _ProfileInfoTile extends StatelessWidget {
  final bool isDark;
  final dynamic icon;
  final String title;
  final String subtitle;
  final String? trailingBadge;
  final bool isDestructive;
  final VoidCallback? onTap;

  const _ProfileInfoTile({
    required this.isDark,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailingBadge,
    this.isDestructive = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textMain = isDestructive
        ? AppColors.errorFailed
        : AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final iconBg = isDestructive
        ? AppColors.errorFailed.withValues(alpha: 0.12)
        : AppColors.elevatedSurface(isDark);

    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(14),
        vertical: context.dp(13),
      ),
      child: Row(
        children: [
          Container(
            width: context.dp(34),
            height: context.dp(34),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(context.dp(10)),
            ),
            child: Center(
              child: huge.HugeIcon(
                icon: icon,
                color: textMain,
                size: context.dp(17),
              ),
            ),
          ),
          SizedBox(width: context.dp(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.sp(14),
                    fontWeight: FontWeight.w600,
                    color: textMain,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.sp(12),
                    color: textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (trailingBadge != null) ...[
            SizedBox(width: context.dp(8)),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(9),
                vertical: context.dp(3),
              ),
              decoration: BoxDecoration(
                color: AppColors.elevatedSurface(isDark),
                borderRadius: BorderRadius.circular(context.dp(12)),
                border: Border.all(color: AppColors.dividerColor(isDark)),
              ),
              child: Text(
                trailingBadge!,
                style: TextStyle(
                  fontSize: context.sp(11),
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMain(isDark),
                ),
              ),
            ),
          ] else if (onTap != null) ...[
            SizedBox(width: context.dp(6)),
            huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedArrowRight01,
              color: textMuted,
              size: context.dp(16),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}
