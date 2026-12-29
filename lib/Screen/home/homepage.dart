import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/resources/auth_method.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:cuqter/modules/message.dart';
import 'package:cuqter/modules/status.dart';
import 'package:cuqter/services/status_service.dart';
import 'package:cuqter/Screen/status/create_status_screen.dart';
import 'package:cuqter/Screen/status/status_view_screen.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:provider/provider.dart';
import 'package:cuqter/providers/theme_provider.dart';
import 'package:cuqter/widgets/full_screen_profile_pic_page.dart';
import 'package:cuqter/Screen/home/notification_screen.dart';
import 'package:cuqter/Screen/home/search_screen.dart';
import 'package:cuqter/Screen/profile/contact_screen.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:cuqter/Screen/chat/share_intent_screen.dart';
import 'package:cuqter/utils/chat_labels.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/chat_filter_chips.dart';
import 'package:cuqter/widgets/empty_chat_list_state.dart';
import 'package:cuqter/widgets/manage_user_labels_sheet.dart';

class Homepage extends StatefulWidget {
  final bool isDesktop;
  final String? selectedUserId;
  final Function(
    String userId,
    String userName,
    String? profilePic,
    bool? isOnline,
  )?
  onChatSelected;

  const Homepage({
    super.key,
    this.isDesktop = false,
    this.selectedUserId,
    this.onChatSelected,
  });

  @override
  State<Homepage> createState() => _HomepageState();
}

