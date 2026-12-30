import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'dart:io';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cuqter/Screen/media/camera_screen.dart';
import 'package:cuqter/widgets/animated_send_button.dart';
import 'package:cuqter/widgets/chat_message_text.dart';
import 'package:cuqter/widgets/emoji_sticker_drawer.dart';
import 'package:cuqter/widgets/inline_audio_player.dart';
import 'package:cuqter/widgets/full_screen_profile_pic_page.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:cuqter/Screen/media/full_screen_video_page.dart';
import 'package:cuqter/Screen/profile/userprofile.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:cuqter/Screen/calls/call_screen.dart';
import 'package:cuqter/services/cloudinary_service.dart';
import 'package:cuqter/services/local_storage_service.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/media.dart';
import 'package:cuqter/modules/wallpaper.dart';
import 'package:cuqter/services/web_lifecycle.dart';
import 'package:cuqter/services/notification_service.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:cuqter/Screen/chat/dropped_files_preview_dialog.dart';
import 'package:cuqter/widgets/robot_boy_empty_chat_state.dart';
import 'package:cuqter/widgets/shared_entity_cards.dart';

class ChatScreen extends StatefulWidget {
  final String receiverId;
  final String receiverName;
  final bool isDesktop;
  final List<SharedMediaFile>? sharedMedia;
  final String? receiverProfilePic;
  final bool? receiverIsOnline;
  final void Function(
    String userId,
    String name,
    String? username,
    String? bio,
    String? profilepic,
  )?
  onViewProfile;

  const ChatScreen({
    super.key,
    required this.receiverId,
    required this.receiverName,
    this.isDesktop = false,
    this.sharedMedia,
    this.receiverProfilePic,
    this.receiverIsOnline,
    this.onViewProfile,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _messageController = TextEditingController();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final MessageService _messageService = MessageService();
  int _wallpaperIndex = 0;
  String? _customWallpaperUrl;
  bool _isLoadingWallpaper = true;
  Stream<QuerySnapshot>? _messageStream;
  Stream<DocumentSnapshot>? _receiverStream;
  String? _lastUnreadMarkedId;
  bool _showEmojiPicker = false;
  bool _emojiPickerMounted = false;
  double _lastKeyboardHeight = 0.0;
  Config? _cachedEmojiConfig;
  String? _cachedEmojiConfigKey;
  late final FocusNode _focusNode;
  bool _alwaysShowSend = false;
  bool _hasText = false;
  bool _isChatEmpty = true;
  bool _isSendingFirstMessage = false;
  double _fontSize = 17.0;
  bool _isAttachmentMenuOpen = false;
  late final AnimationController _attachmentPopupController;
  late final Animation<double> _attachmentPopupAnim;
  bool _isUploading = false;
  bool _uploadCancelled = false;
  String? _uploadingFileName;
  String? _uploadingFileSize;
  String? _uploadingFileType;
  double _uploadProgress = 0.0;
  final Map<String, double> _downloadProgress = {};
  final Map<String, String?> _localFilePaths = {};
  final Set<String> _checkingFiles = {};
  Map<String, dynamic>? _replyMessage;

  // ── Search ──────────────────────────────────────────────
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';

  // ── Mute / Block ─────────────────────────────────────────
  bool _isMuted = false;
  bool _isBlocked = false;

  // ── Multi-select ─────────────────────────────────────────
  bool _isSelecting = false;
  final Set<String> _selectedMessageIds = {};
  Offset? _lastMessageTapPosition;
  bool _isDragging = false;

  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  bool _isRecordingPaused = false;
  int _recordingDuration = 0;
  Timer? _recordingTimer;
  String? _recordingPath;

  Future<void> _loadChatPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
      setState(() {
        _alwaysShowSend = prefs.getBool('chat_always_show_send') ?? false;
        _fontSize = prefs.getDouble('chat_font_size') ?? 17.0;
        _isMuted = prefs.getBool('muted_$chatId') ?? false;
      });
      // Load block status from Firestore
      final blockDoc = await _firestore
          .collection('users')
          .doc(_auth.currentUser!.uid)
          .collection('blocked')
          .doc(widget.receiverId)
          .get();
      if (mounted) {
        setState(() {
          _isBlocked = blockDoc.exists;
        });
      }
    } catch (_) {}
  }

  String _formatDateDivider(DateTime date) {
    DateTime now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return 'Today';
    }
    DateTime yesterday = now.subtract(const Duration(days: 1));
    if (date.year == yesterday.year &&
        date.month == yesterday.month &&
        date.day == yesterday.day) {
      return 'Yesterday';
    }
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String getChatId(String uid1, String uid2) {
    if (uid1.compareTo(uid2) > 0) {
      return '${uid1}_$uid2';
    } else {
      return '${uid2}_$uid1';
    }
  }

