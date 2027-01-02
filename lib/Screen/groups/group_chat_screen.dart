import 'dart:async';
import 'dart:io' show File;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cuqter/Screen/calls/call_screen.dart';
import 'package:cuqter/Screen/groups/group_profile_screen.dart';
import 'package:cuqter/models/group_model.dart';
import 'package:cuqter/modules/wallpaper.dart';
import 'package:cuqter/services/cloudinary_service.dart';
import 'package:cuqter/services/group_service.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/chat_composer_bar.dart';
import 'package:cuqter/widgets/chat_message_text.dart';
import 'package:cuqter/widgets/group_widgets.dart';
import 'package:cuqter/widgets/inline_audio_player.dart';
import 'package:cuqter/widgets/shared_entity_cards.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  MessageService? _messageServiceInstance;
  MessageService get _messageService =>
      _messageServiceInstance ??= MessageService();
  late final Stream<GroupModel?> _groupStream;
  late final Stream<List<GroupMessageModel>> _messagesStream;

  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _composerFocusNode = FocusNode();
  final ImagePicker _imagePicker = ImagePicker();
  final AudioRecorder _audioRecorder = AudioRecorder();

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
  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  String? _recordPath;
  int _previousMessageCount = 0;
  bool _isMuted = false;
  int _wallpaperIndex = 0;
  String? _customWallpaperUrl;
  bool _isSelecting = false;
  final Set<String> _selectedMessageIds = <String>{};

  GroupMessageModel? _replyingTo;
  String? _highlightedMessageId;
  Timer? _highlightTimer;

  String? get _currentUid => _groupService.currentUserId;

  String _getChatId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return ids.join('_');
  }

  @override
  void initState() {
    super.initState();
    _groupService = widget.groupService ?? GroupService();
    _latestGroup = widget.initialGroup;
    _groupStream = _groupService.streamGroupDetails(widget.groupId);
    _messagesStream = _groupService.streamMessages(widget.groupId);

    _messageController.addListener(_onComposerTextChanged);
    _scrollController.addListener(_onScroll);
    _loadGroupPreferences();

    if (_latestGroup != null) {
      _refreshMembersIfNeeded(_latestGroup!);
    }
  }

  Future<void> _loadGroupPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localUrl = prefs.getString('wallpaper_group_${widget.groupId}_url');
      final localIndex = prefs.getInt(
        'wallpaper_group_${widget.groupId}_index',
      );
      final muted = prefs.getBool('mute_group_${widget.groupId}') ?? false;
      if (!mounted) return;
      setState(() {
        _customWallpaperUrl =
            localUrl ?? prefs.getString('global_wallpaper_url');
        _wallpaperIndex =
            localIndex ?? prefs.getInt('global_wallpaper_index') ?? 0;
        _isMuted = muted;
      });
    } catch (_) {
      // Fall back to default theme wallpaper and unmuted state.
    }
  }

  Future<void> _saveWallpaperPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_customWallpaperUrl != null) {
        await prefs.setString(
          'wallpaper_group_${widget.groupId}_url',
          _customWallpaperUrl!,
        );
      } else {
        await prefs.remove('wallpaper_group_${widget.groupId}_url');
      }
      await prefs.setInt(
        'wallpaper_group_${widget.groupId}_index',
        _wallpaperIndex,
      );
    } catch (_) {
      // Ignore persistence failures silently.
    }
  }

  Future<void> _toggleMute() async {
    final next = !_isMuted;
    setState(() => _isMuted = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('mute_group_${widget.groupId}', next);
    } catch (_) {
      // Keep UI responsive.
    }
    if (!mounted) return;
    showCustomSnackBar(
      context,
      next ? 'Notifications muted for this group' : 'Notifications unmuted',
      type: SnackBarType.info,
      duration: const Duration(seconds: 2),
    );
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

  Widget _buildWallpaperBackground(bool isDark) {
    if (_customWallpaperUrl != null && _customWallpaperUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: _customWallpaperUrl!,
        fit: BoxFit.cover,
        errorWidget: (_, _, _) =>
            ColoredBox(color: AppColors.primaryBg(isDark)),
      );
    }
    final safeIdx = _wallpaperIndex.clamp(
      0,
      ChatWallpaper.defaultWallpapers.length - 1,
    );
    final wp = ChatWallpaper.defaultWallpapers[safeIdx];
    switch (wp.type) {
      case WallpaperType.theme:
        return Image.asset(
          isDark
              ? 'assets/Wallpaper/cuqter_dark.jpg'
              : 'assets/Wallpaper/cuqter_light.jpg',
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              ColoredBox(color: AppColors.primaryBg(isDark)),
        );
      case WallpaperType.asset:
        return Image.asset(
          wp.path ??
              (isDark
                  ? 'assets/Wallpaper/cuqter_dark.jpg'
                  : 'assets/Wallpaper/cuqter_light.jpg'),
          fit: wp.fit,
          errorBuilder: (_, _, _) =>
              ColoredBox(color: AppColors.primaryBg(isDark)),
        );
      case WallpaperType.color:
        return ColoredBox(color: wp.color ?? AppColors.primaryBg(isDark));
      case WallpaperType.network:
        return wp.path != null
            ? CachedNetworkImage(
                imageUrl: wp.path!,
                fit: wp.fit,
                errorWidget: (_, _, _) =>
                    ColoredBox(color: AppColors.primaryBg(isDark)),
              )
            : ColoredBox(color: AppColors.primaryBg(isDark));
    }
  }

  void _showWallpaperOptions() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final divider = AppColors.dividerColor(isDark);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      isScrollControlled: true,
      builder: (sheetCtx) {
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
                Text(
                  'Chat Wallpaper',
                  style: TextStyle(
                    color: fg,
                    fontSize: context.sp(17),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: context.dp(4)),
                Text(
                  'Choose a background for this group chat',
                  style: TextStyle(color: muted, fontSize: context.sp(12.5)),
                ),
                SizedBox(height: context.dp(16)),
                SizedBox(
                  height: context.dp(132),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: ChatWallpaper.defaultWallpapers.length,
                    separatorBuilder: (_, _) => SizedBox(width: context.dp(10)),
                    itemBuilder: (_, index) {
                      final wp = ChatWallpaper.defaultWallpapers[index];
                      final isSelected =
                          _customWallpaperUrl == null &&
                          _wallpaperIndex == index;
                      final assetPath = wp.type == WallpaperType.theme
                          ? (isDark
                                ? 'assets/Wallpaper/cuqter_dark.jpg'
                                : 'assets/Wallpaper/cuqter_light.jpg')
                          : wp.path;
                      return GestureDetector(
                        onTap: () async {
                          setState(() {
                            _customWallpaperUrl = null;
                            _wallpaperIndex = index;
                          });
                          await _saveWallpaperPreference();
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        },
                        child: Column(
                          children: [
                            Container(
                              width: context.dp(74),
                              height: context.dp(104),
                              decoration: BoxDecoration(
                                color: elevatedBg,
                                borderRadius: BorderRadius.circular(
                                  context.dp(14),
                                ),
                                border: Border.all(
                                  color: isSelected ? fg : divider,
                                  width: isSelected ? 2.2 : 1,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (assetPath != null)
                                    Image.asset(
                                      assetPath,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          ColoredBox(color: elevatedBg),
                                    ),
                                  if (isSelected)
                                    Align(
                                      alignment: Alignment.topRight,
                                      child: Container(
                                        margin: EdgeInsets.all(context.dp(5)),
                                        padding: EdgeInsets.all(context.dp(2)),
                                        decoration: BoxDecoration(
                                          color: fg,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          Icons.check_rounded,
                                          size: context.dp(12),
                                          color: AppColors.primaryBg(isDark),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            SizedBox(height: context.dp(6)),
                            Text(
                              _wallpaperLabel(wp),
                              style: TextStyle(
                                color: isSelected ? fg : muted,
                                fontSize: context.sp(11),
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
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

  Future<void> _showCallMemberPicker(
    GroupModel? group, {
    required bool isVideo,
  }) async {
    final targetGroup = group ?? _latestGroup;
    if (targetGroup != null && _members.isEmpty) {
      await _refreshMembersIfNeeded(targetGroup);
    }
    if (!mounted) return;

    final uid = _currentUid;
    final callableMembers = _members.where((m) => m.uid != uid).toList();
    if (callableMembers.isEmpty) {
      showCustomSnackBar(
        context,
        'No other members in this group to call.',
        type: SnackBarType.info,
      );
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      isScrollControlled: true,
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.65,
            ),
            padding: EdgeInsets.fromLTRB(
              context.dp(16),
              context.dp(12),
              context.dp(16),
              context.dp(16),
            ),
            decoration: BoxDecoration(
              color: AppColors.modalSurface(isDark),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(context.dp(24)),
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
                    margin: EdgeInsets.only(bottom: context.dp(14)),
                    decoration: BoxDecoration(
                      color: AppColors.dividerColor(isDark),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  isVideo ? 'Video Call a Member' : 'Voice Call a Member',
                  style: TextStyle(
                    color: fg,
                    fontSize: context.sp(17),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: context.dp(4)),
                Text(
                  'Choose who to call from this group',
                  style: TextStyle(color: muted, fontSize: context.sp(12.5)),
                ),
                SizedBox(height: context.dp(10)),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: callableMembers.length,
                    itemBuilder: (_, index) {
                      final member = callableMembers[index];
                      return ListTile(
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: context.dp(4),
                          vertical: context.dp(2),
                        ),
                        leading: GroupAvatar(
                          name: member.displayName,
                          avatarColor:
                              kGroupAvatarColors[member.uid.hashCode.abs() %
                                  kGroupAvatarColors.length],
                          size: context.dp(40),
                        ),
                        title: Text(
                          member.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: member.username.isNotEmpty
                            ? Text(
                                '@${member.username}',
                                style: TextStyle(
                                  color: muted,
                                  fontSize: context.sp(12),
                                ),
                              )
                            : null,
                        trailing: huge.HugeIcon(
                          icon: isVideo
                              ? huge.HugeIcons.strokeRoundedVideo01
                              : huge.HugeIcons.strokeRoundedCall,
                          color: fg,
                          size: context.dp(20),
                        ),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          _startCallWithMember(member, isVideo: isVideo);
                        },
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

  void _startCallWithMember(GroupMember member, {required bool isVideo}) {
    final currentUid = _currentUid;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CallScreen(
          isVideoCall: isVideo,
          receiverName: member.displayName,
          receiverId: member.uid,
          onRoomCreated: (roomId) async {
            if (currentUid == null) return;
            await _messageService.logCall(
              currentUserId: currentUid,
              peerId: member.uid,
              type: isVideo ? 'video' : 'voice',
              status: 'outgoing',
              roomId: roomId,
            );
            await _messageService.logCall(
              currentUserId: member.uid,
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

  Future<void> _confirmClearChat() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          'Clear chat?',
          style: TextStyle(
            color: AppColors.textMain(isDark),
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'This will permanently delete all messages in this group for everyone.',
          style: TextStyle(color: AppColors.textMuted(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textMuted(isDark)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text(
              'Clear',
              style: TextStyle(
                color: Colors.orange,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _groupService.clearAllMessages(widget.groupId);
      if (!mounted) return;
      showCustomSnackBar(context, 'Group chat cleared');
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Could not clear group chat.', isError: true);
    }
  }

  Future<void> _confirmLeaveOrDeleteGroup(GroupModel? group) async {
    final uid = _currentUid;
    final isAdmin = uid != null && group != null && group.isAdmin(uid);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          isAdmin ? 'Delete group?' : 'Leave group?',
          style: TextStyle(
            color: AppColors.textMain(isDark),
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          isAdmin
              ? 'Deleting this group will permanently remove it and all its messages for everyone.'
              : 'You will stop receiving messages from this group until added back.',
          style: TextStyle(color: AppColors.textMuted(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textMuted(isDark)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(
              isAdmin ? 'Delete' : 'Leave',
              style: const TextStyle(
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
      if (isAdmin) {
        await _groupService.deleteGroup(widget.groupId);
      } else {
        await _groupService.leaveGroup(widget.groupId);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        isAdmin ? 'Could not delete group.' : 'Could not leave group.',
        isError: true,
      );
    }
  }

  Future<void> _showForwardSheet(GroupMessageModel msg) async {
    final currentUid = _currentUid;
    if (currentUid == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);

    List<GroupMember> users = const [];
    List<GroupModel> otherGroups = const [];
    try {
      users = await _groupService.fetchSelectableUsers();
      final allGroups = await _groupService.getUserGroups(currentUid).first;
      otherGroups = allGroups.where((g) => g.id != widget.groupId).toList();
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Could not load contacts.', isError: true);
      return;
    }
    if (!mounted) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      isScrollControlled: true,
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.72,
            ),
            padding: EdgeInsets.fromLTRB(
              context.dp(16),
              context.dp(12),
              context.dp(16),
              context.dp(16),
            ),
            decoration: BoxDecoration(
              color: AppColors.modalSurface(isDark),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(context.dp(24)),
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
                    margin: EdgeInsets.only(bottom: context.dp(14)),
                    decoration: BoxDecoration(
                      color: AppColors.dividerColor(isDark),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  'Forward to',
                  style: TextStyle(
                    color: fg,
                    fontSize: context.sp(17),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: context.dp(10)),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (otherGroups.isNotEmpty) ...[
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: context.dp(6),
                          ),
                          child: Text(
                            'GROUPS',
                            style: TextStyle(
                              color: muted,
                              fontSize: context.sp(11),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        ...otherGroups.map(
                          (g) => ListTile(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: context.dp(4),
                            ),
                            leading: GroupAvatar(
                              name: g.name,
                              avatarColor: g.avatarColor,
                              size: context.dp(38),
                            ),
                            title: Text(
                              g.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${g.memberCount} members',
                              style: TextStyle(
                                color: muted,
                                fontSize: context.sp(12),
                              ),
                            ),
                            trailing: Icon(
                              Icons.send_rounded,
                              color: muted,
                              size: context.dp(18),
                            ),
                            onTap: () async {
                              Navigator.of(sheetCtx).pop();
                              await _forwardToGroup(g, msg);
                            },
                          ),
                        ),
                      ],
                      if (users.isNotEmpty) ...[
                        Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: context.dp(6),
                          ),
                          child: Text(
                            'PEOPLE',
                            style: TextStyle(
                              color: muted,
                              fontSize: context.sp(11),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        ...users.map(
                          (u) => ListTile(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: context.dp(4),
                            ),
                            leading: GroupAvatar(
                              name: u.displayName,
                              avatarColor:
                                  kGroupAvatarColors[u.uid.hashCode.abs() %
                                      kGroupAvatarColors.length],
                              size: context.dp(38),
                            ),
                            title: Text(
                              u.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: u.username.isNotEmpty
                                ? Text(
                                    '@${u.username}',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: context.sp(12),
                                    ),
                                  )
                                : null,
                            trailing: Icon(
                              Icons.send_rounded,
                              color: muted,
                              size: context.dp(18),
                            ),
                            onTap: () async {
                              Navigator.of(sheetCtx).pop();
                              await _forwardToUser(u, msg);
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _forwardToGroup(GroupModel target, GroupMessageModel msg) async {
    try {
      final hasMedia =
          (msg.mediaUrl?.isNotEmpty ?? false) && msg.type != 'text';
      if (hasMedia) {
        await _groupService.sendMediaMessage(
          groupId: target.id,
          type: msg.type,
          mediaUrl: msg.mediaUrl!,
          fileName: msg.fileName,
          previewText: _replyPreviewText(msg),
        );
      } else {
        await _groupService.sendTextMessage(groupId: target.id, text: msg.text);
      }
      if (!mounted) return;
      showCustomSnackBar(context, 'Forwarded to ${target.name}');
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to forward message.', isError: true);
    }
  }

  Future<void> _forwardToUser(GroupMember user, GroupMessageModel msg) async {
    final currentUid = _currentUid;
    if (currentUid == null) return;
    try {
      final chatId = _getChatId(currentUid, user.uid);
      final isMedia = (msg.mediaUrl?.isNotEmpty ?? false) && msg.type != 'text';
      await _messageService.sendMessage(
        chatId: chatId,
        senderId: currentUid,
        receiverId: user.uid,
        text: isMedia ? msg.mediaUrl! : msg.text,
        type: isMedia ? msg.type : 'text',
      );
      if (!mounted) return;
      showCustomSnackBar(context, 'Forwarded to ${user.displayName}');
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(context, 'Failed to forward message.', isError: true);
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _recordTimer?.cancel();
    _audioRecorder.dispose();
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

  Future<void> _startRecording() async {
    if (_isRecording || _isUploading) return;
    if (kIsWeb) {
      showCustomSnackBar(
        context,
        'Hold-to-record voice notes are available on mobile.',
        type: SnackBarType.info,
      );
      return;
    }
    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (!mounted) return;
        showCustomSnackBar(
          context,
          'Microphone permission denied.',
          isError: true,
        );
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/group_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      _recordTimer?.cancel();
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
        _recordPath = path;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Could not start voice recording.',
        isError: true,
      );
    }
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    final path = _recordPath;
    setState(() {
      _isRecording = false;
      _recordSeconds = 0;
      _recordPath = null;
    });
    try {
      await _audioRecorder.stop();
      if (path != null) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    } catch (_) {}
  }

  Future<void> _stopAndSendRecording() async {
    if (!_isRecording) return;
    _recordTimer?.cancel();
    final fallbackPath = _recordPath;
    setState(() {
      _isRecording = false;
      _recordSeconds = 0;
      _recordPath = null;
    });
    try {
      final stoppedPath = await _audioRecorder.stop() ?? fallbackPath;
      if (stoppedPath == null || stoppedPath.isEmpty) return;
      final file = File(stoppedPath);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      try {
        await file.delete();
      } catch (_) {}
      if (bytes.isEmpty) return;
      await _uploadAndSendMedia(
        bytes: bytes,
        fileName: 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
        resourceType: 'video',
        messageType: 'audio',
        previewText: 'Voice message',
      );
    } catch (_) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Could not send voice message.',
        isError: true,
      );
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

  Future<void> _openContactShareSheet() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (_) => ShareContactBottomSheet(
        onSend: (contact) async {
          try {
            await _groupService.sendMediaMessage(
              groupId: widget.groupId,
              type: 'contact',
              mediaUrl: '',
              previewText: contact.toJsonString(),
            );
          } catch (_) {
            if (!mounted) return;
            showCustomSnackBar(
              context,
              'Failed to share contact.',
              isError: true,
            );
          }
        },
      ),
    );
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
            showCustomSnackBar(context, 'Failed to share user.', isError: true);
          }
        },
      ),
    );
  }

  void _showAttachmentSheet() {
    showChatAttachmentPopup(
      context,
      onGalleryTap: _pickGalleryMedia,
      onAudioTap: _pickAudio,
      onDocumentTap: _pickDocument,
      onLocationTap: _sendLocation,
      onContactsTap: _openContactShareSheet,
      onUserTap: _openUserShareSheet,
      footerText: 'Shared with all members in this group',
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

  void _showMessageActions(
    GroupMessageModel msg,
    GroupModel? group, {
    Offset? tapPosition,
  }) {
    if (msg.isSystem) return;
    HapticFeedback.mediumImpact();
    final uid = _currentUid;
    final canDelete =
        uid != null &&
        (msg.senderId == uid || (group != null && group.isAdmin(uid)));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final currentReaction = uid != null ? msg.reactions[uid] : null;
    final hasText = msg.text.trim().isNotEmpty;

    // On Web with right-click position, show sleek cursor-positioned context menu.
    if (kIsWeb && tapPosition != null) {
      final overlay =
          Overlay.of(context).context.findRenderObject() as RenderBox?;
      if (overlay != null) {
        final position = RelativeRect.fromRect(
          Rect.fromPoints(tapPosition, tapPosition),
          Offset.zero & overlay.size,
        );
        showMenu<void>(
          context: context,
          position: position,
          color: AppColors.modalSurface(isDark),
          elevation: 12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
          ),
          items: [
            PopupMenuItem<void>(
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
                  children: _quickReactions.map((emoji) {
                    final isSelected = currentReaction == emoji;
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        onTap: () {
                          Navigator.pop(context);
                          _toggleReaction(msg, emoji);
                        },
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(6),
                            vertical: context.dp(4),
                          ),
                          decoration: isSelected
                              ? BoxDecoration(
                                  color: fg.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                )
                              : null,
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
            if (hasText)
              PopupMenuItem<void>(
                height: 38,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: msg.text));
                  showCustomSnackBar(
                    context,
                    'Message copied',
                    type: SnackBarType.info,
                    duration: const Duration(seconds: 1),
                  );
                },
                child: Row(
                  children: [
                    Icon(Icons.copy_rounded, size: 18, color: fg),
                    const SizedBox(width: 12),
                    Text('Copy', style: TextStyle(color: fg, fontSize: 14)),
                  ],
                ),
              ),
            PopupMenuItem<void>(
              height: 38,
              onTap: () {
                setState(() {
                  _replyingTo = msg;
                  _showEmojiPicker = false;
                });
                _composerFocusNode.requestFocus();
              },
              child: Row(
                children: [
                  Icon(Icons.reply_rounded, size: 18, color: fg),
                  const SizedBox(width: 12),
                  Text('Reply', style: TextStyle(color: fg, fontSize: 14)),
                ],
              ),
            ),
            PopupMenuItem<void>(
              height: 38,
              onTap: () => _showForwardSheet(msg),
              child: Row(
                children: [
                  Icon(Icons.forward_rounded, size: 18, color: fg),
                  const SizedBox(width: 12),
                  Text('Forward', style: TextStyle(color: fg, fontSize: 14)),
                ],
              ),
            ),
            PopupMenuItem<void>(
              height: 38,
              onTap: () {
                setState(() {
                  _isSelecting = true;
                  _selectedMessageIds.add(msg.id);
                });
              },
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded, size: 18, color: fg),
                  const SizedBox(width: 12),
                  Text('Select', style: TextStyle(color: fg, fontSize: 14)),
                ],
              ),
            ),
            if (canDelete) ...[
              const PopupMenuDivider(height: 1),
              PopupMenuItem<void>(
                height: 38,
                onTap: () => _confirmDeleteMessage(msg),
                child: const Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.errorFailed,
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Delete',
                      style: TextStyle(
                        color: AppColors.errorFailed,
                        fontSize: 14,
                      ),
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
      final color = isDestructive ? AppColors.errorFailed : fg;
      return ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isDestructive
                ? color.withValues(alpha: 0.1)
                : fg.withValues(alpha: 0.05),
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

    // Mobile: 3-card floating sheet matching ChatScreen.
    showModalBottomSheet<void>(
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
                        children: _quickReactions.map((emoji) {
                          final isSelected = currentReaction == emoji;
                          return Flexible(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                context.dp(20),
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _toggleReaction(msg, emoji);
                              },
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(6),
                                  vertical: context.dp(4),
                                ),
                                decoration: isSelected
                                    ? BoxDecoration(
                                        color: fg.withValues(alpha: 0.14),
                                        shape: BoxShape.circle,
                                      )
                                    : null,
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
                          if (hasText)
                            buildActionItem(
                              ctx,
                              Icons.copy_rounded,
                              'Copy',
                              () {
                                Clipboard.setData(
                                  ClipboardData(text: msg.text),
                                );
                                showCustomSnackBar(
                                  context,
                                  'Message copied',
                                  type: SnackBarType.info,
                                  duration: const Duration(seconds: 1),
                                );
                              },
                            ),
                          buildActionItem(
                            ctx,
                            Icons.reply_rounded,
                            'Reply',
                            () {
                              setState(() {
                                _replyingTo = msg;
                                _showEmojiPicker = false;
                              });
                              _composerFocusNode.requestFocus();
                            },
                          ),
                          buildActionItem(
                            ctx,
                            Icons.forward_rounded,
                            'Forward',
                            () => _showForwardSheet(msg),
                          ),
                          Divider(
                            color: AppColors.dividerColor(isDark),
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
                                _selectedMessageIds.add(msg.id);
                              });
                            },
                          ),
                        ],
                      ),
                    ),

                    // 3. Isolated Destructive Action
                    if (canDelete) ...[
                      const SizedBox(height: 16),
                      Container(
                        decoration: AppColors.modalDecoration(
                          ctx,
                          borderRadius: 20,
                        ),
                        child: buildActionItem(
                          ctx,
                          Icons.delete_outline_rounded,
                          'Delete',
                          () => _confirmDeleteMessage(msg),
                          isDestructive: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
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

    final isSelected = _selectedMessageIds.contains(msg.id);
    Offset? lastLongPressPos;

    return AnimatedContainer(
      key: key,
      duration: const Duration(milliseconds: 220),
      color: isSelected || isHighlighted
          ? AppColors.textMain(
              isDark,
            ).withValues(alpha: isSelected ? 0.14 : 0.1)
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
          if (_isSelecting) ...[
            Padding(
              padding: EdgeInsets.only(
                right: context.dp(6),
                bottom: context.dp(4),
              ),
              child: Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: context.dp(20),
                color: isSelected
                    ? AppColors.textMain(isDark)
                    : AppColors.textMuted(isDark),
              ),
            ),
          ],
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
                  onTap: _isSelecting
                      ? () {
                          setState(() {
                            if (isSelected) {
                              _selectedMessageIds.remove(msg.id);
                              if (_selectedMessageIds.isEmpty) {
                                _isSelecting = false;
                              }
                            } else {
                              _selectedMessageIds.add(msg.id);
                            }
                          });
                        }
                      : null,
                  onLongPressStart: (details) {
                    lastLongPressPos = details.globalPosition;
                  },
                  onLongPress: () => _showMessageActions(
                    msg,
                    group,
                    tapPosition: lastLongPressPos,
                  ),
                  onSecondaryTapDown: (details) => _showMessageActions(
                    msg,
                    group,
                    tapPosition: details.globalPosition,
                  ),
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
            child: _isRecording
                ? ChatRecordingBar(
                    elapsedSeconds: _recordSeconds,
                    isDark: isDark,
                    pillColor: AppColors.surfaceCard(
                      isDark,
                    ).withValues(alpha: 0.96),
                    pillBorderColor: divider,
                    onCancel: _cancelRecording,
                    onSend: _stopAndSendRecording,
                  )
                : ChatComposerBar(
                    controller: _messageController,
                    focusNode: _composerFocusNode,
                    isDark: isDark,
                    pillColor: AppColors.surfaceCard(
                      isDark,
                    ).withValues(alpha: 0.96),
                    pillBorderColor: divider,
                    isAttachmentMenuOpen: false,
                    showEmojiPicker: _showEmojiPicker,
                    alwaysShowSend: false,
                    isBusy: _isUploading,
                    hintText: 'Message...',
                    textInputAction: kIsWeb
                        ? TextInputAction.newline
                        : TextInputAction.send,
                    onSubmitted: (_) {
                      if (!kIsWeb) _sendMessage();
                    },
                    onFieldTap: () {
                      if (_showEmojiPicker) {
                        setState(() => _showEmojiPicker = false);
                      }
                    },
                    onKeyEvent: (_, event) {
                      final isEnter =
                          event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.enter;
                      final isShift = HardwareKeyboard.instance.isShiftPressed;
                      if (kIsWeb && isEnter && !isShift) {
                        _sendMessage();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    onToggleAttachments: _showAttachmentSheet,
                    onToggleEmojiPicker: () {
                      HapticFeedback.selectionClick();
                      if (_showEmojiPicker) {
                        _composerFocusNode.requestFocus();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          setState(() => _showEmojiPicker = false);
                        });
                      } else {
                        _composerFocusNode.unfocus();
                        SystemChannels.textInput.invokeMethod('TextInput.hide');
                        setState(() => _showEmojiPicker = true);
                      }
                    },
                    onOpenCamera: _pickCameraPhoto,
                    onStartRecording: _startRecording,
                    onMicTapHint: () => showCustomSnackBar(
                      context,
                      'Hold the mic to record a voice message',
                      type: SnackBarType.info,
                    ),
                    onSend: _sendMessage,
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
              child: ChatEmojiStickerPanel(
                controller: _messageController,
                onChanged: _onComposerTextChanged,
                config: ChatEmojiStickerPanel.defaultConfig(context, isDark),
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

        final isAdmin =
            _currentUid != null && group != null && group.isAdmin(_currentUid!);
        return PopScope(
          canPop: !_showEmojiPicker && !_isSearching && !_isSelecting,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_isSelecting) {
              setState(() {
                _isSelecting = false;
                _selectedMessageIds.clear();
              });
            } else if (_showEmojiPicker) {
              setState(() => _showEmojiPicker = false);
            } else if (_isSearching) {
              setState(() {
                _isSearching = false;
                _searchQuery = '';
                _searchController.clear();
              });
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
                else ...[
                  IconButton(
                    tooltip: 'Voice Call',
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedCall,
                      color: fg,
                      size: 22,
                    ),
                    onPressed: () =>
                        _showCallMemberPicker(group, isVideo: false),
                  ),
                  IconButton(
                    tooltip: 'Video Call',
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedVideo01,
                      color: fg,
                      size: 22,
                    ),
                    onPressed: () =>
                        _showCallMemberPicker(group, isVideo: true),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'More options',
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedMore03,
                      color: fg,
                      size: 22,
                    ),
                    color: AppColors.modalSurface(isDark),
                    elevation: 12,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: AppColors.modalBorder(isDark),
                        width: 1.25,
                      ),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'info':
                          _openGroupInfo(group);
                          break;
                        case 'search':
                          setState(() => _isSearching = true);
                          break;
                        case 'wallpaper':
                          _showWallpaperOptions();
                          break;
                        case 'mute':
                          _toggleMute();
                          break;
                        case 'clearChat':
                          _confirmClearChat();
                          break;
                        case 'leaveOrDelete':
                          _confirmLeaveOrDeleteGroup(group);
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
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Group Info',
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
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
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Search',
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'wallpaper',
                        child: Row(
                          children: [
                            huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedImage01,
                              color: fg,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Wallpaper',
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'mute',
                        child: Row(
                          children: [
                            Icon(
                              _isMuted
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_off_rounded,
                              color: _isMuted ? fg : muted,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _isMuted
                                  ? 'Unmute Notifications'
                                  : 'Mute Notifications',
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      if (isAdmin)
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
                                  color: fg,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      PopupMenuItem<String>(
                        value: 'leaveOrDelete',
                        child: Row(
                          children: [
                            const huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedDelete01,
                              color: AppColors.errorFailed,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              isAdmin ? 'Delete Group' : 'Leave Group',
                              style: const TextStyle(
                                color: AppColors.errorFailed,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            bottomNavigationBar: _isSelecting
                ? SafeArea(
                    child: Container(
                      color: AppColors.surfaceCard(isDark),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: Icon(Icons.close_rounded, color: fg),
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
                              color: fg,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: Icon(Icons.copy_rounded, color: fg),
                            tooltip: 'Copy',
                            onPressed: _selectedMessageIds.isEmpty
                                ? null
                                : () async {
                                    final selectedTexts = _lastMessages
                                        .where(
                                          (m) =>
                                              _selectedMessageIds.contains(
                                                m.id,
                                              ) &&
                                              m.text.trim().isNotEmpty,
                                        )
                                        .map((m) => m.text.trim())
                                        .toList();
                                    if (selectedTexts.isNotEmpty) {
                                      await Clipboard.setData(
                                        ClipboardData(
                                          text: selectedTexts.join('\n'),
                                        ),
                                      );
                                    }
                                    if (!mounted) return;
                                    showCustomSnackBar(
                                      this.context,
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
                            color: AppColors.errorFailed,
                            onPressed: _selectedMessageIds.isEmpty
                                ? null
                                : () async {
                                    final uid = _currentUid;
                                    final deletableIds = _lastMessages
                                        .where(
                                          (m) =>
                                              _selectedMessageIds.contains(
                                                m.id,
                                              ) &&
                                              (m.senderId == uid || isAdmin),
                                        )
                                        .map((m) => m.id)
                                        .toList();
                                    setState(() {
                                      _isSelecting = false;
                                      _selectedMessageIds.clear();
                                    });
                                    if (deletableIds.isEmpty) {
                                      showCustomSnackBar(
                                        context,
                                        'You can only delete your own messages.',
                                        type: SnackBarType.info,
                                      );
                                      return;
                                    }
                                    try {
                                      await _groupService.deleteMessages(
                                        groupId: widget.groupId,
                                        messageIds: deletableIds,
                                      );
                                    } catch (_) {
                                      if (!mounted) return;
                                      showCustomSnackBar(
                                        this.context,
                                        'Could not delete selected messages.',
                                        isError: true,
                                      );
                                    }
                                  },
                          ),
                        ],
                      ),
                    ),
                  )
                : null,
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
                          child: _buildWallpaperBackground(isDark),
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
