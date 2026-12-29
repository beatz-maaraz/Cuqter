import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cuqter/Screen/groups/group_profile_screen.dart';
import 'package:cuqter/models/group_model.dart';
import 'package:cuqter/services/cloudinary_service.dart';
import 'package:cuqter/services/group_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/animated_send_button.dart';
import 'package:cuqter/widgets/chat_attachment_menu.dart';
import 'package:cuqter/widgets/chat_message_text.dart';
import 'package:cuqter/widgets/group_widgets.dart';
import 'package:cuqter/widgets/inline_audio_player.dart';
import 'package:cuqter/widgets/shared_entity_cards.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

/// Group conversation screen supporting real-time messaging, replies,
/// emoji reactions, media attachments, in-chat search, and navigation to
/// [GroupProfileScreen] (Group Info).
class GroupChatScreen extends StatefulWidget {
  final String groupId;
  final GroupModel? initialGroup;
  final GroupService? groupService;

  const GroupChatScreen({
    super.key,
    required this.groupId,
    this.initialGroup,
    this.groupService,
  });

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  static const List<String> _quickReactions = [
    '👍',
    '❤️',
    '😂',
    '😮',
    '😢',
    '🙏',
  ];

  late final GroupService _groupService;
  late final Stream<GroupModel?> _groupStream;
  late final Stream<List<GroupMessageModel>> _messagesStream;

  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _composerFocusNode = FocusNode();
  final ImagePicker _imagePicker = ImagePicker();

  final Map<String, GlobalKey> _messageKeys = {};

  GroupModel? _latestGroup;
  List<GroupMember> _members = const [];
  String _lastMemberSignature = '';
  List<GroupMessageModel> _lastMessages = const [];

  bool _isSearching = false;
  String _searchQuery = '';
  bool _showEmojiPicker = false;
  bool _hasText = false;
  bool _isSending = false;
  bool _isUploading = false;
  double _uploadProgress = 0;
  bool _showScrollToBottom = false;
  int _previousMessageCount = 0;

  GroupMessageModel? _replyingTo;
  String? _highlightedMessageId;
  Timer? _highlightTimer;

  String? get _currentUid => _groupService.currentUserId;