  void sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isNotEmpty) {
      final wasEmpty = _isChatEmpty;
      if (wasEmpty && mounted) {
        setState(() {
          _isSendingFirstMessage = true;
        });
      }
      _messageController.clear(); // Clear immediately for better UX

      String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
      final replyParams = _getReplyParams();
      _clearReply();

      try {
        // Use MessageService to send message with isRead field
        await _messageService.sendMessage(
          chatId: chatId,
          senderId: _auth.currentUser!.uid,
          receiverId: widget.receiverId,
          text: text,
          replyToId: replyParams['replyToId'],
          replyToText: replyParams['replyToText'],
          replyToSenderId: replyParams['replyToSenderId'],
          replyToType: replyParams['replyToType'],
        );

        // Update contacts
        await _firestore.collection('users').doc(_auth.currentUser!.uid).set({
          'contacts': FieldValue.arrayUnion([widget.receiverId]),
        }, SetOptions(merge: true));

        await _firestore.collection('users').doc(widget.receiverId).set({
          'contacts': FieldValue.arrayUnion([_auth.currentUser!.uid]),
        }, SetOptions(merge: true));
      } catch (e) {
        if (wasEmpty && mounted && _isChatEmpty) {
          setState(() {
            _isSendingFirstMessage = false;
          });
        }
        rethrow;
      }
    }
  }

  // ── Message Long-Press Context Menu ─────────────────────────────────────────
  void _showMessageContextMenu(
    BuildContext context,
    Map<String, dynamic> message,
    String docId,
    bool isMe, {
    Offset? tapPosition,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final String text = message['text']?.toString() ?? '';
    final String type = message['type']?.toString() ?? 'text';
    HapticFeedback.mediumImpact();

    // On Desktop and Web with right-click mouse, open sleek cursor-positioned context menu
    if ((kIsWeb || widget.isDesktop) && tapPosition != null) {
      final overlay =
          Overlay.of(context).context.findRenderObject() as RenderBox?;
      if (overlay != null) {
        final position = RelativeRect.fromRect(
          Rect.fromPoints(tapPosition, tapPosition),
          Offset.zero & overlay.size,
        );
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
              enabled: false,
              height: context.dp(42),
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(8),
                vertical: context.dp(4),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: ['👍', '❤️', '😂', '😮', '😢', '🙏'].map((emoji) {
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        onTap: () async {
                          Navigator.pop(context);
                          await _sendReaction(docId, emoji);
                        },
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(6),
                            vertical: context.dp(4),
                          ),
                          child: Text(
                            emoji,
                            style: TextStyle(
                              fontSize: context.sp(21),
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const PopupMenuDivider(height: 1),
            PopupMenuItem(
              height: 38,
              onTap: () {
                Clipboard.setData(ClipboardData(text: text));
                showCustomSnackBar(
                  context,
                  'Message copied',
                  type: SnackBarType.info,
                  duration: const Duration(seconds: 1),
                );
              },
              child: Row(
                children: [
                  Icon(
                    Icons.copy_rounded,
                    size: 18,
                    color: colorScheme.onSurface,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Copy',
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
                  _replyMessage = {'id': docId, ...message};
                });
                _focusNode.requestFocus();
              },
              child: Row(
                children: [
                  Icon(
                    Icons.reply_rounded,
                    size: 18,
                    color: colorScheme.onSurface,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Reply',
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
                _showForwardSheet(text, type);
              },
              child: Row(
                children: [
                  Icon(
                    Icons.forward_rounded,
                    size: 18,
                    color: colorScheme.onSurface,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Forward',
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
                  _isSelecting = true;
                  _selectedMessageIds.add(docId);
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
            if (isMe) ...<PopupMenuEntry<dynamic>>[
              const PopupMenuDivider(height: 1),
              PopupMenuItem(
                height: 38,
                onTap: () async {
                  await _deleteSingleMessage(docId);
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
                      'Delete',
                      style: TextStyle(color: Color(0xFFE57373), fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
        return;
      }
    }

    Widget buildActionItem(
      BuildContext ctx,
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool isDestructive = false,
    }) {
      final color = isDestructive
          ? const Color(0xFFE57373)
          : colorScheme.onSurface;
      return ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isDestructive
                ? color.withValues(alpha: 0.1)
                : colorScheme.onSurface.withValues(alpha: 0.05),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        onTap: () {
          Navigator.pop(ctx);
          onTap();
        },
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. Floating Reaction Pill
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(10),
                        vertical: context.dp(8),
                      ),
                      decoration: AppColors.modalDecoration(
                        ctx,
                        borderRadius: context.dp(28),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: ['👍', '❤️', '😂', '😮', '😢', '🙏'].map((
                          emoji,
                        ) {
                          return Flexible(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                context.dp(20),
                              ),
                              onTap: () async {
                                Navigator.pop(ctx);
                                await _sendReaction(docId, emoji);
                              },
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(4),
                                  vertical: context.dp(4),
                                ),
                                child: Text(
                                  emoji,
                                  style: TextStyle(
                                    fontSize: context.sp(23),
                                    height: 1.0,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. Core Action Group
                    Container(
                      decoration: AppColors.modalDecoration(
                        ctx,
                        borderRadius: 20,
                      ),
                      child: Column(
                        children: [
                          buildActionItem(ctx, Icons.copy_rounded, 'Copy', () {
                            Clipboard.setData(ClipboardData(text: text));
                            showCustomSnackBar(
                              context,
                              'Message copied',
                              type: SnackBarType.info,
                              duration: const Duration(seconds: 1),
                            );
                          }),
                          buildActionItem(
                            ctx,
                            Icons.reply_rounded,
                            'Reply',
                            () {
                              setState(() {
                                _replyMessage = {'id': docId, ...message};
                              });
                              _focusNode.requestFocus();
                            },
                          ),
                          buildActionItem(
                            ctx,
                            Icons.forward_rounded,
                            'Forward',
                            () {
                              _showForwardSheet(text, type);
                            },
                          ),
                          Divider(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.4,
                            ),
                            height: 1,
                            indent: 56,
                          ),
                          buildActionItem(
                            ctx,
                            Icons.check_circle_outline_rounded,
                            'Select',
                            () {
                              setState(() {
                                _isSelecting = true;
                                _selectedMessageIds.add(docId);
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. Isolated Destructive Action
                    if (isMe)
                      Container(
                        decoration: AppColors.modalDecoration(
                          ctx,
                          borderRadius: 20,
                        ),
                        child: buildActionItem(
                          ctx,
                          Icons.delete_outline_rounded,
                          'Delete',
                          () async {
                            await _deleteSingleMessage(docId);
                          },
                          isDestructive: true,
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
  }

  Future<void> _sendReaction(String docId, String emoji) async {
    final chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
    final uid = _auth.currentUser!.uid;
    await _firestore
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .doc(docId)
        .set({
          'reactions': {uid: emoji},
        }, SetOptions(merge: true));
  }

  Future<void> _deleteSingleMessage(String docId) async {
    final chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
    await _firestore
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .doc(docId)
        .delete();
  }

  void _showForwardSheet(String text, String type) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.6,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          decoration: AppColors.modalDecoration(ctx, borderRadius: 24),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Forward to...',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: _firestore
                      .collection('users')
                      .doc(_auth.currentUser!.uid)
                      .collection('contacts')
                      .snapshots(),
                  builder: (_, snapshot) {
                    // Fallback: load from users contacts array
                    return StreamBuilder<DocumentSnapshot>(
                      stream: _firestore
                          .collection('users')
                          .doc(_auth.currentUser!.uid)
                          .snapshots(),
                      builder: (_, userSnap) {
                        List<String> contactIds = [];
                        if (userSnap.hasData && userSnap.data!.exists) {
                          final data =
                              userSnap.data!.data() as Map<String, dynamic>?;
                          if (data != null && data['contacts'] is List) {
                            contactIds = List<String>.from(data['contacts']);
                          }
                        }
                        if (contactIds.isEmpty) {
                          return Center(
                            child: Text(
                              'No contacts found',
                              style: TextStyle(
                                color: colorScheme.onSurface.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                          );
                        }
                        return ListView.builder(
                          itemCount: contactIds.length,
                          itemBuilder: (_, i) {
                            final cid = contactIds[i];
                            if (cid == _auth.currentUser!.uid) {
                              return const SizedBox.shrink();
                            }
                            return FutureBuilder<DocumentSnapshot>(
                              future: _firestore
                                  .collection('users')
                                  .doc(cid)
                                  .get(),
                              builder: (_, snap) {
                                if (!snap.hasData) {
                                  return const SizedBox.shrink();
                                }
                                final cdata =
                                    snap.data!.data() as Map<String, dynamic>?;
                                final name =
                                    cdata?['name']?.toString() ?? 'Unknown';
                                final pic =
                                    cdata?['profilepic']?.toString() ?? '';
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundImage: pic.isNotEmpty
                                        ? CachedNetworkImageProvider(pic)
                                              as ImageProvider
                                        : null,
                                    child: !(pic.isNotEmpty)
                                        ? const Icon(
                                            Icons.person,
                                            color: Colors.grey,
                                          )
                                        : null,
                                  ),
                                  title: Text(name),
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    final fwdChatId = getChatId(
                                      _auth.currentUser!.uid,
                                      cid,
                                    );
                                    await _messageService.sendMessage(
                                      chatId: fwdChatId,
                                      senderId: _auth.currentUser!.uid,
                                      receiverId: cid,
                                      text: text,
                                      type: type,
                                    );
                                    if (mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text('Forwarded to $name'),
                                          duration: const Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  },
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatLastSeen(Timestamp? timestamp) {
    if (timestamp == null) return 'Offline';
    DateTime date = timestamp.toDate();
    Duration diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Active just now';
    if (diff.inHours < 1) return 'Active ${diff.inMinutes}m';
    if (diff.inDays < 1) return 'Active ${diff.inHours}h';
    if (diff.inDays < 7) return 'Active ${diff.inDays}d';
    return 'Offline';
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    DateTime date = timestamp.toDate();
    return TimeOfDay.fromDateTime(date).format(context);
  }

  Future<void> _deleteAllChat() async {
    String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
    try {
      final snapshot = await _firestore
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .get();

      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      if (mounted) {
        showCustomSnackBar(
          context,
          'All messages deleted',
          type: SnackBarType.info,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      debugPrint('Error deleting all messages: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Error deleting messages'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _showDeleteConfirmation() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppColors.modalSurface(isDark),
          insetPadding: EdgeInsets.symmetric(
            horizontal: context.dp(20),
            vertical: context.dp(24),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(18)),
            side: BorderSide(color: AppColors.modalBorder(isDark)),
          ),
          title: Text(
            'Drop Chat?',
            style: TextStyle(
              fontSize: context.sp(17),
              fontWeight: FontWeight.bold,
            ),
          ),
          content: ConstrainedBox(
            constraints: Responsive.dialogConstraints(context, maxWidth: 360),
            child: Text(
              'Are you sure you want to delete all messages in this chat? This action cannot be undone.',
              style: TextStyle(
                fontSize: context.sp(13.5),
                color: colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _deleteAllChat();
              },
              child: Text(
                'Delete All',
                style: TextStyle(
                  color: colorScheme.error,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ── CLEAR CHAT (local only — keeps the chat, deletes messages) ──────────────
  Future<void> _clearChat() async {
    String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
    try {
      final snapshot = await _firestore
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .get();
      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      if (mounted) {
        showCustomSnackBar(
          context,
          'Chat cleared',
          type: SnackBarType.info,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      if (mounted) _showErrorSnackBar('Error clearing chat');
    }
  }

  void _showClearChatConfirmation() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(18)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          'Clear Chat?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 360),
          child: Text(
            'This will delete all messages in this chat. This action cannot be undone.',
            style: TextStyle(
              fontSize: context.sp(13.5),
              color: colorScheme.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _clearChat();
            },
            child: Text(
              'Clear',
              style: TextStyle(
                color: colorScheme.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── MUTE NOTIFICATIONS ───────────────────────────────────────────────────────
  Future<void> _toggleMute() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
      final newMuted = !_isMuted;
      await prefs.setBool('muted_$chatId', newMuted);
      if (mounted) {
        setState(() => _isMuted = newMuted);
        showCustomSnackBar(
          context,
          newMuted
              ? 'Notifications muted for this chat'
              : 'Notifications unmuted',
          type: SnackBarType.info,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      if (mounted) _showErrorSnackBar('Failed to update mute setting');
    }
  }

  // ── BLOCK USER ───────────────────────────────────────────────────────────────
  Future<void> _toggleBlock() async {
    try {
      final blockRef = _firestore
          .collection('users')
          .doc(_auth.currentUser!.uid)
          .collection('blocked')
          .doc(widget.receiverId);
      if (_isBlocked) {
        await blockRef.delete();
        if (mounted) {
          setState(() => _isBlocked = false);
          showCustomSnackBar(
            context,
            '${widget.receiverName} unblocked',
            type: SnackBarType.success,
            duration: const Duration(seconds: 2),
          );
        }
      } else {
        await blockRef.set({'blockedAt': FieldValue.serverTimestamp()});
        if (mounted) {
          setState(() => _isBlocked = true);
          showCustomSnackBar(
            context,
            '${widget.receiverName} blocked',
            type: SnackBarType.info,
            duration: const Duration(seconds: 2),
          );
        }
      }
    } catch (e) {
      if (mounted) _showErrorSnackBar('Failed to update block status');
    }
  }

  void _showBlockConfirmation() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(18)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          _isBlocked ? 'Unblock User?' : 'Block User?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 360),
          child: Text(
            _isBlocked
                ? 'Unblock ${widget.receiverName}? They will be able to send you messages again.'
                : 'Block ${widget.receiverName}? They will not be able to send you messages.',
            style: TextStyle(
              fontSize: context.sp(13.5),
              color: colorScheme.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _toggleBlock();
            },
            child: Text(
              _isBlocked ? 'Unblock' : 'Block',
              style: TextStyle(
                color: _isBlocked ? colorScheme.primary : colorScheme.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReactionsRow(Map reactions, bool isMe, ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Aggregate: count per emoji
    final Map<String, int> counts = {};
    for (final emoji in reactions.values) {
      counts[emoji.toString()] = (counts[emoji.toString()] ?? 0) + 1;
    }
    return Padding(
      padding: EdgeInsets.only(
        left: isMe ? 0 : context.dp(4),
        right: isMe ? context.dp(4) : 0,
        bottom: context.dp(3),
        top: context.dp(2),
      ),
      child: Wrap(
        spacing: context.dp(4),
        runSpacing: context.dp(3),
        children: counts.entries.map((e) {
          return Container(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(6),
              vertical: context.dp(2),
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard(isDark),
              borderRadius: BorderRadius.circular(context.dp(12)),
              border: Border.all(
                color: AppColors.dividerColor(isDark),
                width: 1.0,
              ),
            ),
            child: Text(
              e.value > 1 ? '${e.key} ${e.value}' : e.key,
              style: TextStyle(
                fontSize: context.sp(12.5),
                height: 1.15,
                color: AppColors.textMain(isDark),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Future<void> _loadWallpaperPreference() async {
    try {
      String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
      final prefs = await SharedPreferences.getInstance();

      final localUrl = prefs.getString('wallpaper_${chatId}_url');
      final localIndex = prefs.getInt('wallpaper_${chatId}_index');

      if (mounted) {
        setState(() {
          _customWallpaperUrl =
              localUrl ?? prefs.getString('global_wallpaper_url');
          _wallpaperIndex =
              localIndex ?? prefs.getInt('global_wallpaper_index') ?? 0;
          _isLoadingWallpaper = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading wallpaper: $e');
      if (mounted) {
        setState(() {
          _isLoadingWallpaper = false;
        });
      }
    }
  }

  Future<void> _saveWallpaperPreference() async {
    try {
      String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
      final prefs = await SharedPreferences.getInstance();

      if (_customWallpaperUrl != null) {
        await prefs.setString('wallpaper_${chatId}_url', _customWallpaperUrl!);
      } else {
        await prefs.remove('wallpaper_${chatId}_url');
      }
      await prefs.setInt('wallpaper_${chatId}_index', _wallpaperIndex);
    } catch (e) {
      debugPrint('Error saving wallpaper: $e');
    }
  }

  String _wallpaperLabel(ChatWallpaper wp) {
    if (wp.type == WallpaperType.theme) return 'Auto';
    final path = (wp.path ?? '').toLowerCase();
    if (path.contains('cuqter_dark')) return 'Cuqter Dark';
    if (path.contains('cuqter_light')) return 'Cuqter Light';
    if (path.contains('dark.png')) return 'Classic Dark';
    if (path.contains('light.png')) return 'Classic Light';
    if (path.contains('1.png')) return 'Minimal';
    return 'Color';
  }

  void _showWallpaperOptions() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final divider = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      isScrollControlled: true,
      builder: (BuildContext sheetCtx) {
        return SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              context.dp(18),
              context.dp(12),
              context.dp(18),
              context.dp(22),
            ),
            decoration: BoxDecoration(
              color: AppColors.modalSurface(isDark),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(context.dp(26)),
              ),
              border: Border.all(
                color: AppColors.modalBorder(isDark),
                width: 1.2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: context.dp(38),
                    height: context.dp(4),
                    margin: EdgeInsets.only(bottom: context.dp(16)),
                    decoration: BoxDecoration(
                      color: divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: context.dp(38),
                      height: context.dp(38),
                      decoration: BoxDecoration(
                        color: elevatedBg,
                        borderRadius: BorderRadius.circular(context.dp(12)),
                        border: Border.all(color: divider),
                      ),
                      child: Center(
                        child: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedImage02,
                          color: fg,
                          size: context.dp(19),
                          strokeWidth: 1.9,
                        ),
                      ),
                    ),
                    SizedBox(width: context.dp(12)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chat Wallpaper',
                            style: TextStyle(
                              fontSize: context.sp(17.5),
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                              color: fg,
                            ),
                          ),
                          Text(
                            'Personalize your chat background',
                            style: TextStyle(
                              fontSize: context.sp(12),
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_customWallpaperUrl != null || _wallpaperIndex != 0)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _wallpaperIndex = 0;
                            _customWallpaperUrl = null;
                          });
                          _saveWallpaperPreference();
                          Navigator.pop(sheetCtx);
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: muted,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: Text(
                          'Reset',
                          style: TextStyle(
                            fontSize: context.sp(12.5),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: context.dp(18)),
                // Pick from gallery action row
                Material(
                  color: fg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(context.dp(16)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      final ImagePicker picker = ImagePicker();
                      final XFile? image = await picker.pickImage(
                        source: ImageSource.gallery,
                      );
                      if (image != null) {
                        setState(() {
                          _customWallpaperUrl = image.path;
                        });
                        _saveWallpaperPreference();
                      }
                    },
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: context.dp(13),
                        horizontal: context.dp(16),
                      ),
                      child: Row(
                        children: [
                          huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedAlbum02,
                            color: inverseFg,
                            size: context.dp(20),
                            strokeWidth: 1.9,
                          ),
                          SizedBox(width: context.dp(12)),
                          Expanded(
                            child: Text(
                              'Pick from Gallery',
                              style: TextStyle(
                                color: inverseFg,
                                fontSize: context.sp(14.5),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedArrowRight01,
                            color: inverseFg.withValues(alpha: 0.72),
                            size: context.dp(18),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(height: context.dp(18)),
                Text(
                  'WALLPAPERS',
                  style: TextStyle(
                    fontSize: context.sp(11),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: muted,
                  ),
                ),
                SizedBox(height: context.dp(10)),
                SizedBox(
                  height: context.dp(146),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: ChatWallpaper.defaultWallpapers.length,
                    separatorBuilder: (_, _) => SizedBox(width: context.dp(10)),
                    itemBuilder: (context, index) {
                      final wp = ChatWallpaper.defaultWallpapers[index];
                      final isSelected =
                          _wallpaperIndex == index &&
                          _customWallpaperUrl == null;
                      final assetPath = wp.type == WallpaperType.theme
                          ? (isDark
                                ? 'assets/Wallpaper/cuqter_dark.jpg'
                                : 'assets/Wallpaper/cuqter_light.jpg')
                          : wp.path;

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _wallpaperIndex = index;
                            _customWallpaperUrl = null;
                          });
                          _saveWallpaperPreference();
                          Navigator.pop(sheetCtx);
                        },
                        child: SizedBox(
                          width: context.dp(82),
                          child: Column(
                            children: [
                              Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOutCubic,
                                  decoration: BoxDecoration(
                                    color: wp.type == WallpaperType.color
                                        ? (wp.color ?? cardBg)
                                        : cardBg,
                                    borderRadius: BorderRadius.circular(
                                      context.dp(16),
                                    ),
                                    border: Border.all(
                                      color: isSelected ? fg : divider,
                                      width: isSelected ? 2.4 : 1.0,
                                    ),
                                    image: assetPath != null
                                        ? DecorationImage(
                                            image: AssetImage(assetPath),
                                            fit: BoxFit.cover,
                                            onError: (_, _) {},
                                          )
                                        : null,
                                  ),
                                  child: isSelected
                                      ? Align(
                                          alignment: Alignment.topRight,
                                          child: Container(
                                            margin: EdgeInsets.all(
                                              context.dp(6),
                                            ),
                                            width: context.dp(22),
                                            height: context.dp(22),
                                            decoration: BoxDecoration(
                                              color: fg,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Center(
                                              child: huge.HugeIcon(
                                                icon: huge
                                                    .HugeIcons
                                                    .strokeRoundedTick02,
                                                color: inverseFg,
                                                size: context.dp(13),
                                                strokeWidth: 2.5,
                                              ),
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                              SizedBox(height: context.dp(6)),
                              Text(
                                _wallpaperLabel(wp),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: context.sp(11),
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isSelected ? fg : muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _startCall(BuildContext context, {required bool isVideo}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CallScreen(
          isVideoCall: isVideo,
          receiverName: widget.receiverName,
          receiverId: widget.receiverId,
          onRoomCreated: (roomId) async {
            // Send a call message
            String chatId = getChatId(
              _auth.currentUser!.uid,
              widget.receiverId,
            );
            await _messageService.sendMessage(
              chatId: chatId,
              senderId: _auth.currentUser!.uid,
              receiverId: widget.receiverId,
              text: roomId,
              type: isVideo ? 'video_call' : 'voice_call',
            );

            // Log call for caller
            await _messageService.logCall(
              currentUserId: _auth.currentUser!.uid,
              peerId: widget.receiverId,
              type: isVideo ? 'video' : 'voice',
              status: 'outgoing',
              roomId: roomId,
            );

            // Log call for receiver
            await _messageService.logCall(
              currentUserId: widget.receiverId,
              peerId: _auth.currentUser!.uid,
              type: isVideo ? 'video' : 'voice',
              status: 'incoming',
              roomId: roomId,
            );
          },
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    NotificationService.activeChatUserId = widget.receiverId;
    _messageController.addListener(() {
      final hasText = _messageController.text.trim().isNotEmpty;
      if (_hasText != hasText && mounted) {
        setState(() {
          _hasText = hasText;
        });
      }
    });
    _attachmentPopupController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 190),
    );
    _attachmentPopupAnim = CurvedAnimation(
      parent: _attachmentPopupController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _focusNode = FocusNode(
      onKeyEvent: (node, event) {
        if (!(kIsWeb || widget.isDesktop)) {
          return KeyEventResult.ignored;
        }
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
          final isModifierPressed =
              HardwareKeyboard.instance.isShiftPressed ||
              HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isAltPressed ||
              HardwareKeyboard.instance.isMetaPressed;
          final isComposing =
              _messageController.value.composing.isValid &&
              !_messageController.value.composing.isCollapsed;
          if (!isModifierPressed && !isComposing) {
            if (_messageController.text.trim().isNotEmpty) {
              sendMessage();
            }
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
    );
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        _setAttachmentMenuOpen(false);
        if (_showEmojiPicker) {
          setState(() {
            _showEmojiPicker = false;
          });
        }
      }
    });
    String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
    _messageStream = _firestore
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('timestamp', descending: true)
        .snapshots();
    _receiverStream = _firestore
        .collection('users')
        .doc(widget.receiverId)
        .snapshots();

    // Mark all unread messages as read when opening the chat
    _messageService.markAllMessagesAsRead(chatId, _auth.currentUser!.uid);
    // Load saved wallpaper preference
    _loadWallpaperPreference();
    _loadChatPreferences();
    if (widget.sharedMedia != null && widget.sharedMedia!.isNotEmpty) {
      _processSharedMedia(widget.sharedMedia!);
    }
  }

  Future<void> _processSharedMedia(List<SharedMediaFile> mediaFiles) async {
    for (var media in mediaFiles) {
      File file = File(media.path);
      String type = 'document';
      if (media.type == SharedMediaType.image) {
        type = 'image';
      } else if (media.type == SharedMediaType.video) {
        type = 'video';
      } else if (media.type == SharedMediaType.file) {
        type = 'document';
      }

      await _uploadFileAndSendMessage(file, type);
    }
  }

  Future<void> _uploadFileAndSendMessage(File file, String type) async {
    if (_isUploading) return;

    try {
      final bytes = await file.readAsBytes();
      final fileName = file.path.split('/').last;

      setState(() {
        _isUploading = true;
        _uploadCancelled = false;
        _uploadingFileName = fileName;
        _uploadingFileSize = _formatFileSize(bytes.length);
        _uploadingFileType = type;
        _uploadProgress = 0.0;
      });

      String folderPath = 'cuqter_media/Document';
      if (type == 'image') {
        folderPath = 'cuqter_media/Photo';
      } else if (type == 'video') {
        folderPath = 'cuqter_media/Video';
      } else if (type == 'audio') {
        folderPath = 'cuqter_media/Audio';
      }

      final uploadResult = await CloudinaryService.uploadFile(
        fileBytes: kIsWeb ? bytes : null,
        filePath: kIsWeb ? null : file.path,
        fileName: fileName,
        folderPath: folderPath,
        resourceType: type,
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _uploadProgress = progress;
            });
          }
        },
      );

      if (_uploadCancelled) return;

      if (uploadResult != null && uploadResult['url'] != null) {
        String finalUrl = uploadResult['url']!;
        if (type == 'image') {
          finalUrl = finalUrl.replaceFirst(
            '/upload/',
            '/upload/q_auto,f_auto/',
          );
        }

        if (!_uploadCancelled) {
          String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
          final replyParams = _getReplyParams();
          _clearReply();
          await _messageService.sendMessage(
            chatId: chatId,
            senderId: _auth.currentUser!.uid,
            receiverId: widget.receiverId,
            text: '$finalUrl|${_formatFileSize(bytes.length)}',
            type: type,
            replyToId: replyParams['replyToId'],
            replyToText: replyParams['replyToText'],
            replyToSenderId: replyParams['replyToSenderId'],
            replyToType: replyParams['replyToType'],
          );
        }
      }
    } catch (e) {
      if (mounted) _showErrorSnackBar('Failed to send shared media');
    } finally {
      if (mounted && !_uploadCancelled) {
        setState(() {
          _isUploading = false;
          _uploadingFileName = null;
          _uploadingFileSize = null;
          _uploadingFileType = null;
          _uploadProgress = 0.0;
        });
      }
    }
  }

  Future<void> _startRecording() async {
    try {
      if (await _audioRecorder.hasPermission()) {
        String? path;
        if (!kIsWeb) {
          final directory = await getApplicationDocumentsDirectory();
          path =
              '${directory.path}/voice_message_${DateTime.now().millisecondsSinceEpoch}.m4a';
        }
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: path ?? '',
        );
        setState(() {
          _isRecording = true;
          _isRecordingPaused = false;
          _recordingDuration = 0;
          _recordingPath = path;
        });
        _recordingTimer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
          setState(() {
            _recordingDuration++;
          });
        });
      } else {
        if (mounted) {
          showCustomSnackBar(
            context,
            'Microphone permission denied.',
            type: SnackBarType.error,
          );
        }
      }
    } catch (e) {
      debugPrint('Error starting record: $e');
    }
  }

  Future<void> _pauseRecording() async {
    await _audioRecorder.pause();
    _recordingTimer?.cancel();
    setState(() {
      _isRecordingPaused = true;
    });
  }

  Future<void> _resumeRecording() async {
    await _audioRecorder.resume();
    setState(() {
      _isRecordingPaused = false;
    });
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      setState(() {
        _recordingDuration++;
      });
    });
  }

  Future<void> _cancelRecording() async {
    await _audioRecorder.stop();
    _recordingTimer?.cancel();
    if (_recordingPath != null && !kIsWeb) {
      final file = File(_recordingPath!);
      if (await file.exists()) {
        await file.delete();
      }
    }
    setState(() {
      _isRecording = false;
      _isRecordingPaused = false;
      _recordingDuration = 0;
      _recordingPath = null;
    });
  }

  Future<void> _stopAndSendRecording() async {
    final path = await _audioRecorder.stop();
    _recordingTimer?.cancel();
    setState(() {
      _isRecording = false;
      _isRecordingPaused = false;
      _recordingDuration = 0;
    });
    if (path != null) {
      await _sendRecordedAudio(path);
    }
  }

  Future<void> _sendRecordedAudio(String path) async {
    if (_isUploading) return;
    _setAttachmentMenuOpen(false);

    try {
      Uint8List fileBytes;
      if (kIsWeb) {
        final response = await http.get(Uri.parse(path));
        fileBytes = response.bodyBytes;
      } else {
        File file = File(path);
        fileBytes = await file.readAsBytes();
      }

      setState(() {
        _isUploading = true;
        _uploadCancelled = false;
        _uploadingFileName = 'Voice Message';
        _uploadingFileSize = _formatFileSize(fileBytes.length);
        _uploadingFileType = 'audio';
        _uploadProgress = 0.0;
      });

      String fileName =
          '${DateTime.now().millisecondsSinceEpoch}_voice_message.m4a';

      String? localPath;
      if (!kIsWeb) {
        localPath = await LocalStorageService.saveFileLocally(
          fileName,
          fileBytes,
          'audio',
        );
      }

      final uploadResult = await CloudinaryService.uploadFile(
        fileBytes: kIsWeb ? fileBytes : (localPath == null ? fileBytes : null),
        filePath: kIsWeb ? null : (localPath ?? path),
        folderPath: 'cuqter_media/Audio',
        fileName: fileName,
        resourceType: 'video',
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _uploadProgress = progress;
            });
          }
        },
      );

      if (_uploadCancelled) return;

      if (uploadResult != null && uploadResult['url'] != null) {
        final String fileUrl = uploadResult['url']!;
        if (localPath != null) {
          _localFilePaths[fileUrl] = localPath;
        }
        String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
        final replyParams = _getReplyParams();
        _clearReply();
        await _messageService.sendMessage(
          chatId: chatId,
          senderId: _auth.currentUser!.uid,
          receiverId: widget.receiverId,
          text: '$fileUrl|${_formatFileSize(fileBytes.length)}',
          type: 'audio',
          replyToId: replyParams['replyToId'],
          replyToText: replyParams['replyToText'],
          replyToSenderId: replyParams['replyToSenderId'],
          replyToType: replyParams['replyToType'],
        );
      } else {
        if (mounted) {
          showCustomSnackBar(
            context,
            'Failed to send voice message.',
            type: SnackBarType.error,
          );
        }
      }
    } catch (e) {
      debugPrint('Error sending voice message: $e');
      if (mounted) {
        showCustomSnackBar(
          context,
          'Failed to send voice message.',
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  String _formatRecordingDuration(int seconds) {
    int m = seconds ~/ 60;
    int s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _setAttachmentMenuOpen(bool open) {
    if (_isAttachmentMenuOpen == open) return;
    setState(() {
      _isAttachmentMenuOpen = open;
    });
    if (open) {
      _attachmentPopupController.forward();
    } else {
      _attachmentPopupController.reverse();
    }
  }

  @override
  void dispose() {
    if (NotificationService.activeChatUserId == widget.receiverId) {
      NotificationService.activeChatUserId = null;
    }
    _attachmentPopupController.dispose();
    _audioRecorder.dispose();
    _recordingTimer?.cancel();
    _messageController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: _isSearching
            ? ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard(isDark),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.dividerColor(isDark),
                      width: 1,
                    ),
                  ),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (context, value, _) {
                      final searchForeground = AppColors.textMain(isDark);
                      return TextField(
                        controller: _searchController,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(color: searchForeground, fontSize: 16),
                        cursorColor: searchForeground,
                        textAlignVertical: TextAlignVertical.center,
                        decoration: InputDecoration(
                          hintText: 'Search messages...',
                          hintStyle: TextStyle(
                            color: searchForeground.withValues(alpha: 0.65),
                            fontSize: 16,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: searchForeground.withValues(alpha: 0.7),
                          ),
                          suffixIcon: value.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear search',
                                  icon: Icon(
                                    Icons.clear_rounded,
                                    size: 18,
                                    color: searchForeground.withValues(
                                      alpha: 0.8,
                                    ),
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        onChanged: (val) => setState(
                          () => _searchQuery = val.trim().toLowerCase(),
                        ),
                      );
                    },
                  ),
                ),
              )
            : StreamBuilder<DocumentSnapshot>(
                stream: _receiverStream,
                builder: (context, snapshot) {
                  String status = (widget.receiverIsOnline ?? false)
                      ? 'Active Now'
                      : 'Offline';
                  Map<String, dynamic>? data;
                  if (snapshot.hasData && snapshot.data!.exists) {
                    data = snapshot.data!.data() as Map<String, dynamic>?;
                    if (data != null) {
                      if (data['isOnline'] == true) {
                        status = 'Active Now';
                      } else {
                        status = _formatLastSeen(
                          data['lastSeen'] as Timestamp?,
                        );
                      }
                    }
                  }
                  return GestureDetector(
                    onTap: () {
                      if (widget.onViewProfile != null) {
                        widget.onViewProfile!(
                          widget.receiverId,
                          widget.receiverName,
                          data?['username']?.toString(),
                          data?['bio']?.toString(),
                          data?['profilepic']?.toString() ??
                              widget.receiverProfilePic,
                        );
                        return;
                      }
                      if (widget.isDesktop) {
                        showDialog(
                          context: context,
                          builder: (context) => Dialog(
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: ConstrainedBox(
                              constraints: Responsive.dialogConstraints(
                                context,
                                maxWidth: 420,
                                maxHeightFraction: 0.85,
                              ),
                              child: UserProfilePage(
                                userId: widget.receiverId,
                                name: widget.receiverName,
                                username: data?['username']?.toString() ?? '',
                                bio: data?['bio']?.toString() ?? '',
                                profilepic:
                                    data?['profilepic']?.toString() ??
                                    widget.receiverProfilePic ??
                                    '',
                                onOpenChat: () => Navigator.pop(context),
                              ),
                            ),
                          ),
                        );
                      } else {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => UserProfilePage(
                              userId: widget.receiverId,
                              name: widget.receiverName,
                              username: data?['username']?.toString() ?? '',
                              bio: data?['bio']?.toString() ?? '',
                              profilepic:
                                  data?['profilepic']?.toString() ??
                                  widget.receiverProfilePic ??
                                  '',
                              onOpenChat: () => Navigator.pop(context),
                            ),
                          ),
                        );
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            final pic =
                                data?['profilepic']?.toString() ??
                                widget.receiverProfilePic ??
                                '';
                            if (widget.onViewProfile != null) {
                              widget.onViewProfile!(
                                widget.receiverId,
                                widget.receiverName,
                                data?['username']?.toString(),
                                data?['bio']?.toString(),
                                pic,
                              );
                              return;
                            }
                            if (pic.isNotEmpty) {
                              if (widget.isDesktop) {
                                showDialog(
                                  context: context,
                                  builder: (context) => Dialog(
                                    clipBehavior: Clip.antiAlias,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(24),
                                    ),
                                    child: ConstrainedBox(
                                      constraints: Responsive.dialogConstraints(
                                        context,
                                        maxWidth: 420,
                                        maxHeightFraction: 0.85,
                                      ),
                                      child: FullScreenProfilePicPage(
                                        imageUrl: pic,
                                        heroTag:
                                            'profile_pic_hero_${widget.receiverId}',
                                      ),
                                    ),
                                  ),
                                );
                              } else {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => FullScreenProfilePicPage(
                                      imageUrl: pic,
                                      heroTag:
                                          'profile_pic_hero_${widget.receiverId}',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          child: Stack(
                            children: [
                              Hero(
                                tag: 'profile_pic_hero_${widget.receiverId}',
                                child: CircleAvatar(
                                  radius: context.dp(18),
                                  backgroundColor: colorScheme.primaryContainer,
                                  backgroundImage:
                                      (data != null &&
                                          data['profilepic'] != null &&
                                          data['profilepic']
                                              .toString()
                                              .isNotEmpty)
                                      ? (data['profilepic']
                                                .toString()
                                                .startsWith('http')
                                            ? ResizeImage(
                                                CachedNetworkImageProvider(
                                                  data['profilepic'].toString(),
                                                ),
                                                width: 160,
                                                height: 160,
                                              )
                                            : AssetImage(
                                                    data['profilepic']
                                                        .toString(),
                                                  )
                                                  as ImageProvider)
                                      : (widget.receiverProfilePic != null &&
                                            widget
                                                .receiverProfilePic!
                                                .isNotEmpty)
                                      ? (widget.receiverProfilePic!.startsWith(
                                              'http',
                                            )
                                            ? ResizeImage(
                                                CachedNetworkImageProvider(
                                                  widget.receiverProfilePic!,
                                                ),
                                                width: 160,
                                                height: 160,
                                              )
                                            : AssetImage(
                                                    widget.receiverProfilePic!,
                                                  )
                                                  as ImageProvider)
                                      : null,
                                  child:
                                      !((data != null &&
                                          data['profilepic'] != null &&
                                          data['profilepic']
                                              .toString()
                                              .isNotEmpty))
                                      ? const Icon(
                                          Icons.person,
                                          color: Colors.grey,
                                        )
                                      : null,
                                ),
                              ),
                              if (data != null
                                  ? data['isOnline'] == true
                                  : (widget.receiverIsOnline == true))
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: Colors.green,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: colorScheme.primary,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(width: context.dp(8)),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.receiverName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: context.sp(16),
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMain(isDark),
                                ),
                              ),
                              Text(
                                status,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: context.sp(11.5),
                                  color: status == 'Active Now'
                                      ? AppColors.onlineSuccess
                                      : AppColors.textMuted(isDark),
                                  fontWeight: status == 'Active Now'
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
        backgroundColor: AppColors.surfaceCard(isDark),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: AppColors.dividerColor(isDark),
          ),
        ),
        iconTheme: IconThemeData(color: AppColors.textMain(isDark)),
        leading: _isSearching
            ? IconButton(
                tooltip: 'Exit search',
                icon: huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                  color: AppColors.textMain(isDark),
                  size: context.dp(22),
                  strokeWidth: 1.9,
                ),
                onPressed: () => setState(() {
                  _isSearching = false;
                  _searchQuery = '';
                  _searchController.clear();
                }),
              )
            : (widget.isDesktop
                  ? null
                  : IconButton(
                      icon: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                        color: AppColors.textMain(isDark),
                        size: context.dp(22),
                        strokeWidth: 1.9,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    )),
        actions: [
          if (_isSearching) ...[
            IconButton(
              icon: Icon(
                Icons.close_rounded,
                color: AppColors.textMain(isDark),
              ),
              tooltip: 'Cancel Search',
              onPressed: () => setState(() {
                _isSearching = false;
                _searchQuery = '';
                _searchController.clear();
              }),
            ),
          ] else ...[
            IconButton(
              icon: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedCall,
                color: AppColors.textMain(isDark),
                size: 22,
              ),
              tooltip: 'Voice Call',
              onPressed: () => _startCall(context, isVideo: false),
            ),
            IconButton(
              icon: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedVideo01,
                color: AppColors.textMain(isDark),
                size: 22,
              ),
              tooltip: 'Video Call',
              onPressed: () => _startCall(context, isVideo: true),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'search':
                    setState(() {
                      _isSearching = true;
                      _searchQuery = '';
                      _searchController.clear();
                    });
                    break;
                  case 'wallpaper':
                    _showWallpaperOptions();
                    break;
                  case 'mute':
                    _toggleMute();
                    break;
                  case 'block':
                    _showBlockConfirmation();
                    break;
                  case 'clearChat':
                    _showClearChatConfirmation();
                    break;
                  case 'deleteAll':
                    _showDeleteConfirmation();
                    break;
                }
              },
              color: AppColors.modalSurface(isDark),
              elevation: 12,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: AppColors.modalBorder(isDark),
                  width: 1.25,
                ),
              ),
              itemBuilder: (BuildContext context) => [
                // ── Search Messages
                PopupMenuItem<String>(
                  value: 'search',
                  child: Row(
                    children: [
                      huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedSearch01,
                        color: colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Search',
                        style: TextStyle(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                // ── Change Wallpaper
                PopupMenuItem<String>(
                  value: 'wallpaper',
                  child: Row(
                    children: [
                      huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedImage01,
                        color: colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Wallpaper',
                        style: TextStyle(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                // ── Mute Notifications
                PopupMenuItem<String>(
                  value: 'mute',
                  child: Row(
                    children: [
                      Icon(
                        _isMuted
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_off_rounded,
                        color: _isMuted
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        _isMuted
                            ? 'Unmute Notifications'
                            : 'Mute Notifications',
                        style: TextStyle(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                // ── Block User
                PopupMenuItem<String>(
                  value: 'block',
                  child: Row(
                    children: [
                      Icon(
                        _isBlocked
                            ? Icons.lock_open_rounded
                            : Icons.block_rounded,
                        color: _isBlocked ? Colors.green : Colors.orange,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        _isBlocked ? 'Unblock' : 'Block',
                        style: TextStyle(
                          color: _isBlocked ? Colors.green : Colors.orange,
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                // ── Clear Chat
                PopupMenuItem<String>(
                  value: 'clearChat',
                  child: Row(
                    children: [
                      const Icon(
                        Icons.cleaning_services_rounded,
                        color: Colors.orange,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Clear Chat',
                        style: TextStyle(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                // ── Drop Chat (delete all)
                PopupMenuItem<String>(
                  value: 'deleteAll',
                  child: Row(
                    children: [
                      huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedDelete01,
                        color: colorScheme.error,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Drop Chat',
                        style: TextStyle(
                          color: colorScheme.error,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              icon: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedMore03,
                color: AppColors.textMain(isDark),
                size: 22,
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: _isSelecting
          ? SafeArea(
              child: Container(
                color: Theme.of(context).colorScheme.surface,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      tooltip: 'Cancel Selection',
                      onPressed: () => setState(() {
                        _isSelecting = false;
                        _selectedMessageIds.clear();
                      }),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${_selectedMessageIds.length} selected',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded),
                      tooltip: 'Copy',
                      onPressed: _selectedMessageIds.isEmpty
                          ? null
                          : () {
                              // Copy first selected message text (simplistic)
                              showCustomSnackBar(
                                context,
                                'Copied selected message(s)',
                                type: SnackBarType.info,
                                duration: const Duration(seconds: 1),
                              );
                              setState(() {
                                _isSelecting = false;
                                _selectedMessageIds.clear();
                              });
                            },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      tooltip: 'Delete Selected',
                      color: Theme.of(context).colorScheme.error,
                      onPressed: _selectedMessageIds.isEmpty
                          ? null
                          : () async {
                              final ids = Set<String>.from(_selectedMessageIds);
                              setState(() {
                                _isSelecting = false;
                                _selectedMessageIds.clear();
                              });
                              final chatId = getChatId(
                                _auth.currentUser!.uid,
                                widget.receiverId,
                              );
                              final batch = _firestore.batch();
                              for (final id in ids) {
                                batch.delete(
                                  _firestore
                                      .collection('chats')
                                      .doc(chatId)
                                      .collection('messages')
                                      .doc(id),
                                );
                              }
                              await batch.commit();
                            },
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: _isLoadingWallpaper
          ? const Center(child: CircularProgressIndicator())
          : DropTarget(
              onDragEntered: (detail) {
                setState(() {
                  _isDragging = true;
                });
              },
              onDragExited: (detail) {
                setState(() {
                  _isDragging = false;
                });
              },
              onDragDone: (detail) {
                setState(() {
                  _isDragging = false;
                });
                _handleDroppedFiles(detail.files);
              },
              child: PopScope(
                canPop: !_showEmojiPicker && !_isAttachmentMenuOpen,
                onPopInvokedWithResult: (bool didPop, dynamic result) {
                  if (didPop) return;
                  if (_isAttachmentMenuOpen || _showEmojiPicker) {
                    _setAttachmentMenuOpen(false);
                    if (_showEmojiPicker) {
                      setState(() {
                        _showEmojiPicker = false;
                      });
                    }
                  }
                },
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: _customWallpaperUrl != null
                          ? (kIsWeb
                                ? Image.network(
                                    _customWallpaperUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => ColoredBox(
                                      color: AppColors.primaryBg(isDark),
                                    ),
                                  )
                                : Image.file(
                                    File(_customWallpaperUrl!),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => ColoredBox(
                                      color: AppColors.primaryBg(isDark),
                                    ),
                                  ))
                          : (() {
                              int index = _wallpaperIndex;
                              if (index < 0 ||
                                  index >=
                                      ChatWallpaper.defaultWallpapers.length) {
                                index = 0;
                              }
                              final wp = ChatWallpaper.defaultWallpapers[index];
                              if (wp.type == WallpaperType.theme) {
                                return Image.asset(
                                  isDark
                                      ? 'assets/Wallpaper/cuqter_dark.jpg'
                                      : 'assets/Wallpaper/cuqter_light.jpg',
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => ColoredBox(
                                    color: AppColors.primaryBg(isDark),
                                  ),
                                );
                              }
                              if (wp.type == WallpaperType.asset &&
                                  wp.path != null) {
                                return Image.asset(
                                  wp.path!,
                                  fit: wp.fit,
                                  errorBuilder: (_, _, _) => ColoredBox(
                                    color: AppColors.primaryBg(isDark),
                                  ),
                                );
                              }
                              return ColoredBox(
                                color:
                                    wp.type == WallpaperType.color &&
                                        wp.color != null
                                    ? wp.color!
                                    : AppColors.primaryBg(isDark),
                              );
                            })(),
                    ),
                    Column(
                      children: [
                        if (_isUploading)
                          LinearProgressIndicator(
                            value: _uploadProgress > 0 ? _uploadProgress : null,
                            minHeight: 2.5,
                            backgroundColor: AppColors.elevatedSurface(isDark),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              AppColors.textMain(isDark),
                            ),
                          ),
                        Expanded(
                          child: Stack(
                            children: [
                              StreamBuilder<QuerySnapshot>(
                                stream: _messageStream,
                                builder: (context, snapshot) {
                                  return AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 350),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                          opacity: animation,
                                          child: ScaleTransition(
                                            scale: Tween<double>(
                                              begin: 0.96,
                                              end: 1.0,
                                            ).animate(animation),
                                            child: child,
                                          ),
                                        ),
                                    child: Builder(
                                      key: ValueKey(
                                        snapshot.connectionState ==
                                                ConnectionState.waiting
                                            ? 'loading'
                                            : (!snapshot.hasData ||
                                                      snapshot
                                                          .data!
                                                          .docs
                                                          .isEmpty
                                                  ? 'empty'
                                                  : 'messages'),
                                      ),
                                      builder: (context) {
                                        if (snapshot.connectionState ==
                                            ConnectionState.waiting) {
                                          return const Center(
                                            child: CircularProgressIndicator(),
                                          );
                                        }

                                        final isEmpty =
                                            !snapshot.hasData ||
                                            snapshot.data!.docs.isEmpty;
                                        _isChatEmpty = isEmpty;
                                        if (!isEmpty) {
                                          _isSendingFirstMessage = false;
                                        }

                                        if (isEmpty) {
                                          return RobotBoyEmptyChatState(
                                            isTyping: _hasText,
                                            isSending: _isSendingFirstMessage,
                                            onPromptTap: () =>
                                                _focusNode.requestFocus(),
                                          );
                                        }

                                        var allMessages = snapshot.data!.docs;
                                        // Apply search filter (skip raw media URLs so searches match actual message content)
                                        var messages = _searchQuery.isEmpty
                                            ? allMessages
                                            : allMessages.where((doc) {
                                                final data =
                                                    doc.data()
                                                        as Map<String, dynamic>;
                                                final type =
                                                    (data['type'] ?? 'text')
                                                        .toString();
                                                final rawText =
                                                    (data['text'] ?? '')
                                                        .toString();
                                                if (type == 'text') {
                                                  return rawText
                                                      .toLowerCase()
                                                      .contains(_searchQuery);
                                                }
                                                if (type == 'document') {
                                                  final parts = rawText.split(
                                                    '|',
                                                  );
                                                  final nonUrlParts = parts
                                                      .where(
                                                        (p) => !p
                                                            .trim()
                                                            .startsWith('http'),
                                                      )
                                                      .join(' ')
                                                      .toLowerCase();
                                                  return nonUrlParts.contains(
                                                    _searchQuery,
                                                  );
                                                }
                                                return false;
                                              }).toList();

                                        // Mark received messages as read only when a new unread message arrives
                                        String? newestUnreadId;
                                        for (var messageDoc in allMessages) {
                                          var message =
                                              messageDoc.data()
                                                  as Map<String, dynamic>;
                                          bool isReceived =
                                              message['senderId'] !=
                                              _auth.currentUser!.uid;
                                          bool isRead =
                                              message['isRead'] ?? false;

                                          if (isReceived && !isRead) {
                                            newestUnreadId = messageDoc.id;
                                            break;
                                          }
                                        }
                                        if (newestUnreadId != null &&
                                            newestUnreadId !=
                                                _lastUnreadMarkedId) {
                                          _lastUnreadMarkedId = newestUnreadId;
                                          WidgetsBinding.instance
                                              .addPostFrameCallback((_) {
                                                if (mounted) {
                                                  _messageService
                                                      .markAllMessagesAsRead(
                                                        chatId,
                                                        _auth.currentUser!.uid,
                                                      );
                                                }
                                              });
                                        }

                                        if (_searchQuery.isNotEmpty &&
                                            messages.isEmpty) {
                                          return Center(
                                            child: Padding(
                                              padding: const EdgeInsets.all(24),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.search_off_rounded,
                                                    size: 40,
                                                    color: colorScheme
                                                        .onSurfaceVariant
                                                        .withValues(alpha: 0.6),
                                                  ),
                                                  const SizedBox(height: 12),
                                                  Text(
                                                    'No messages match "$_searchQuery"',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(
                                                      fontSize: 15,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 10),
                                                  TextButton(
                                                    onPressed: () {
                                                      _searchController.clear();
                                                      setState(
                                                        () => _searchQuery = '',
                                                      );
                                                    },
                                                    child: const Text(
                                                      'Clear search',
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        }

                                        return LayoutBuilder(
                                          builder: (context, constraints) {
                                            return RawScrollbar(
                                              controller: _scrollController,
                                              thumbColor: colorScheme
                                                  .onSurfaceVariant
                                                  .withValues(alpha: 0.3),
                                              thickness: 3.0,
                                              radius: const Radius.circular(4),
                                              child: ListView.builder(
                                                controller: _scrollController,
                                                scrollCacheExtent:
                                                    const ScrollCacheExtent.pixels(
                                                      600,
                                                    ),
                                                padding: EdgeInsets.only(
                                                  top: 12,
                                                  bottom:
                                                      (_replyMessage != null
                                                          ? 136
                                                          : 82) +
                                                      (_showEmojiPicker
                                                          ? 0
                                                          : MediaQuery.paddingOf(
                                                              context,
                                                            ).bottom),
                                                ),
                                                physics:
                                                    kIsWeb || widget.isDesktop
                                                    ? const ClampingScrollPhysics(
                                                        parent:
                                                            RangeMaintainingScrollPhysics(),
                                                      )
                                                    : const BouncingScrollPhysics(
                                                        parent:
                                                            AlwaysScrollableScrollPhysics(),
                                                      ),
                                                reverse: true,
                                                itemCount: _isUploading
                                                    ? messages.length + 1
                                                    : messages.length,
                                                itemBuilder: (context, index) {
                                                  if (_isUploading &&
                                                      index == 0) {
                                                    return Align(
                                                      alignment:
                                                          Alignment.centerRight,
                                                      child: Container(
                                                        margin:
                                                            const EdgeInsets.symmetric(
                                                              vertical: 4,
                                                              horizontal: 12,
                                                            ),
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              vertical: 8,
                                                              horizontal: 16,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: colorScheme
                                                              .primaryContainer
                                                              .withValues(
                                                                alpha: 0.85,
                                                              ),
                                                          borderRadius: const BorderRadius.only(
                                                            topLeft:
                                                                Radius.circular(
                                                                  20,
                                                                ),
                                                            topRight:
                                                                Radius.circular(
                                                                  20,
                                                                ),
                                                            bottomLeft:
                                                                Radius.circular(
                                                                  20,
                                                                ),
                                                            bottomRight:
                                                                Radius.circular(
                                                                  4,
                                                                ),
                                                          ),
                                                        ),
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Icon(
                                                                  _getUploadIcon(
                                                                    _uploadingFileType,
                                                                  ),
                                                                  size: 20,
                                                                  color: colorScheme
                                                                      .onPrimaryContainer,
                                                                ),
                                                                const SizedBox(
                                                                  width: 8,
                                                                ),
                                                                Container(
                                                                  constraints:
                                                                      const BoxConstraints(
                                                                        maxWidth:
                                                                            180,
                                                                      ),
                                                                  child: Text(
                                                                    _uploadingFileName ??
                                                                        'Uploading...',
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: TextStyle(
                                                                      fontSize:
                                                                          13,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold,
                                                                      color: colorScheme
                                                                          .onPrimaryContainer,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                            const SizedBox(
                                                              height: 6,
                                                            ),
                                                            Row(
                                                              mainAxisSize:
                                                                  MainAxisSize
                                                                      .min,
                                                              children: [
                                                                Text(
                                                                  _uploadingFileSize !=
                                                                              null &&
                                                                          _uploadingFileSize!
                                                                              .isNotEmpty
                                                                      ? '$_uploadingFileSize • ${(_uploadProgress * 100).toInt()}%'
                                                                      : '${(_uploadProgress * 100).toInt()}%',
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    color: colorScheme
                                                                        .onPrimaryContainer
                                                                        .withValues(
                                                                          alpha:
                                                                              0.7,
                                                                        ),
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 12,
                                                                ),
                                                                SizedBox(
                                                                  width: 18,
                                                                  height: 18,
                                                                  child: CircularProgressIndicator(
                                                                    value:
                                                                        _uploadProgress,
                                                                    strokeWidth:
                                                                        2.0,
                                                                    valueColor:
                                                                        AlwaysStoppedAnimation<
                                                                          Color
                                                                        >(
                                                                          colorScheme
                                                                              .onPrimaryContainer,
                                                                        ),
                                                                    backgroundColor: colorScheme
                                                                        .onPrimaryContainer
                                                                        .withValues(
                                                                          alpha:
                                                                              0.2,
                                                                        ),
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 12,
                                                                ),
                                                                GestureDetector(
                                                                  onTap: () {
                                                                    setState(() {
                                                                      _uploadCancelled =
                                                                          true;
                                                                      _isUploading =
                                                                          false;
                                                                    });
                                                                    showCustomSnackBar(
                                                                      context,
                                                                      'Upload cancelled',
                                                                      type: SnackBarType
                                                                          .info,
                                                                      duration: const Duration(
                                                                        seconds:
                                                                            2,
                                                                      ),
                                                                    );
                                                                  },
                                                                  child: Container(
                                                                    padding:
                                                                        const EdgeInsets.all(
                                                                          4,
                                                                        ),
                                                                    decoration: BoxDecoration(
                                                                      color: colorScheme
                                                                          .onPrimaryContainer
                                                                          .withValues(
                                                                            alpha:
                                                                                0.15,
                                                                          ),
                                                                      shape: BoxShape
                                                                          .circle,
                                                                    ),
                                                                    child: Icon(
                                                                      Icons
                                                                          .close_rounded,
                                                                      size: 12,
                                                                      color: colorScheme
                                                                          .onPrimaryContainer,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    );
                                                  }

                                                  final int msgIndex =
                                                      _isUploading
                                                      ? index - 1
                                                      : index;
                                                  var message =
                                                      messages[msgIndex].data()
                                                          as Map<
                                                            String,
                                                            dynamic
                                                          >;
                                                  String docId =
                                                      messages[msgIndex].id;
                                                  bool isMe =
                                                      message['senderId'] ==
                                                      _auth.currentUser!.uid;
                                                  bool isRead =
                                                      message['isRead'] ??
                                                      false;
                                                  String timeText = _formatTime(
                                                    message['timestamp']
                                                        as Timestamp?,
                                                  );

                                                  bool showDivider = false;
                                                  DateTime? currentDt =
                                                      (message['timestamp']
                                                              as Timestamp?)
                                                          ?.toDate();

                                                  if (msgIndex ==
                                                      messages.length - 1) {
                                                    showDivider = true;
                                                  } else {
                                                    var olderMsg =
                                                        messages[msgIndex + 1]
                                                                .data()
                                                            as Map<
                                                              String,
                                                              dynamic
                                                            >;
                                                    DateTime? olderDt =
                                                        (olderMsg['timestamp']
                                                                as Timestamp?)
                                                            ?.toDate();
                                                    if (currentDt != null &&
                                                        olderDt != null) {
                                                      if (currentDt.year !=
                                                              olderDt.year ||
                                                          currentDt.month !=
                                                              olderDt.month ||
                                                          currentDt.day !=
                                                              olderDt.day) {
                                                        showDivider = true;
                                                      }
                                                    } else if (currentDt !=
                                                            null &&
                                                        olderDt == null) {
                                                      showDivider = true;
                                                    }
                                                  }

                                                  Widget
                                                  messageWidget = SwipeToReply(
                                                    onReply: () {
                                                      if (_isSelecting) return;
                                                      setState(() {
                                                        _replyMessage = {
                                                          'id': docId,
                                                          ...message,
                                                        };
                                                      });
                                                      _focusNode.requestFocus();
                                                    },
                                                    child: Align(
                                                      alignment: isMe
                                                          ? Alignment
                                                                .centerRight
                                                          : Alignment
                                                                .centerLeft,
                                                      child: GestureDetector(
                                                        behavior:
                                                            HitTestBehavior
                                                                .opaque,
                                                        onLongPressStart:
                                                            (
                                                              details,
                                                            ) => _lastMessageTapPosition =
                                                                details
                                                                    .globalPosition,
                                                        onLongPress: () =>
                                                            _showMessageContextMenu(
                                                              context,
                                                              message,
                                                              docId,
                                                              isMe,
                                                              tapPosition:
                                                                  _lastMessageTapPosition,
                                                            ),
                                                        onSecondaryTapDown:
                                                            (
                                                              details,
                                                            ) => _lastMessageTapPosition =
                                                                details
                                                                    .globalPosition,
                                                        onSecondaryTap: () =>
                                                            _showMessageContextMenu(
                                                              context,
                                                              message,
                                                              docId,
                                                              isMe,
                                                              tapPosition:
                                                                  _lastMessageTapPosition,
                                                            ),
                                                        onTap: _isSelecting
                                                            ? () => setState(() {
                                                                if (_selectedMessageIds
                                                                    .contains(
                                                                      docId,
                                                                    )) {
                                                                  _selectedMessageIds
                                                                      .remove(
                                                                        docId,
                                                                      );
                                                                  if (_selectedMessageIds
                                                                      .isEmpty) {
                                                                    _isSelecting =
                                                                        false;
                                                                  }
                                                                } else {
                                                                  _selectedMessageIds
                                                                      .add(
                                                                        docId,
                                                                      );
                                                                }
                                                              })
                                                            : null,

                                                        child: ConstrainedBox(
                                                          constraints: BoxConstraints(
                                                            maxWidth:
                                                                Responsive.bubbleMaxWidth(
                                                                  context,
                                                                  constraints
                                                                      .maxWidth,
                                                                ),
                                                          ),
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                isMe
                                                                ? CrossAxisAlignment
                                                                      .end
                                                                : CrossAxisAlignment
                                                                      .start,
                                                            children: [
                                                              if (message['replyToId'] !=
                                                                  null)
                                                                _buildExternalReplyWidget(
                                                                  message:
                                                                      message,
                                                                  isMe: isMe,
                                                                  colorScheme:
                                                                      colorScheme,
                                                                ),
                                                              Container(
                                                                margin: EdgeInsets.symmetric(
                                                                  vertical: 1.5,
                                                                  horizontal:
                                                                      context
                                                                          .dp(
                                                                            8,
                                                                          ),
                                                                ),
                                                                padding:
                                                                    (message['type'] ==
                                                                            'image' ||
                                                                        message['type'] ==
                                                                            'video')
                                                                    ? const EdgeInsets.all(
                                                                        4,
                                                                      )
                                                                    : EdgeInsets.symmetric(
                                                                        vertical:
                                                                            context.dp(
                                                                              5.5,
                                                                            ),
                                                                        horizontal:
                                                                            context.dp(
                                                                              11,
                                                                            ),
                                                                      ),
                                                                decoration: BoxDecoration(
                                                                  color:
                                                                      _selectedMessageIds
                                                                          .contains(
                                                                            docId,
                                                                          )
                                                                      ? colorScheme
                                                                            .primary
                                                                            .withValues(
                                                                              alpha: 0.15,
                                                                            )
                                                                      : (isMe
                                                                            ? (isDark
                                                                                  ? (_customWallpaperUrl !=
                                                                                            null
                                                                                        ? AppColors.outgoingMessage.withValues(
                                                                                            alpha: 0.92,
                                                                                          )
                                                                                        : AppColors.outgoingMessage)
                                                                                  : colorScheme.primaryContainer)
                                                                            : (isDark
                                                                                  ? (_customWallpaperUrl !=
                                                                                            null
                                                                                        ? AppColors.incomingMessage.withValues(
                                                                                            alpha: 0.92,
                                                                                          )
                                                                                        : AppColors.incomingMessage)
                                                                                  : colorScheme.surfaceContainerHighest)),
                                                                  borderRadius: BorderRadius.only(
                                                                    topLeft:
                                                                        const Radius.circular(
                                                                          20,
                                                                        ),
                                                                    topRight:
                                                                        const Radius.circular(
                                                                          20,
                                                                        ),
                                                                    bottomLeft:
                                                                        isMe
                                                                        ? const Radius.circular(
                                                                            20,
                                                                          )
                                                                        : const Radius.circular(
                                                                            4,
                                                                          ),
                                                                    bottomRight:
                                                                        isMe
                                                                        ? const Radius.circular(
                                                                            4,
                                                                          )
                                                                        : const Radius.circular(
                                                                            20,
                                                                          ),
                                                                  ),
                                                                  border:
                                                                      _selectedMessageIds
                                                                          .contains(
                                                                            docId,
                                                                          )
                                                                      ? Border.all(
                                                                          color:
                                                                              colorScheme.primary,
                                                                          width:
                                                                              2,
                                                                        )
                                                                      : Border.all(
                                                                          color:
                                                                              isMe
                                                                              ? colorScheme.primary.withValues(
                                                                                  alpha:
                                                                                      Theme.of(
                                                                                            context,
                                                                                          ).brightness ==
                                                                                          Brightness.dark
                                                                                      ? 0.3
                                                                                      : 0.25,
                                                                                )
                                                                              : (Theme.of(
                                                                                              context,
                                                                                            ).brightness ==
                                                                                        Brightness.dark
                                                                                    ? colorScheme.outlineVariant.withValues(
                                                                                        alpha: 0.2,
                                                                                      )
                                                                                    : colorScheme.outlineVariant.withValues(
                                                                                        alpha: 0.6,
                                                                                      )),
                                                                          width:
                                                                              1.0,
                                                                        ),
                                                                  boxShadow: [
                                                                    BoxShadow(
                                                                      color: Colors.black.withValues(
                                                                        alpha:
                                                                            Theme.of(
                                                                                  context,
                                                                                ).brightness ==
                                                                                Brightness.dark
                                                                            ? 0.2
                                                                            : 0.04,
                                                                      ),
                                                                      blurRadius:
                                                                          4,
                                                                      offset:
                                                                          const Offset(
                                                                            0,
                                                                            1,
                                                                          ),
                                                                    ),
                                                                  ],
                                                                ),
                                                                child: Column(
                                                                  crossAxisAlignment:
                                                                      isMe
                                                                      ? CrossAxisAlignment
                                                                            .end
                                                                      : CrossAxisAlignment
                                                                            .start,
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    _buildRawMessageBubbleBody(
                                                                      message:
                                                                          message,
                                                                      isMe:
                                                                          isMe,
                                                                      colorScheme:
                                                                          colorScheme,
                                                                      timeText:
                                                                          timeText,
                                                                      isRead:
                                                                          isRead,
                                                                    ),
                                                                    if ((message['reactions']
                                                                                as Map?)
                                                                            ?.isNotEmpty ==
                                                                        true)
                                                                      _buildReactionsRow(
                                                                        message['reactions']
                                                                            as Map,
                                                                        isMe,
                                                                        colorScheme,
                                                                      ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  );

                                                  if (showDivider &&
                                                      currentDt != null) {
                                                    String dateText =
                                                        _formatDateDivider(
                                                          currentDt,
                                                        );
                                                    return RepaintBoundary(
                                                      child: Column(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  vertical:
                                                                      16.0,
                                                                ),
                                                            child: Container(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        16,
                                                                    vertical: 6,
                                                                  ),
                                                              decoration: BoxDecoration(
                                                                color: isDark
                                                                    ? AppColors
                                                                          .interactiveContainer
                                                                    : colorScheme
                                                                          .surfaceContainerHighest
                                                                          .withValues(
                                                                            alpha:
                                                                                0.8,
                                                                          ),
                                                                borderRadius:
                                                                    BorderRadius.circular(
                                                                      16,
                                                                    ),
                                                              ),
                                                              child: Text(
                                                                dateText,
                                                                style: TextStyle(
                                                                  fontSize: 12,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: isDark
                                                                      ? AppColors
                                                                            .textPrimary
                                                                      : colorScheme
                                                                            .onSurfaceVariant,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                          messageWidget,
                                                        ],
                                                      ),
                                                    );
                                                  }

                                                  return RepaintBoundary(
                                                    child: messageWidget,
                                                  );
                                                },
                                              ),
                                            );
                                          },
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                              if (_isAttachmentMenuOpen)
                                Positioned.fill(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _setAttachmentMenuOpen(false),
                                    child: Container(
                                      color: AppColors.modalScrim(
                                        isDark,
                                      ).withValues(alpha: 0.35),
                                    ),
                                  ),
                                ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: _buildMessageInput(context),
                              ),
                            ],
                          ),
                        ),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isDark =
                                Theme.of(context).brightness == Brightness.dark;
                            final double paneWidth =
                                constraints.maxWidth.isFinite
                                ? constraints.maxWidth
                                : MediaQuery.sizeOf(context).width;
                            final int columns = paneWidth >= 640
                                ? 10
                                : (paneWidth >= 420
                                      ? 9
                                      : (paneWidth < 360 ? 7 : 8));
                            final double bottomInset = MediaQuery.paddingOf(
                              context,
                            ).bottom;
                            final double kbHeight = MediaQuery.viewInsetsOf(
                              context,
                            ).bottom;
                            if (kbHeight >= 180.0) {
                              _lastKeyboardHeight = kbHeight;
                            }
                            final double fallbackHeight = (context.hp(
                              0.36,
                            )).clamp(context.dp(260), context.dp(340));
                            final double totalHeight =
                                _lastKeyboardHeight >= 180.0
                                ? _lastKeyboardHeight.clamp(
                                    context.dp(240),
                                    context.hp(0.50),
                                  )
                                : (fallbackHeight + bottomInset);
                            final double pickerHeight =
                                (totalHeight - bottomInset).clamp(
                                  context.dp(220),
                                  context.hp(0.50),
                                );
                            final double emojiSize =
                                context.dp(paneWidth < 360 ? 23.0 : 26.0) *
                                (kIsWeb ? 1.0 : (Platform.isIOS ? 1.18 : 1.0));
                            final String configKey =
                                '$isDark|$columns|${pickerHeight.round()}|${emojiSize.round()}';

                            final Color barBg = AppColors.surfaceCard(isDark);
                            final Color gridBg = AppColors.primaryBg(isDark);
                            final Color fg = AppColors.textMain(isDark);
                            final Color muted = AppColors.textMuted(isDark);
                            final Color divider = AppColors.dividerColor(
                              isDark,
                            );

                            if (_cachedEmojiConfig == null ||
                                _cachedEmojiConfigKey != configKey) {
                              _cachedEmojiConfigKey = configKey;
                              _cachedEmojiConfig = Config(
                                height: pickerHeight - 1.0,
                                checkPlatformCompatibility: false,
                                emojiViewConfig: EmojiViewConfig(
                                  columns: columns,
                                  emojiSizeMax: emojiSize,
                                  verticalSpacing: context.dp(2),
                                  horizontalSpacing: context.dp(2),
                                  gridPadding: EdgeInsets.symmetric(
                                    horizontal: context.dp(6),
                                    vertical: context.dp(4),
                                  ),
                                  backgroundColor: gridBg,
                                  noRecents: Text(
                                    'No Recents',
                                    style: TextStyle(
                                      fontSize: context.sp(14),
                                      color: muted,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                categoryViewConfig: CategoryViewConfig(
                                  tabBarHeight: context.dp(40),
                                  tabIndicatorAnimDuration: const Duration(
                                    milliseconds: 240,
                                  ),
                                  backgroundColor: barBg,
                                  indicatorColor: fg,
                                  iconColor: muted,
                                  iconColorSelected: fg,
                                  backspaceColor: fg,
                                  dividerColor: divider,
                                  customCategoryView:
                                      (
                                        config,
                                        state,
                                        tabController,
                                        pageController,
                                      ) {
                                        return RepaintBoundary(
                                          child: Container(
                                            height: config
                                                .categoryViewConfig
                                                .tabBarHeight,
                                            color: config
                                                .categoryViewConfig
                                                .backgroundColor,
                                            child: TabBar(
                                              controller: tabController,
                                              labelPadding: EdgeInsets.zero,
                                              indicatorSize:
                                                  TabBarIndicatorSize.tab,
                                              indicatorPadding:
                                                  EdgeInsets.symmetric(
                                                    horizontal: context.dp(4),
                                                    vertical: context.dp(5),
                                                  ),
                                              indicator: BoxDecoration(
                                                color: config
                                                    .categoryViewConfig
                                                    .indicatorColor
                                                    .withValues(
                                                      alpha: isDark
                                                          ? 0.14
                                                          : 0.10,
                                                    ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      context.dp(12),
                                                    ),
                                              ),
                                              enableFeedback: false,
                                              labelColor: config
                                                  .categoryViewConfig
                                                  .iconColorSelected,
                                              unselectedLabelColor: config
                                                  .categoryViewConfig
                                                  .iconColor,
                                              dividerColor: config
                                                  .categoryViewConfig
                                                  .dividerColor,
                                              splashFactory:
                                                  NoSplash.splashFactory,
                                              onTap: (index) {
                                                if (!pageController
                                                    .hasClients) {
                                                  return;
                                                }
                                                final int current =
                                                    pageController.page
                                                        ?.round() ??
                                                    tabController.index;
                                                final int distance =
                                                    (index - current).abs();
                                                if (distance == 0) return;
                                                // For far jumps, hop next to the target first
                                                // so we get a smooth 1-page slide without
                                                // building all intermediate emoji grids.
                                                if (distance > 2) {
                                                  final int stepFrom =
                                                      index > current
                                                      ? index - 1
                                                      : index + 1;
                                                  pageController.jumpToPage(
                                                    stepFrom,
                                                  );
                                                }
                                                pageController.animateToPage(
                                                  index,
                                                  duration: Duration(
                                                    milliseconds: distance == 1
                                                        ? 220
                                                        : 200,
                                                  ),
                                                  curve: Curves.easeOutCubic,
                                                );
                                              },
                                              tabs: state.categoryEmoji
                                                  .map(
                                                    (item) => Tab(
                                                      icon: Icon(
                                                        getIconForCategory(
                                                          config
                                                              .categoryViewConfig
                                                              .categoryIcons,
                                                          item.category,
                                                        ),
                                                        size: context.dp(20),
                                                      ),
                                                    ),
                                                  )
                                                  .toList(),
                                            ),
                                          ),
                                        );
                                      },
                                ),
                                bottomActionBarConfig:
                                    const BottomActionBarConfig(enabled: false),
                                searchViewConfig: SearchViewConfig(
                                  backgroundColor: barBg,
                                  buttonIconColor: fg,
                                  hintText: 'Search emoji',
                                  inputTextStyle: TextStyle(
                                    color: fg,
                                    fontSize: context.sp(14),
                                  ),
                                  hintTextStyle: TextStyle(
                                    color: muted,
                                    fontSize: context.sp(14),
                                  ),
                                ),
                                skinToneConfig: SkinToneConfig(
                                  dialogBackgroundColor: AppColors.modalSurface(
                                    isDark,
                                  ),
                                  indicatorColor: muted,
                                ),
                              );
                            }

                            final BorderRadius topRadius =
                                BorderRadius.vertical(
                                  top: Radius.circular(context.dp(20)),
                                );
                            final BorderRadius innerTopRadius =
                                BorderRadius.vertical(
                                  top: Radius.circular(context.dp(19)),
                                );

                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeInOut,
                              height: _showEmojiPicker ? totalHeight : 0.0,
                              child: ClipRect(
                                child: IgnorePointer(
                                  ignoring: !_showEmojiPicker,
                                  child: OverflowBox(
                                    alignment: Alignment.topCenter,
                                    minHeight: totalHeight,
                                    maxHeight: totalHeight,
                                    child: RepaintBoundary(
                                      child: Container(
                                        height: totalHeight,
                                        padding: EdgeInsets.only(
                                          top: 1.0,
                                          left: 1.0,
                                          right: 1.0,
                                          bottom: bottomInset,
                                        ),
                                        decoration: BoxDecoration(
                                          color: divider,
                                          borderRadius: topRadius,
                                        ),
                                        child: ClipRRect(
                                          borderRadius: innerTopRadius,
                                          child: ColoredBox(
                                            color: barBg,
                                            child: _emojiPickerMounted
                                                ? EmojiStickerDrawer(
                                                    onBackspacePressed: () {
                                                      final value =
                                                          _messageController
                                                              .value;
                                                      if (value.text.isEmpty) {
                                                        return;
                                                      }
                                                      final shortened = value
                                                          .text
                                                          .characters
                                                          .skipLast(1)
                                                          .toString();
                                                      _messageController
                                                          .value = TextEditingValue(
                                                        text: shortened,
                                                        selection:
                                                            TextSelection.collapsed(
                                                              offset: shortened
                                                                  .length,
                                                            ),
                                                      );
                                                    },
                                                    emojiView: EmojiPicker(
                                                      textEditingController:
                                                          _messageController,
                                                      config:
                                                          _cachedEmojiConfig!,
                                                    ),
                                                    onStickerSelected: (glyph) {
                                                      final nextText =
                                                          '${_messageController.text}$glyph';
                                                      _messageController
                                                          .value = TextEditingValue(
                                                        text: nextText,
                                                        selection:
                                                            TextSelection.collapsed(
                                                              offset: nextText
                                                                  .length,
                                                            ),
                                                      );
                                                    },
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    if (_isDragging)
                      Positioned.fill(
                        child: IgnorePointer(child: _buildDropOverlay()),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildDropOverlay() {
    final contactName = widget.receiverName.isNotEmpty
        ? widget.receiverName
        : 'Contact';
    return Container(
      color: Colors.black.withValues(alpha: 0.82),
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.4),
              width: 2.0,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
            color: Colors.white.withValues(alpha: 0.04),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.15),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.upload_file_rounded,
                  size: 48,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Drop files here to send to $contactName',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.2,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleDroppedFiles(List<XFile> rawFiles) async {
    if (rawFiles.isEmpty) return;

    final validFiles = <XFile>[];
    int emptyCount = 0;

    for (final xfile in rawFiles) {
      try {
        final length = await xfile.length();
        if (length <= 0) {
          emptyCount++;
        } else {
          validFiles.add(xfile);
        }
      } catch (_) {
        emptyCount++;
      }
    }

    if (emptyCount > 0 && mounted) {
      showCustomSnackBar(
        context,
        emptyCount == 1
            ? 'Ignored 1 empty folder or 0-byte file.'
            : 'Ignored $emptyCount empty folders or 0-byte files.',
        type: SnackBarType.warning,
        duration: const Duration(seconds: 2),
      );
    }

    if (validFiles.isEmpty || !mounted) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (ctx) => DroppedFilesPreviewDialog(
        files: validFiles,
        contactName: widget.receiverName,
        onSend: (List<XFile> filesToSend, String caption) {
          _sendDroppedFiles(filesToSend, caption);
        },
      ),
    );
  }

  Future<void> _sendDroppedFiles(
    List<XFile> filesToSend,
    String caption,
  ) async {
    for (int i = 0; i < filesToSend.length; i++) {
      if (_uploadCancelled) break;
      final xfile = filesToSend[i];
      try {
        final bytes = await xfile.readAsBytes();
        final rawFileName = xfile.name.isNotEmpty
            ? xfile.name
            : xfile.path.split(RegExp(r'[\\/]')).last;
        final cleanFileName = rawFileName.replaceAll(' ', '_');
        final uniqueFileName =
            '${DateTime.now().millisecondsSinceEpoch}_$cleanFileName';
        final ext = rawFileName.split('.').last.toLowerCase();
        final formattedSize = _formatFileSize(bytes.length);

        String type = 'document';
        String folder = 'cuqter_media/Document';
        String resourceType = 'auto';
        if (['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'].contains(ext)) {
          type = 'image';
          folder = 'cuqter_media/Photo';
          resourceType = 'image';
        } else if ([
          'mp4',
          'mov',
          'mkv',
          'avi',
          'webm',
          'flv',
          '3gp',
        ].contains(ext)) {
          type = 'video';
          folder = 'cuqter_media/Video';
          resourceType = 'video';
        } else if ([
          'mp3',
          'wav',
          'm4a',
          'aac',
          'ogg',
          'opus',
          'flac',
        ].contains(ext)) {
          type = 'audio';
          folder = 'cuqter_media/Audio';
          resourceType =
              'video'; // Cloudinary uses video resourceType for audio
        }

        setState(() {
          _isUploading = true;
          _uploadCancelled = false;
          _uploadingFileName = rawFileName;
          _uploadingFileSize = formattedSize;
          _uploadingFileType = type;
          _uploadProgress = 0.0;
        });

        String? localPath;
        if (!kIsWeb) {
          localPath = await LocalStorageService.saveFileLocally(
            uniqueFileName,
            bytes,
            type,
          );
        }

        final uploadResult = await CloudinaryService.uploadFile(
          fileBytes: (kIsWeb || localPath == null) ? bytes : null,
          filePath: kIsWeb ? null : localPath,
          folderPath: folder,
          fileName: uniqueFileName,
          resourceType: resourceType,
          onProgress: (progress) {
            if (mounted) {
              setState(() {
                _uploadProgress = progress;
              });
            }
          },
        );

        if (_uploadCancelled) break;

        if (uploadResult != null && uploadResult['url'] != null) {
          String finalUrl = uploadResult['url']!;
          if (type == 'image') {
            finalUrl = finalUrl.replaceFirst(
              '/upload/',
              '/upload/q_auto,f_auto/',
            );
          }
          if (localPath != null) {
            _localFilePaths[finalUrl] = localPath;
          }

          String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
          final replyParams = _getReplyParams();
          _clearReply();

          String messageText = '$finalUrl|$formattedSize';
          if (type == 'document') {
            messageText = '$finalUrl|$formattedSize|$rawFileName';
          }

          await _messageService.sendMessage(
            chatId: chatId,
            senderId: _auth.currentUser!.uid,
            receiverId: widget.receiverId,
            text: messageText,
            type: type,
            replyToId: replyParams['replyToId'],
            replyToText: replyParams['replyToText'],
            replyToSenderId: replyParams['replyToSenderId'],
            replyToType: replyParams['replyToType'],
          );

          if (caption.trim().isNotEmpty && i == 0) {
            await _messageService.sendMessage(
              chatId: chatId,
              senderId: _auth.currentUser!.uid,
              receiverId: widget.receiverId,
              text: caption.trim(),
              type: 'text',
            );
          }
        } else {
          if (!_uploadCancelled && mounted) {
            _showErrorSnackBar('Failed to upload $rawFileName to Cloudinary');
          }
        }
      } catch (e) {
        if (!_uploadCancelled && mounted) {
          _showErrorSnackBar('Failed to send file: $e');
        }
      }
    }

    if (mounted && !_uploadCancelled) {
      setState(() {
        _isUploading = false;
        _uploadingFileName = null;
        _uploadingFileSize = null;
        _uploadingFileType = null;
        _uploadProgress = 0.0;
      });
    }
  }

  Widget _buildReplyPreviewBar(BuildContext context) {
    if (_replyMessage == null) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    final String type = _replyMessage!['type'] ?? 'text';
    final String rawText = _replyMessage!['text'] ?? '';
    final List<String> parts = rawText.split('|');
    final String text = parts[0];

    final String replyToSenderId = _replyMessage!['senderId'] ?? '';
    final bool isReplyMe = replyToSenderId == _auth.currentUser!.uid;
    final String replySenderName = isReplyMe ? 'You' : widget.receiverName;

    IconData? typeIcon;
    String displayPreview = text;

    if (type != 'text' &&
        type != 'location' &&
        type != 'contact' &&
        type != 'user') {
      displayPreview = _getFileNameFromUrl(text);
    }

    switch (type) {
      case 'image':
        typeIcon = Icons.image_rounded;
        displayPreview = displayPreview.isEmpty ? 'Photo' : displayPreview;
        break;
      case 'video':
        typeIcon = Icons.videocam_rounded;
        displayPreview = displayPreview.isEmpty ? 'Video' : displayPreview;
        break;
      case 'audio':
        typeIcon = Icons.audiotrack_rounded;
        displayPreview = displayPreview.isEmpty ? 'Audio file' : displayPreview;
        break;
      case 'document':
        typeIcon = Icons.description_rounded;
        displayPreview = displayPreview.isEmpty ? 'Document' : displayPreview;
        break;
      case 'location':
        typeIcon = Icons.location_on_rounded;
        displayPreview = 'Location';
        break;
      case 'contact':
        final contact = SharedContactPayload.tryParse(rawText);
        typeIcon = Icons.contacts_rounded;
        displayPreview = contact != null ? contact.displayLabel : 'Contact';
        break;
      case 'user':
        final user = SharedUserPayload.tryParse(rawText);
        typeIcon = Icons.person_outline_rounded;
        displayPreview = user != null ? user.displayLabel : 'Cuqter User';
        break;
      case 'video_call':
      case 'voice_call':
        typeIcon = type == 'video_call'
            ? Icons.videocam_rounded
            : Icons.call_rounded;
        displayPreview = type == 'video_call' ? 'Video Call' : 'Voice Call';
        break;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: _ConditionalBlur(
          sigma: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: AppColors.modalDecoration(context, borderRadius: 22),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Replying to $replySenderName',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.textPrimary
                              : colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (typeIcon != null) ...[
                            Icon(
                              typeIcon,
                              size: 14,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              displayPreview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(28, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    setState(() {
                      _replyMessage = null;
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Map<String, String?> _getReplyParams() {
    if (_replyMessage == null) return {};
    return {
      'replyToId': _replyMessage!['id'] as String?,
      'replyToText': _replyMessage!['text'] as String?,
      'replyToSenderId': _replyMessage!['senderId'] as String?,
      'replyToType': (_replyMessage!['type'] ?? 'text') as String?,
    };
  }

  void _clearReply() {
    if (_replyMessage != null) {
      setState(() {
        _replyMessage = null;
      });
    }
  }

  Widget _buildRecordingUI(ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color fg = AppColors.textMain(isDark);
    final Color muted = AppColors.textMuted(isDark);
    final Color bg = AppColors.primaryBg(isDark);

    return SizedBox(
      height: context.dp(46),
      child: Row(
        children: [
          SizedBox(width: context.dp(4)),
          // Animated Discard / Delete Button
          _AnimatedDiscardButton(isDark: isDark, onDiscard: _cancelRecording),
          SizedBox(width: context.dp(8)),
          // Pulsing Live Indicator Dot + Timer
          _RecordingPulseDot(isPaused: _isRecordingPaused),
          SizedBox(width: context.dp(6)),
          Text(
            _formatRecordingDuration(_recordingDuration),
            style: TextStyle(
              color: fg,
              fontSize: context.sp(13.5),
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          SizedBox(width: context.dp(8)),
          // Smooth CustomPainter Waveform
          Expanded(
            child: AnimatedWaveform(
              isRecordingPaused: _isRecordingPaused,
              color: _isRecordingPaused ? muted : fg,
              audioRecorder: _audioRecorder,
            ),
          ),
          SizedBox(width: context.dp(6)),
          // Pause / Resume Button with smooth icon morph
          SizedBox(
            width: context.dp(36),
            height: context.dp(36),
            child: IconButton(
              tooltip: _isRecordingPaused
                  ? 'Resume recording'
                  : 'Pause recording',
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                backgroundColor: isDark
                    ? AppColors.darkSurfaceContainerHigh
                    : AppColors.lightSurfaceContainerHigh,
                shape: const CircleBorder(),
              ),
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.72,
                        end: 1.0,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: Icon(
                  _isRecordingPaused
                      ? Icons.play_arrow_rounded
                      : Icons.pause_rounded,
                  key: ValueKey(_isRecordingPaused ? 'rec_play' : 'rec_pause'),
                  color: fg,
                  size: context.dp(20),
                ),
              ),
              onPressed: _isRecordingPaused
                  ? _resumeRecording
                  : _pauseRecording,
            ),
          ),
          SizedBox(width: context.dp(6)),
          // Monochrome Send Button
          SizedBox(
            width: context.dp(38),
            height: context.dp(38),
            child: Material(
              color: fg,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _stopAndSendRecording,
                child: Tooltip(
                  message: 'Send voice message',
                  child: Center(
                    child: Icon(
                      Icons.send_rounded,
                      color: bg,
                      size: context.dp(17.5),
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

  Widget _buildMessageInput(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pillColor = isDark
        ? AppColors.darkChatListSurface.withValues(alpha: 0.97)
        : AppColors.lightChatListSurface.withValues(alpha: 0.97);
    final pillBorderColor = AppColors.dividerColor(isDark);

    return SafeArea(
      top: false,
      bottom: !_showEmojiPicker,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.dp(8),
          context.dp(4),
          context.dp(8),
          _showEmojiPicker ? context.dp(6) : context.dp(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Anchored '+' Attachment Pop-up Menu (smooth 60fps controller-driven reveal)
            Align(
              alignment: Alignment.centerLeft,
              child: AnimatedBuilder(
                animation: _attachmentPopupAnim,
                builder: (context, child) {
                  final t = _attachmentPopupAnim.value.clamp(0.0, 1.0);
                  if (t == 0.0 && !_isAttachmentMenuOpen) {
                    return const SizedBox.shrink();
                  }
                  final scale = 0.86 + (0.14 * t);
                  final dy = 14.0 * (1.0 - t);
                  return IgnorePointer(
                    ignoring: !_isAttachmentMenuOpen,
                    child: Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, dy),
                        child: Transform.scale(
                          scale: scale,
                          alignment: Alignment.bottomLeft,
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
                child: RepaintBoundary(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: context.dp(8)),
                    child: Container(
                      width: (MediaQuery.sizeOf(context).width * 0.56).clamp(
                        176.0,
                        228.0,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(context.dp(20)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.34 : 0.12,
                            ),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(context.dp(20)),
                        child: _ConditionalBlur(
                          sigma: 12,
                          child: Container(
                            padding: EdgeInsets.all(context.dp(6)),
                            decoration: AppColors.modalDecoration(
                              context,
                              borderRadius: context.dp(20),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildAttachmentItem(
                                  icon: Icons.photo_library_rounded,
                                  label: 'Gallery',
                                  color: AppColors.textMain(isDark),
                                  onTap: _openBottomMediaPicker,
                                ),
                                _buildAttachmentItem(
                                  icon: Icons.audiotrack_rounded,
                                  label: 'Audio',
                                  color: AppColors.textMain(isDark),
                                  onTap: _sendAudio,
                                ),
                                _buildAttachmentItem(
                                  icon: Icons.description_rounded,
                                  label: 'Document',
                                  color: AppColors.textMain(isDark),
                                  onTap: _sendDocument,
                                ),
                                _buildAttachmentItem(
                                  icon: Icons.location_on_rounded,
                                  label: 'Location',
                                  color: AppColors.textMain(isDark),
                                  onTap: _sendLocation,
                                ),
                                _buildAttachmentItem(
                                  icon: Icons.contacts_rounded,
                                  label: 'Contacts',
                                  color: AppColors.textMain(isDark),
                                  onTap: _openContactShareSheet,
                                ),
                                _buildAttachmentItem(
                                  icon: Icons.person_outline_rounded,
                                  label: 'User',
                                  color: AppColors.textMain(isDark),
                                  onTap: _openUserShareSheet,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder:
                  (Widget? currentChild, List<Widget> previousChildren) {
                    return Stack(
                      alignment: Alignment.bottomCenter,
                      children: <Widget>[...previousChildren, ?currentChild],
                    );
                  },
              transitionBuilder: (child, animation) {
                return SizeTransition(
                  sizeFactor: animation,
                  alignment: Alignment.topCenter,
                  child: FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.14),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                );
              },
              child: _replyMessage != null
                  ? KeyedSubtree(
                      key: ValueKey('reply_${_replyMessage!['id'] ?? ''}'),
                      child: _buildReplyPreviewBar(context),
                    )
                  : const SizedBox.shrink(key: ValueKey('reply_empty')),
            ),
            // Floating Navigation-Style Chat Input Bar (+ separated, input pill, Send separated)
            RepaintBoundary(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.95,
                        end: 1.0,
                      ).animate(animation),
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.08),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                  );
                },
                child: _isRecording
                    ? KeyedSubtree(
                        key: const ValueKey('recording_ui'),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(context.dp(28)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.34 : 0.09,
                                ),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Container(
                            height: context.dp(50),
                            padding: EdgeInsets.symmetric(
                              horizontal: context.dp(5),
                            ),
                            decoration: BoxDecoration(
                              color: pillColor,
                              borderRadius: BorderRadius.circular(
                                context.dp(28),
                              ),
                              border: Border.all(
                                color: pillBorderColor,
                                width: 1.25,
                              ),
                            ),
                            child: _buildRecordingUI(colorScheme),
                          ),
                        ),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('text_ui'),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // Separated Floating '+' Circular Pill
                            Padding(
                              padding: EdgeInsets.only(bottom: context.dp(2)),
                              child: Container(
                                width: context.dp(42),
                                height: context.dp(42),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.3 : 0.08,
                                      ),
                                      blurRadius: 16,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: _ConditionalBlur(
                                    sigma: 12,
                                    child: AnimatedBuilder(
                                      animation: _attachmentPopupAnim,
                                      builder: (context, _) {
                                        final t = _attachmentPopupAnim.value
                                            .clamp(0.0, 1.0);
                                        final bgColor = Color.lerp(
                                          pillColor,
                                          colorScheme.error.withValues(
                                            alpha: 0.16,
                                          ),
                                          t,
                                        )!;
                                        final borderColor = Color.lerp(
                                          pillBorderColor,
                                          colorScheme.error.withValues(
                                            alpha: 0.45,
                                          ),
                                          t,
                                        )!;
                                        final iconColor = Color.lerp(
                                          isDark
                                              ? AppColors.textSecondary
                                              : colorScheme.primary,
                                          colorScheme.error,
                                          t,
                                        )!;
                                        return Container(
                                          decoration: BoxDecoration(
                                            color: bgColor,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: borderColor,
                                              width: 1.25,
                                            ),
                                          ),
                                          child: Transform.rotate(
                                            angle: t * 0.7853981633974483,
                                            child: IconButton(
                                              tooltip: _isAttachmentMenuOpen
                                                  ? 'Close attachments'
                                                  : 'Attach media',
                                              style: IconButton.styleFrom(
                                                padding: EdgeInsets.zero,
                                                minimumSize: Size(
                                                  context.dp(42),
                                                  context.dp(42),
                                                ),
                                                maximumSize: Size(
                                                  context.dp(42),
                                                  context.dp(42),
                                                ),
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              icon: Center(
                                                child: huge.HugeIcon(
                                                  icon: huge
                                                      .HugeIcons
                                                      .strokeRoundedAdd01,
                                                  color: iconColor,
                                                  size: context.dp(20),
                                                  strokeWidth: 2.4,
                                                ),
                                              ),
                                              onPressed: () {
                                                final next =
                                                    !_isAttachmentMenuOpen;
                                                _setAttachmentMenuOpen(next);
                                                if (next) {
                                                  if (_showEmojiPicker) {
                                                    setState(() {
                                                      _showEmojiPicker = false;
                                                    });
                                                  }
                                                  _focusNode.unfocus();
                                                }
                                              },
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(width: context.dp(6)),
                            // Floating Navigation-Style Text Field Pill
                            Expanded(
                              child: ListenableBuilder(
                                listenable: _focusNode,
                                builder: (context, child) {
                                  final isFocused = _focusNode.hasFocus;
                                  final double pillRadius = context.dp(24);
                                  return Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(
                                        pillRadius,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: isDark ? 0.3 : 0.08,
                                          ),
                                          blurRadius: 16,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        pillRadius,
                                      ),
                                      child: _ConditionalBlur(
                                        sigma: 12,
                                        child: AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 180,
                                          ),
                                          padding: EdgeInsets.symmetric(
                                            horizontal: context.dp(5),
                                            vertical: context.dp(2.5),
                                          ),
                                          decoration: BoxDecoration(
                                            color: pillColor,
                                            borderRadius: BorderRadius.circular(
                                              pillRadius,
                                            ),
                                            border: Border.all(
                                              color: isFocused
                                                  ? colorScheme.primary
                                                        .withValues(alpha: 0.75)
                                                  : pillBorderColor,
                                              width: 1.25,
                                            ),
                                          ),
                                          child: child,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    SizedBox(
                                      width: context.dp(36),
                                      height: context.dp(36),
                                      child: IconButton(
                                        tooltip: _showEmojiPicker
                                            ? 'Show keyboard'
                                            : 'Show emojis',
                                        style: IconButton.styleFrom(
                                          padding: EdgeInsets.zero,
                                          minimumSize: Size(
                                            context.dp(36),
                                            context.dp(36),
                                          ),
                                          maximumSize: Size(
                                            context.dp(36),
                                            context.dp(36),
                                          ),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        icon: AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 180,
                                          ),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          transitionBuilder:
                                              (child, animation) {
                                                return FadeTransition(
                                                  opacity: animation,
                                                  child: ScaleTransition(
                                                    scale: Tween<double>(
                                                      begin: 0.78,
                                                      end: 1.0,
                                                    ).animate(animation),
                                                    child: child,
                                                  ),
                                                );
                                              },
                                          child: _showEmojiPicker
                                              ? huge.HugeIcon(
                                                  key: const ValueKey(
                                                    'keyboard_icon',
                                                  ),
                                                  icon: huge
                                                      .HugeIcons
                                                      .strokeRoundedKeyboard,
                                                  color: isDark
                                                      ? AppColors.textSecondary
                                                      : colorScheme.primary,
                                                  size: context.dp(20),
                                                  strokeWidth: 1.8,
                                                )
                                              : huge.HugeIcon(
                                                  key: const ValueKey(
                                                    'emoji_icon',
                                                  ),
                                                  icon: huge
                                                      .HugeIcons
                                                      .strokeRoundedSmile,
                                                  color: isDark
                                                      ? AppColors.textSecondary
                                                      : colorScheme.primary,
                                                  size: context.dp(20),
                                                  strokeWidth: 1.8,
                                                ),
                                        ),
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          if (_showEmojiPicker) {
                                            _focusNode.requestFocus();
                                            WidgetsBinding.instance
                                                .addPostFrameCallback((_) {
                                                  if (!mounted) return;
                                                  setState(() {
                                                    _showEmojiPicker = false;
                                                  });
                                                });
                                          } else {
                                            _setAttachmentMenuOpen(false);
                                            _focusNode.unfocus();
                                            SystemChannels.textInput
                                                .invokeMethod('TextInput.hide');
                                            setState(() {
                                              _emojiPickerMounted = true;
                                              _showEmojiPicker = true;
                                            });
                                          }
                                        },
                                      ),
                                    ),
                                    Expanded(
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minHeight: context.dp(36),
                                        ),
                                        child: Center(
                                          child: AnimatedSize(
                                            duration: const Duration(
                                              milliseconds: 160,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            alignment: Alignment.bottomCenter,
                                            child: TextField(
                                              focusNode: _focusNode,
                                              controller: _messageController,
                                              minLines: 1,
                                              maxLines: 5,
                                              textCapitalization:
                                                  TextCapitalization.sentences,
                                              textInputAction:
                                                  TextInputAction.newline,
                                              keyboardType:
                                                  TextInputType.multiline,
                                              textAlignVertical:
                                                  TextAlignVertical.center,
                                              strutStyle: StrutStyle(
                                                fontSize: context.sp(14.5),
                                                height: 1.25,
                                                forceStrutHeight: true,
                                                leading: 0.0,
                                              ),
                                              style: TextStyle(
                                                color: isDark
                                                    ? AppColors.textPrimary
                                                    : colorScheme.onSurface,
                                                fontSize: context.sp(14.5),
                                                height: 1.25,
                                                leadingDistribution:
                                                    TextLeadingDistribution
                                                        .even,
                                              ),
                                              decoration: InputDecoration(
                                                isDense: true,
                                                hintText: 'Text a Message...',
                                                hintStyle: TextStyle(
                                                  color: isDark
                                                      ? AppColors.textSecondary
                                                      : colorScheme.onSurface
                                                            .withValues(
                                                              alpha: 0.45,
                                                            ),
                                                  fontSize: context.sp(14.5),
                                                  height: 1.25,
                                                  leadingDistribution:
                                                      TextLeadingDistribution
                                                          .even,
                                                ),
                                                filled: false,
                                                contentPadding:
                                                    EdgeInsets.symmetric(
                                                      horizontal: context.dp(5),
                                                      vertical: context.dp(6),
                                                    ),
                                                border: InputBorder.none,
                                                enabledBorder: InputBorder.none,
                                                focusedBorder: InputBorder.none,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    ValueListenableBuilder<TextEditingValue>(
                                      valueListenable: _messageController,
                                      builder: (context, value, child) {
                                        final isEmpty = value.text
                                            .trim()
                                            .isEmpty;
                                        return AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          layoutBuilder:
                                              (
                                                Widget? currentChild,
                                                List<Widget> previousChildren,
                                              ) {
                                                return Stack(
                                                  alignment:
                                                      Alignment.centerRight,
                                                  children: <Widget>[
                                                    ...previousChildren,
                                                    ?currentChild,
                                                  ],
                                                );
                                              },
                                          transitionBuilder:
                                              (child, animation) {
                                                return SizeTransition(
                                                  axis: Axis.horizontal,
                                                  sizeFactor: animation,
                                                  alignment:
                                                      Alignment.centerRight,
                                                  child: FadeTransition(
                                                    opacity: animation,
                                                    child: ScaleTransition(
                                                      scale: Tween<double>(
                                                        begin: 0.85,
                                                        end: 1.0,
                                                      ).animate(animation),
                                                      alignment:
                                                          Alignment.center,
                                                      child: child,
                                                    ),
                                                  ),
                                                );
                                              },
                                          child: isEmpty
                                              ? Row(
                                                  key: const ValueKey(
                                                    'media_actions',
                                                  ),
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.center,
                                                  children: [
                                                    SizedBox(
                                                      width: context.dp(36),
                                                      height: context.dp(36),
                                                      child: IconButton(
                                                        tooltip: 'Take photo',
                                                        style: IconButton.styleFrom(
                                                          padding:
                                                              EdgeInsets.zero,
                                                          minimumSize: Size(
                                                            context.dp(36),
                                                            context.dp(36),
                                                          ),
                                                          maximumSize: Size(
                                                            context.dp(36),
                                                            context.dp(36),
                                                          ),
                                                          tapTargetSize:
                                                              MaterialTapTargetSize
                                                                  .shrinkWrap,
                                                        ),
                                                        icon: huge.HugeIcon(
                                                          icon: huge
                                                              .HugeIcons
                                                              .strokeRoundedCamera01,
                                                          color: isDark
                                                              ? AppColors
                                                                    .textSecondary
                                                              : colorScheme
                                                                    .primary,
                                                          size: context.dp(20),
                                                          strokeWidth: 1.8,
                                                        ),
                                                        onPressed:
                                                            _openCameraCapture,
                                                      ),
                                                    ),
                                                    Semantics(
                                                      button: true,
                                                      label:
                                                          'Voice message. Hold to record.',
                                                      child: Tooltip(
                                                        message:
                                                            'Hold to record voice message',
                                                        child: GestureDetector(
                                                          behavior:
                                                              HitTestBehavior
                                                                  .opaque,
                                                          onLongPress:
                                                              _startRecording,
                                                          onTap: () {
                                                            _showErrorSnackBar(
                                                              'Hold the mic to record a voice message',
                                                            );
                                                          },
                                                          child: SizedBox(
                                                            width: context.dp(
                                                              36,
                                                            ),
                                                            height: context.dp(
                                                              36,
                                                            ),
                                                            child: Center(
                                                              child: huge.HugeIcon(
                                                                icon: huge
                                                                    .HugeIcons
                                                                    .strokeRoundedMic01,
                                                                color: isDark
                                                                    ? AppColors
                                                                          .textSecondary
                                                                    : colorScheme
                                                                          .primary,
                                                                size: 22,
                                                                strokeWidth:
                                                                    1.8,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                )
                                              : const SizedBox(
                                                  key: ValueKey(
                                                    'media_actions_empty',
                                                  ),
                                                  width: 6,
                                                ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Separated Floating Send Circular Pill (44x44)
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _messageController,
                              builder: (context, value, child) {
                                final showSend =
                                    _alwaysShowSend ||
                                    value.text.trim().isNotEmpty;
                                return AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  switchOutCurve: Curves.easeInCubic,
                                  switchInCurve: Curves.easeOutCubic,
                                  layoutBuilder:
                                      (
                                        Widget? currentChild,
                                        List<Widget> previousChildren,
                                      ) {
                                        return Stack(
                                          alignment: Alignment.bottomRight,
                                          children: <Widget>[
                                            ...previousChildren,
                                            ?currentChild,
                                          ],
                                        );
                                      },
                                  transitionBuilder: (child, animation) {
                                    return SizeTransition(
                                      axis: Axis.horizontal,
                                      sizeFactor: animation,
                                      alignment: Alignment.bottomLeft,
                                      child: ScaleTransition(
                                        scale: Tween<double>(
                                          begin: 0.85,
                                          end: 1.0,
                                        ).animate(animation),
                                        alignment: Alignment.center,
                                        child: FadeTransition(
                                          opacity: animation,
                                          child: child,
                                        ),
                                      ),
                                    );
                                  },
                                  child: showSend
                                      ? Padding(
                                          key: const ValueKey('send_btn'),
                                          padding: const EdgeInsets.only(
                                            bottom: 3.5,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const SizedBox(width: 8),
                                              Semantics(
                                                button: true,
                                                label: 'Send message',
                                                child: Tooltip(
                                                  message: 'Send message',
                                                  child: Container(
                                                    width: 44,
                                                    height: 44,
                                                    decoration: BoxDecoration(
                                                      color: isDark
                                                          ? AppColors
                                                                .interactiveFocus
                                                          : colorScheme.primary,
                                                      shape: BoxShape.circle,
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: Colors.black
                                                              .withValues(
                                                                alpha: isDark
                                                                    ? 0.3
                                                                    : 0.12,
                                                              ),
                                                          blurRadius: 16,
                                                          offset: const Offset(
                                                            0,
                                                            4,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    child: AnimatedSendButton(
                                                      onTap: sendMessage,
                                                      backgroundColor:
                                                          Colors.transparent,
                                                      pressedColor: isDark
                                                          ? AppColors
                                                                .interactiveContainer
                                                          : null,
                                                      iconColor: isDark
                                                          ? AppColors
                                                                .textPrimary
                                                          : colorScheme
                                                                .onPrimary,
                                                      iconSize: 20.0,
                                                      radius: 22.0,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      : const SizedBox.shrink(
                                          key: ValueKey('empty'),
                                        ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(context.dp(14)),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(8),
            vertical: context.dp(7),
          ),
          child: Row(
            children: [
              Container(
                width: context.dp(34),
                height: context.dp(34),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(context.dp(10)),
                ),
                child: Icon(icon, color: color, size: context.dp(18)),
              ),
              SizedBox(width: context.dp(10)),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.sp(14),
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.textPrimary
                        : colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB'];
    var i = (bytes > 0) ? (bytes / 1024).floor().toString().length ~/ 3 : 0;
    if (i >= suffixes.length) i = suffixes.length - 1;
    double size = bytes / (1 << (10 * i));
    return '${size.toStringAsFixed(1)} ${suffixes[i]}';
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    showCustomSnackBar(context, message, type: SnackBarType.error);
  }

  Future<void> _startDownload(
    String url,
    String fileType, {
    String? originalFileName,
  }) async {
    if (kIsWeb) return;
    setState(() {
      _downloadProgress[url] = 0.0;
    });

    final path = await LocalStorageService.downloadAndSaveFile(url, fileType, (
      progress,
    ) {
      if (mounted) {
        setState(() {
          _downloadProgress[url] = progress;
        });
      }
    }, originalFileName: originalFileName);

    if (mounted) {
      setState(() {
        _downloadProgress.remove(url);
        if (path != null) {
          _localFilePaths[url] = path;
        }
      });
      if (path == null) {
        _showErrorSnackBar('Download failed');
      }
    }
  }

  IconData _getUploadIcon(String? type) {
    switch (type) {
      case 'image':
        return Icons.image_rounded;
      case 'video':
        return Icons.video_library_rounded;
      case 'audio':
        return Icons.audiotrack_rounded;
      case 'document':
        return Icons.description_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  String? _getVideoThumbnailUrl(String videoUrl) {
    if (videoUrl.startsWith('http://')) {
      videoUrl = 'https://${videoUrl.substring(7)}';
    }
    if (videoUrl.contains('res.cloudinary.com')) {
      final int lastDot = videoUrl.lastIndexOf('.');
      if (lastDot != -1) {
        return '${videoUrl.substring(0, lastDot)}.jpg';
      }
    }
    return null;
  }

  Widget _buildVideoPlaceholderFallback(
    ColorScheme colorScheme,
    String fileName,
    String fileSize,
  ) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primaryContainer,
            colorScheme.surfaceContainerHighest,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.videocam_rounded, size: 40, color: Colors.red),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                fileSize,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openBottomMediaPicker() async {
    _setAttachmentMenuOpen(false);
    setState(() {
      _showEmojiPicker = false;
      _focusNode.unfocus();
    });

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetHeight = (MediaQuery.sizeOf(context).height * 0.78).clamp(
      360.0,
      700.0,
    );
    final AppAsset? selectedAsset = await showModalBottomSheet<AppAsset>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      barrierColor: AppColors.modalScrim(isDark),
      backgroundColor: Colors.transparent,
      elevation: 0,
      constraints: const BoxConstraints(maxWidth: 680),
      builder: (context) => SizedBox(
        height: sheetHeight,
        child: const AssetManagerScreen(isPicker: true, title: 'Send Media'),
      ),
    );

    if (selectedAsset != null) {
      _sendAsset(selectedAsset);
    }
  }

  Future<void> _openCameraCapture() async {
    _setAttachmentMenuOpen(false);
    setState(() {
      _showEmojiPicker = false;
      _focusNode.unfocus();
    });

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (context) => const CustomCameraScreen()),
    );

    if (result == null || result['file'] == null) return;

    final XFile file = result['file'] as XFile;
    final String type = result['type'] as String;

    final fileStat = await File(file.path).stat();
    final appAsset = AppAsset(
      id: file.path,
      imageUrl: file.path,
      title: file.name,
      category: 'Camera',
      type: type == 'photo' ? 'image' : 'video',
      date: DateTime.now(),
      size: _formatFileSize(fileStat.size),
      duration: '',
    );
    _sendAsset(appAsset);
  }

  Future<void> _sendAsset(AppAsset asset) async {
    if (_isUploading) return;
    final isVideo = asset.type == 'video';

    try {
      final file = File(asset.id);
      if (!await file.exists()) return;

      final bytes = await file.readAsBytes();
      final fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${asset.title.replaceAll(' ', '_')}';

      setState(() {
        _isUploading = true;
        _uploadCancelled = false;
        _uploadingFileName = asset.title;
        _uploadingFileSize = _formatFileSize(bytes.length);
        _uploadingFileType = asset.type;
        _uploadProgress = 0.0;
      });

      String? localPath;
      if (!kIsWeb) {
        localPath = await LocalStorageService.saveFileLocally(
          fileName,
          bytes,
          asset.type,
        );
      }

      final uploadResult = await CloudinaryService.uploadFile(
        fileBytes: localPath == null ? bytes : null,
        filePath: localPath,
        folderPath: isVideo ? 'cuqter_media/Video' : 'cuqter_media/Photo',
        fileName: fileName,
        resourceType: isVideo ? 'video' : 'image',
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _uploadProgress = progress;
            });
          }
        },
      );

      if (_uploadCancelled) return;

      if (uploadResult != null && uploadResult['url'] != null) {
        final String fileUrl = uploadResult['url']!;
        if (localPath != null) {
          _localFilePaths[fileUrl] = localPath;
        }
        String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
        final replyParams = _getReplyParams();
        _clearReply();
        await _messageService.sendMessage(
          chatId: chatId,
          senderId: _auth.currentUser!.uid,
          receiverId: widget.receiverId,
          text: '$fileUrl|${_formatFileSize(bytes.length)}',
          type: asset.type,
          replyToId: replyParams['replyToId'],
          replyToText: replyParams['replyToText'],
          replyToSenderId: replyParams['replyToSenderId'],
          replyToType: replyParams['replyToType'],
        );
      } else {
        if (!_uploadCancelled) {
          _showErrorSnackBar('Failed to upload ${asset.type} to Cloudinary');
        }
      }
    } catch (e) {
      if (!_uploadCancelled) {
        _showErrorSnackBar('Error sending ${asset.type}: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  Future<void> _sendAudio() async {
    if (_isUploading) return;
    _setAttachmentMenuOpen(false);

    try {
      FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.audio,
      );
      if (result == null) return;

      PlatformFile file = result.files.first;
      final Uint8List bytes;
      if (file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      } else {
        bytes = await file.readAsBytes();
      }

      final fileBytes = bytes;

      setState(() {
        _isUploading = true;
        _uploadCancelled = false;
        _uploadingFileName = file.name;
        _uploadingFileSize = _formatFileSize(fileBytes.length);
        _uploadingFileType = 'audio';
        _uploadProgress = 0.0;
      });

      String fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${file.name.replaceAll(' ', '_')}';

      String? localPath;
      if (!kIsWeb) {
        localPath = await LocalStorageService.saveFileLocally(
          fileName,
          fileBytes,
          'audio',
        );
      }

      final uploadResult = await CloudinaryService.uploadFile(
        fileBytes: localPath == null ? fileBytes : null,
        filePath: localPath,
        folderPath: 'cuqter_media/Audio',
        fileName: fileName,
        resourceType: 'video',
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _uploadProgress = progress;
            });
          }
        },
      );

      if (_uploadCancelled) return;

      if (uploadResult != null && uploadResult['url'] != null) {
        final String fileUrl = uploadResult['url']!;
        if (localPath != null) {
          _localFilePaths[fileUrl] = localPath;
        }
        String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
        final replyParams = _getReplyParams();
        _clearReply();
        await _messageService.sendMessage(
          chatId: chatId,
          senderId: _auth.currentUser!.uid,
          receiverId: widget.receiverId,
          text: '$fileUrl|${_formatFileSize(fileBytes.length)}',
          type: 'audio',
          replyToId: replyParams['replyToId'],
          replyToText: replyParams['replyToText'],
          replyToSenderId: replyParams['replyToSenderId'],
          replyToType: replyParams['replyToType'],
        );
      } else {
        if (!_uploadCancelled) {
          _showErrorSnackBar('Failed to upload audio to Cloudinary');
        }
      }
    } catch (e) {
      if (!_uploadCancelled) {
        _showErrorSnackBar('Error sending audio: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  Future<void> _sendDocument() async {
    if (_isUploading) return;
    _setAttachmentMenuOpen(false);

    try {
      FilePickerResult? result = await FilePicker.pickFiles(type: FileType.any);
      if (result == null) return;

      PlatformFile file = result.files.first;
      final Uint8List bytes = await file.readAsBytes();

      final fileBytes = bytes;

      setState(() {
        _isUploading = true;
        _uploadCancelled = false;
        _uploadingFileName = file.name;
        _uploadingFileSize = _formatFileSize(fileBytes.length);
        _uploadingFileType = 'document';
        _uploadProgress = 0.0;
      });

      String fileName =
          '${DateTime.now().millisecondsSinceEpoch}_${file.name.replaceAll(' ', '_')}';

      String? localPath;
      if (!kIsWeb) {
        localPath = await LocalStorageService.saveFileLocally(
          fileName,
          fileBytes,
          'document',
        );
      }

      final uploadResult = await CloudinaryService.uploadFile(
        fileBytes: localPath == null ? fileBytes : null,
        filePath: localPath,
        folderPath: 'cuqter_media/Document',
        fileName: fileName,
        resourceType: 'auto',
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _uploadProgress = progress;
            });
          }
        },
      );

      if (_uploadCancelled) return;

      if (uploadResult != null && uploadResult['url'] != null) {
        final String fileUrl = uploadResult['url']!;
        if (localPath != null) {
          _localFilePaths[fileUrl] = localPath;
        }
        String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
        final replyParams = _getReplyParams();
        _clearReply();
        await _messageService.sendMessage(
          chatId: chatId,
          senderId: _auth.currentUser!.uid,
          receiverId: widget.receiverId,
          text: '$fileUrl|${_formatFileSize(fileBytes.length)}|${file.name}',
          type: 'document',
          replyToId: replyParams['replyToId'],
          replyToText: replyParams['replyToText'],
          replyToSenderId: replyParams['replyToSenderId'],
          replyToType: replyParams['replyToType'],
        );
      } else {
        if (!_uploadCancelled) {
          _showErrorSnackBar('Failed to upload document to Cloudinary');
        }
      }
    } catch (e) {
      if (!_uploadCancelled) {
        _showErrorSnackBar('Error sending document: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  Future<void> _sendLocation() async {
    _setAttachmentMenuOpen(false);

    try {
      // Request and check location permission on all platforms (including web)
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showErrorSnackBar(
            'Location permission denied. Please allow location access.',
          );
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (!kIsWeb) {
          // On mobile, guide user to app settings
          _showErrorSnackBar(
            'Location permission permanently denied. Please enable it in app settings.',
          );
          await Geolocator.openAppSettings();
        } else {
          _showErrorSnackBar(
            'Location permission is blocked. Please allow location in your browser settings.',
          );
        }
        return;
      }

      if (!kIsWeb) {
        bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          _showErrorSnackBar(
            'Location services are disabled. Please enable GPS.',
          );
          return;
        }
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      String chatId = getChatId(_auth.currentUser!.uid, widget.receiverId);
      final replyParams = _getReplyParams();
      _clearReply();
      await _messageService.sendMessage(
        chatId: chatId,
        senderId: _auth.currentUser!.uid,
        receiverId: widget.receiverId,
        text: '${position.latitude},${position.longitude}',
        type: 'location',
        replyToId: replyParams['replyToId'],
        replyToText: replyParams['replyToText'],
        replyToSenderId: replyParams['replyToSenderId'],
        replyToType: replyParams['replyToType'],
      );
    } catch (e) {
      _showErrorSnackBar('Error getting location: $e');
    }
  }

  Future<void> _sendSharedPayload({
    required String type,
    required String text,
  }) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;
    final chatId = getChatId(currentUser.uid, widget.receiverId);
    final replyParams = _getReplyParams();
    _clearReply();
    await _messageService.sendMessage(
      chatId: chatId,
      senderId: currentUser.uid,
      receiverId: widget.receiverId,
      text: text,
      type: type,
      replyToId: replyParams['replyToId'],
      replyToText: replyParams['replyToText'],
      replyToSenderId: replyParams['replyToSenderId'],
      replyToType: replyParams['replyToType'],
    );
  }

  void _openContactShareSheet() {
    _setAttachmentMenuOpen(false);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (_) => ShareContactBottomSheet(
        onSend: (contact) {
          _sendSharedPayload(type: 'contact', text: contact.toJsonString());
        },
      ),
    );
  }

  void _openUserShareSheet() {
    _setAttachmentMenuOpen(false);
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (_) => ShareUserBottomSheet(
        currentUserId: currentUser.uid,
        onUserSelected: (user) {
          _sendSharedPayload(type: 'user', text: user.toJsonString());
        },
      ),
    );
  }

  String _getFileNameFromUrl(String url) {
    try {
      String decoded = Uri.decodeFull(url);
      String filename = decoded.split('/').last.split('?').first;

      // Clean up double extensions if any (e.g. "my_video.mp4.mp4" -> "my_video.mp4")
      final List<String> parts = filename.split('.');
      if (parts.length > 2 &&
          parts[parts.length - 1].toLowerCase() ==
              parts[parts.length - 2].toLowerCase()) {
        filename = parts.sublist(0, parts.length - 1).join('.');
      }

      final int underscoreIdx = filename.indexOf('_');
      if (underscoreIdx != -1 && underscoreIdx < 15) {
        final prefix = filename.substring(0, underscoreIdx);
        if (RegExp(r'^\d+$').hasMatch(prefix)) {
          return filename.substring(underscoreIdx + 1);
        }
      }
      return filename;
    } catch (_) {
      return 'Shared File';
    }
  }

  Widget _buildDownloadPlaceholder({
    required ColorScheme colorScheme,
    required String url,
    required String fileType,
    required String fileName,
    required String fileSize,
    required bool isMe,
    String? originalFileName,
  }) {
    final bool isDownloading = _downloadProgress.containsKey(url);
    final double progress = _downloadProgress[url] ?? 0.0;

    IconData typeIcon;
    switch (fileType) {
      case 'image':
        typeIcon = Icons.image_rounded;
        break;
      case 'video':
        typeIcon = Icons.video_library_rounded;
        break;
      case 'audio':
        typeIcon = Icons.audiotrack_rounded;
        break;
      default:
        typeIcon = Icons.description_rounded;
    }

    return Container(
      constraints: BoxConstraints(
        maxWidth: (MediaQuery.sizeOf(context).width * 0.64).clamp(180.0, 260.0),
      ),
      padding: EdgeInsets.all(context.dp(10)),
      decoration: BoxDecoration(
        color: isMe
            ? colorScheme.primaryContainer.withValues(alpha: 0.5)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMe
              ? colorScheme.primary.withValues(alpha: 0.15)
              : colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          isDownloading
              ? SizedBox(
                  width: 36,
                  height: 36,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3.0,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isMe
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.primary,
                        ),
                        backgroundColor:
                            (isMe
                                    ? colorScheme.onPrimaryContainer
                                    : colorScheme.primary)
                                .withValues(alpha: 0.2),
                      ),
                      Text(
                        '${(progress * 100).toInt()}',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: isMe
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                )
              : Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color:
                        (isMe
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.primary)
                            .withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    typeIcon,
                    color: isMe
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.primary,
                    size: 20,
                  ),
                ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isMe
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  fileSize.isNotEmpty ? fileSize : 'Media File',
                  style: TextStyle(
                    fontSize: 11,
                    color: isMe
                        ? colorScheme.onPrimaryContainer.withValues(alpha: 0.7)
                        : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!isDownloading)
            IconButton(
              icon: Icon(
                Icons.download_rounded,
                color: isMe
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.primary,
              ),
              onPressed: () => _startDownload(
                url,
                fileType,
                originalFileName: originalFileName,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openLocalFile(String localPath) async {
    try {
      final result = await OpenFilex.open(localPath);
      if (result.type != ResultType.done) {
        // Fallback: use Share sheet which acts as an app chooser
        await SharePlus.instance.share(
          ShareParams(files: [XFile(localPath)], text: 'Open document'),
        );
      }
    } catch (e) {
      _showErrorSnackBar('Error opening file: $e');
    }
  }

  Widget _buildDownloadPlaceholderCard(
    String url,
    String fileType,
    String fileSize,
    ColorScheme colorScheme,
    bool isMe,
    String timeText,
    bool isRead, {
    String? originalFileName,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildDownloadPlaceholder(
          colorScheme: colorScheme,
          url: url,
          fileType: fileType,
          fileName: originalFileName?.isNotEmpty == true
              ? originalFileName!
              : _getFileNameFromUrl(url),
          fileSize: fileSize,
          isMe: isMe,
          originalFileName: originalFileName,
        ),
        const SizedBox(height: 4),
        _buildTimeAndStatusRow(
          isMe,
          colorScheme,
          timeText,
          isRead,
          isOverMedia: false,
        ),
      ],
    );
  }

  Widget _buildLocalImageBubble(
    String localPath,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
    String text,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FullScreenProfilePicPage(
                  imageUrl: localPath,
                  heroTag: text,
                ),
              ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Hero(
                tag: text,
                child: Image.file(
                  File(localPath),
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      height: 100,
                      color: colorScheme.surfaceContainerHighest,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error_outline, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Failed to load cached image'),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        _buildTimeAndStatusRow(
          isMe,
          colorScheme,
          timeText,
          isRead,
          isOverMedia: true,
        ),
      ],
    );
  }

  Widget _buildLocalVideoBubble(
    String localPath,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
    String text,
    String fileName,
    String fileSize,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FullScreenVideoPage(
                  videoUrl: text,
                  localFilePath: localPath,
                ),
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: context.dp(185),
                  width: double.infinity,
                  color: colorScheme.surfaceContainerHighest,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_getVideoThumbnailUrl(text) != null)
                        Image.network(
                          Uri.encodeFull(
                            Uri.decodeFull(_getVideoThumbnailUrl(text)!),
                          ),
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              color: colorScheme.surfaceContainerHighest,
                              child: const Center(
                                child: CircularProgressIndicator(),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return _buildVideoPlaceholderFallback(
                              colorScheme,
                              fileName,
                              fileSize,
                            );
                          },
                        )
                      else
                        _buildVideoPlaceholderFallback(
                          colorScheme,
                          fileName,
                          fileSize,
                        ),
                      Container(color: Colors.black.withValues(alpha: 0.35)),
                      Positioned(
                        left: 12,
                        bottom: 12,
                        right: 12,
                        child: Text(
                          fileSize,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            shadows: [
                              Shadow(
                                offset: Offset(0, 1),
                                blurRadius: 3,
                                color: Colors.black54,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 30,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        _buildTimeAndStatusRow(
          isMe,
          colorScheme,
          timeText,
          isRead,
          isOverMedia: true,
        ),
      ],
    );
  }

  Widget _buildLocalAudioBubble(
    String localPath,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
    String fileName,
    String fileSize,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InlineAudioPlayer(
          source: localPath,
          isLocal: true,
          colorScheme: colorScheme,
          isMe: isMe,
          fileName: fileName,
          fileSize: fileSize,
          titlePrefix: 'Cached Audio',
        ),
        const SizedBox(height: 6),
        _buildTimeAndStatusRow(isMe, colorScheme, timeText, isRead),
      ],
    );
  }

  Widget _buildLocalDocumentBubble(
    String localPath,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
    String fileName,
    String fileSize,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () {
            _openLocalFile(localPath);
          },
          borderRadius: BorderRadius.circular(12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.description_rounded,
                  color: Colors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isMe
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      fileSize.isNotEmpty
                          ? 'Cached Document • $fileSize'
                          : 'Cached Document',
                      style: TextStyle(
                        fontSize: 11,
                        color: isMe
                            ? colorScheme.onPrimaryContainer.withValues(
                                alpha: 0.7,
                              )
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        _buildTimeAndStatusRow(isMe, colorScheme, timeText, isRead),
      ],
    );
  }

  // ── Network / Remote bubble builders (no local copy) ──────────────────────

  /// Like WhatsApp: images load from network automatically
  Widget _buildNetworkImageBubble(
    String url,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
  ) {
    final String safeUrl = Uri.encodeFull(
      Uri.decodeFull(
        url.startsWith('http://') ? 'https://${url.substring(7)}' : url,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    FullScreenProfilePicPage(imageUrl: url, heroTag: url),
              ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Hero(
                tag: url,
                child: CachedNetworkImage(
                  imageUrl: safeUrl,
                  fit: BoxFit.contain,
                  placeholder: (context, url) => Container(
                    height: 150,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    height: 100,
                    color: colorScheme.surfaceContainerHighest,
                    child: const Center(
                      child: Icon(
                        Icons.broken_image_rounded,
                        color: Colors.grey,
                        size: 40,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        _buildTimeAndStatusRow(
          isMe,
          colorScheme,
          timeText,
          isRead,
          isOverMedia: true,
        ),
      ],
    );
  }

  Widget _buildWebImageBubble(
    String text,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    FullScreenProfilePicPage(imageUrl: text, heroTag: text),
              ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Hero(
                tag: text,
                child: Image.network(
                  Uri.encodeFull(
                    Uri.decodeFull(
                      text.startsWith('http://')
                          ? 'https://${text.substring(7)}'
                          : text,
                    ),
                  ),
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, loadingProgress) {
                    if (loadingProgress == null) return child;
                    return Container(
                      height: 150,
                      color: colorScheme.surfaceContainerHighest,
                      child: const Center(child: CircularProgressIndicator()),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      height: 100,
                      color: colorScheme.surfaceContainerHighest,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error_outline, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Failed to load image'),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        _buildTimeAndStatusRow(
          isMe,
          colorScheme,
          timeText,
          isRead,
          isOverMedia: true,
        ),
      ],
    );
  }

  Widget _buildWebVideoBubble(
    String text,
    String fileName,
    String fileSize,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FullScreenVideoPage(videoUrl: text),
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: context.dp(185),
                  width: double.infinity,
                  color: colorScheme.surfaceContainerHighest,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_getVideoThumbnailUrl(text) != null)
                        Image.network(
                          Uri.encodeFull(
                            Uri.decodeFull(_getVideoThumbnailUrl(text)!),
                          ),
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              color: colorScheme.surfaceContainerHighest,
                              child: const Center(
                                child: CircularProgressIndicator(),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return _buildVideoPlaceholderFallback(
                              colorScheme,
                              fileName,
                              fileSize,
                            );
                          },
                        )
                      else
                        _buildVideoPlaceholderFallback(
                          colorScheme,
                          fileName,
                          fileSize,
                        ),
                      Container(color: Colors.black.withValues(alpha: 0.35)),
                      Positioned(
                        left: 12,
                        bottom: 12,
                        right: 12,
                        child: Text(
                          fileSize,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            shadows: [
                              Shadow(
                                offset: Offset(0, 1),
                                blurRadius: 3,
                                color: Colors.black54,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 30,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        _buildTimeAndStatusRow(
          isMe,
          colorScheme,
          timeText,
          isRead,
          isOverMedia: true,
        ),
      ],
    );
  }

  Widget _buildWebAudioBubble(
    String text,
    String fileName,
    String fileSize,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InlineAudioPlayer(
          source: text,
          isLocal: false,
          colorScheme: colorScheme,
          isMe: isMe,
          fileName: fileName,
          fileSize: fileSize,
          titlePrefix: 'Audio',
        ),
        const SizedBox(height: 6),
        _buildTimeAndStatusRow(isMe, colorScheme, timeText, isRead),
      ],
    );
  }

  Future<void> _downloadWebDocument(String url, String fileName) async {
    if (_downloadProgress.containsKey(url)) return;
    setState(() {
      _downloadProgress[url] = 0.0;
    });

    try {
      await downloadFileOnWeb(
        url: url,
        fileName: fileName,
        onProgress: (progress) {
          if (mounted) {
            setState(() {
              _downloadProgress[url] = progress;
            });
          }
        },
      );
    } catch (e) {
      debugPrint('Web document download failed: $e');
      if (mounted) {
        _showErrorSnackBar('Download failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloadProgress.remove(url);
        });
      }
    }
  }

  Widget _buildWebDocumentBubble(
    String text,
    String fileName,
    String fileSize,
    ColorScheme colorScheme,
    String timeText,
    bool isMe,
    bool isRead,
  ) {
    final bool isDownloading = _downloadProgress.containsKey(text);
    final double progress = _downloadProgress[text] ?? 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () {
            if (!isDownloading) {
              _downloadWebDocument(text, fileName);
            }
          },
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.description_rounded,
                    color: Colors.blue,
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (MediaQuery.sizeOf(context).width * 0.45).clamp(
                        120.0,
                        200.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isMe
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          fileSize.isNotEmpty
                              ? 'Document • $fileSize'
                              : 'Document',
                          style: TextStyle(
                            fontSize: 11,
                            color: isMe
                                ? colorScheme.onPrimaryContainer.withValues(
                                    alpha: 0.7,
                                  )
                                : colorScheme.onSurfaceVariant.withValues(
                                    alpha: 0.7,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (isDownloading)
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: progress > 0 ? progress : null,
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isMe
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.primary,
                          ),
                        ),
                        if (progress > 0)
                          Text(
                            '${(progress * 100).toInt()}%',
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                              color: isMe
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  IconButton(
                    icon: Icon(
                      Icons.download_rounded,
                      size: 22,
                      color: isMe
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.primary,
                    ),
                    onPressed: () => _downloadWebDocument(text, fileName),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        _buildTimeAndStatusRow(isMe, colorScheme, timeText, isRead),
      ],
    );
  }

  void _triggerFileCheck(String text, String type, {String? originalFileName}) {
    if (!_checkingFiles.contains(text)) {
      _checkingFiles.add(text);
      LocalStorageService.checkFileExists(
        text,
        type,
        originalFileName: originalFileName,
      ).then((path) {
        if (mounted) {
          setState(() {
            _localFilePaths[text] = path;
            _checkingFiles.remove(text);
          });
        }
      });
    }
  }

  Widget _buildReplyQuoteWidget({
    required String senderName,
    required String text,
    required String type,
    required bool isMe,
    required ColorScheme colorScheme,
  }) {
    IconData? typeIcon;
    String displayPreview = text;

    if (type != 'text' &&
        type != 'location' &&
        type != 'contact' &&
        type != 'user') {
      final List<String> parts = text.split('|');
      final String fileUrl = parts[0];
      displayPreview = _getFileNameFromUrl(fileUrl);
    }

    switch (type) {
      case 'image':
        typeIcon = Icons.image_rounded;
        displayPreview = displayPreview.isEmpty ? 'Photo' : displayPreview;
        break;
      case 'video':
        typeIcon = Icons.videocam_rounded;
        displayPreview = displayPreview.isEmpty ? 'Video' : displayPreview;
        break;
      case 'audio':
        typeIcon = Icons.audiotrack_rounded;
        displayPreview = displayPreview.isEmpty ? 'Audio file' : displayPreview;
        break;
      case 'document':
        typeIcon = Icons.description_rounded;
        displayPreview = displayPreview.isEmpty ? 'Document' : displayPreview;
        break;
      case 'location':
        typeIcon = Icons.location_on_rounded;
        displayPreview = 'Location';
        break;
      case 'contact':
        final contact = SharedContactPayload.tryParse(text);
        typeIcon = Icons.contacts_rounded;
        displayPreview = contact != null ? contact.displayLabel : 'Contact';
        break;
      case 'user':
        final user = SharedUserPayload.tryParse(text);
        typeIcon = Icons.person_outline_rounded;
        displayPreview = user != null ? user.displayLabel : 'Cuqter User';
        break;
      case 'video_call':
      case 'voice_call':
        typeIcon = type == 'video_call'
            ? Icons.videocam_rounded
            : Icons.call_rounded;
        displayPreview = type == 'video_call' ? 'Video Call' : 'Voice Call';
        break;
    }

    final Color verticalLineColor = isMe
        ? colorScheme.onPrimaryContainer.withValues(alpha: 0.8)
        : colorScheme.primary;

    final Color bgColor = isMe
        ? colorScheme.onPrimary.withValues(alpha: 0.12)
        : colorScheme.primary.withValues(alpha: 0.08);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.all(Radius.circular(8)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(width: 4, color: verticalLineColor),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 6.0,
                  horizontal: 4.0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      senderName,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isMe
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (typeIcon != null) ...[
                          Icon(
                            typeIcon,
                            size: 14,
                            color: isMe
                                ? colorScheme.onPrimaryContainer.withValues(
                                    alpha: 0.7,
                                  )
                                : colorScheme.onSurfaceVariant.withValues(
                                    alpha: 0.7,
                                  ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            displayPreview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: isMe
                                  ? colorScheme.onPrimaryContainer.withValues(
                                      alpha: 0.8,
                                    )
                                  : colorScheme.onSurfaceVariant.withValues(
                                      alpha: 0.8,
                                    ),
                            ),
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
    );
  }

  Widget _buildExternalReplyWidget({
    required Map<String, dynamic> message,
    required bool isMe,
    required ColorScheme colorScheme,
  }) {
    final String replyToText = message['replyToText'] ?? '';
    final String replyToSenderId = message['replyToSenderId'] ?? '';
    final String replyToType = message['replyToType'] ?? 'text';

    final bool isReplyMe = replyToSenderId == _auth.currentUser!.uid;
    final String replySenderName = isReplyMe ? 'You' : widget.receiverName;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                width: 1.5,
              ),
            ),
            child: _buildReplyQuoteWidget(
              senderName: replySenderName,
              text: replyToText,
              type: replyToType,
              isMe: isMe,
              colorScheme: colorScheme,
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              left: isMe ? 0 : 20,
              right: isMe ? 20 : 0,
              top: 2,
              bottom: 2,
            ),
            child: SizedBox(
              width: 24,
              height: 20,
              child: CustomPaint(
                painter: CurvedReplyArrowPainter(
                  isMe: isMe,
                  color: colorScheme.primary.withValues(alpha: 0.7),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRawMessageBubbleBody({
    required Map<String, dynamic> message,
    required bool isMe,
    required ColorScheme colorScheme,
    required String timeText,
    required bool isRead,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final String type = message['type'] ?? 'text';
    final String rawText = message['text'] ?? '';
    final List<String> parts = rawText.split('|');
    final String text = parts[0];
    final String fileSize = parts.length > 1 ? parts[1] : '';
    final String originalFileName = parts.length > 2 ? parts[2] : '';

    switch (type) {
      case 'image':
        if (kIsWeb) {
          return _buildWebImageBubble(
            text,
            colorScheme,
            timeText,
            isMe,
            isRead,
          );
        }
        final bool isDownloadingImage = _downloadProgress.containsKey(text);
        if (isDownloadingImage) {
          return _buildDownloadPlaceholderCard(
            text,
            'image',
            fileSize,
            colorScheme,
            isMe,
            timeText,
            isRead,
          );
        }
        if (_localFilePaths.containsKey(text)) {
          final String? localPath = _localFilePaths[text];
          if (localPath != null) {
            return _buildLocalImageBubble(
              localPath,
              colorScheme,
              timeText,
              isMe,
              isRead,
              text,
            );
          } else {
            return _buildNetworkImageBubble(
              text,
              colorScheme,
              timeText,
              isMe,
              isRead,
            );
          }
        }
        _triggerFileCheck(text, 'image');
        return _buildNetworkImageBubble(
          text,
          colorScheme,
          timeText,
          isMe,
          isRead,
        );

      case 'video':
        String fileName = _getFileNameFromUrl(text);
        if (kIsWeb) {
          return _buildWebVideoBubble(
            text,
            fileName,
            fileSize,
            colorScheme,
            timeText,
            isMe,
            isRead,
          );
        }
        final bool isDownloadingVideo = _downloadProgress.containsKey(text);
        if (isDownloadingVideo) {
          return _buildDownloadPlaceholderCard(
            text,
            'video',
            fileSize,
            colorScheme,
            isMe,
            timeText,
            isRead,
          );
        }
        if (_localFilePaths.containsKey(text)) {
          final String? localPath = _localFilePaths[text];
          if (localPath != null) {
            return _buildLocalVideoBubble(
              localPath,
              colorScheme,
              timeText,
              isMe,
              isRead,
              text,
              fileName,
              fileSize,
            );
          } else {
            return _buildDownloadPlaceholderCard(
              text,
              'video',
              fileSize,
              colorScheme,
              isMe,
              timeText,
              isRead,
            );
          }
        }
        _triggerFileCheck(text, 'video');
        return _buildDownloadPlaceholderCard(
          text,
          'video',
          fileSize,
          colorScheme,
          isMe,
          timeText,
          isRead,
        );

      case 'audio':
        String fileName = _getFileNameFromUrl(text);
        if (kIsWeb) {
          return _buildWebAudioBubble(
            text,
            fileName,
            fileSize,
            colorScheme,
            timeText,
            isMe,
            isRead,
          );
        }
        final bool isDownloadingAudio = _downloadProgress.containsKey(text);
        if (isDownloadingAudio) {
          return _buildDownloadPlaceholderCard(
            text,
            'audio',
            fileSize,
            colorScheme,
            isMe,
            timeText,
            isRead,
          );
        }
        if (_localFilePaths.containsKey(text)) {
          final String? localPath = _localFilePaths[text];
          if (localPath != null) {
            return _buildLocalAudioBubble(
              localPath,
              colorScheme,
              timeText,
              isMe,
              isRead,
              fileName,
              fileSize,
            );
          } else {
            return _buildDownloadPlaceholderCard(
              text,
              'audio',
              fileSize,
              colorScheme,
              isMe,
              timeText,
              isRead,
            );
          }
        }
        _triggerFileCheck(text, 'audio');
        return _buildDownloadPlaceholderCard(
          text,
          'audio',
          fileSize,
          colorScheme,
          isMe,
          timeText,
          isRead,
        );

      case 'document':
        String fileName = originalFileName.isNotEmpty
            ? originalFileName
            : _getFileNameFromUrl(text);
        if (kIsWeb) {
          return _buildWebDocumentBubble(
            text,
            fileName,
            fileSize,
            colorScheme,
            timeText,
            isMe,
            isRead,
          );
        }
        final bool isDownloadingDocument = _downloadProgress.containsKey(text);
        if (isDownloadingDocument) {
          return _buildDownloadPlaceholderCard(
            text,
            'document',
            fileSize,
            colorScheme,
            isMe,
            timeText,
            isRead,
            originalFileName: fileName,
          );
        }
        if (_localFilePaths.containsKey(text)) {
          final String? localPath = _localFilePaths[text];
          if (localPath != null) {
            return _buildLocalDocumentBubble(
              localPath,
              colorScheme,
              timeText,
              isMe,
              isRead,
              fileName,
              fileSize,
            );
          } else {
            return _buildDownloadPlaceholderCard(
              text,
              'document',
              fileSize,
              colorScheme,
              isMe,
              timeText,
              isRead,
              originalFileName: fileName,
            );
          }
        }
        _triggerFileCheck(text, 'document', originalFileName: fileName);
        return _buildDownloadPlaceholderCard(
          text,
          'document',
          fileSize,
          colorScheme,
          isMe,
          timeText,
          isRead,
          originalFileName: fileName,
        );

      case 'location':
        List<String> latLng = text.split(',');
        String displayCoords = text;
        if (latLng.length == 2) {
          displayCoords =
              '${double.tryParse(latLng[0])?.toStringAsFixed(4) ?? latLng[0]}, ${double.tryParse(latLng[1])?.toStringAsFixed(4) ?? latLng[1]}';
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () {
                _launchLocation(text);
              },
              borderRadius: BorderRadius.circular(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: (MediaQuery.sizeOf(context).width * 0.64).clamp(
                      190.0,
                      260.0,
                    ),
                  ),
                  decoration: BoxDecoration(
                    color: isMe
                        ? colorScheme.primaryContainer.withValues(alpha: 0.5)
                        : colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.5,
                          ),
                    border: Border.all(
                      color: isMe
                          ? colorScheme.primary.withValues(alpha: 0.15)
                          : colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (latLng.length == 2)
                        SizedBox(
                          height: context.dp(140),
                          width: double.infinity,
                          child: Image.network(
                            'https://static-maps.yandex.ru/1.x/?ll=${latLng[1].trim()},${latLng[0].trim()}&z=15&l=map&size=450,250&pt=${latLng[1].trim()},${latLng[0].trim()},pm2rdm',
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return Container(
                                color: colorScheme.surfaceContainerHighest,
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: colorScheme.surfaceContainerHighest,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.map_rounded,
                                      size: 36,
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Map Preview Unavailable',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.teal.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.location_on_rounded,
                                color: Colors.teal,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Shared Location',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: isMe
                                          ? colorScheme.onPrimaryContainer
                                          : colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    displayCoords,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isMe
                                          ? colorScheme.onPrimaryContainer
                                                .withValues(alpha: 0.7)
                                          : colorScheme.onSurfaceVariant
                                                .withValues(alpha: 0.7),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            _buildTimeAndStatusRow(
              isMe,
              colorScheme,
              timeText,
              isRead,
              isOverMedia: false,
            ),
          ],
        );

      case 'contact':
        final contact =
            SharedContactPayload.tryParse(text) ??
            SharedContactPayload(name: 'Contact', phone: text);
        return SharedContactBubbleCard(
          contact: contact,
          isMe: isMe,
          timeText: timeText,
          isRead: isRead,
        );

      case 'user':
        final userPayload = SharedUserPayload.tryParse(text);
        if (userPayload == null) {
          return Text(text);
        }
        return SharedUserBubbleCard(
          user: userPayload,
          isMe: isMe,
          timeText: timeText,
          isRead: isRead,
          onViewProfile: () {
            if (widget.isDesktop && widget.onViewProfile != null) {
              widget.onViewProfile!(
                userPayload.uid,
                userPayload.name,
                userPayload.username,
                userPayload.bio,
                userPayload.profilepic,
              );
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => UserProfilePage(
                    userId: userPayload.uid,
                    name: userPayload.name,
                    username: userPayload.username,
                    bio: userPayload.bio,
                    profilepic: userPayload.profilepic,
                  ),
                ),
              );
            }
          },
        );

      case 'video_call':
      case 'voice_call':
        bool isVideo = type == 'video_call';
        final int? duration = message['duration'] as int?;
        String durationText = '';
        if (duration != null && duration > 0) {
          if (duration < 60) {
            durationText = '$duration Sec';
          } else {
            final minutes = (duration ~/ 60).toString().padLeft(2, '0');
            final secs = (duration % 60).toString().padLeft(2, '0');
            durationText = '$minutes:$secs min';
          }
        }

        String statusText = durationText.isNotEmpty
            ? durationText
            : (isVideo ? 'Video Call' : 'Voice Call');

        IconData callIcon;
        if (isVideo) {
          callIcon = Icons.videocam_rounded;
        } else {
          // Missed/no answer vs answered
          if (duration == null || duration == 0) {
            callIcon = Icons.phone_missed_rounded;
          } else {
            callIcon = Icons.call_rounded;
          }
        }

        Color innerBoxColor = isMe
            ? colorScheme.onPrimary.withValues(alpha: 0.15)
            : colorScheme.primary.withValues(alpha: 0.08);

        Color borderColor = isMe
            ? colorScheme.onPrimaryContainer.withValues(alpha: 0.2)
            : colorScheme.outlineVariant.withValues(alpha: 0.5);

        Color iconBgColor = isMe
            ? colorScheme.onPrimary.withValues(alpha: 0.25)
            : colorScheme.primary.withValues(alpha: 0.15);

        Color iconColor = isMe
            ? colorScheme.onPrimaryContainer
            : colorScheme.primary;

        // If missed, make icon red
        if (!isVideo && (duration == null || duration == 0)) {
          iconBgColor = Colors.red.withValues(alpha: 0.15);
          iconColor = Colors.red;
          if (!isMe) {
            statusText = 'Missed Call';
          }
        }

        return Column(
          crossAxisAlignment: isMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () {
                if (!isMe) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => CallScreen(
                        roomId: text, // text holds the room ID
                        isVideoCall: isVideo,
                        receiverName: widget.receiverName,
                        receiverId: widget.receiverId,
                      ),
                    ),
                  );
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: innerBoxColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: iconBgColor,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(callIcon, size: 20, color: iconColor),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: _fontSize,
                        fontWeight: FontWeight.w600,
                        color: isMe
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            _buildTimeAndStatusRow(isMe, colorScheme, timeText, isRead),
          ],
        );

      case 'text':
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ChatMessageText(
              text: text,
              baseStyle: TextStyle(
                fontSize: _fontSize,
                color: isDark
                    ? AppColors.textPrimary
                    : (isMe
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onSurfaceVariant),
              ),
              linkColor: isMe
                  ? (Theme.of(context).brightness == Brightness.dark
                        ? colorScheme.onPrimary
                        : colorScheme.primary)
                  : colorScheme.primary,
            ),
            const SizedBox(height: 1),
            _buildTimeAndStatusRow(isMe, colorScheme, timeText, isRead),
          ],
        );
    }
  }

  Widget _buildTimeAndStatusRow(
    bool isMe,
    ColorScheme colorScheme,
    String timeText,
    bool isRead, {
    bool isOverMedia = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color textColor = isOverMedia
        ? (isDark
              ? AppColors.textPrimary.withValues(alpha: 0.70)
              : colorScheme.onSurfaceVariant.withValues(alpha: 0.6))
        : (isMe
              ? (isDark
                    ? AppColors.textPrimary.withValues(alpha: 0.70)
                    : colorScheme.onPrimaryContainer.withValues(alpha: 0.6))
              : (isDark
                    ? AppColors.textSecondary
                    : colorScheme.onSurfaceVariant.withValues(alpha: 0.6)));

    return Padding(
      padding: isOverMedia
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
          : EdgeInsets.zero,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(timeText, style: TextStyle(fontSize: 10, color: textColor)),
          if (isMe) ...[
            const SizedBox(width: 4),
            Icon(
              isRead ? Icons.done_all_rounded : Icons.done_rounded,
              size: 14,
              color: isRead ? Colors.blue : textColor,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _launchLocation(String latLngString) async {
    final Uri uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$latLngString',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showErrorSnackBar('Could not launch maps');
    }
  }
}

class ZigZagLoading extends StatefulWidget {
  const ZigZagLoading({super.key});

  @override
  State<ZigZagLoading> createState() => _ZigZagLoadingState();
}

class _ZigZagLoadingState extends State<ZigZagLoading>
    with TickerProviderStateMixin {
  late List<AnimationController> _controllers;
  late List<Animation<double>> _animations;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(3, (index) {
      return AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      );
    });

    _animations = _controllers.map((controller) {
      return Tween<double>(
        begin: 0,
        end: -12,
      ).animate(CurvedAnimation(parent: controller, curve: Curves.easeInOut));
    }).toList();

    // Start staggered animation loop
    for (int i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: i * 150), () {
        if (mounted) {
          _controllers[i].repeat(reverse: true);
        }
      });
    }
  }

  @override
  void dispose() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Uploading',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(3, (index) {
              return AnimatedBuilder(
                animation: _animations[index],
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(0, _animations[index].value),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }
}

class ZigZagLoadingDotsOnly extends StatefulWidget {
  final Color color;
  const ZigZagLoadingDotsOnly({super.key, required this.color});

  @override
  State<ZigZagLoadingDotsOnly> createState() => _ZigZagLoadingDotsOnlyState();
}

class _ZigZagLoadingDotsOnlyState extends State<ZigZagLoadingDotsOnly>
    with TickerProviderStateMixin {
  late List<AnimationController> _controllers;
  late List<Animation<double>> _animations;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(3, (index) {
      return AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 600),
      );
    });

    _animations = _controllers.map((controller) {
      return Tween<double>(
        begin: 0,
        end: -6,
      ).animate(CurvedAnimation(parent: controller, curve: Curves.easeInOut));
    }).toList();

    for (int i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: i * 150), () {
        if (mounted) {
          _controllers[i].repeat(reverse: true);
        }
      });
    }
  }

  @override
  void dispose() {
    for (var controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(3, (index) {
        return AnimatedBuilder(
          animation: _animations[index],
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(0, _animations[index].value),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            );
          },
        );
      }),
    );
  }
}

class SwipeToReply extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;

  const SwipeToReply({super.key, required this.child, required this.onReply});

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  double _dragOffset = 0.0;
  bool _triggered = false;
  static const double _threshold = 60.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _controller.stop();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (details.primaryDelta! > 0 || _dragOffset > 0) {
      setState(() {
        _dragOffset = (_dragOffset + details.primaryDelta!).clamp(
          0.0,
          _threshold + 30.0,
        );
        if (_dragOffset >= _threshold && !_triggered) {
          _triggered = true;
        } else if (_dragOffset < _threshold) {
          _triggered = false;
        }
      });
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_triggered) {
      widget.onReply();
    }
    _triggered = false;

    final Animation<double> animation = Tween<double>(
      begin: _dragOffset,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    animation.addListener(() {
      setState(() {
        _dragOffset = animation.value;
      });
    });
    _controller.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    if (_dragOffset <= 0.0) {
      return GestureDetector(
        onHorizontalDragStart: _onHorizontalDragStart,
        onHorizontalDragUpdate: _onHorizontalDragUpdate,
        onHorizontalDragEnd: _onHorizontalDragEnd,
        behavior: HitTestBehavior.translucent,
        child: widget.child,
      );
    }

    return GestureDetector(
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      behavior: HitTestBehavior.translucent,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          AnimatedOpacity(
            opacity: _dragOffset > 10
                ? (_dragOffset / _threshold).clamp(0.0, 1.0)
                : 0.0,
            duration: Duration.zero,
            child: Padding(
              padding: const EdgeInsets.only(left: 16.0),
              child: Transform.scale(
                scale: (_dragOffset / _threshold).clamp(0.5, 1.1),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.reply,
                    color: _triggered
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.6),
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class CurvedReplyArrowPainter extends CustomPainter {
  final bool isMe;
  final Color color;

  CurvedReplyArrowPainter({required this.isMe, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final Path path = Path();
    if (isMe) {
      // Start top right
      path.moveTo(size.width, 0);
      // Curve down and to the left
      path.quadraticBezierTo(size.width, size.height, 0, size.height);
      canvas.drawPath(path, paint);

      // Arrow head pointing left
      final Path arrow = Path()
        ..moveTo(6, size.height - 4)
        ..lineTo(0, size.height)
        ..lineTo(6, size.height + 4);
      canvas.drawPath(arrow, paint);
    } else {
      // Start top left
      path.moveTo(0, 0);
      // Curve down and to the right
      path.quadraticBezierTo(0, size.height, size.width, size.height);
      canvas.drawPath(path, paint);

      // Arrow head pointing right
      final Path arrow = Path()
        ..moveTo(size.width - 6, size.height - 4)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width - 6, size.height + 4);
      canvas.drawPath(arrow, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AnimatedDiscardButton extends StatefulWidget {
  final bool isDark;
  final VoidCallback onDiscard;

  const _AnimatedDiscardButton({required this.isDark, required this.onDiscard});

  @override
  State<_AnimatedDiscardButton> createState() => _AnimatedDiscardButtonState();
}

class _AnimatedDiscardButtonState extends State<_AnimatedDiscardButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _rotation;
  late final Animation<double> _scale;
  bool _isPressed = false;
  bool _isDiscarding = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _rotation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: -0.22,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: -0.22,
          end: 0.20,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.20,
          end: -0.10,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 24,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: -0.10,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 26,
      ),
    ]).animate(_controller);
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 1.0,
          end: 1.14,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 1.14,
          end: 0.78,
        ).chain(CurveTween(curve: Curves.easeInCubic)),
        weight: 65,
      ),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (_isDiscarding) return;
    _isDiscarding = true;
    HapticFeedback.lightImpact();
    await _controller.forward(from: 0.0);
    if (!mounted) return;
    widget.onDiscard();
  }

  @override
  Widget build(BuildContext context) {
    final double size = context.dp(36);
    final Color bg = AppColors.errorFailed.withValues(
      alpha: widget.isDark
          ? (_isDiscarding ? 0.28 : 0.16)
          : (_isDiscarding ? 0.20 : 0.10),
    );

    return Tooltip(
      message: 'Discard recording',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: _handleTap,
        child: AnimatedScale(
          scale: _isPressed ? 0.86 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: size,
            height: size,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _controller.isAnimating || _isDiscarding
                        ? _scale.value
                        : 1.0,
                    child: Transform.rotate(
                      angle: _rotation.value,
                      child: child,
                    ),
                  );
                },
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.errorFailed,
                  size: context.dp(19),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecordingPulseDot extends StatefulWidget {
  final bool isPaused;
  const _RecordingPulseDot({required this.isPaused});

  @override
  State<_RecordingPulseDot> createState() => _RecordingPulseDotState();
}

class _RecordingPulseDotState extends State<_RecordingPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (!widget.isPaused) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _RecordingPulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPaused != oldWidget.isPaused) {
      if (widget.isPaused) {
        _controller.animateTo(0.0, duration: const Duration(milliseconds: 180));
      } else {
        _controller.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color pausedColor = AppColors.textMuted(isDark);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double t = Curves.easeInOut.transform(_controller.value);
        final double scale = widget.isPaused ? 0.92 : (0.85 + 0.30 * t);
        final double opacity = widget.isPaused ? 0.55 : (0.55 + 0.45 * t);
        return Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: scale,
            child: Container(
              width: context.dp(8),
              height: context.dp(8),
              decoration: BoxDecoration(
                color: widget.isPaused ? pausedColor : AppColors.errorFailed,
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      },
    );
  }
}

class AnimatedWaveform extends StatefulWidget {
  final bool isRecordingPaused;
  final Color color;
  final AudioRecorder audioRecorder;

  const AnimatedWaveform({
    super.key,
    required this.isRecordingPaused,
    required this.color,
    required this.audioRecorder,
  });

  @override
  State<AnimatedWaveform> createState() => _AnimatedWaveformState();
}

class _AnimatedWaveformState extends State<AnimatedWaveform>
    with SingleTickerProviderStateMixin {
  static const int _barCount = 18;
  StreamSubscription<Amplitude>? _amplitudeSub;
  late final AnimationController _ticker;
  final List<double> _targets = List<double>.filled(_barCount, 0.0);
  final List<double> _current = List<double>.filled(_barCount, 0.0);

  @override
  void initState() {
    super.initState();
    _ticker =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1000),
        )..addListener(() {
          for (int i = 0; i < _barCount; i++) {
            final double target = widget.isRecordingPaused ? 0.0 : _targets[i];
            final double rate = target > _current[i] ? 0.36 : 0.16;
            _current[i] += (target - _current[i]) * rate;
          }
        });
    _ticker.repeat();
    _startListening();
  }

  void _startListening() {
    _amplitudeSub = widget.audioRecorder
        .onAmplitudeChanged(const Duration(milliseconds: 70))
        .listen((amplitude) {
          if (!mounted || widget.isRecordingPaused) return;
          double normalized = (amplitude.current + 52) / 52;
          normalized = normalized.clamp(0.06, 1.0);
          for (int i = _barCount - 1; i > 0; i--) {
            _targets[i] = _targets[i - 1];
          }
          _targets[0] = normalized;
        });
  }

  @override
  void didUpdateWidget(covariant AnimatedWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.audioRecorder != oldWidget.audioRecorder) {
      _amplitudeSub?.cancel();
      _startListening();
    }
  }

  @override
  void dispose() {
    _amplitudeSub?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size(double.infinity, 28),
        painter: _WaveformPainter(
          values: _current,
          color: widget.color,
          paused: widget.isRecordingPaused,
          repaint: _ticker,
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final bool paused;

  _WaveformPainter({
    required this.values,
    required this.color,
    required this.paused,
    required Listenable repaint,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final int count = values.length;
    if (count == 0 || size.width <= 0 || size.height <= 0) return;

    final double barWidth = (size.width / (count * 2.1)).clamp(2.2, 3.2);
    final double totalBarWidth = barWidth * count;
    final double gap = count > 1
        ? ((size.width - totalBarWidth) / (count - 1)).clamp(2.0, 5.0)
        : 0.0;
    final double usedWidth = totalBarWidth + gap * (count - 1);
    double x = (size.width - usedWidth) / 2.0;
    final double centerY = size.height / 2.0;
    final double minH = barWidth * 1.15;
    final double maxH = size.height * 0.86;

    final Paint paint = Paint()
      ..color = paused ? color.withValues(alpha: 0.45) : color
      ..style = PaintingStyle.fill;

    for (int i = 0; i < count; i++) {
      final double v = values[i].clamp(0.0, 1.0);
      final double h = minH + (maxH - minH) * v;
      final RRect rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x + barWidth / 2.0, centerY),
          width: barWidth,
          height: h,
        ),
        Radius.circular(barWidth / 2.0),
      );
      canvas.drawRRect(rect, paint);
      x += barWidth + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.paused != paused ||
        oldDelegate.values != values;
  }
}

class _ConditionalBlur extends StatelessWidget {
  final Widget child;
  final double sigma;
  const _ConditionalBlur({required this.child, this.sigma = 10});

  @override
  Widget build(BuildContext context) {
    // Avoid real-time BackdropFilter over scrolling lists to prevent GPU
    // framebuffer readback and blur jank on every scroll/typing frame.
    return child;
  }
}
