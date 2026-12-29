import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cuqter/Screen/calls/call_screen.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:cuqter/utils/chat_labels.dart';
import 'package:cuqter/widgets/full_screen_profile_pic_page.dart';
import 'package:cuqter/widgets/manage_user_labels_sheet.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';

class UserProfilePage extends StatefulWidget {
  final String userId;
  final String name;
  final String username;
  final String bio;
  final String profilepic;
  final bool isFriend;
  final bool isRequested;
  final VoidCallback? onOpenChat;

  const UserProfilePage({
    super.key,
    required this.userId,
    required this.name,
    required this.username,
    required this.bio,
    required this.profilepic,
    this.isFriend = false,
    this.isRequested = false,
    this.onOpenChat,
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  void _confirmAndBlockUser(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedUserBlock01,
                  color: colorScheme.error,
                  size: 32,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Block ${widget.name}?',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Blocked users will not be able to call you, send you messages, or see your profile. They will also be removed from your friends list.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme.error,
                    foregroundColor: colorScheme.onError,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(dialogContext); // Close the dialog
                    if (_currentUserId != null) {
                      try {
                        // 1. Add to blocked_users collection
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(_currentUserId)
                            .collection('blocked_users')
                            .doc(widget.userId)
                            .set({
                              'peerId': widget.userId,
                              'blockedAt': FieldValue.serverTimestamp(),
                            });

                        // 2. Remove from contacts list (unfriend)
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(_currentUserId)
                            .update({
                              'contacts': FieldValue.arrayRemove([
                                widget.userId,
                              ]),
                            });
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(widget.userId)
                            .update({
                              'contacts': FieldValue.arrayRemove([
                                _currentUserId,
                              ]),
                            });

                        if (context.mounted) {
                          showCustomSnackBar(
                            context,
                            '${widget.name} has been blocked',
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
                    }
                  },
                  child: const Text(
                    'Block',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.5),
                    foregroundColor: colorScheme.onSurface,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  final MessageService _messageService = MessageService();
  final ChatLabelRepository _labelRepository = ChatLabelRepository();

  String _getChatId(String uid1, String uid2) {
    if (uid1.compareTo(uid2) > 0) {
      return '${uid1}_$uid2';
    }
    return '${uid2}_$uid1';
  }

  void _openChat(
    BuildContext context, {
    required String name,
    required String profilePic,
    required bool isOnline,
  }) {
    if (_currentUserId != null && widget.userId == _currentUserId) {
      showCustomSnackBar(
        context,
        'You cannot chat with yourself',
        type: SnackBarType.info,
      );
      return;
    }

    if (widget.onOpenChat != null) {
      widget.onOpenChat!();
      return;
    }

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

  void _startCall(
    BuildContext context, {
    required bool isVideo,
    required String name,
  }) {
    final currentUid = _currentUserId;
    if (currentUid == null) {
      showCustomSnackBar(
        context,
        'Please sign in to place a call',
        type: SnackBarType.warning,
      );
      return;
    }
    if (widget.userId == currentUid) {
      showCustomSnackBar(
        context,
        'You cannot call yourself',
        type: SnackBarType.info,
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CallScreen(
          isVideoCall: isVideo,
          receiverName: name,
          receiverId: widget.userId,
          onRoomCreated: (roomId) async {
            final chatId = _getChatId(currentUid, widget.userId);
            await _messageService.sendMessage(
              chatId: chatId,
              senderId: currentUid,
              receiverId: widget.userId,
              text: roomId,
              type: isVideo ? 'video_call' : 'voice_call',
            );

            await _messageService.logCall(
              currentUserId: currentUid,
              peerId: widget.userId,
              type: isVideo ? 'video' : 'voice',
              status: 'outgoing',
              roomId: roomId,
            );

            await _messageService.logCall(
              currentUserId: widget.userId,
              peerId: currentUid,
              type: isVideo ? 'video' : 'voice',
              status: 'incoming',
              roomId: roomId,
            );
          },
        ),
      ),
    );
  }

  void _openManageLabels(BuildContext context, {required String name}) {
    final currentUid = _currentUserId;
    if (currentUid == null || widget.userId == currentUid) return;
    showManageUserLabelsSheet(
      context: context,
      currentUserId: currentUid,
      peerId: widget.userId,
      peerName: name,
      repository: _labelRepository,
    );
  }

  Future<void> _toggleFavorite(
    BuildContext context, {
    required String name,
  }) async {
    final currentUid = _currentUserId;
    if (currentUid == null) return;
    try {
      final isNowFav = await _labelRepository.toggleLabel(
        currentUserId: currentUid,
        peerId: widget.userId,
        label: 'Favorites',
      );
      if (context.mounted) {
        showCustomSnackBar(
          context,
          isNowFav
              ? 'Added $name to favorites'
              : 'Removed $name from favorites',
          type: isNowFav ? SnackBarType.success : SnackBarType.info,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showCustomSnackBar(
          context,
          'Failed to update favorites: $e',
          type: SnackBarType.error,
        );
      }
    }
  }

  Future<void> _removeFriend(BuildContext context) async {
    final currentUid = _currentUserId;
    if (currentUid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUid)
          .update({
            'contacts': FieldValue.arrayRemove([widget.userId]),
          });
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .update({
            'contacts': FieldValue.arrayRemove([currentUid]),
          });
      if (context.mounted) {
        showCustomSnackBar(
          context,
          'Removed from friend list',
          type: SnackBarType.info,
        );
      }
    } catch (e) {
      if (context.mounted) {
        showCustomSnackBar(
          context,
          'Failed to remove friend',
          type: SnackBarType.error,
        );
      }
    }
  }

  bool _localIsRequested = false;
  Stream<DocumentSnapshot>? _currentUserStream;
  Stream<DocumentSnapshot>? _peerUserStream;
  Stream<DocumentSnapshot>? _friendRequestStream;
  final String? _currentUserId = FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _localIsRequested = widget.isRequested;

    if (widget.userId.isNotEmpty) {
      _peerUserStream = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .snapshots();
    }

    if (_currentUserId != null) {
      _currentUserStream = FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .snapshots();
      _friendRequestStream = FirebaseFirestore.instance
          .collection('friend_requests')
          .doc('${_currentUserId}_${widget.userId}')
          .snapshots();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isSelf = _currentUserId != null && widget.userId == _currentUserId;

    return StreamBuilder<DocumentSnapshot>(
      stream: _peerUserStream,
      builder: (context, peerSnapshot) {
        final peerData = peerSnapshot.data?.data() as Map<String, dynamic>?;
        final displayName =
            (peerData?['name']?.toString().trim().isNotEmpty == true)
            ? peerData!['name'].toString().trim()
            : widget.name;
        final displayUsername =
            (peerData?['username']?.toString().trim().isNotEmpty == true)
            ? peerData!['username'].toString().trim()
            : widget.username;
        final displayBio = peerData != null
            ? (peerData['bio']?.toString() ?? widget.bio)
            : widget.bio;
        final displayPic =
            (peerData?['profilepic']?.toString().trim().isNotEmpty == true)
            ? peerData!['profilepic'].toString().trim()
            : widget.profilepic;
        final isOnline = peerData?['isOnline'] == true;

        return StreamBuilder<DocumentSnapshot>(
          stream: _currentUserStream,
          builder: (context, userSnapshot) {
            final myData = userSnapshot.data?.data() as Map<String, dynamic>?;
            bool isFriend = widget.isFriend;
            if (myData != null) {
              final List<dynamic> contacts = myData['contacts'] ?? [];
              isFriend = contacts.contains(widget.userId);
            }
            final assignedLabels = parseUserLabels(myData, widget.userId);
            final isFavorite = userHasLabel(
              myData,
              widget.userId,
              'Favorites',
            );

            return Scaffold(
              appBar: AppBar(
                title: Text(
                  displayUsername.isNotEmpty ? displayUsername : displayName,
                ),
                actions: [
                  if (!isSelf)
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert),
                      color: AppColors.modalSurface(isDark),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: AppColors.modalBorder(isDark),
                          width: 1.25,
                        ),
                      ),
                      onSelected: (value) {
                        switch (value) {
                          case 'labels':
                            _openManageLabels(context, name: displayName);
                            break;
                          case 'favorite':
                            _toggleFavorite(context, name: displayName);
                            break;
                          case 'block':
                            _confirmAndBlockUser(context);
                            break;
                          case 'remove':
                            _removeFriend(context);
                            break;
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem<String>(
                          value: 'labels',
                          child: Row(
                            children: [
                              Icon(
                                Icons.label_outline_rounded,
                                size: 19,
                                color: colorScheme.onSurface,
                              ),
                              const SizedBox(width: 12),
                              const Text('Labels'),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'favorite',
                          child: Row(
                            children: [
                              Icon(
                                isFavorite
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 19,
                                color: colorScheme.onSurface,
                              ),
                              const SizedBox(width: 12),
                              Text(isFavorite ? 'Unfavorite' : 'Favorite'),
                            ],
                          ),
                        ),
                        if (isFriend) ...[
                          const PopupMenuDivider(height: 1),
                          PopupMenuItem<String>(
                            value: 'block',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.block_rounded,
                                  size: 19,
                                  color: colorScheme.onSurface,
                                ),
                                const SizedBox(width: 12),
                                const Text('Block'),
                              ],
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'remove',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.person_remove_rounded,
                                  size: 19,
                                  color: colorScheme.error,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  'Remove',
                                  style: TextStyle(color: colorScheme.error),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
              body: Stack(
                children: [
                  SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      context.dp(18),
                      context.dp(16),
                      context.dp(18),
                      context.dp(96),
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        displayName,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: context.sp(21),
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      SizedBox(height: context.dp(3)),
                                      Text(
                                        '@$displayUsername',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: context.sp(14.5),
                                          fontWeight: FontWeight.w500,
                                          color: colorScheme.onSurface
                                              .withValues(alpha: 0.6),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(width: context.dp(12)),
                                GestureDetector(
                                  onTap: () {
                                    if (displayPic.isNotEmpty) {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              FullScreenProfilePicPage(
                                                imageUrl: displayPic,
                                                heroTag:
                                                    'profile_pic_hero_$displayUsername',
                                              ),
                                        ),
                                      );
                                    }
                                  },
                                  child: Hero(
                                    tag: 'profile_pic_hero_$displayUsername',
                                    child: CircleAvatar(
                                      radius: context.dp(34),
                                      backgroundColor:
                                          colorScheme.surfaceContainerHighest,
                                      backgroundImage: displayPic.isNotEmpty
                                          ? (displayPic.startsWith('http')
                                                    ? CachedNetworkImageProvider(
                                                        displayPic,
                                                      )
                                                    : AssetImage(displayPic))
                                                as ImageProvider
                                          : null,
                                      child: displayPic.isEmpty
                                          ? Icon(
                                              Icons.person,
                                              color: Colors.grey,
                                              size: context.dp(28),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: context.dp(18)),
                            if (displayBio.isNotEmpty) ...[
                              Text(
                                displayBio,
                                style: TextStyle(
                                  fontSize: context.sp(14.5),
                                  height: 1.45,
                                ),
                              ),
                              SizedBox(height: context.dp(18)),
                            ],
                            Center(
                              child: OutlinedButton(
                                onPressed: () {
                                  // Action to follow
                                },
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.dp(36),
                                    vertical: context.dp(10),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                  side: BorderSide(
                                    color: colorScheme.primary,
                                    width: 1.5,
                                  ),
                                ),
                                child: Text(
                                  'Follow',
                                  style: TextStyle(
                                    fontSize: context.sp(15),
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: context.dp(24)),
                            // Chat and Call actions with labels
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(
                                vertical: context.dp(8),
                                horizontal: context.dp(8),
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(
                                  context.dp(18),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _ProfileActionButton(
                                      icon: huge.HugeIcons.strokeRoundedChat01,
                                      label: 'Chat',
                                      tooltip: 'Open chat',
                                      onTap: () => _openChat(
                                        context,
                                        name: displayName,
                                        profilePic: displayPic,
                                        isOnline: isOnline,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: _ProfileActionButton(
                                      icon: huge.HugeIcons.strokeRoundedVideo01,
                                      label: 'Video',
                                      tooltip: 'Start video call',
                                      onTap: () => _startCall(
                                        context,
                                        isVideo: true,
                                        name: displayName,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: _ProfileActionButton(
                                      icon: huge.HugeIcons.strokeRoundedCall,
                                      label: 'Voice',
                                      tooltip: 'Start voice call',
                                      onTap: () => _startCall(
                                        context,
                                        isVideo: false,
                                        name: displayName,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!isSelf) ...[
                              SizedBox(height: context.dp(16)),
                              _buildLabelsSection(
                                context,
                                isDark: isDark,
                                colorScheme: colorScheme,
                                assignedLabels: assignedLabels,
                                peerName: displayName,
                              ),
                            ],
                            SizedBox(height: context.dp(16)),
                            // Luv Colab Banner
                            Center(
                              child: Container(
                                height: context.hp(0.16).clamp(110.0, 160.0),
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      colorScheme.primaryContainer.withValues(
                                        alpha: 0.7,
                                      ),
                                      colorScheme.tertiaryContainer.withValues(
                                        alpha: 0.7,
                                      ),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.3,
                                    ),
                                    width: 1.5,
                                  ),
                                ),
                                child: Stack(
                                  children: [
                                    Align(
                                      alignment: Alignment.center,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const TwoHeartsAnimation(),
                                          const SizedBox(height: 16),
                                          Text(
                                            "Luv Colab",
                                            style: TextStyle(
                                              fontSize: 16,
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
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
      Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 32.0),
              child: StreamBuilder<DocumentSnapshot>(
                stream: _friendRequestStream,
                builder: (context, requestSnapshot) {
                  bool isRequested = _localIsRequested;
                  if (requestSnapshot.hasData &&
                      requestSnapshot.data?.exists == true) {
                    var reqData =
                        requestSnapshot.data!.data() as Map<String, dynamic>?;
                    if (reqData != null && reqData['status'] == 'pending') {
                      isRequested = true;
                    } else {
                      isRequested = false;
                    }
                  }

                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () async {
                          if (isFriend) return;
                          if (_currentUserId == null) return;

                          String requestId =
                              '${_currentUserId}_${widget.userId}';

                          if (isRequested) {
                            // Cancel request
                            setState(() {
                              _localIsRequested = false;
                            });
                            try {
                              await FirebaseFirestore.instance
                                  .collection('friend_requests')
                                  .doc(requestId)
                                  .delete();
                              await FirebaseFirestore.instance
                                  .collection('notifications')
                                  .doc('friend_request_$requestId')
                                  .delete();
                              if (context.mounted) {
                                showCustomSnackBar(
                                  context,
                                  'Friend request cancelled',
                                  type: SnackBarType.info,
                                );
                              }
                            } catch (e) {
                              setState(() {
                                _localIsRequested = true;
                              });
                              if (context.mounted) {
                                showCustomSnackBar(
                                  context,
                                  'Failed to cancel request',
                                  type: SnackBarType.error,
                                );
                              }
                            }
                          } else {
                            // Send request
                            setState(() {
                              _localIsRequested = true;
                            });

                            try {
                              DocumentSnapshot myDoc = await FirebaseFirestore
                                  .instance
                                  .collection('users')
                                  .doc(_currentUserId)
                                  .get();
                              String myName =
                                  (myDoc.data()
                                      as Map<String, dynamic>?)?['name'] ??
                                  'Unknown User';
                              String myPic =
                                  (myDoc.data()
                                      as Map<
                                        String,
                                        dynamic
                                      >?)?['profilepic'] ??
                                  '';

                              await FirebaseFirestore.instance
                                  .collection('friend_requests')
                                  .doc(requestId)
                                  .set({
                                    'senderId': _currentUserId,
                                    'receiverId': widget.userId,
                                    'status': 'pending',
                                    'senderName': myName,
                                    'senderProfilePic': myPic,
                                    'timestamp': FieldValue.serverTimestamp(),
                                  });

                              await FirebaseFirestore.instance
                                  .collection('notifications')
                                  .doc('friend_request_$requestId')
                                  .set({
                                    'notificationId':
                                        'friend_request_$requestId',
                                    'type': 'friend_request',
                                    'requestId': requestId,
                                    'senderId': _currentUserId,
                                    'receiverId': widget.userId,
                                    'senderName': myName,
                                    'senderProfilePic': myPic,
                                    'title': 'Friend Request',
                                    'body': '$myName sent you a friend request',
                                    'timestamp': FieldValue.serverTimestamp(),
                                    'isRead': false,
                                  });

                              if (context.mounted) {
                                showCustomSnackBar(
                                  context,
                                  'Friend request sent!',
                                  type: SnackBarType.success,
                                );
                              }
                            } catch (e) {
                              setState(() {
                                _localIsRequested = false;
                              });
                              if (context.mounted) {
                                showCustomSnackBar(
                                  context,
                                  'Failed to send request',
                                  type: SnackBarType.error,
                                );
                              }
                            }
                          }
                        },
                        icon: Icon(
                          isFriend
                              ? Icons.check
                              : (isRequested
                                    ? Icons.access_time
                                    : Icons.person_add),
                          size: 20,
                        ),
                        label: Text(
                          isFriend
                              ? 'Friend'
                              : (isRequested ? 'Requested' : 'Add Friend'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isFriend || isRequested
                              ? colorScheme.secondaryContainer
                              : colorScheme.primary,
                          foregroundColor: isFriend || isRequested
                              ? colorScheme.onSecondaryContainer
                              : colorScheme.onPrimary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 48,
                            vertical: 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                          elevation: 6,
                          shadowColor: colorScheme.primary.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                      if (isFriend) ...[
                        const SizedBox(width: 12),
                        AnimatedThreeDotsMenu(
                          colorScheme: colorScheme,
                          isFavorite: isFavorite,
                          onManageLabels: () =>
                              _openManageLabels(context, name: displayName),
                          onRemove: () => _removeFriend(context),
                          onBlock: () => _confirmAndBlockUser(context),
                          onFavorite: () =>
                              _toggleFavorite(context, name: displayName),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
          },
        );
      },
    );
  }

  Widget _buildLabelsSection(
    BuildContext context, {
    required bool isDark,
    required ColorScheme colorScheme,
    required List<String> assignedLabels,
    required String peerName,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(14),
        vertical: context.dp(12),
      ),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkChatListSurface
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(
          color: AppColors.dividerColor(isDark),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.label_outline_rounded,
                size: context.dp(17),
                color: AppColors.textMuted(isDark),
              ),
              SizedBox(width: context.dp(6)),
              Text(
                'Labels',
                style: TextStyle(
                  fontSize: context.sp(13.5),
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _openManageLabels(context, name: peerName),
                icon: Icon(
                  assignedLabels.isEmpty
                      ? Icons.add_rounded
                      : Icons.edit_outlined,
                  size: context.dp(15),
                ),
                label: Text(
                  assignedLabels.isEmpty ? 'Add label' : 'Edit',
                  style: TextStyle(
                    fontSize: context.sp(12.5),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(8),
                    vertical: context.dp(4),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: context.dp(6)),
          if (assignedLabels.isEmpty)
            Text(
              'No labels yet — add labels like Favorites, Friends, or Work to filter chats.',
              style: TextStyle(
                fontSize: context.sp(12.5),
                color: AppColors.textMuted(isDark),
                height: 1.35,
              ),
            )
          else
            Wrap(
              spacing: context.dp(8),
              runSpacing: context.dp(8),
              children: [
                for (final label in assignedLabels)
                  InkWell(
                    onTap: () => _openManageLabels(context, name: peerName),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(10),
                        vertical: context.dp(6),
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.interactiveContainer
                            : colorScheme.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkModalBorder
                              : AppColors.lightModalBorder,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            iconForChatLabel(label, selected: true),
                            size: context.dp(13.5),
                            color: colorScheme.onSurface,
                          ),
                          SizedBox(width: context.dp(5)),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: context.sp(12.5),
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ProfileActionButton extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  const _ProfileActionButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(context.dp(14)),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: context.dp(8)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                huge.HugeIcon(
                  icon: icon,
                  color: colorScheme.onSurface,
                  size: context.dp(22),
                ),
                SizedBox(height: context.dp(4)),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.sp(12),
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class TwoHeartsAnimation extends StatefulWidget {
  const TwoHeartsAnimation({super.key});

  @override
  State<TwoHeartsAnimation> createState() => _TwoHeartsAnimationState();
}

class _TwoHeartsAnimationState extends State<TwoHeartsAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _moveLeft;
  late Animation<double> _moveRight;
  late Animation<double> _scale;
  late Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );

    _moveLeft = Tween<double>(begin: -40.0, end: -6.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
      ),
    );
    _moveRight = Tween<double>(begin: 40.0, end: 6.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
      ),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 40),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.3,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.3,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.3,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.3,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 10,
      ),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 20),
    ]).animate(_controller);

    _opacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 10,
      ),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 70),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 20,
      ),
    ]).animate(_controller);

    _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _opacity.value,
          child: Transform.scale(
            scale: _scale.value,
            child: SizedBox(
              width: 100,
              height: 50,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(_moveLeft.value, 0),
                    child: const Icon(
                      Icons.favorite,
                      color: Colors.pinkAccent,
                      size: 40,
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(_moveRight.value, 0),
                    child: const Icon(
                      Icons.favorite,
                      color: Colors.redAccent,
                      size: 40,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class AnimatedThreeDotsMenu extends StatefulWidget {
  final ColorScheme colorScheme;
  final bool isFavorite;
  final VoidCallback? onManageLabels;
  final VoidCallback? onRemove;
  final VoidCallback? onBlock;
  final VoidCallback? onFavorite;

  const AnimatedThreeDotsMenu({
    super.key,
    required this.colorScheme,
    this.isFavorite = false,
    this.onManageLabels,
    this.onRemove,
    this.onBlock,
    this.onFavorite,
  });

  @override
  State<AnimatedThreeDotsMenu> createState() => _AnimatedThreeDotsMenuState();
}

class _AnimatedThreeDotsMenuState extends State<AnimatedThreeDotsMenu>
    with SingleTickerProviderStateMixin {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  bool _isOpen = false;
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _scaleAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutBack,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeIn,
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    if (_isOpen) {
      _overlayEntry?.remove();
    }
    super.dispose();
  }

  void _toggleMenu() {
    if (_isOpen) {
      _closeMenu();
    } else {
      _showMenu();
    }
  }

  void _showMenu() {
    _overlayEntry = _createOverlayEntry();
    Overlay.of(context).insert(_overlayEntry!);
    _animationController.forward();
    setState(() {
      _isOpen = true;
    });
  }

  void _closeMenu() {
    _animationController.reverse().then((_) {
      if (_isOpen && mounted) {
        _overlayEntry?.remove();
        _overlayEntry = null;
        setState(() {
          _isOpen = false;
        });
      }
    });
  }

  OverlayEntry _createOverlayEntry() {
    return OverlayEntry(
      builder: (context) => Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _closeMenu,
            child: Container(color: Colors.transparent),
          ),
          Positioned(
            width: 170,
            child: CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              offset: const Offset(-122, -210),
              child: Material(
                color: Colors.transparent,
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  alignment: Alignment.bottomRight,
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    child: Container(
                      decoration: BoxDecoration(
                        color: widget.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                        border: Border.all(
                          color: widget.colorScheme.outline.withValues(
                            alpha: 0.1,
                          ),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildMenuItem(
                            Icons.label_outline_rounded,
                            'Labels',
                            () {
                              _closeMenu();
                              widget.onManageLabels?.call();
                            },
                          ),
                          Divider(
                            height: 1,
                            color: widget.colorScheme.onSurface.withValues(
                              alpha: 0.1,
                            ),
                          ),
                          _buildMenuItem(
                            widget.isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            widget.isFavorite ? 'Unfavorite' : 'Favorite',
                            () {
                              _closeMenu();
                              widget.onFavorite?.call();
                            },
                          ),
                          Divider(
                            height: 1,
                            color: widget.colorScheme.onSurface.withValues(
                              alpha: 0.1,
                            ),
                          ),
                          _buildMenuItem(Icons.block_rounded, 'Block', () {
                            _closeMenu();
                            widget.onBlock?.call();
                          }),
                          Divider(
                            height: 1,
                            color: widget.colorScheme.onSurface.withValues(
                              alpha: 0.1,
                            ),
                          ),
                          _buildMenuItem(
                            Icons.person_remove_rounded,
                            'Remove',
                            () {
                              _closeMenu();
                              widget.onRemove?.call();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem(IconData icon, String text, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: widget.colorScheme.onSurface),
            const SizedBox(width: 12),
            Text(
              text,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: widget.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: Container(
        decoration: BoxDecoration(
          color: widget.colorScheme.secondaryContainer,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: widget.colorScheme.primary.withValues(alpha: 0.2),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: IconButton(
          icon: Icon(
            Icons.more_horiz,
            color: widget.colorScheme.onSecondaryContainer,
          ),
          onPressed: _toggleMenu,
        ),
      ),
    );
  }
}