  @override
  void initState() {
    super.initState();
    _groupService = widget.groupService ?? GroupService();
    _latestGroup = widget.initialGroup;
    _groupStream = _groupService.streamGroupDetails(widget.groupId);
    _messagesStream = _groupService.streamMessages(widget.groupId);

    _messageController.addListener(_onComposerTextChanged);
    _scrollController.addListener(_onScroll);

    if (_latestGroup != null) {
      _refreshMembersIfNeeded(_latestGroup!);
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _messageController.removeListener(_onComposerTextChanged);
    _messageController.dispose();
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _composerFocusNode.dispose();
    super.dispose();
  }

  void _onComposerTextChanged() {
    final hasText = _messageController.text.trim().isNotEmpty;
    if (hasText != _hasText && mounted) {
      setState(() => _hasText = hasText);
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final distanceFromBottom = position.maxScrollExtent - position.pixels;
    final shouldShow = distanceFromBottom > 180;
    if (shouldShow != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  Future<void> _refreshMembersIfNeeded(GroupModel group) async {
    final sortedIds = List<String>.from(group.memberIds)..sort();
    final signature = sortedIds.join(',');
    if (signature == _lastMemberSignature) return;
    _lastMemberSignature = signature;

    try {
      final resolved = await _groupService.getGroupMembers(group);
      if (!mounted) return;
      setState(() => _members = resolved);
    } catch (_) {
      // Keep previous member preview gracefully.
    }
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (animated) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(target);
      }
    });
  }

  void _jumpToMessage(String messageId) {
    final key = _messageKeys[messageId];
    final targetContext = key?.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: 0.45,
      );
      _highlightTimer?.cancel();
      setState(() => _highlightedMessageId = messageId);
      _highlightTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) {
          setState(() => _highlightedMessageId = null);
        }
      });
    } else {
      showCustomSnackBar(
        context,
        'Original message is not in view.',
        type: SnackBarType.info,
      );
    }
  }

  void _openGroupInfo(GroupModel? group) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupProfileScreen(
          groupId: widget.groupId,
          initialGroup: group ?? _latestGroup,
          groupService: _groupService,
        ),
      ),
    );
  }

  String _subtitleForGroup(GroupModel? group) {
    if (group == null) return 'Loading...';
    final count = group.memberCount;
    final memberLabel = count == 1 ? '1 member' : '$count members';
    if (_members.isEmpty) return memberLabel;

    final uid = _currentUid;
    final names = _members.map((m) => m.uid == uid ? 'You' : m.displayName);
    final joined = names.take(4).join(', ');
    if (_members.length > 4) {
      return '$joined +${_members.length - 4}';
    }
    return joined.isNotEmpty ? joined : memberLabel;
  }

  Color _senderNameColor(String senderId, bool isDark) {
    final idx = senderId.hashCode.abs() % kGroupAvatarColors.length;
    final base = parseGroupAvatarColor(kGroupAvatarColors[idx]);
    if (isDark) {
      return Color.lerp(base, Colors.white, 0.32) ?? base;
    }
    return base;
  }

  String _replyPreviewText(GroupMessageModel msg) {
    final trimmed = msg.text.trim();
    if (trimmed.isNotEmpty) {
      return trimmed.length > 140 ? '${trimmed.substring(0, 140)}…' : trimmed;
    }
    return switch (msg.type) {
      'image' => 'Photo',
      'video' => 'Video',
      'audio' => 'Audio',
      'document' => msg.fileName?.isNotEmpty == true ? msg.fileName! : 'File',
      _ => 'Message',
    };
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    final reply = _replyingTo;
    setState(() {
      _isSending = true;
      _messageController.clear();
      _replyingTo = null;
      _hasText = false;
    });

    try {
      await _groupService.sendTextMessage(
        groupId: widget.groupId,
        text: text,
        replyToId: reply?.id,
        replyToText: reply != null ? _replyPreviewText(reply) : null,
        replyToSenderName: reply?.senderName,
      );
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      _messageController.text = text;
      _messageController.selection = TextSelection.fromPosition(
        TextPosition(offset: text.length),
      );
      setState(() {
        _replyingTo = reply;
        _hasText = true;
      });
      showCustomSnackBar(
        context,
        'Failed to send message. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _uploadAndSendMedia({
    required Uint8List bytes,
    required String fileName,
    required String resourceType,
    required String messageType,
    required String previewText,
  }) async {
    if (_isUploading) return;
    final reply = _replyingTo;
    setState(() {
      _isUploading = true;
      _uploadProgress = 0;
      _replyingTo = null;
    });

    try {
      final safeName =
          '${DateTime.now().millisecondsSinceEpoch}_${fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}';
      final result = await CloudinaryService.uploadFile(
        fileBytes: bytes,
        folderPath: 'groups/${widget.groupId}',
        fileName: safeName,
        resourceType: resourceType,
        onProgress: (progress) {
          if (mounted) {
            setState(() => _uploadProgress = progress.clamp(0.0, 1.0));
          }
        },
      );

      final url = result?['url'];
      if (url == null || url.isEmpty) {
        throw StateError('Upload returned no URL.');
      }

      await _groupService.sendMediaMessage(
        groupId: widget.groupId,
        type: messageType,
        mediaUrl: url,
        previewText: previewText,
        fileName: fileName,
        replyToId: reply?.id,
        replyToText: reply != null ? _replyPreviewText(reply) : null,
        replyToSenderName: reply?.senderName,
      );
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      setState(() => _replyingTo = reply);
      showCustomSnackBar(
        context,
        'Could not upload attachment. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _uploadProgress = 0;
        });
      }
    }
  }

  Future<void> _pickImage() async {
    Navigator.of(context).pop();
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await _uploadAndSendMedia(
        bytes: bytes,
        fileName: picked.name.isNotEmpty ? picked.name : 'photo.jpg',
        resourceType: 'image',
        messageType: 'image',
        previewText: 'Photo',
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to pick image.', isError: true);
    }
  }

  Future<void> _pickCameraPhoto() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await _uploadAndSendMedia(
        bytes: bytes,
        fileName: picked.name.isNotEmpty
            ? picked.name
            : 'cam_${DateTime.now().millisecondsSinceEpoch}.jpg',
        resourceType: 'image',
        messageType: 'image',
        previewText: 'Photo',
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to capture photo.', isError: true);
    }
  }

  Future<void> _pickVideo() async {
    Navigator.of(context).pop();
    try {
      final picked = await _imagePicker.pickVideo(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await _uploadAndSendMedia(
        bytes: bytes,
        fileName: picked.name.isNotEmpty ? picked.name : 'video.mp4',
        resourceType: 'video',
        messageType: 'video',
        previewText: 'Video',
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to pick video.', isError: true);
    }
  }

  Future<void> _pickDocument() async {
    Navigator.of(context).pop();
    try {
      final picked = await FilePicker.pickFiles(type: FileType.any);
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        if (!mounted) return;
        showCustomSnackBar(
          context,
          'Could not read the selected file.',
          isError: true,
        );
        return;
      }
      final name = file.name.isNotEmpty ? file.name : 'document';
      final ext = (file.extension ?? '').toLowerCase();
      final isAudio = const {
        'mp3',
        'm4a',
        'wav',
        'aac',
        'ogg',
        'flac',
      }.contains(ext);
      await _uploadAndSendMedia(
        bytes: bytes,
        fileName: name,
        resourceType: isAudio ? 'video' : 'raw',
        messageType: isAudio ? 'audio' : 'document',
        previewText: isAudio ? 'Audio' : name,
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to pick document.', isError: true);
    }
  }

  Future<void> _pickGalleryMedia() async {
    try {
      final picked = await _imagePicker.pickMedia();
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final name = picked.name;
      final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
      final isVideo = const {
        'mp4',
        'mov',
        'avi',
        'mkv',
        'webm',
        'm4v',
      }.contains(ext);
      await _uploadAndSendMedia(
        bytes: bytes,
        fileName: name,
        resourceType: isVideo ? 'video' : 'image',
        messageType: isVideo ? 'video' : 'image',
        previewText: isVideo ? 'Video' : 'Photo',
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to pick media.', isError: true);
    }
  }

  Future<void> _pickAudio() async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.audio);
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = await file.readAsBytes();
      await _uploadAndSendMedia(
        bytes: bytes,
        fileName: file.name,
        resourceType: 'video',
        messageType: 'audio',
        previewText: 'Audio',
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to pick audio.', isError: true);
    }
  }

  Future<void> _sendLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (!mounted) return;
          showCustomSnackBar(
            context,
            'Location permission denied. Please allow location access.',
            isError: true,
          );
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        showCustomSnackBar(
          context,
          'Location permission permanently denied. Please enable it in settings.',
          isError: true,
        );
        return;
      }
      if (!kIsWeb) {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          if (!mounted) return;
          showCustomSnackBar(
            context,
            'Location services are disabled. Please enable GPS.',
            isError: true,
          );
          return;
        }
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final coords = '${position.latitude},${position.longitude}';
      await _groupService.sendMediaMessage(
        groupId: widget.groupId,
        type: 'location',
        mediaUrl: coords,
        previewText: coords,
      );
      _scrollToBottom();
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to share location.', isError: true);
    }
  }

  Future<void> _openUserShareSheet() async {
    final uid = _currentUid;
    if (uid == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (_) => ShareUserBottomSheet(
        currentUserId: uid,
        onUserSelected: (payload) async {
          try {
            await _groupService.sendMediaMessage(
              groupId: widget.groupId,
              type: 'user',
              mediaUrl: '',
              previewText: payload.toJsonString(),
            );
            _scrollToBottom();
          } catch (_) {
            if (!mounted) return;
            showCustomSnackBar(
              context,
              'Failed to share user.',
              isError: true,
            );
          }
        },
      ),
    );
  }

  void _showAttachmentSheet() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (dialogContext) {
        return SafeArea(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: EdgeInsets.only(
                left: context.dp(12),
                bottom: context.dp(68),
              ),
              child: Material(
                color: Colors.transparent,
                child: ChatAttachmentMenu(
                  onGalleryTap: () {
                    Navigator.of(dialogContext).pop();
                    _pickGalleryMedia();
                  },
                  onAudioTap: () {
                    Navigator.of(dialogContext).pop();
                    _pickAudio();
                  },
                  onDocumentTap: () {
                    Navigator.of(dialogContext).pop();
                    _pickDocument();
                  },
                  onLocationTap: () {
                    Navigator.of(dialogContext).pop();
                    _sendLocation();
                  },
                  onUserTap: () {
                    Navigator.of(dialogContext).pop();
                    _openUserShareSheet();
                  },
                  footerText: 'Shared with all members in this group',
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _toggleReaction(GroupMessageModel msg, String emoji) async {
    final uid = _currentUid;
    if (uid == null) return;
    try {
      await _groupService.toggleReaction(
        groupId: widget.groupId,
        messageId: msg.id,
        emoji: emoji,
        currentEmoji: msg.reactions[uid],
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Could not update reaction.', isError: true);
    }
  }

  Future<void> _confirmDeleteMessage(GroupMessageModel msg) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(18)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          'Delete message?',
          style: TextStyle(
            color: AppColors.textMain(isDark),
            fontSize: context.sp(17),
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'This removes the message for everyone in the group.',
          style: TextStyle(
            color: AppColors.textMuted(isDark),
            fontSize: context.sp(13.5),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textMuted(isDark)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: AppColors.errorFailed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await _groupService.deleteMessage(
        groupId: widget.groupId,
        messageId: msg.id,
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Could not delete message.', isError: true);
    }
  }

  void _showMessageActions(GroupMessageModel msg, GroupModel? group) {
    if (msg.isSystem) return;
    final uid = _currentUid;
    final canDelete =
        uid != null &&
        (msg.senderId == uid || (group != null && group.isAdmin(uid)));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final currentReaction = uid != null ? msg.reactions[uid] : null;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              context.dp(12),
              context.dp(12),
              context.dp(12),
              context.dp(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Quick emoji reaction bar
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(8),
                    vertical: context.dp(6),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurface(isDark),
                    borderRadius: BorderRadius.circular(context.dp(30)),
                    border: Border.all(color: AppColors.dividerColor(isDark)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: _quickReactions.map((emoji) {
                      final isSelected = currentReaction == emoji;
                      return InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _toggleReaction(msg, emoji);
                        },
                        child: Container(
                          padding: EdgeInsets.all(context.dp(6)),
                          decoration: isSelected
                              ? BoxDecoration(
                                  color: fg.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                )
                              : null,
                          child: Text(
                            emoji,
                            style: TextStyle(fontSize: context.sp(22)),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                SizedBox(height: context.dp(8)),
                ListTile(
                  leading: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedMessage01,
                    color: fg,
                    size: context.dp(20),
                  ),
                  title: Text(
                    'Reply',
                    style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() {
                      _replyingTo = msg;
                      _showEmojiPicker = false;
                    });
                    _composerFocusNode.requestFocus();
                  },
                ),
                if (msg.text.trim().isNotEmpty)
                  ListTile(
                    leading: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedCopy01,
                      color: fg,
                      size: context.dp(20),
                    ),
                    title: Text(
                      'Copy text',
                      style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                    ),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      await Clipboard.setData(ClipboardData(text: msg.text));
                      if (!mounted) return;
                      showCustomSnackBar(
                        context,
                        'Copied to clipboard',
                        duration: const Duration(seconds: 2),
                      );
                    },
                  ),
                if (canDelete)
                  ListTile(
                    leading: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedDelete02,
                      color: AppColors.errorFailed,
                      size: context.dp(20),
                    ),
                    title: const Text(
                      'Delete',
                      style: TextStyle(
                        color: AppColors.errorFailed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _confirmDeleteMessage(msg);
                    },
                  ),
                if (msg.senderName.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: context.dp(4)),
                    child: Text(
                      msg.createdAt != null
                          ? '${msg.senderName} · ${DateFormat('MMM d, h:mm a').format(msg.createdAt!)}'
                          : msg.senderName,
                      style: TextStyle(color: muted, fontSize: context.sp(11)),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        showCustomSnackBar(context, 'Could not open link.', isError: true);
      }
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Could not open link.', isError: true);
    }
  }

  void _openFullScreenImage(String imageUrl) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.contain,
                  placeholder: (_, _) => const CircularProgressIndicator(
                    color: Colors.white70,
                    strokeWidth: 2,
                  ),
                  errorWidget: (_, _, _) => const Icon(
                    Icons.broken_image_rounded,
                    color: Colors.white70,
                    size: 48,
                  ),
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(dialogContext).top + 8,
              right: 12,
              child: IconButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _formatDayLabel(DateTime date) {
    final now = DateTime.now();
    if (_isSameDay(date, now)) return 'Today';
    final yesterday = now.subtract(const Duration(days: 1));
    if (_isSameDay(date, yesterday)) return 'Yesterday';
    return DateFormat('MMM d, y').format(date);
  }

  Widget _buildDateChip(DateTime date, bool isDark) {
    return Center(
      child: Container(
        margin: EdgeInsets.symmetric(vertical: context.dp(10)),
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(5),
        ),
        decoration: BoxDecoration(
          color: AppColors.elevatedSurface(isDark).withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(context.dp(16)),
          border: Border.all(
            color: AppColors.dividerColor(isDark).withValues(alpha: 0.8),
          ),
        ),
        child: Text(
          _formatDayLabel(date),
          style: TextStyle(
            color: AppColors.textMuted(isDark),
            fontSize: context.sp(11),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildSystemPill(GroupMessageModel msg, bool isDark) {
    return Center(
      child: Container(
        constraints: BoxConstraints(maxWidth: context.dp(320)),
        margin: EdgeInsets.symmetric(
          vertical: context.dp(6),
          horizontal: context.dp(16),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(6),
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard(isDark).withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(context.dp(14)),
          border: Border.all(color: AppColors.dividerColor(isDark)),
        ),
        child: Text(
          msg.text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textMuted(isDark),
            fontSize: context.sp(11.5),
            fontWeight: FontWeight.w500,
            height: 1.3,
          ),
        ),
      ),
    );
  }

  Widget _buildReactionRow(GroupMessageModel msg, bool isMe, bool isDark) {
    if (msg.reactions.isEmpty) return const SizedBox.shrink();
    final counts = <String, int>{};
    for (final emoji in msg.reactions.values) {
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }
    final myEmoji = _currentUid != null ? msg.reactions[_currentUid!] : null;

    return Padding(
      padding: EdgeInsets.only(top: context.dp(4)),
      child: Wrap(
        spacing: context.dp(4),
        runSpacing: context.dp(4),
        alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
        children: counts.entries.map((entry) {
          final isSelected = myEmoji == entry.key;
          return GestureDetector(
            onTap: () => _toggleReaction(msg, entry.key),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(7),
                vertical: context.dp(3),
              ),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.textMain(isDark).withValues(alpha: 0.14)
                    : AppColors.elevatedSurface(isDark),
                borderRadius: BorderRadius.circular(context.dp(14)),
                border: Border.all(
                  color: isSelected
                      ? AppColors.textMain(isDark).withValues(alpha: 0.45)
                      : AppColors.dividerColor(isDark),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(entry.key, style: TextStyle(fontSize: context.sp(12.5))),
                  if (entry.value > 1) ...[
                    SizedBox(width: context.dp(3)),
                    Text(
                      '${entry.value}',
                      style: TextStyle(
                        color: AppColors.textMain(isDark),
                        fontSize: context.sp(11),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMediaContent(
    GroupMessageModel msg,
    bool isMe,
    bool isDark,
    Color textColor,
    Color mutedColor,
  ) {
    final url = msg.mediaUrl ?? '';
    if (msg.isImage) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: msg.text.isNotEmpty && msg.text != 'Photo'
              ? context.dp(6)
              : 0,
        ),
        child: GestureDetector(
          onTap: () => _openFullScreenImage(url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(context.dp(12)),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.dp(240),
                maxHeight: context.dp(280),
              ),
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, _) => Container(
                  width: context.dp(200),
                  height: context.dp(160),
                  color: AppColors.elevatedSurface(isDark),
                  child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                errorWidget: (_, _, _) => Container(
                  width: context.dp(200),
                  height: context.dp(120),
                  color: AppColors.elevatedSurface(isDark),
                  child: Icon(Icons.broken_image_rounded, color: mutedColor),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (msg.isVideo) {
      return InkWell(
        borderRadius: BorderRadius.circular(context.dp(12)),
        onTap: () => _openExternalUrl(url),
        child: Container(
          width: context.dp(220),
          padding: EdgeInsets.all(context.dp(12)),
          decoration: BoxDecoration(
            color: (isMe && !isDark ? Colors.white : textColor).withValues(
              alpha: 0.08,
            ),
            borderRadius: BorderRadius.circular(context.dp(12)),
            border: Border.all(
              color: (isMe && !isDark ? Colors.white : textColor).withValues(
                alpha: 0.14,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: context.dp(36),
                height: context.dp(36),
                decoration: BoxDecoration(
                  color: textColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.play_arrow_rounded, color: textColor),
              ),
              SizedBox(width: context.dp(10)),
              Expanded(
                child: Text(
                  msg.fileName?.isNotEmpty == true ? msg.fileName! : 'Video',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: context.sp(13),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (msg.isAudio) {
      return SizedBox(
        width: context.dp(240),
        child: InlineAudioPlayer(
          source: url,
          isLocal: false,
          colorScheme: Theme.of(context).colorScheme,
          isMe: isMe,
          fileName: msg.fileName?.isNotEmpty == true ? msg.fileName! : 'Audio',
          fileSize: 'Audio',
          titlePrefix: msg.senderName,
        ),
      );
    }

    if (msg.isDocument) {
      return InkWell(
        borderRadius: BorderRadius.circular(context.dp(12)),
        onTap: () => _openExternalUrl(url),
        child: Container(
          constraints: BoxConstraints(maxWidth: context.dp(240)),
          padding: EdgeInsets.all(context.dp(10)),
          decoration: BoxDecoration(
            color: (isMe && !isDark ? Colors.white : textColor).withValues(
              alpha: 0.08,
            ),
            borderRadius: BorderRadius.circular(context.dp(12)),
            border: Border.all(
              color: (isMe && !isDark ? Colors.white : textColor).withValues(
                alpha: 0.14,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedFile01,
                color: textColor,
                size: context.dp(22),
              ),
              SizedBox(width: context.dp(10)),
              Flexible(
                child: Text(
                  msg.fileName?.isNotEmpty == true ? msg.fileName! : msg.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: context.sp(13),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(width: context.dp(6)),
              Icon(
                Icons.open_in_new_rounded,
                size: context.dp(15),
                color: mutedColor,
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildMessageRow({
    required GroupMessageModel msg,
    required GroupMessageModel? prevMsg,
    required GroupMessageModel? nextMsg,
    required GroupModel? group,
    required bool isDark,
  }) {
    if (msg.isSystem) {
      return _buildSystemPill(msg, isDark);
    }

    final uid = _currentUid;
    final isMe = uid != null && msg.senderId == uid;
    final sameAsPrev =
        prevMsg != null &&
        !prevMsg.isSystem &&
        prevMsg.senderId == msg.senderId &&
        (prevMsg.createdAt != null &&
            msg.createdAt != null &&
            _isSameDay(prevMsg.createdAt!, msg.createdAt!));
    final sameAsNext =
        nextMsg != null &&
        !nextMsg.isSystem &&
        nextMsg.senderId == msg.senderId &&
        (nextMsg.createdAt != null &&
            msg.createdAt != null &&
            _isSameDay(nextMsg.createdAt!, msg.createdAt!));

    final showSenderHeader = !isMe && !sameAsPrev;
    final showAvatar = !isMe && !sameAsNext;
    final isHighlighted = _highlightedMessageId == msg.id;

    final bubbleBg = isMe
        ? (isDark
              ? AppColors.outgoingMessageDark
              : AppColors.outgoingMessageLight)
        : (isDark
              ? AppColors.incomingMessageDark
              : AppColors.incomingMessageLight);
    final bubbleBorder = isMe
        ? (isDark ? AppColors.darkDivider : Colors.transparent)
        : AppColors.dividerColor(isDark);
    final textColor = isMe ? Colors.white : AppColors.textMain(isDark);
    final mutedColor = isMe
        ? Colors.white.withValues(alpha: 0.68)
        : AppColors.textMuted(isDark);
    final linkColor = isMe
        ? const Color(0xFF93C5FD)
        : (isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB));

    final radius = BorderRadius.only(
      topLeft: Radius.circular(context.dp(!isMe && sameAsPrev ? 6 : 18)),
      topRight: Radius.circular(context.dp(isMe && sameAsPrev ? 6 : 18)),
      bottomLeft: Radius.circular(context.dp(!isMe && !sameAsNext ? 5 : 18)),
      bottomRight: Radius.circular(context.dp(isMe && !sameAsNext ? 5 : 18)),
    );

    final avatarColorHex =
        kGroupAvatarColors[msg.senderId.hashCode.abs() %
            kGroupAvatarColors.length];
    final hasMedia =
        msg.isImage || msg.isVideo || msg.isAudio || msg.isDocument;
    final showText =
        msg.text.trim().isNotEmpty &&
        !(hasMedia &&
            (msg.text == 'Photo' ||
                msg.text == 'Video' ||
                msg.text == 'Audio' ||
                msg.text == msg.fileName));
    final timeLabel = msg.createdAt != null
        ? DateFormat('h:mm a').format(msg.createdAt!)
        : '';

    final key = _messageKeys.putIfAbsent(msg.id, GlobalKey.new);
    final maxBubbleWidth = (MediaQuery.sizeOf(context).width * 0.74).clamp(
      200.0,
      460.0,
    );

    return AnimatedContainer(
      key: key,
      duration: const Duration(milliseconds: 280),
      color: isHighlighted
          ? AppColors.textMain(isDark).withValues(alpha: 0.1)
          : Colors.transparent,
      padding: EdgeInsets.fromLTRB(
        context.dp(10),
        sameAsPrev ? context.dp(1.5) : context.dp(5),
        context.dp(10),
        sameAsNext ? context.dp(1.5) : context.dp(4),
      ),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            if (showAvatar)
              GroupAvatar(
                name: msg.senderName.isNotEmpty ? msg.senderName : 'U',
                avatarColor: avatarColorHex,
                size: context.dp(28),
              )
            else
              SizedBox(width: context.dp(28)),
            SizedBox(width: context.dp(7)),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: isMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onLongPress: () => _showMessageActions(msg, group),
                  onSecondaryTap: () => _showMessageActions(msg, group),
                  child: Container(
                    constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                    padding: EdgeInsets.fromLTRB(
                      context.dp(11),
                      context.dp(8),
                      context.dp(11),
                      context.dp(6),
                    ),
                    decoration: BoxDecoration(
                      color: bubbleBg,
                      borderRadius: radius,
                      border: Border.all(color: bubbleBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showSenderHeader && msg.senderName.isNotEmpty)
                          Padding(
                            padding: EdgeInsets.only(bottom: context.dp(3)),
                            child: Text(
                              msg.senderName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _senderNameColor(msg.senderId, isDark),
                                fontSize: context.sp(12),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (msg.replyToId != null &&
                            (msg.replyToText?.isNotEmpty ?? false))
                          GestureDetector(
                            onTap: () => _jumpToMessage(msg.replyToId!),
                            child: Container(
                              margin: EdgeInsets.only(bottom: context.dp(6)),
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(8),
                                vertical: context.dp(5),
                              ),
                              decoration: BoxDecoration(
                                color: textColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(
                                  context.dp(8),
                                ),
                                border: Border(
                                  left: BorderSide(
                                    color: isMe
                                        ? Colors.white.withValues(alpha: 0.7)
                                        : AppColors.textMain(isDark),
                                    width: 2.5,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (msg.replyToSenderName?.isNotEmpty ??
                                      false)
                                    Text(
                                      msg.replyToSenderName!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: context.sp(11),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  Text(
                                    msg.replyToText!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: mutedColor,
                                      fontSize: context.sp(12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (hasMedia)
                          _buildMediaContent(
                            msg,
                            isMe,
                            isDark,
                            textColor,
                            mutedColor,
                          ),
                        if (showText)
                          ChatMessageText(
                            text: msg.text,
                            baseStyle: TextStyle(
                              color: textColor,
                              fontSize: context.sp(14.5),
                              height: 1.35,
                            ),
                            linkColor: linkColor,
                          ),
                        if (timeLabel.isNotEmpty) ...[
                          SizedBox(height: context.dp(3)),
                          Align(
                            alignment: Alignment.bottomRight,
                            widthFactor: 1.0,
                            child: Text(
                              timeLabel,
                              style: TextStyle(
                                color: mutedColor,
                                fontSize: context.sp(10),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                _buildReactionRow(msg, isMe, isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppBarTitle(GroupModel? group, bool isDark) {
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);

    if (_isSearching) {
      return TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: (value) => setState(() => _searchQuery = value),
        style: TextStyle(color: fg, fontSize: context.sp(15)),
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: 'Search messages...',
          hintStyle: TextStyle(color: muted, fontSize: context.sp(15)),
        ),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(context.dp(12)),
      onTap: () => _openGroupInfo(group),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(4),
          vertical: context.dp(4),
        ),
        child: Row(
          children: [
            GroupAvatar(
              name: group?.name.isNotEmpty == true ? group!.name : 'Group',
              avatarColor: group?.avatarColor ?? kGroupAvatarColors.first,
              size: context.dp(38),
            ),
            SizedBox(width: context.dp(10)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    group?.name.isNotEmpty == true ? group!.name : 'Group Chat',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: context.sp(15.5),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _subtitleForGroup(group),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: muted,
                      fontSize: context.sp(11.5),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(GroupModel? group, bool isDark) {
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final uid = _currentUid;
    final isMember =
        group == null || uid == null || group.memberIds.contains(uid);

    if (!isMember) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(16),
            vertical: context.dp(14),
          ),
          decoration: BoxDecoration(
            color: cardBg,
            border: Border(top: BorderSide(color: divider)),
          ),
          child: Text(
            'You are no longer a member of this group.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: muted,
              fontSize: context.sp(13),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_replyingTo != null)
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              context.dp(14),
              context.dp(8),
              context.dp(6),
              context.dp(8),
            ),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border(top: BorderSide(color: divider)),
            ),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: context.dp(34),
                  decoration: BoxDecoration(
                    color: fg,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(width: context.dp(10)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Replying to ${_replyingTo!.senderName.isNotEmpty ? _replyingTo!.senderName : 'message'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontSize: context.sp(12),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _replyPreviewText(_replyingTo!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: muted,
                          fontSize: context.sp(12),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: muted, size: 18),
                  onPressed: () => setState(() => _replyingTo = null),
                ),
              ],
            ),
          ),
        SafeArea(
          top: false,
          bottom: !_showEmojiPicker,
          child: Container(
            padding: EdgeInsets.fromLTRB(
              context.dp(10),
              context.dp(6),
              context.dp(10),
              context.dp(10),
            ),
            color: Colors.transparent,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Circular + attachment button (matches ChatScreen)
                Material(
                  color: AppColors.surfaceCard(isDark).withValues(alpha: 0.96),
                  shape: CircleBorder(side: BorderSide(color: divider)),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _isUploading ? null : _showAttachmentSheet,
                    child: SizedBox(
                      width: context.dp(44),
                      height: context.dp(44),
                      child: Center(
                        child: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedAdd01,
                          color: fg,
                          size: context.dp(21),
                          strokeWidth: 2.0,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: context.dp(8)),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard(
                        isDark,
                      ).withValues(alpha: 0.96),
                      borderRadius: BorderRadius.circular(context.dp(24)),
                      border: Border.all(color: divider),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: 'Emoji',
                          icon: huge.HugeIcon(
                            icon: _showEmojiPicker
                                ? huge.HugeIcons.strokeRoundedKeyboard
                                : huge.HugeIcons.strokeRoundedSmile,
                            color: muted,
                            size: context.dp(21),
                          ),
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            setState(
                              () => _showEmojiPicker = !_showEmojiPicker,
                            );
                          },
                        ),
                        Expanded(
                          child: Focus(
                            onKeyEvent: (_, event) {
                              final isEnter =
                                  event is KeyDownEvent &&
                                  event.logicalKey == LogicalKeyboardKey.enter;
                              final isShift =
                                  HardwareKeyboard.instance.isShiftPressed;
                              if (kIsWeb && isEnter && !isShift) {
                                _sendMessage();
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: TextField(
                              controller: _messageController,
                              focusNode: _composerFocusNode,
                              minLines: 1,
                              maxLines: 5,
                              textCapitalization: TextCapitalization.sentences,
                              textInputAction: kIsWeb
                                  ? TextInputAction.newline
                                  : TextInputAction.send,
                              onSubmitted: (_) {
                                if (!kIsWeb) _sendMessage();
                              },
                              onTap: () {
                                if (_showEmojiPicker) {
                                  setState(() => _showEmojiPicker = false);
                                }
                              },
                              style: TextStyle(
                                color: fg,
                                fontSize: context.sp(14.5),
                              ),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                hintText: 'Message...',
                                hintStyle: TextStyle(
                                  color: muted,
                                  fontSize: context.sp(14.5),
                                ),
                                contentPadding: EdgeInsets.fromLTRB(
                                  0,
                                  context.dp(11),
                                  context.dp(10),
                                  context.dp(11),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (!_hasText)
                          IconButton(
                            tooltip: 'Camera',
                            icon: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedCamera01,
                              color: muted,
                              size: context.dp(20),
                            ),
                            onPressed: _isUploading ? null : _pickCameraPhoto,
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(width: context.dp(8)),
                AnimatedSendButton(
                  onTap: _sendMessage,
                  backgroundColor: _hasText
                      ? fg
                      : AppColors.surfaceCard(isDark).withValues(alpha: 0.96),
                  pressedColor: fg.withValues(alpha: 0.78),
                  iconColor: _hasText
                      ? (isDark
                            ? AppColors.darkBackground
                            : AppColors.lightBackground)
                      : muted,
                  iconSize: context.dp(20),
                  radius: context.dp(22),
                ),
              ],
            ),
          ),
        ),
        if (_showEmojiPicker)
          ClipRRect(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(context.dp(20)),
            ),
            child: Container(
              height: context.dp(270),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard(isDark),
                border: Border(
                  top: BorderSide(color: AppColors.dividerColor(isDark)),
                ),
              ),
              child: EmojiPicker(
                textEditingController: _messageController,
                onEmojiSelected: (_, _) => _onComposerTextChanged(),
                config: Config(
                  height: context.dp(260),
                  emojiViewConfig: EmojiViewConfig(
                    backgroundColor: AppColors.primaryBg(isDark),
                    columns: 8,
                    emojiSizeMax: 26,
                  ),
                  categoryViewConfig: CategoryViewConfig(
                    backgroundColor: cardBg,
                    iconColor: muted,
                    iconColorSelected: fg,
                    indicatorColor: fg,
                  ),
                  bottomActionBarConfig: const BottomActionBarConfig(
                    enabled: false,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMessagesArea(GroupModel? group, bool isDark) {
    final muted = AppColors.textMuted(isDark);
    final fg = AppColors.textMain(isDark);

    return StreamBuilder<List<GroupMessageModel>>(
      stream: _messagesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(context.dp(24)),
              child: Text(
                'Could not load messages.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: context.sp(14)),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allMessages = snapshot.data ?? const <GroupMessageModel>[];
        _lastMessages = allMessages;

        if (allMessages.length > _previousMessageCount) {
          final wasInitial = _previousMessageCount == 0;
          _previousMessageCount = allMessages.length;
          if (wasInitial || !_showScrollToBottom) {
            _scrollToBottom(animated: !wasInitial);
          }
        } else {
          _previousMessageCount = allMessages.length;
        }

        final q = _searchQuery.trim().toLowerCase();
        final messages = q.isEmpty
            ? allMessages
            : allMessages.where((m) {
                return m.text.toLowerCase().contains(q) ||
                    m.senderName.toLowerCase().contains(q) ||
                    (m.fileName?.toLowerCase().contains(q) ?? false);
              }).toList();

        if (messages.isEmpty) {
          return Center(
            child: Padding(
              padding: EdgeInsets.all(context.dp(28)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  huge.HugeIcon(
                    icon: q.isEmpty
                        ? huge.HugeIcons.strokeRoundedMessage02
                        : huge.HugeIcons.strokeRoundedSearch01,
                    color: muted.withValues(alpha: 0.7),
                    size: context.dp(36),
                  ),
                  SizedBox(height: context.dp(10)),
                  Text(
                    q.isEmpty
                        ? 'No messages yet. Say hi to the group!'
                        : 'No messages match "$_searchQuery".',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: muted,
                      fontSize: context.sp(13.5),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (q.isEmpty) ...[
                    SizedBox(height: context.dp(10)),
                    TextButton(
                      onPressed: () => _openGroupInfo(group),
                      child: Text(
                        'View Group Info',
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          controller: _scrollController,
          padding: EdgeInsets.symmetric(vertical: context.dp(8)),
          itemCount: messages.length,
          itemBuilder: (context, index) {
            final msg = messages[index];
            final prev = index > 0 ? messages[index - 1] : null;
            final next = index < messages.length - 1
                ? messages[index + 1]
                : null;
            final showDateHeader =
                msg.createdAt != null &&
                (prev?.createdAt == null ||
                    !_isSameDay(prev!.createdAt!, msg.createdAt!));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showDateHeader) _buildDateChip(msg.createdAt!, isDark),
                _buildMessageRow(
                  msg: msg,
                  prevMsg: prev,
                  nextMsg: next,
                  group: group,
                  isDark: isDark,
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);

    return StreamBuilder<GroupModel?>(
      stream: _groupStream,
      initialData: widget.initialGroup,
      builder: (context, groupSnapshot) {
        final group = groupSnapshot.data ?? _latestGroup;
        if (groupSnapshot.hasData && groupSnapshot.data != null) {
          _latestGroup = groupSnapshot.data;
          _refreshMembersIfNeeded(groupSnapshot.data!);
        }

        final groupDeleted =
            groupSnapshot.connectionState == ConnectionState.active &&
            !groupSnapshot.hasError &&
            groupSnapshot.data == null;

        return PopScope(
          canPop: !_showEmojiPicker && !_isSearching,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              if (_showEmojiPicker) {
                setState(() => _showEmojiPicker = false);
              } else if (_isSearching) {
                setState(() {
                  _isSearching = false;
                  _searchQuery = '';
                  _searchController.clear();
                });
              }
            }
          },
          child: Scaffold(
            backgroundColor: AppColors.primaryBg(isDark),
            appBar: AppBar(
              automaticallyImplyLeading: false,
              backgroundColor: AppColors.surfaceCard(isDark),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              titleSpacing: 0,
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(height: 1, thickness: 1, color: divider),
              ),
              leading: IconButton(
                tooltip: _isSearching ? 'Exit search' : 'Back',
                icon: huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                  color: fg,
                  size: context.dp(22),
                  strokeWidth: 1.9,
                ),
                onPressed: () {
                  if (_isSearching) {
                    setState(() {
                      _isSearching = false;
                      _searchQuery = '';
                      _searchController.clear();
                    });
                  } else {
                    Navigator.of(context).pop();
                  }
                },
              ),
              title: _buildAppBarTitle(group, isDark),
              actions: [
                if (_isSearching)
                  IconButton(
                    tooltip: 'Clear search',
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedCancel01,
                      color: fg,
                      size: context.dp(20),
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                else
                  PopupMenuButton<String>(
                    tooltip: 'More options',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: fg,
                      size: context.dp(22),
                    ),
                    color: AppColors.modalSurface(isDark),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: AppColors.modalBorder(isDark)),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'info':
                          _openGroupInfo(group);
                          break;
                        case 'search':
                          setState(() => _isSearching = true);
                          break;
                        case 'attach':
                          if (!_isUploading) _showAttachmentSheet();
                          break;
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem<String>(
                        value: 'info',
                        child: Row(
                          children: [
                            huge.HugeIcon(
                              icon:
                                  huge.HugeIcons.strokeRoundedInformationCircle,
                              color: fg,
                              size: context.dp(18),
                            ),
                            SizedBox(width: context.dp(10)),
                            Text(
                              'Group Info',
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'search',
                        child: Row(
                          children: [
                            huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedSearch01,
                              color: fg,
                              size: context.dp(18),
                            ),
                            SizedBox(width: context.dp(10)),
                            Text(
                              'Search messages',
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'attach',
                        child: Row(
                          children: [
                            huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedAdd01,
                              color: fg,
                              size: context.dp(18),
                            ),
                            SizedBox(width: context.dp(10)),
                            Text(
                              'Share media & files',
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            body: groupDeleted
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(context.dp(24)),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'This group no longer exists.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: muted,
                              fontSize: context.sp(14.5),
                            ),
                          ),
                          SizedBox(height: context.dp(12)),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Go Back'),
                          ),
                        ],
                      ),
                    ),
                  )
                : Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: Image.asset(
                            isDark
                                ? 'assets/Wallpaper/cuqter_dark.jpg'
                                : 'assets/Wallpaper/cuqter_light.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                ColoredBox(color: AppColors.primaryBg(isDark)),
                          ),
                        ),
                      ),
                      Column(
                        children: [
                          if (_isUploading)
                            LinearProgressIndicator(
                              value: _uploadProgress > 0
                                  ? _uploadProgress
                                  : null,
                              minHeight: 2.5,
                              backgroundColor: AppColors.elevatedSurface(
                                isDark,
                              ),
                              valueColor: AlwaysStoppedAnimation<Color>(fg),
                            ),
                          if (groupSnapshot.hasError)
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(14),
                                vertical: context.dp(6),
                              ),
                              color: AppColors.errorFailed.withValues(
                                alpha: 0.14,
                              ),
                              child: Text(
                                'Could not refresh group details.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.errorFailed,
                                  fontSize: context.sp(12),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Stack(
                              children: [
                                _buildMessagesArea(group, isDark),
                                if (_showScrollToBottom &&
                                    _lastMessages.isNotEmpty)
                                  Positioned(
                                    right: context.dp(14),
                                    bottom: context.dp(12),
                                    child: Material(
                                      color: AppColors.surfaceCard(isDark),
                                      elevation: 3,
                                      shape: CircleBorder(
                                        side: BorderSide(color: divider),
                                      ),
                                      child: IconButton(
                                        tooltip: 'Scroll to bottom',
                                        icon: Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          color: fg,
                                        ),
                                        onPressed: _scrollToBottom,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          _buildComposer(group, isDark),
                        ],
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _AttachmentOption extends StatelessWidget {
  final dynamic icon;
  final String label;
  final Color color;
  final Color fg;
  final VoidCallback onTap;

  const _AttachmentOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.fg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(context.dp(14)),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: context.dp(50),
              height: context.dp(50),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: huge.HugeIcon(
                  icon: icon,
                  color: color,
                  size: context.dp(24),
                ),
              ),
            ),
            SizedBox(height: context.dp(6)),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: context.sp(12.5),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