class _HomepageState extends State<Homepage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  bool _pendingUpdateScheduled = false;

  void _scheduleUpdate() {
    if (_pendingUpdateScheduled || !mounted) return;
    _pendingUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingUpdateScheduled = false;
      if (mounted) {
        setState(() {});
      }
    });
  }

  String username = "";
  final TextEditingController _searchController = TextEditingController();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final MessageService _messageService = MessageService();
  String searchQuery = "";
  ChatFilter _selectedFilter = ChatFilter.all;
  String? _selectedLabel;
  Stream<DocumentSnapshot>? _currentUserStream;
  Stream<QuerySnapshot>? _usersStream;
  Stream<QuerySnapshot>? _callHistoryStream;
  final Map<String, int> _unreadCounts = {};
  final Map<String, StreamSubscription<int>> _unreadCountSubscriptions = {};
  final Map<String, Message?> _lastMessages = {};
  final Map<String, StreamSubscription<Message?>> _lastMessageSubscriptions =
      {};
  Stream<List<Status>>? _statusesStream;
  bool _isSelectionMode = false;
  final Set<String> _selectedUserIds = {};
  bool _isLoading = false;
  final StatusService _statusService = StatusService();
  StreamSubscription? _intentSub;
  final List<SharedMediaFile> _sharedFiles = [];

  @override
  void initState() {
    super.initState();
    getUsername();
    if (_auth.currentUser != null) {
      final uid = _auth.currentUser!.uid;
      _currentUserStream = _firestore.collection('users').doc(uid).snapshots();
      _callHistoryStream = _firestore
          .collection('users')
          .doc(uid)
          .collection('call_history')
          .orderBy('timestamp', descending: true)
          .snapshots();
    }
    _usersStream = _firestore.collection('users').snapshots();
    _statusesStream = _statusService.getActiveStatuses();

    // Listen to media sharing incoming intents when app is in memory
    if (!kIsWeb) {
      _intentSub = ReceiveSharingIntent.instance.getMediaStream().listen(
        (List<SharedMediaFile> value) {
          if (value.isNotEmpty) _handleIncomingSharing(value);
        },
        onError: (err) {
          debugPrint("getIntentDataStream error: $err");
        },
      );

      // Get the media sharing incoming intent when app is closed
      ReceiveSharingIntent.instance.getInitialMedia().then((
        List<SharedMediaFile> value,
      ) {
        if (value.isNotEmpty) _handleIncomingSharing(value);
      });
    }
  }

  void _handleIncomingSharing(List<SharedMediaFile> value) {
    if (value.isEmpty) return;
    ReceiveSharingIntent.instance.reset(); // Reset to avoid duplicate handling
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ShareIntentScreen(sharedFiles: value),
      ),
    );
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    for (var sub in _unreadCountSubscriptions.values) {
      sub.cancel();
    }
    _unreadCountSubscriptions.clear();
    for (var sub in _lastMessageSubscriptions.values) {
      sub.cancel();
    }
    _lastMessageSubscriptions.clear();
    _searchController.dispose();
    super.dispose();
  }

  void getUsername() async {
    try {
      var snap = await AuthMethod().getUserDetails();
      if (snap.exists && snap.data() != null) {
        setState(() {
          username = (snap.data() as Map<String, dynamic>)['name'] ?? '';
        });
      }
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  String getChatId(String uid1, String uid2) {
    if (uid1.compareTo(uid2) > 0) {
      return '${uid1}_$uid2';
    } else {
      return '${uid2}_$uid1';
    }
  }

  String _formatDateTime(DateTime? dateTime) {
    if (dateTime == null) return '';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate = DateTime(dateTime.year, dateTime.month, dateTime.day);

    if (messageDate == today) {
      return TimeOfDay.fromDateTime(dateTime).format(context);
    } else if (messageDate == yesterday) {
      return 'Yesterday';
    } else {
      return '${dateTime.day.toString().padLeft(2, '0')}/${dateTime.month.toString().padLeft(2, '0')}/${dateTime.year}';
    }
  }

  String _getLastMessageDisplay(Message message) {
    final String type = message.type;
    final String text = message.text.split('|').first;

    if (type == 'image') return '📷 Photo';
    if (type == 'video') return '🎥 Video';
    if (type == 'audio') return '🎵 Audio';
    if (type == 'document') return '📄 Document';
    if (type == 'location') return '📍 Location';
    if (type == 'video_call') return '📹 Video Call';
    if (type == 'voice_call') return '📞 Voice Call';

    // Fallback URL checking for legacy messages
    if (text.startsWith('http') &&
        (text.contains('cloudinary.com') ||
            text.contains('firebasestorage.googleapis.com'))) {
      final String lowerText = text.toLowerCase();
      if (lowerText.contains('cuqter_media/photo') ||
          lowerText.contains('/image/upload')) {
        return '📷 Photo';
      }
      if (lowerText.contains('cuqter_media/video')) {
        return '🎥 Video';
      }
      if (lowerText.contains('cuqter_media/audio')) {
        return '🎵 Audio';
      }
      if (lowerText.contains('cuqter_media/document') ||
          lowerText.contains('/raw/upload')) {
        return '📄 Document';
      }

      // Fallback by extension parsing from URL path
      try {
        final String uriPath = Uri.parse(text).path.toLowerCase();
        if (uriPath.endsWith('.mp3') ||
            uriPath.endsWith('.m4a') ||
            uriPath.endsWith('.wav') ||
            uriPath.endsWith('.ogg')) {
          return '🎵 Audio';
        }
        if (uriPath.endsWith('.mp4') ||
            uriPath.endsWith('.mov') ||
            uriPath.endsWith('.avi') ||
            uriPath.endsWith('.mkv') ||
            uriPath.endsWith('.3gp')) {
          return '🎥 Video';
        }
        if (uriPath.endsWith('.jpg') ||
            uriPath.endsWith('.jpeg') ||
            uriPath.endsWith('.png') ||
            uriPath.endsWith('.webp') ||
            uriPath.endsWith('.gif')) {
          return '📷 Photo';
        }
        if (uriPath.endsWith('.pdf') ||
            uriPath.endsWith('.doc') ||
            uriPath.endsWith('.docx') ||
            uriPath.endsWith('.xls') ||
            uriPath.endsWith('.xlsx') ||
            uriPath.endsWith('.txt')) {
          return '📄 Document';
        }
      } catch (_) {}

      // Default type by Cloudinary resource folders
      if (lowerText.contains('/video/upload')) {
        return '🎥 Video'; // General video upload path fallback (includes audio)
      }
      return '📄 Shared File';
    }

    return text;
  }

  Future<void> _pinChat(String otherUserId) async {
    final String currentUserId = _auth.currentUser!.uid;
    final userDoc = await _firestore
        .collection('users')
        .doc(currentUserId)
        .get();

    List<dynamic> pinnedChats = [];
    if (userDoc.exists) {
      final data = userDoc.data();
      if (data != null && data.containsKey('pinnedChats')) {
        pinnedChats = List.from(data['pinnedChats'] as List<dynamic>);
      }
    }

    // Toggle Pin: if already pinned, unpin it
    if (pinnedChats.contains(otherUserId)) {
      pinnedChats.remove(otherUserId);
    } else {
      // Pin it: insert at the beginning (LIFO / top)
      pinnedChats.insert(0, otherUserId);
      // Keep only up to 3 pins
      if (pinnedChats.length > 3) {
        pinnedChats = pinnedChats.sublist(0, 3);
      }
    }

    await _firestore.collection('users').doc(currentUserId).update({
      'pinnedChats': pinnedChats,
    });
  }

  Future<void> _deleteChat(String otherUserId) async {
    final String currentUserId = _auth.currentUser!.uid;
    final String chatId = getChatId(currentUserId, otherUserId);

    // 1. Remove from contacts list on Firestore
    await _firestore.collection('users').doc(currentUserId).update({
      'contacts': FieldValue.arrayRemove([otherUserId]),
    });

    // 2. Delete messages subcollection
    final messagesSnapshot = await _firestore
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .get();

    final batch = _firestore.batch();
    for (var doc in messagesSnapshot.docs) {
      batch.delete(doc.reference);
    }

    // Also delete the main chat document
    batch.delete(_firestore.collection('chats').doc(chatId));
    await batch.commit();
  }

  void _showDeleteConfirmDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(20)),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        title: Text(
          'Delete conversations?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(isDark),
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            child: Text(
              'Are you sure you want to delete the selected ${_selectedUserIds.length} chat(s) and all their messages? This action cannot be undone.',
              style: TextStyle(
                fontSize: context.sp(13.5),
                color: AppColors.textMuted(isDark),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorFailed,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(12)),
              ),
            ),
            onPressed: () async {
              Navigator.pop(dialogContext);
              setState(() {
                _isLoading = true;
              });
              try {
                for (var userId in _selectedUserIds) {
                  await _deleteChat(userId);
                }
                if (mounted) {
                  showCustomSnackBar(
                    context,
                    'Selected chats deleted successfully',
                    type: SnackBarType.info,
                  );
                }
              } catch (e) {
                if (mounted) {
                  showCustomSnackBar(
                    context,
                    'Failed to delete chats: $e',
                    type: SnackBarType.error,
                  );
                }
              } finally {
                if (mounted) {
                  setState(() {
                    _isLoading = false;
                    _isSelectionMode = false;
                    _selectedUserIds.clear();
                  });
                }
              }
            },
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showChatContextMenu(
    BuildContext context,
    Offset tapPosition,
    String otherUserId,
    Map<String, dynamic> userData,
    List<dynamic> pinnedChats,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final position = RelativeRect.fromRect(
      Rect.fromPoints(tapPosition, tapPosition),
      Offset.zero & overlay.size,
    );

    final isPinned = pinnedChats.contains(otherUserId);

    final userName = userData['name']?.toString() ?? 'Unknown User';
    final profilePic = userData['profilepic']?.toString();
    final isOnline = userData['isOnline'] == true;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    showMenu(
      context: context,
      position: position,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
      ),
      color: AppColors.modalSurface(isDark),
      elevation: 12,
      items: <PopupMenuEntry<dynamic>>[
        PopupMenuItem(
          height: 38,
          onTap: () {
            if (widget.isDesktop && widget.onChatSelected != null) {
              widget.onChatSelected!(
                otherUserId,
                userName,
                profilePic,
                isOnline,
              );
            } else {
              Navigator.push(
                context,
                PageRouteBuilder(
                  pageBuilder: (context, animation, secondaryAnimation) =>
                      ChatScreen(
                    receiverId: otherUserId,
                    receiverName: userName,
                    receiverProfilePic: profilePic,
                    receiverIsOnline: isOnline,
                    isDesktop: widget.isDesktop,
                  ),
                  transitionsBuilder:
                      (context, animation, secondaryAnimation, child) {
                    return SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(1.0, 0.0),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                      child: FadeTransition(
                        opacity: animation,
                        child: child,
                      ),
                    );
                  },
                  transitionDuration: const Duration(milliseconds: 250),
                ),
              );
            }
          },
          child: Row(
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 18,
                color: colorScheme.onSurface,
              ),
              const SizedBox(width: 12),
              Text(
                'Open Chat',
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: () async {
            await _pinChat(otherUserId);
          },
          child: Row(
            children: [
              Icon(
                isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                size: 18,
                color: colorScheme.onSurface,
              ),
              const SizedBox(width: 12),
              Text(
                isPinned ? 'Unpin Chat' : 'Pin Chat',
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: () {
            final currentUid = _auth.currentUser?.uid;
            if (currentUid == null) return;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              showManageUserLabelsSheet(
                context: context,
                currentUserId: currentUid,
                peerId: otherUserId,
                peerName: userName,
              );
            });
          },
          child: Row(
            children: [
              Icon(
                Icons.label_outline_rounded,
                size: 18,
                color: colorScheme.onSurface,
              ),
              const SizedBox(width: 12),
              Text(
                'Labels',
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          height: 38,
          onTap: () {
            setState(() {
              _isSelectionMode = true;
              _selectedUserIds.add(otherUserId);
            });
          },
          child: Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                size: 18,
                color: colorScheme.onSurface,
              ),
              const SizedBox(width: 12),
              Text(
                'Select',
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          height: 38,
          onTap: () {
            setState(() {
              _selectedUserIds.clear();
              _selectedUserIds.add(otherUserId);
            });
            _showDeleteConfirmDialog();
          },
          child: const Row(
            children: [
              Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: Color(0xFFE57373),
              ),
              SizedBox(width: 12),
              Text(
                'Delete Chat',
                style: TextStyle(
                  color: Color(0xFFE57373),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openContactList() {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const ContactScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position:
                Tween<Offset>(
                  begin: const Offset(1.0, 0.0),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        transitionDuration: const Duration(milliseconds: 250),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusInNavigation = context.select<ThemeProvider, bool>(
      (provider) => provider.statusInNavigation,
    );

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        top: !widget.isDesktop,
        bottom: false,
        child: Column(
          children: [
            if (_isLoading) const LinearProgressIndicator(),
            // Custom Header
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(16),
                vertical: context.dp(10),
              ),
              child: _isSelectionMode
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              IconButton(
                                icon: huge.HugeIcon(
                                  icon: huge.HugeIcons.strokeRoundedCancel01,
                                  color: AppColors.textMain(isDark),
                                  size: context.dp(22),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _isSelectionMode = false;
                                    _selectedUserIds.clear();
                                  });
                                },
                              ),
                              SizedBox(width: context.dp(6)),
                              Expanded(
                                child: Text(
                                  '${_selectedUserIds.length} Selected',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: context.sp(19),
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textMain(isDark),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedPin02,
                                color: AppColors.textMain(isDark),
                                size: context.dp(22),
                              ),
                              onPressed: () async {
                                for (var userId in _selectedUserIds) {
                                  await _pinChat(userId);
                                }
                                setState(() {
                                  _isSelectionMode = false;
                                  _selectedUserIds.clear();
                                });
                              },
                            ),
                            IconButton(
                              icon: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedDelete01,
                                color: colorScheme.error,
                                size: context.dp(22),
                              ),
                              onPressed: () {
                                _showDeleteConfirmDialog();
                              },
                            ),
                          ],
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Cuqter',
                          style: TextStyle(
                            fontSize: context.sp(25),
                            fontWeight: FontWeight.w800,
                            color: AppColors.textMain(isDark),
                            letterSpacing: -0.6,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Notification icon
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  PageRouteBuilder(
                                    pageBuilder:
                                        (
                                          context,
                                          animation,
                                          secondaryAnimation,
                                        ) => const NotificationScreen(),
                                    transitionsBuilder:
                                        (
                                          context,
                                          animation,
                                          secondaryAnimation,
                                          child,
                                        ) {
                                          return SlideTransition(
                                            position:
                                                Tween<Offset>(
                                                  begin: const Offset(1.0, 0.0),
                                                  end: Offset.zero,
                                                ).animate(
                                                  CurvedAnimation(
                                                    parent: animation,
                                                    curve: Curves.easeOutCubic,
                                                  ),
                                                ),
                                            child: FadeTransition(
                                              opacity: animation,
                                              child: child,
                                            ),
                                          );
                                        },
                                    transitionDuration: const Duration(
                                      milliseconds: 250,
                                    ),
                                  ),
                                );
                              },
                              icon: AnimatedNotificationBell(
                                color: AppColors.textMain(isDark),
                                size: context.dp(22),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),

            // Search Bar
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.dp(16)),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard(isDark),
                  borderRadius: BorderRadius.circular(context.dp(18)),
                  border: Border.all(
                    color: AppColors.dividerColor(isDark),
                    width: 1.0,
                  ),
                  boxShadow: isDark
                      ? null
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: TextField(
                  readOnly: true,
                  onTap: () {
                    Navigator.push(
                      context,
                      PageRouteBuilder(
                        pageBuilder: (context, animation, secondaryAnimation) =>
                            const SearchScreen(),
                        transitionsBuilder:
                            (context, animation, secondaryAnimation, child) {
                              return FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position:
                                      Tween<Offset>(
                                        begin: const Offset(0.0, 0.05),
                                        end: Offset.zero,
                                      ).animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOutCubic,
                                        ),
                                      ),
                                  child: child,
                                ),
                              );
                            },
                        transitionDuration: const Duration(milliseconds: 250),
                      ),
                    );
                  },
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search users...',
                    hintStyle: TextStyle(
                      color: AppColors.textMuted(isDark),
                      fontSize: context.sp(14),
                    ),
                    prefixIcon: Icon(
                      Icons.search,
                      size: context.dp(20),
                      color: AppColors.textMuted(isDark),
                    ),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(14),
                      vertical: context.dp(9),
                    ),
                  ),
                ),
              ),
            ),

            SizedBox(height: context.dp(8)),

            // Filter chips, status list, and chat list share one user doc stream
            Expanded(
              child: StreamBuilder<DocumentSnapshot>(
                stream: _currentUserStream ?? const Stream.empty(),
                builder: (context, userSnapshot) {
                  List<dynamic> myContacts = [];
                  List<dynamic> pinnedChats = [];
                  Map<String, dynamic>? myData;
                  if (userSnapshot.hasData &&
                      userSnapshot.data?.exists == true) {
                    myData =
                        userSnapshot.data!.data() as Map<String, dynamic>?;
                    if (myData != null) {
                      myContacts = myData['contacts'] as List<dynamic>? ?? [];
                      pinnedChats =
                          myData['pinnedChats'] as List<dynamic>? ?? [];
                    }
                  }

                  final dynamicLabels = collectFilterableCustomLabels(myData);
                  final activeLabel =
                      (_selectedLabel != null &&
                          dynamicLabels.any(
                            (l) =>
                                l.toLowerCase() ==
                                _selectedLabel!.toLowerCase(),
                          ))
                      ? _selectedLabel
                      : null;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ChatFilterChips(
                        selectedFilter: _selectedFilter,
                        labels: dynamicLabels,
                        selectedLabel: activeLabel,
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(24),
                        ),
                        onSelected: (filter) {
                          if (_selectedFilter != filter ||
                              _selectedLabel != null) {
                            setState(() {
                              _selectedFilter = filter;
                              _selectedLabel = null;
                            });
                          }
                        },
                        onLabelSelected: (label) {
                          setState(() {
                            _selectedLabel = label;
                            if (label == null) {
                              _selectedFilter = ChatFilter.all;
                            }
                          });
                        },
                      ),

                      SizedBox(height: context.dp(8)),

                      if (!widget.isDesktop && !statusInNavigation) ...[
                        // Status List
                        _buildStatusList(context),

                        Divider(
                          height: context.dp(8),
                          thickness: 1,
                          indent: context.dp(16),
                          endIndent: context.dp(16),
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.35),
                        ),
                      ],

                      Expanded(
                        child: StreamBuilder<QuerySnapshot>(
                          stream: _usersStream,
                          builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final allUserDocs = snapshot.data?.docs ?? [];
                      final currentUid = _auth.currentUser?.uid;

                      if (activeLabel == null &&
                          _selectedFilter == ChatFilter.calls) {
                        return _buildFilteredCallList(
                          allUserDocs,
                          colorScheme,
                          isDark,
                        );
                      }

                      var baseUsers = allUserDocs.where((doc) {
                        if (currentUid == null) return false;
                        if (doc.id == currentUid) return false;

                        if (searchQuery.isNotEmpty) {
                          var data = doc.data() as Map<String, dynamic>?;
                          String username = (data?['username'] ?? '')
                              .toString()
                              .toLowerCase();
                          return username.contains(searchQuery);
                        }
                        return myContacts.contains(doc.id);
                      }).toList();

                      // Setup subscriptions for last messages and unread counts
                      // on all contacts so switching filters is instant.
                      if (currentUid != null) {
                        for (var doc in baseUsers) {
                          String userId = doc.id;
                          String chatId = getChatId(currentUid, userId);
                          if (!_lastMessageSubscriptions.containsKey(chatId)) {
                            _lastMessageSubscriptions[chatId] = _messageService
                                .getLastMessage(chatId)
                                .listen((message) {
                                  _lastMessages[chatId] = message;
                                  _scheduleUpdate();
                                });
                          }
                          if (!_unreadCountSubscriptions.containsKey(chatId)) {
                            _unreadCountSubscriptions[chatId] = _messageService
                                .getUnreadMessageCountStream(chatId, currentUid)
                                .listen((count) {
                                  _unreadCounts[chatId] = count;
                                  _scheduleUpdate();
                                });
                          }
                        }
                      }

                      var users = baseUsers.where((doc) {
                        if (currentUid == null) return false;
                        if (activeLabel != null) {
                          return userHasLabel(myData, doc.id, activeLabel);
                        }
                        switch (_selectedFilter) {
                          case ChatFilter.all:
                            return true;
                          case ChatFilter.unread:
                            final chatId = getChatId(currentUid, doc.id);
                            return (_unreadCounts[chatId] ?? 0) > 0;
                          case ChatFilter.favorites:
                            return userHasLabel(myData, doc.id, 'Favorites');
                          case ChatFilter.groups:
                            final data = doc.data() as Map<String, dynamic>?;
                            return data?['isGroup'] == true ||
                                data?['type'] == 'group';
                          case ChatFilter.calls:
                            return false;
                        }
                      }).toList();

                      // Sort users: pinned chats at top (LIFO order), then others by message date
                      if (currentUid != null && users.isNotEmpty) {
                        users.sort((a, b) {
                          bool isPinnedA = pinnedChats.contains(a.id);
                          bool isPinnedB = pinnedChats.contains(b.id);

                          if (isPinnedA && isPinnedB) {
                            return pinnedChats
                                .indexOf(a.id)
                                .compareTo(pinnedChats.indexOf(b.id));
                          }
                          if (isPinnedA) return -1;
                          if (isPinnedB) return 1;

                          String chatIdA = getChatId(currentUid, a.id);
                          String chatIdB = getChatId(currentUid, b.id);
                          Message? msgA = _lastMessages[chatIdA];
                          Message? msgB = _lastMessages[chatIdB];

                          if (msgA == null && msgB == null) {
                            return a.id.compareTo(b.id);
                          }
                          if (msgA == null) return 1;
                          if (msgB == null) return -1;

                          return msgB.timestamp.compareTo(msgA.timestamp);
                        });
                      }

                      if (users.isEmpty) {
                        return EmptyChatListState(
                          onStartChat: _openContactList,
                          message: activeLabel != null
                              ? chatLabelEmptyStateMessage(activeLabel)
                              : _selectedFilter.emptyStateMessage,
                        );
                      }

                      return Scrollbar(
                        child: ListView.separated(
                          scrollCacheExtent: const ScrollCacheExtent.pixels(500),
                          padding: EdgeInsets.only(
                            top: context.dp(4),
                            bottom: widget.isDesktop
                                ? context.dp(16)
                                : context.dp(84),
                          ),
                          physics: const ClampingScrollPhysics(
                            parent: RangeMaintainingScrollPhysics(),
                          ),
                          itemCount: users.length,
                          separatorBuilder: (context, index) => Divider(
                            height: 1,
                            thickness: 1,
                            color: AppColors.dividerColor(isDark),
                            indent: context.dp(68),
                            endIndent: context.dp(12),
                          ),
                          itemBuilder: (context, index) {
                            var userData =
                                users[index].data() as Map<String, dynamic>;
                            String userName =
                                userData['name'] ?? 'Unknown User';
                            String userBio =
                                userData['bio'] ?? 'Stay cozy today!';
                            String userId = users[index].id;
                            bool isOnline = userData['isOnline'] ?? false;
                            String chatId = getChatId(
                              _auth.currentUser!.uid,
                              userId,
                            );

                            final lastMsg = _lastMessages[chatId];
                            final isLastMsgFromMe =
                                lastMsg != null &&
                                lastMsg.senderId == _auth.currentUser!.uid;
                            final subtitle = lastMsg != null
                                ? _getLastMessageDisplay(lastMsg)
                                : (userData['username'] != null &&
                                          userData['username']
                                              .toString()
                                              .isNotEmpty
                                      ? '@${userData['username']}'
                                      : userBio);
                            final timeText = lastMsg != null
                                ? _formatDateTime(lastMsg.timestamp)
                                : '';

                            final isSelected = _selectedUserIds.contains(
                              userId,
                            );
                            return InkWell(
                              onTap: () {
                                if (_isSelectionMode) {
                                  setState(() {
                                    if (isSelected) {
                                      _selectedUserIds.remove(userId);
                                      if (_selectedUserIds.isEmpty) {
                                        _isSelectionMode = false;
                                      }
                                    } else {
                                      _selectedUserIds.add(userId);
                                    }
                                  });
                                } else {
                                  if (widget.isDesktop &&
                                      widget.onChatSelected != null) {
                                    widget.onChatSelected!(
                                      userId,
                                      userName,
                                      userData['profilepic']?.toString(),
                                      isOnline,
                                    );
                                  } else {
                                    Navigator.push(
                                      context,
                                      PageRouteBuilder(
                                        pageBuilder:
                                            (
                                              context,
                                              animation,
                                              secondaryAnimation,
                                            ) {
                                              final currentShared =
                                                  List<SharedMediaFile>.from(
                                                    _sharedFiles,
                                                  );
                                              if (currentShared.isNotEmpty) {
                                                Future.microtask(() {
                                                  if (mounted) {
                                                    setState(() {
                                                      _sharedFiles.clear();
                                                    });
                                                  }
                                                });
                                              }
                                              return ChatScreen(
                                                receiverId: userId,
                                                receiverName: userName,
                                                receiverProfilePic:
                                                    userData['profilepic']
                                                        ?.toString(),
                                                receiverIsOnline: isOnline,
                                                sharedMedia:
                                                    currentShared.isNotEmpty
                                                    ? currentShared
                                                    : null,
                                              );
                                            },
                                        transitionsBuilder:
                                            (
                                              context,
                                              animation,
                                              secondaryAnimation,
                                              child,
                                            ) {
                                              return SlideTransition(
                                                position:
                                                    Tween<Offset>(
                                                      begin: const Offset(
                                                        1.0,
                                                        0.0,
                                                      ),
                                                      end: Offset.zero,
                                                    ).animate(
                                                      CurvedAnimation(
                                                        parent: animation,
                                                        curve:
                                                            Curves.easeOutCubic,
                                                      ),
                                                    ),
                                                child: FadeTransition(
                                                  opacity: animation,
                                                  child: child,
                                                ),
                                              );
                                            },
                                        transitionDuration: const Duration(
                                          milliseconds: 250,
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                              onLongPress: () {
                                setState(() {
                                  _isSelectionMode = true;
                                  _selectedUserIds.add(userId);
                                });
                              },
                              onSecondaryTapDown: (details) {
                                _showChatContextMenu(
                                  context,
                                  details.globalPosition,
                                  userId,
                                  userData,
                                  pinnedChats,
                                );
                              },
                              child: RepaintBoundary(
                                child: Container(
                                  margin: EdgeInsets.symmetric(
                                    horizontal: context.dp(6),
                                    vertical: context.dp(1),
                                  ),
                                decoration: BoxDecoration(
                                  color:
                                      (widget.selectedUserId == userId ||
                                          isSelected)
                                      ? (isDark
                                          ? AppColors.interactiveContainer
                                          : colorScheme.primary.withValues(
                                              alpha: 0.1,
                                            ))
                                      : Colors.transparent,
                                  border:
                                      (widget.selectedUserId == userId ||
                                          isSelected)
                                      ? Border.all(
                                          color: isDark
                                              ? AppColors.interactiveFocus
                                              : colorScheme.primary,
                                          width: 1.5,
                                        )
                                      : Border.all(
                                          color: Colors.transparent,
                                          width: 1.5,
                                        ),
                                  borderRadius: BorderRadius.circular(
                                    context.dp(14),
                                  ),
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(10),
                                  vertical: context.dp(7),
                                ),
                                child: Row(
                                  children: [
                                    // Avatar with status
                                    Stack(
                                      children: [
                                        GestureDetector(
                                          onTap: () {
                                            final pic =
                                                userData['profilepic']
                                                    ?.toString() ??
                                                '';
                                            if (pic.isNotEmpty) {
                                              if (widget.isDesktop) {
                                                showDialog(
                                                  context: context,
                                                  barrierColor:
                                                      AppColors.modalScrim(
                                                        isDark,
                                                      ),
                                                  builder: (context) => Dialog(
                                                    backgroundColor:
                                                        AppColors.modalSurface(
                                                          isDark,
                                                        ),
                                                    clipBehavior:
                                                        Clip.antiAlias,
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            context.dp(20),
                                                          ),
                                                      side: BorderSide(
                                                        color:
                                                            AppColors.modalBorder(
                                                              isDark,
                                                            ),
                                                        width: 1.25,
                                                      ),
                                                    ),
                                                    child: ConstrainedBox(
                                                      constraints:
                                                          Responsive.dialogConstraints(
                                                            context,
                                                            maxWidth: 420,
                                                            maxHeightFraction:
                                                                0.82,
                                                          ),
                                                      child: FullScreenProfilePicPage(
                                                        imageUrl: pic,
                                                        heroTag:
                                                            'profile_pic_hero_$userId',
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              } else {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (context) =>
                                                        FullScreenProfilePicPage(
                                                          imageUrl: pic,
                                                          heroTag:
                                                              'profile_pic_hero_$userId',
                                                        ),
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          child: Hero(
                                            tag: 'profile_pic_hero_$userId',
                                            child: CircleAvatar(
                                              radius: context.dp(23),
                                              backgroundColor:
                                                  colorScheme.primaryContainer,
                                              backgroundImage:
                                                  userData['profilepic'] !=
                                                          null &&
                                                      userData['profilepic']
                                                          .toString()
                                                          .isNotEmpty
                                                  ? (userData['profilepic']
                                                            .toString()
                                                            .startsWith('http')
                                                        ? ResizeImage(
                                                            CachedNetworkImageProvider(
                                                              userData['profilepic']
                                                                  .toString(),
                                                            ),
                                                            width: 160,
                                                            height: 160,
                                                          )
                                                        : AssetImage(
                                                                userData['profilepic']
                                                                    .toString(),
                                                              )
                                                              as ImageProvider)
                                                  : null,
                                              child: !(userData['profilepic'] !=
                                                            null &&
                                                        userData['profilepic']
                                                            .toString()
                                                            .isNotEmpty)
                                                  ? Icon(
                                                      Icons.person,
                                                      color: Colors.grey,
                                                      size: context.dp(22),
                                                    )
                                                  : null,
                                            ),
                                          ),
                                        ),
                                        if (isOnline)
                                          Positioned(
                                            bottom: 0,
                                            right: 0,
                                            child: Container(
                                              width: context.dp(11.5),
                                              height: context.dp(11.5),
                                              decoration: BoxDecoration(
                                                color: Colors.green,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: colorScheme.surface,
                                                  width: 2,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    SizedBox(width: context.dp(12)),
                                    // Content
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  userName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: context.sp(15.5),
                                                    color: AppColors.textMain(
                                                      isDark,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(width: context.dp(6)),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (pinnedChats.contains(
                                                    userId,
                                                  )) ...[
                                                    huge.HugeIcon(
                                                      icon: huge
                                                          .HugeIcons
                                                          .strokeRoundedPin02,
                                                      color: AppColors.textMain(
                                                        isDark,
                                                      ),
                                                      size: context.dp(13),
                                                    ),
                                                    SizedBox(
                                                      width: context.dp(4),
                                                    ),
                                                  ],
                                                  Text(
                                                    timeText,
                                                    style: TextStyle(
                                                      fontSize: context.sp(
                                                        11.5,
                                                      ),
                                                      color: AppColors.textMuted(
                                                        isDark,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: context.dp(2)),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Row(
                                                  children: [
                                                    if (isLastMsgFromMe) ...[
                                                      Icon(
                                                        lastMsg.isRead
                                                            ? Icons.done_all
                                                            : Icons.done,
                                                        size: context.dp(15),
                                                        color: lastMsg.isRead
                                                            ? AppColors.textMain(
                                                                isDark,
                                                              )
                                                            : AppColors.textMuted(
                                                                isDark,
                                                              ),
                                                      ),
                                                      SizedBox(
                                                        width: context.dp(4),
                                                      ),
                                                    ],
                                                    Expanded(
                                                      child: Text(
                                                        subtitle,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: AppColors.textMuted(
                                                            isDark,
                                                          ),
                                                          fontSize: context.sp(
                                                            13.5,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Builder(
                                                builder: (context) {
                                                  int count =
                                                      _unreadCounts[chatId] ??
                                                      0;
                                                  if (count > 0 ||
                                                      userName == "Luv 🌺💕") {
                                                    // Demo match for screenshot
                                                    return Container(
                                                      margin: EdgeInsets.only(
                                                        left: context.dp(6),
                                                      ),
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                            horizontal: context
                                                                .dp(6),
                                                            vertical: context
                                                                .dp(1.5),
                                                          ),
                                                      constraints:
                                                          BoxConstraints(
                                                            minWidth: context
                                                                .dp(18),
                                                            minHeight: context
                                                                .dp(18),
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color:
                                                            colorScheme.primary,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              context.dp(10),
                                                            ),
                                                      ),
                                                      child: Center(
                                                        child: Text(
                                                          count > 0
                                                              ? '$count'
                                                              : '1',
                                                          textScaler: context
                                                              .clampedTextScaler(
                                                                maxScale: 1.15,
                                                              ),
                                                          style: TextStyle(
                                                            color: colorScheme
                                                                .onPrimary,
                                                            fontSize: context
                                                                .sp(10.5),
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                  return const SizedBox.shrink();
                                                },
                                              ),
                                            ],
                                          ),
                                          Builder(
                                            builder: (context) {
                                              final userLabels =
                                                  parseUserLabels(
                                                    myData,
                                                    userId,
                                                  );
                                              if (userLabels.isEmpty) {
                                                return const SizedBox.shrink();
                                              }
                                              final visibleLabels = userLabels
                                                  .take(2)
                                                  .toList();
                                              final extraCount =
                                                  userLabels.length -
                                                  visibleLabels.length;
                                              return Padding(
                                                padding: EdgeInsets.only(
                                                  top: context.dp(4),
                                                ),
                                                child: Row(
                                                  children: [
                                                    for (
                                                      var i = 0;
                                                      i < visibleLabels.length;
                                                      i++
                                                    ) ...[
                                                      if (i > 0)
                                                        SizedBox(
                                                          width: context.dp(4),
                                                        ),
                                                      Flexible(
                                                        child: Container(
                                                          padding:
                                                              EdgeInsets.symmetric(
                                                                horizontal:
                                                                    context.dp(
                                                                      6,
                                                                    ),
                                                                vertical:
                                                                    context.dp(
                                                                      1.5,
                                                                    ),
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color: isDark
                                                                ? AppColors
                                                                      .interactiveContainer
                                                                : const Color(
                                                                    0xFFECECEE,
                                                                  ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  context.dp(8),
                                                                ),
                                                          ),
                                                          child: Row(
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              Icon(
                                                                iconForChatLabel(
                                                                  visibleLabels[i],
                                                                  selected: true,
                                                                ),
                                                                size: context
                                                                    .dp(10),
                                                                color:
                                                                    AppColors.textMuted(
                                                                      isDark,
                                                                    ),
                                                              ),
                                                              SizedBox(
                                                                width: context
                                                                    .dp(3),
                                                              ),
                                                              Flexible(
                                                                child: Text(
                                                                  visibleLabels[i],
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        context.sp(
                                                                          10,
                                                                        ),
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    color: AppColors.textMuted(
                                                                      isDark,
                                                                    ),
                                                                    height: 1.1,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                    if (extraCount > 0) ...[
                                                      SizedBox(
                                                        width: context.dp(4),
                                                      ),
                                                      Text(
                                                        '+$extraCount',
                                                        style: TextStyle(
                                                          fontSize: context.sp(
                                                            10,
                                                          ),
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color:
                                                              AppColors.textMuted(
                                                                isDark,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                ),
                              ),
                            ); // return InkWell
                          }, // itemBuilder
                        ), // ListView.builder
                      ); // Scrollbar
                    }, // StreamBuilder builder
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: widget.isDesktop
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: context.dp(68)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton.small(
                    heroTag: 'add_status_fab',
                    onPressed: () {
                      Navigator.push(
                        context,
                        PageRouteBuilder(
                          pageBuilder:
                              (context, animation, secondaryAnimation) =>
                                  const CreateStatusScreen(),
                          transitionsBuilder:
                              (context, animation, secondaryAnimation, child) {
                                return FadeTransition(
                                  opacity: animation,
                                  child: child,
                                );
                              },
                          transitionDuration: const Duration(milliseconds: 250),
                        ),
                      );
                    },
                    backgroundColor: colorScheme.primaryContainer,
                    child: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedCamera01,
                      color: colorScheme.onPrimaryContainer,
                      size: context.dp(20),
                    ),
                  ),
                  SizedBox(height: context.dp(10)),
                  FloatingActionButton(
                    heroTag: 'contacts_fab',
                    onPressed: _openContactList,
                    backgroundColor: colorScheme.primaryContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(context.dp(16)),
                    ),
                    child: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedContactBook,
                      color: colorScheme.onPrimaryContainer,
                      size: context.dp(24),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildFilteredCallList(
    List<QueryDocumentSnapshot> allUserDocs,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final userMap = <String, Map<String, dynamic>>{
      for (final doc in allUserDocs)
        if (doc.data() is Map<String, dynamic>)
          doc.id: doc.data() as Map<String, dynamic>,
    };

    return StreamBuilder<QuerySnapshot>(
      stream: _callHistoryStream ?? const Stream.empty(),
      builder: (context, callSnapshot) {
        if (callSnapshot.connectionState == ConnectionState.waiting &&
            !callSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = callSnapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return EmptyChatListState(
            onStartChat: _openContactList,
            message: ChatFilter.calls.emptyStateMessage,
          );
        }

        return Scrollbar(
          child: ListView.separated(
            padding: const EdgeInsets.only(top: 8, bottom: 90),
            physics: kIsWeb || widget.isDesktop
                ? const ClampingScrollPhysics(
                    parent: RangeMaintainingScrollPhysics(),
                  )
                : const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
            itemCount: docs.length,
            separatorBuilder: (context, index) => Divider(
              height: 1,
              thickness: 1,
              color: isDark ? AppColors.divider : const Color(0xFFF3F4F6),
              indent: 80,
              endIndent: 16,
            ),
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>? ?? {};
              final peerId = data['peerId']?.toString() ?? '';
              final peerData = userMap[peerId];
              final peerName =
                  peerData?['name']?.toString() ?? 'Unknown User';
              final profilePic = peerData?['profilepic']?.toString() ?? '';
              final isOnline = peerData?['isOnline'] == true;
              final callType = data['type']?.toString() ?? 'voice';
              final status = data['status']?.toString() ?? '';
              final timestamp = data['timestamp'] as Timestamp?;

              final isMissed = status == 'missed' || status == 'declined';
              final isOutgoing = status == 'outgoing';
              final IconData statusIcon = isMissed
                  ? Icons.call_missed_rounded
                  : (isOutgoing
                        ? Icons.call_made_rounded
                        : Icons.call_received_rounded);
              final Color statusColor = isMissed
                  ? AppColors.errorFailed
                  : (isOutgoing
                        ? AppColors.onlineSuccess
                        : AppColors.accentHighlight);
              final String statusLabel = isMissed
                  ? (status == 'declined' ? 'Declined' : 'Missed')
                  : (isOutgoing ? 'Outgoing' : 'Incoming');
              final String typeLabel =
                  callType == 'video' ? 'Video call' : 'Voice call';
              final String timeText = _formatDateTime(timestamp?.toDate());

              return InkWell(
                onTap: peerId.isEmpty
                    ? null
                    : () {
                        if (widget.isDesktop &&
                            widget.onChatSelected != null) {
                          widget.onChatSelected!(
                            peerId,
                            peerName,
                            profilePic.isNotEmpty ? profilePic : null,
                            isOnline,
                          );
                        } else {
                          Navigator.push(
                            context,
                            PageRouteBuilder(
                              pageBuilder:
                                  (context, animation, secondaryAnimation) =>
                                      ChatScreen(
                                        receiverId: peerId,
                                        receiverName: peerName,
                                        receiverProfilePic:
                                            profilePic.isNotEmpty
                                            ? profilePic
                                            : null,
                                        receiverIsOnline: isOnline,
                                        isDesktop: widget.isDesktop,
                                      ),
                              transitionsBuilder:
                                  (
                                    context,
                                    animation,
                                    secondaryAnimation,
                                    child,
                                  ) {
                                    return SlideTransition(
                                      position:
                                          Tween<Offset>(
                                            begin: const Offset(1.0, 0.0),
                                            end: Offset.zero,
                                          ).animate(
                                            CurvedAnimation(
                                              parent: animation,
                                              curve: Curves.easeOutCubic,
                                            ),
                                          ),
                                      child: FadeTransition(
                                        opacity: animation,
                                        child: child,
                                      ),
                                    );
                                  },
                              transitionDuration: const Duration(
                                milliseconds: 250,
                              ),
                            ),
                          );
                        }
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 10.0,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: colorScheme.primaryContainer,
                        backgroundImage:
                            profilePic.isNotEmpty &&
                                profilePic.startsWith('http')
                            ? ResizeImage(
                                CachedNetworkImageProvider(profilePic),
                                width: 140,
                                height: 140,
                              )
                            : null,
                        child: profilePic.isEmpty
                            ? Icon(
                                Icons.person,
                                color: isDark
                                    ? AppColors.textSecondary
                                    : Colors.grey,
                              )
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    peerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: isMissed
                                          ? AppColors.errorFailed
                                          : (isDark
                                                ? AppColors.textPrimary
                                                : const Color(0xFF111827)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  timeText,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? AppColors.textSecondary
                                        : const Color(0xFF4B5563),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(statusIcon, size: 15, color: statusColor),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '$statusLabel · $typeLabel',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? AppColors.textSecondary
                                          : const Color(0xFF4B5563),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        callType == 'video'
                            ? Icons.videocam_outlined
                            : Icons.call_outlined,
                        size: 20,
                        color: isDark
                            ? AppColors.accentHighlight
                            : colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildStatusList(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _currentUserStream ?? const Stream.empty(),
      builder: (context, userSnapshot) {
        List<dynamic> myContacts = [];
        String myProfilePic = '';
        if (userSnapshot.hasData && userSnapshot.data?.exists == true) {
          var myData = userSnapshot.data!.data() as Map<String, dynamic>?;
          if (myData != null) {
            myContacts = myData['contacts'] as List<dynamic>? ?? [];
            myProfilePic = (myData['profilepic'] ?? '').toString();
          }
        }

        return StreamBuilder<List<Status>>(
          stream: _statusesStream,
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return SizedBox(
                height: context.dp(86),
                child: const Center(child: CircularProgressIndicator()),
              );
            }

            final statuses = snapshot.data!;
            Map<String, List<Status>> groupedStatuses = {};
            for (var s in statuses) {
              if (s.uid == _auth.currentUser?.uid ||
                  myContacts.contains(s.uid)) {
                groupedStatuses.putIfAbsent(s.uid, () => []).add(s);
              }
            }

            String? currentUserId = _auth.currentUser?.uid;
            List<Status> myStatuses = [];
            if (currentUserId != null &&
                groupedStatuses.containsKey(currentUserId)) {
              myStatuses = groupedStatuses[currentUserId]!;
              groupedStatuses.remove(currentUserId);
            }

            List<List<Status>> allOtherUserStatuses = groupedStatuses.values
                .toList();

            if (currentUserId != null) {
              allOtherUserStatuses.sort((a, b) {
                bool aAllViewed = a.every(
                  (s) => s.viewers.any((v) => v.uid == currentUserId),
                );
                bool bAllViewed = b.every(
                  (s) => s.viewers.any((v) => v.uid == currentUserId),
                );
                if (aAllViewed == bAllViewed) {
                  return b.last.createdAt.compareTo(a.last.createdAt);
                }
                return aAllViewed ? 1 : -1;
              });
            }

            return SizedBox(
              height: context.dp(88),
              child: ListView.builder(
                padding: EdgeInsets.symmetric(horizontal: context.dp(16)),
                scrollDirection: Axis.horizontal,
                itemCount: allOtherUserStatuses.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _buildMyStatusAvatar(
                      context,
                      myStatuses,
                      myProfilePic,
                    );
                  }
                  List<Status> userStatuses = allOtherUserStatuses[index - 1];
                  return _buildUserStatusAvatar(
                    context,
                    userStatuses,
                    allOtherUserStatuses,
                    index - 1,
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildMyStatusAvatar(
    BuildContext context,
    List<Status> myStatuses,
    String profilePic,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () {
        if (myStatuses.isNotEmpty) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => StatusViewScreen(statuses: myStatuses),
            ),
          );
        } else {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => const CreateStatusScreen(),
            ),
          );
        }
      },
      child: Padding(
        padding: EdgeInsets.only(right: context.dp(12)),
        child: SizedBox(
          width: context.dp(64),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: myStatuses.isNotEmpty
                            ? colorScheme.primary
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: context.dp(26),
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      backgroundImage: profilePic.isNotEmpty
                          ? (profilePic.startsWith('http')
                                    ? ResizeImage(
                                        CachedNetworkImageProvider(
                                          profilePic,
                                        ),
                                        width: 160,
                                        height: 160,
                                      )
                                    : AssetImage(profilePic))
                                as ImageProvider
                          : null,
                      child: !(profilePic.isNotEmpty)
                          ? Icon(
                              Icons.person,
                              color: Colors.grey,
                              size: context.dp(23),
                            )
                          : null,
                    ),
                  ),
                  if (myStatuses.isEmpty)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: colorScheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colorScheme.surface,
                            width: 2,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(2.0),
                          child: Icon(
                            Icons.add,
                            size: context.dp(15),
                            color: colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: context.dp(4)),
              Text(
                'My status',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                textScaler: context.clampedTextScaler(maxScale: 1.15),
                style: TextStyle(
                  fontSize: context.sp(11.5),
                  fontWeight: FontWeight.w500,
                  color: AppColors.textMain(
                    Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserStatusAvatar(
    BuildContext context,
    List<Status> statuses,
    List<List<Status>> allUserStatuses,
    int userIndex,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final latestStatus =
        statuses.last; // Use the most recent status for profile pic

    final currentUserId = _auth.currentUser?.uid;
    bool allViewed =
        currentUserId != null &&
        statuses.every((s) => s.viewers.any((v) => v.uid == currentUserId));
    Color ringColor = allViewed
        ? colorScheme.onSurface.withValues(alpha: 0.2)
        : colorScheme.primary;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => StatusViewScreen(
              groupedStatusesList: allUserStatuses,
              initialUserIndex: userIndex,
            ),
          ),
        );
      },
      child: Padding(
        padding: EdgeInsets.only(right: context.dp(12)),
        child: SizedBox(
          width: context.dp(64),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ringColor, width: 2),
                ),
                child: CircleAvatar(
                  radius: context.dp(26),
                  backgroundImage: latestStatus.profilePic.isNotEmpty
                      ? (latestStatus.profilePic.startsWith('http')
                                ? ResizeImage(
                                    CachedNetworkImageProvider(
                                      latestStatus.profilePic,
                                    ),
                                    width: 160,
                                    height: 160,
                                  )
                                : AssetImage(latestStatus.profilePic))
                            as ImageProvider
                      : null,
                  child: !(latestStatus.profilePic.isNotEmpty)
                      ? Icon(
                          Icons.person,
                          color: Colors.grey,
                          size: context.dp(23),
                        )
                      : null,
                ),
              ),
              SizedBox(height: context.dp(4)),
              Text(
                latestStatus.username,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                textScaler: context.clampedTextScaler(maxScale: 1.15),
                style: TextStyle(
                  fontSize: context.sp(11.5),
                  fontWeight: FontWeight.w500,
                  color: AppColors.textMain(
                    Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AnimatedNotificationBell extends StatefulWidget {
  final Color color;
  final double size;

  const AnimatedNotificationBell({
    super.key,
    required this.color,
    required this.size,
  });

  @override
  State<AnimatedNotificationBell> createState() =>
      _AnimatedNotificationBellState();
}

class _AnimatedNotificationBellState extends State<AnimatedNotificationBell>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _hasNotifications = false;
  Stream<DocumentSnapshot>? _userStream;
  Stream<QuerySnapshot>? _notifStream;
  Stream<QuerySnapshot>? _freqStream;

  @override
  void initState() {
    super.initState();
    final currentUser = _auth.currentUser;
    if (currentUser != null) {
      _userStream = _firestore
          .collection('users')
          .doc(currentUser.uid)
          .snapshots();
      _notifStream = _firestore
          .collection('notifications')
          .where('receiverId', isEqualTo: currentUser.uid)
          .snapshots();
      _freqStream = _firestore
          .collection('friend_requests')
          .where('receiverId', isEqualTo: currentUser.uid)
          .where('status', isEqualTo: 'pending')
          .snapshots();
    }
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _animation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: 0.25,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.25,
          end: -0.25,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: -0.25,
          end: 0.15,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.15,
          end: -0.15,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 20,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: -0.15,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeIn)),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(0.0),
        weight: 120,
      ), // Rest phase
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  DateTime? _parseTimestamp(dynamic ts) {
    if (ts is Timestamp) return ts.toDate();
    if (ts is DateTime) return ts;
    return null;
  }

  bool _isNewer(dynamic ts, DateTime? lastSeen) {
    if (lastSeen == null) return true;
    final dt = _parseTimestamp(ts);
    if (dt == null) return false;
    return dt.isAfter(lastSeen);
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return _buildIcon();

    return StreamBuilder<DocumentSnapshot>(
      stream: _userStream,
      builder: (context, userSnapshot) {
        DateTime? lastSeen;
        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final userData = userSnapshot.data!.data() as Map<String, dynamic>?;
          if (userData != null && userData['lastNotificationSeen'] != null) {
            lastSeen = _parseTimestamp(userData['lastNotificationSeen']);
          }
        }

        return StreamBuilder<QuerySnapshot>(
          stream: _notifStream,
          builder: (context, notifSnapshot) {
            return StreamBuilder<QuerySnapshot>(
              stream: _freqStream,
              builder: (context, freqSnapshot) {
                bool hasUnread = false;

                if (notifSnapshot.hasData) {
                  for (var doc in notifSnapshot.data!.docs) {
                    final data = doc.data() as Map<String, dynamic>;
                    final bool isRead = data['isRead'] == true;
                    if (!isRead && _isNewer(data['timestamp'], lastSeen)) {
                      hasUnread = true;
                      break;
                    }
                  }
                }

                if (!hasUnread && freqSnapshot.hasData) {
                  for (var doc in freqSnapshot.data!.docs) {
                    final data = doc.data() as Map<String, dynamic>;
                    if (_isNewer(data['timestamp'], lastSeen)) {
                      hasUnread = true;
                      break;
                    }
                  }
                }

                if (hasUnread) {
                  if (!_hasNotifications) {
                    _hasNotifications = true;
                    _controller.forward(from: 0.0); // Play animation only once
                  }
                } else {
                  _hasNotifications = false;
                  _controller.stop();
                  _controller.reset();
                }

                return _buildIcon(hasDot: _hasNotifications);
              },
            );
          },
        );
      },
    );
  }

  Widget _buildIcon({bool hasDot = false}) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: _animation.value,
          alignment: Alignment.topCenter, // Pivot from the top of the bell
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedNotification03,
                color: widget.color,
                size: widget.size,
              ),
              if (hasDot)
                Positioned(
                  top: 2,
                  right: 4,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.surface,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
