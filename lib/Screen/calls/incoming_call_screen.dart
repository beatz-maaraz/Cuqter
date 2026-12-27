import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Screen/calls/call_screen.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:cuqter/services/notification_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

class IncomingCallScreen extends StatefulWidget {
  final String callerName;
  final String callerId;
  final String roomId;
  final bool isVideoCall;

  const IncomingCallScreen({
    super.key,
    required this.callerName,
    required this.callerId,
    required this.roomId,
    required this.isVideoCall,
  });

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  final _database = FirebaseDatabase.instance;
  final _auth = FirebaseAuth.instance;

  StreamSubscription? _incomingCallSubscription;
  Stream<DocumentSnapshot>? _callerDocStream;
  bool _isActionTaken = false;

  bool get _supportsRingtone =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    if (widget.callerId.isNotEmpty) {
      _callerDocStream = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.callerId)
          .snapshots();
    }

    // Play ringtone for incoming call on mobile
    if (_supportsRingtone) {
      try {
        FlutterRingtonePlayer().play(
          android: AndroidSounds.ringtone,
          ios: IosSounds.glass,
          looping: true,
          volume: 0.3,
        );
      } catch (e) {
        debugPrint('Incoming ringtone error: $e');
      }
    }

    if (_auth.currentUser != null) {
      _incomingCallSubscription = _database
          .ref('incoming_calls/${_auth.currentUser!.uid}')
          .onValue
          .listen(
            (event) {
              if (event.snapshot.value == null && mounted && !_isActionTaken) {
                // Caller hung up
                _stopRingtone();
                NotificationService.cancelCallNotification(widget.roomId);
                Navigator.pop(context);
              }
            },
            onError: (Object error) {
              debugPrint('Incoming call listener error: $error');
            },
          );
    }
  }

  void _stopRingtone() {
    if (_supportsRingtone) {
      try {
        FlutterRingtonePlayer().stop();
      } catch (e) {
        debugPrint('Stop ringtone error: $e');
      }
    }
  }

  @override
  void dispose() {
    _incomingCallSubscription?.cancel();
    _stopRingtone();
    super.dispose();
  }

  void _acceptCall() {
    if (_isActionTaken) return;
    _isActionTaken = true;
    HapticFeedback.mediumImpact();
    _stopRingtone();
    NotificationService.cancelCallNotification(widget.roomId);

    // Remove the incoming call node so it stops ringing for other devices
    if (_auth.currentUser != null) {
      _database.ref('incoming_calls/${_auth.currentUser!.uid}').remove();
    }

    if (!mounted) return;

    // Replace current screen with CallScreen
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => CallScreen(
          roomId: widget.roomId,
          isVideoCall: widget.isVideoCall,
          receiverName: widget.callerName,
          receiverId: widget.callerId,
        ),
      ),
    );
  }

  void _declineCall() {
    if (_isActionTaken) return;
    _isActionTaken = true;
    HapticFeedback.mediumImpact();
    _stopRingtone();
    NotificationService.cancelCallNotification(widget.roomId);

    final currentUid = _auth.currentUser?.uid;
    if (currentUid != null) {
      _database.ref('incoming_calls/$currentUid').remove();
      // Log call as missed for receiver
      final messageService = MessageService();
      messageService.logCall(
        currentUserId: currentUid,
        peerId: widget.callerId,
        type: widget.isVideoCall ? 'video' : 'voice',
        status: 'missed',
        roomId: widget.roomId,
      );
    }
    // Remove the call room so the caller's screen closes
    _database.ref('calls/${widget.roomId}').remove();

    if (mounted) {
      Navigator.pop(context);
    }
  }

  void _showReplyOptionsModal(BuildContext context) {
    final TextEditingController customMessageController =
        TextEditingController();
    final MessageService messageService = MessageService();
    final String currentUserId = _auth.currentUser?.uid ?? '';

    final List<String> quickReplies = [
      "Can't talk right now. What's up?",
      "I'll call you right back.",
      "I'm in a meeting.",
      "Can you text me instead?",
    ];

    Future<void> sendReplyAndOpenChat(String replyText) async {
      if (replyText.trim().isEmpty) return;
      if (_isActionTaken) return;

      _isActionTaken = true;
      _stopRingtone();
      NotificationService.cancelCallNotification(widget.roomId);

      // Stop call & clean nodes
      if (_auth.currentUser != null) {
        _database.ref('incoming_calls/${_auth.currentUser!.uid}').remove();
        messageService.logCall(
          currentUserId: _auth.currentUser!.uid,
          peerId: widget.callerId,
          type: widget.isVideoCall ? 'video' : 'voice',
          status: 'missed',
          roomId: widget.roomId,
        );
      }
      _database.ref('calls/${widget.roomId}').remove();

      // Send text message
      if (currentUserId.isNotEmpty) {
        String chatId = widget.callerId.compareTo(currentUserId) > 0
            ? '${widget.callerId}_$currentUserId'
            : '${currentUserId}_${widget.callerId}';

        await messageService.sendMessage(
          chatId: chatId,
          senderId: currentUserId,
          receiverId: widget.callerId,
          text: replyText.trim(),
          type: 'text',
        );
      }

      if (!mounted || !context.mounted) return;
      Navigator.pop(context); // Close bottom sheet
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ChatScreen(
            receiverId: widget.callerId,
            receiverName: widget.callerName,
          ),
        ),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      backgroundColor: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
      ),
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: Responsive.dialogConstraints(
              context,
              maxWidth: 520,
              maxHeightFraction: 0.85,
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                left: context.dp(16),
                right: context.dp(16),
                top: context.dp(16),
                bottom:
                    MediaQuery.viewInsetsOf(context).bottom + context.dp(16),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Quick Reply',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: context.sp(17),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.close,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                          size: context.dp(20),
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  SizedBox(height: context.dp(8)),
                  ...quickReplies.map(
                    (text) => Container(
                      margin: EdgeInsets.only(bottom: context.dp(6)),
                      child: Material(
                        color: colorScheme.onSurface.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(context.dp(14)),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(context.dp(14)),
                          onTap: () => sendReplyAndOpenChat(text),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: context.dp(14),
                              vertical: context.dp(11),
                            ),
                            child: Row(
                              children: [
                                huge.HugeIcon(
                                  icon: huge.HugeIcons.strokeRoundedMessage01,
                                  color: colorScheme.onSurface.withValues(
                                    alpha: 0.7,
                                  ),
                                  size: context.dp(18),
                                ),
                                SizedBox(width: context.dp(10)),
                                Expanded(
                                  child: Text(
                                    text,
                                    style: TextStyle(
                                      color: colorScheme.onSurface,
                                      fontSize: context.sp(13.5),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: context.dp(8)),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: customMessageController,
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: context.sp(14),
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Type custom message...',
                            hintStyle: TextStyle(
                              fontSize: context.sp(13.5),
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                            filled: true,
                            fillColor: colorScheme.onSurface.withValues(
                              alpha: 0.06,
                            ),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: context.dp(14),
                              vertical: context.dp(10),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(22),
                              ),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onSubmitted: (val) => sendReplyAndOpenChat(val),
                        ),
                      ),
                      SizedBox(width: context.dp(8)),
                      IconButton(
                        onPressed: () =>
                            sendReplyAndOpenChat(customMessageController.text),
                        style: IconButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                        ),
                        icon: Icon(
                          Icons.send,
                          color: colorScheme.onPrimary,
                          size: context.dp(18),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ).whenComplete(customMessageController.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final avatarRadius = context.dp(56).clamp(44.0, 68.0);
    final btnPadding = context.dp(18);
    final btnIconSize = context.dp(28);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0B),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF161618), Color(0xFF0A0A0B)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(20),
                          vertical: context.dp(16),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(12),
                                vertical: context.dp(5),
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.darkSurfaceContainerHigh,
                                borderRadius: BorderRadius.circular(
                                  context.dp(20),
                                ),
                                border: Border.all(
                                  color: AppColors.darkModalBorder,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  huge.HugeIcon(
                                    icon: widget.isVideoCall
                                        ? huge.HugeIcons.strokeRoundedVideo01
                                        : huge.HugeIcons.strokeRoundedCall,
                                    color: AppColors.darkTextPrimary,
                                    size: context.dp(14),
                                  ),
                                  SizedBox(width: context.dp(6)),
                                  Text(
                                    widget.isVideoCall
                                        ? 'Incoming Video Call'
                                        : 'Incoming Voice Call',
                                    style: TextStyle(
                                      color: AppColors.darkTextPrimary,
                                      fontSize: context.sp(12),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: context.dp(16)),
                            Column(
                              children: [
                                RepaintBoundary(
                                  child: RippleAnimation(
                                    child: _callerDocStream == null
                                        ? Container(
                                            padding: EdgeInsets.all(
                                              context.dp(3),
                                            ),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color:
                                                    AppColors.darkModalBorder,
                                                width: 1.5,
                                              ),
                                            ),
                                            child: CircleAvatar(
                                              radius: avatarRadius,
                                              backgroundColor: AppColors
                                                  .darkSurfaceContainerHigh,
                                              child: Icon(
                                                Icons.person,
                                                color: AppColors
                                                    .darkTextSecondary,
                                                size: context.dp(34),
                                              ),
                                            ),
                                          )
                                        : StreamBuilder<DocumentSnapshot>(
                                            stream: _callerDocStream,
                                            builder: (context, snapshot) {
                                              String? profilePic;
                                              if (snapshot.hasData &&
                                                  snapshot.data!.exists) {
                                                final data =
                                                    snapshot.data!.data()
                                                        as Map<String, dynamic>?;
                                                profilePic =
                                                    data?['profilepic'];
                                              }
                                              final hasPic =
                                                  profilePic != null &&
                                                  profilePic.isNotEmpty;
                                              return Container(
                                                padding: EdgeInsets.all(
                                                  context.dp(3),
                                                ),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: AppColors
                                                        .darkModalBorder,
                                                    width: 1.5,
                                                  ),
                                                ),
                                                child: CircleAvatar(
                                                  radius: avatarRadius,
                                                  backgroundColor: AppColors
                                                      .darkSurfaceContainerHigh,
                                                  backgroundImage: hasPic
                                                      ? ResizeImage(
                                                          CachedNetworkImageProvider(
                                                            profilePic,
                                                          ),
                                                          width: 256,
                                                          height: 256,
                                                        )
                                                      : null,
                                                  onBackgroundImageError: hasPic
                                                      ? (_, _) {}
                                                      : null,
                                                  child: !hasPic
                                                      ? Icon(
                                                          Icons.person,
                                                          color: AppColors
                                                              .darkTextSecondary,
                                                          size: context.dp(34),
                                                        )
                                                      : null,
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                ),
                                SizedBox(height: context.dp(18)),
                                Text(
                                  widget.callerName,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: context.sp(24),
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.darkTextPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                SizedBox(height: context.dp(5)),
                                Text(
                                  'Ringing...',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: context.sp(13.5),
                                    color: AppColors.darkTextSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: context.dp(24)),
                            RepaintBoundary(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Material(
                                    color: AppColors.darkModalSurface,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(24),
                                      ),
                                      side: const BorderSide(
                                        color: AppColors.darkModalBorder,
                                        width: 1.1,
                                      ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(24),
                                      ),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        _showReplyOptionsModal(context);
                                      },
                                      child: Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: context.dp(18),
                                          vertical: context.dp(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            huge.HugeIcon(
                                              icon: huge
                                                  .HugeIcons
                                                  .strokeRoundedMessage01,
                                              color: AppColors.darkTextPrimary,
                                              size: context.dp(16),
                                            ),
                                            SizedBox(width: context.dp(7)),
                                            Text(
                                              'Reply',
                                              style: TextStyle(
                                                color:
                                                    AppColors.darkTextPrimary,
                                                fontSize: context.sp(13),
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: context.dp(24)),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 320,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Material(
                                              color: AppColors.errorFailed,
                                              shape: const CircleBorder(),
                                              elevation: 4,
                                              shadowColor: AppColors.errorFailed
                                                  .withValues(alpha: 0.4),
                                              child: InkWell(
                                                customBorder:
                                                    const CircleBorder(),
                                                onTap: _declineCall,
                                                child: Padding(
                                                  padding: EdgeInsets.all(
                                                    btnPadding,
                                                  ),
                                                  child: Transform.rotate(
                                                    angle: 2.356,
                                                    child: huge.HugeIcon(
                                                      icon: huge
                                                          .HugeIcons
                                                          .strokeRoundedCall,
                                                      color: Colors.white,
                                                      size: btnIconSize,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SizedBox(height: context.dp(8)),
                                            Text(
                                              'Decline',
                                              style: TextStyle(
                                                color:
                                                    AppColors.darkTextSecondary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: context.sp(13),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Material(
                                              color: AppColors.onlineSuccess,
                                              shape: const CircleBorder(),
                                              elevation: 4,
                                              shadowColor: AppColors
                                                  .onlineSuccess
                                                  .withValues(alpha: 0.4),
                                              child: InkWell(
                                                customBorder:
                                                    const CircleBorder(),
                                                onTap: _acceptCall,
                                                child: Padding(
                                                  padding: EdgeInsets.all(
                                                    btnPadding,
                                                  ),
                                                  child: huge.HugeIcon(
                                                    icon: widget.isVideoCall
                                                        ? huge
                                                              .HugeIcons
                                                              .strokeRoundedVideo01
                                                        : huge
                                                              .HugeIcons
                                                              .strokeRoundedCall,
                                                    color: Colors.white,
                                                    size: btnIconSize,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            SizedBox(height: context.dp(8)),
                                            Text(
                                              'Accept',
                                              style: TextStyle(
                                                color:
                                                    AppColors.darkTextPrimary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: context.sp(13),
                                              ),
                                            ),
                                          ],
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
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
