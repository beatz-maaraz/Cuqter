import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cuqter/services/active_call_manager.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

class CallScreen extends StatefulWidget {
  final String? roomId;
  final bool isVideoCall;
  final String receiverName;
  final String? receiverId;
  final Function(String)? onRoomCreated;
  final bool restoreActiveSession;

  const CallScreen({
    super.key,
    this.roomId,
    required this.isVideoCall,
    required this.receiverName,
    this.receiverId,
    this.onRoomCreated,
    this.restoreActiveSession = false,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final ActiveCallManager _callManager = ActiveCallManager.instance;
  String? _cachedProfilePicUrl;
  ImageProvider? _cachedAvatarProvider;
  bool _hasPopped = false;
  bool _sessionStartedByScreen = false;

  @override
  void initState() {
    super.initState();
    _syncCachedAvatar();
    _callManager.addListener(_onManagerChanged);

    if (widget.restoreActiveSession && _callManager.hasActiveCall) {
      _sessionStartedByScreen = true;
    } else {
      _initSession();
    }
  }

  void _syncCachedAvatar() {
    final pic = _callManager.receiverProfilePic;
    if (pic != null && pic.isNotEmpty && pic != _cachedProfilePicUrl) {
      _cachedProfilePicUrl = pic;
      _cachedAvatarProvider = ResizeImage(
        CachedNetworkImageProvider(pic),
        width: 256,
        height: 256,
      );
    }
  }

  Future<void> _initSession() async {
    final started = await _callManager.startCall(
      roomId: widget.roomId,
      isVideoCall: widget.isVideoCall,
      receiverName: widget.receiverName,
      receiverId: widget.receiverId,
      onRoomCreated: widget.onRoomCreated,
    );
    _sessionStartedByScreen = started;
    if (!started && mounted && !_hasPopped) {
      _hasPopped = true;
      Navigator.pop(context);
    }
  }

  void _onManagerChanged() {
    if (!mounted) return;
    if (_sessionStartedByScreen && !_callManager.hasActiveCall && !_hasPopped) {
      _hasPopped = true;
      Navigator.pop(context);
      return;
    }
    _syncCachedAvatar();
    setState(() {});
  }

  @override
  void dispose() {
    _callManager.removeListener(_onManagerChanged);
    super.dispose();
  }

  void _minimizeCall() {
    if (_hasPopped) return;
    HapticFeedback.selectionClick();
    if (_callManager.hasActiveCall) {
      _callManager.minimize();
    }
    _hasPopped = true;
    Navigator.pop(context);
  }

  Future<void> _hangUp() async {
    if (_hasPopped) return;
    HapticFeedback.mediumImpact();
    _hasPopped = true;
    Navigator.pop(context);
    await _callManager.endCall();
  }

  @override
  Widget build(BuildContext context) {
    final remoteRenderer = _callManager.remoteRenderer;
    final localRenderer = _callManager.localRenderer;
    final hasRemoteVideo =
        widget.isVideoCall &&
        remoteRenderer != null &&
        remoteRenderer.srcObject != null;
    final hasLocalVideo =
        widget.isVideoCall &&
        localRenderer != null &&
        localRenderer.srcObject != null;

    final displayName = _callManager.receiverName.isNotEmpty
        ? _callManager.receiverName
        : widget.receiverName;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _minimizeCall();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.darkBackground,
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.darkChatListSurface, AppColors.darkBackground],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                if (hasRemoteVideo)
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: RTCVideoView(
                        remoteRenderer,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      ),
                    ),
                  )
                else
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(
                            context.dp(18),
                            context.dp(64),
                            context.dp(18),
                            context.dp(80),
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight:
                                  (constraints.maxHeight - context.dp(144))
                                      .clamp(0.0, double.infinity),
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildAvatarWithRipple(),
                                  SizedBox(height: context.dp(14)),
                                  Text(
                                    displayName,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.darkTextPrimary,
                                      fontSize: context.sp(19.5),
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(6)),
                                  _buildStatusPill(),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                // Local Video PiP preview
                if (hasLocalVideo)
                  Positioned(
                    top: context.dp(66),
                    right: context.dp(12),
                    child: Container(
                      width: context.dp(80).clamp(68.0, 102.0),
                      height: context.dp(112).clamp(96.0, 144.0),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(context.dp(12)),
                        border: Border.all(
                          color: AppColors.darkModalBorder,
                          width: 1.3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(context.dp(10.5)),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            RepaintBoundary(
                              child: RTCVideoView(
                                localRenderer,
                                mirror: true,
                                objectFit: RTCVideoViewObjectFit
                                    .RTCVideoViewObjectFitCover,
                              ),
                            ),
                            if (_callManager.isVideoDisabled)
                              Container(
                                color: AppColors.darkChatListSurface.withValues(
                                  alpha: 0.9,
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.videocam_off_rounded,
                                    color: AppColors.darkTextSecondary,
                                    size: context.dp(22),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Top floating header bar (Minimize, Call Header Info, Add User)
                Positioned(
                  top: context.dp(8),
                  left: context.dp(12),
                  right: context.dp(12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Container(
                        constraints: BoxConstraints(minHeight: context.dp(44)),
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(6),
                          vertical: context.dp(4),
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.darkModalSurface.withValues(
                            alpha: 0.88,
                          ),
                          borderRadius: BorderRadius.circular(context.dp(16)),
                          border: Border.all(
                            color: AppColors.darkModalBorder,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Minimize call',
                              visualDensity: VisualDensity.compact,
                              icon: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedArrowDown01,
                                color: AppColors.darkTextPrimary,
                                size: context.dp(19),
                              ),
                              onPressed: _minimizeCall,
                            ),
                            Expanded(
                              child: hasRemoteVideo
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Text(
                                          displayName,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppColors.darkTextPrimary,
                                            fontSize: context.sp(14.5),
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        SizedBox(height: context.dp(1)),
                                        _buildHeaderStatusText(),
                                      ],
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.lock_outline_rounded,
                                          size: context.dp(12),
                                          color: AppColors.darkTextSecondary,
                                        ),
                                        SizedBox(width: context.dp(5)),
                                        Flexible(
                                          child: Text(
                                            widget.isVideoCall
                                                ? 'Cuqter Video'
                                                : 'Cuqter Voice',
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: AppColors.darkTextPrimary,
                                              fontSize: context.sp(13),
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                            IconButton(
                              tooltip: 'Add participant',
                              visualDensity: VisualDensity.compact,
                              icon: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedUserAdd01,
                                color: AppColors.darkTextSecondary,
                                size: context.dp(17),
                              ),
                              onPressed: () {
                                showCustomSnackBar(
                                  context,
                                  'Add participant feature coming soon!',
                                  type: SnackBarType.info,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Bottom monochrome control dock
                Positioned(
                  bottom: context.dp(16),
                  left: context.dp(14),
                  right: context.dp(14),
                  child: Center(
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(11),
                        vertical: context.dp(8),
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.darkModalSurface.withValues(
                          alpha: 0.94,
                        ),
                        borderRadius: BorderRadius.circular(context.dp(34)),
                        border: Border.all(
                          color: AppColors.darkModalBorder,
                          width: 1.1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!widget.isVideoCall) ...[
                              _buildPillControlButton(
                                tooltip: _callManager.isSpeakerOn
                                    ? 'Speaker on'
                                    : 'Speaker',
                                icon: huge.HugeIcons.strokeRoundedVolumeHigh,
                                color: _callManager.isSpeakerOn
                                    ? AppColors.darkTextPrimary
                                    : AppColors.darkSurfaceContainerHigh,
                                iconColor: _callManager.isSpeakerOn
                                    ? AppColors.darkBackground
                                    : AppColors.darkTextPrimary,
                                size: context.dp(41),
                                iconSize: context.dp(18.5),
                                onTap: _callManager.toggleSpeaker,
                              ),
                              SizedBox(width: context.dp(9.5)),
                            ],
                            _buildPillControlButton(
                              tooltip: _callManager.isMicMuted
                                  ? 'Unmute mic'
                                  : 'Mute mic',
                              icon: _callManager.isMicMuted
                                  ? huge.HugeIcons.strokeRoundedMicOff01
                                  : huge.HugeIcons.strokeRoundedMic01,
                              color: _callManager.isMicMuted
                                  ? AppColors.errorFailed
                                  : AppColors.darkSurfaceContainerHigh,
                              iconColor: Colors.white,
                              size: context.dp(41),
                              iconSize: context.dp(18.5),
                              onTap: _callManager.toggleMic,
                            ),
                            if (widget.isVideoCall) ...[
                              SizedBox(width: context.dp(9.5)),
                              _buildPillControlButton(
                                tooltip: _callManager.isVideoDisabled
                                    ? 'Turn camera on'
                                    : 'Turn camera off',
                                icon: _callManager.isVideoDisabled
                                    ? huge.HugeIcons.strokeRoundedVideoOff
                                    : huge.HugeIcons.strokeRoundedVideo01,
                                color: _callManager.isVideoDisabled
                                    ? AppColors.errorFailed
                                    : AppColors.darkSurfaceContainerHigh,
                                iconColor: Colors.white,
                                size: context.dp(41),
                                iconSize: context.dp(18.5),
                                onTap: _callManager.toggleCamera,
                              ),
                              SizedBox(width: context.dp(9.5)),
                              _buildPillControlButton(
                                tooltip: 'Flip camera',
                                icon:
                                    huge.HugeIcons.strokeRoundedCameraRotated01,
                                color: AppColors.darkSurfaceContainerHigh,
                                iconColor: AppColors.darkTextPrimary,
                                size: context.dp(41),
                                iconSize: context.dp(18.5),
                                onTap: _callManager.switchCamera,
                              ),
                            ],
                            SizedBox(width: context.dp(11)),
                            _buildPillControlButton(
                              tooltip: 'End call',
                              icon: huge.HugeIcons.strokeRoundedCall,
                              isRotatedCallEnd: true,
                              color: AppColors.errorFailed,
                              iconColor: Colors.white,
                              size: context.dp(46),
                              iconSize: context.dp(20.5),
                              onTap: _hangUp,
                            ),
                          ],
                        ),
                      ),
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

  Widget _buildHeaderStatusText() {
    if (!_callManager.isConnected) {
      return Text(
        widget.roomId == null ? 'Calling...' : 'Connecting...',
        style: TextStyle(
          color: AppColors.darkTextSecondary,
          fontSize: context.sp(12),
          fontWeight: FontWeight.w500,
        ),
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: _callManager.durationNotifier,
      builder: (context, duration, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: context.dp(6),
              height: context.dp(6),
              decoration: const BoxDecoration(
                color: AppColors.onlineSuccess,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: context.dp(6)),
            Text(
              _callManager.formatDuration(duration),
              style: TextStyle(
                color: AppColors.darkTextPrimary,
                fontSize: context.sp(12.5),
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStatusPill() {
    return Container(
      constraints: BoxConstraints(minWidth: context.dp(74)),
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(12),
        vertical: context.dp(5),
      ),
      decoration: BoxDecoration(
        color: AppColors.darkSurfaceContainerHigh,
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(color: AppColors.darkModalBorder),
      ),
      child: Center(widthFactor: 1, child: _buildHeaderStatusText()),
    );
  }

  Widget _buildAvatarWithRipple() {
    final radius = context.dp(44).clamp(36.0, 54.0);
    return RippleAnimation(
      child: Container(
        padding: EdgeInsets.all(context.dp(2.5)),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.darkModalBorder, width: 1.4),
        ),
        child: CircleAvatar(
          radius: radius,
          backgroundColor: AppColors.darkSurfaceContainerHigh,
          backgroundImage: _cachedAvatarProvider,
          onBackgroundImageError: _cachedAvatarProvider != null
              ? (_, _) {}
              : null,
          child: _cachedAvatarProvider == null
              ? Icon(
                  Icons.person,
                  color: AppColors.darkTextSecondary,
                  size: context.dp(28),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildPillControlButton({
    required String tooltip,
    required dynamic icon,
    required Color color,
    required Color iconColor,
    required VoidCallback onTap,
    bool isRotatedCallEnd = false,
    double size = 44,
    double iconSize = 20,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: isRotatedCallEnd
                  ? Transform.rotate(
                      angle: 2.356,
                      child: huge.HugeIcon(
                        icon: icon,
                        color: iconColor,
                        size: iconSize,
                      ),
                    )
                  : (icon is IconData
                        ? Icon(icon, color: iconColor, size: iconSize)
                        : huge.HugeIcon(
                            icon: icon,
                            color: iconColor,
                            size: iconSize,
                          )),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fixed-bounds ripple pulse around a centered widget so animated rings never
/// shift adjacent layout elements vertically or horizontally.
class RippleAnimation extends StatefulWidget {
  final Widget child;
  const RippleAnimation({super.key, required this.child});

  @override
  State<RippleAnimation> createState() => _RippleAnimationState();
}

class _RippleAnimationState extends State<RippleAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseInner = context.dp(94);
    final baseOuter = context.dp(106);
    final ringDelta = context.dp(28);
    final outerDelta = context.dp(44);
    final maxSize = baseOuter + outerDelta;

    return SizedBox(
      width: maxSize,
      height: maxSize,
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: baseInner + (_controller.value * ringDelta),
                height: baseInner + (_controller.value * ringDelta),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(
                    alpha: (1 - _controller.value) * 0.16,
                  ),
                ),
              ),
              Container(
                width: baseOuter + (_controller.value * outerDelta),
                height: baseOuter + (_controller.value * outerDelta),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(
                    alpha: (1 - _controller.value) * 0.08,
                  ),
                ),
              ),
              ?child,
            ],
          );
        },
      ),
    );
  }
}
