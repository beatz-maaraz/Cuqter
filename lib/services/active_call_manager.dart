import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Screen/calls/call_screen.dart';
import 'package:cuqter/services/signaling_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:permission_handler/permission_handler.dart';

/// Singleton coordinator for an active WebRTC call so the session survives
/// minimizing [CallScreen] and renders a compact status bar above every AppBar.
class ActiveCallManager extends ChangeNotifier {
  ActiveCallManager._();
  static final ActiveCallManager instance = ActiveCallManager._();

  SignalingService? _signaling;
  RTCVideoRenderer? _localRenderer;
  RTCVideoRenderer? _remoteRenderer;

  String? _roomId;
  bool _isVideoCall = false;
  String _receiverName = '';
  String? _receiverId;
  String? _receiverProfilePic;
  bool _isOutgoing = true;

  bool _hasActiveCall = false;
  bool _isMinimized = false;
  bool _isConnected = false;
  bool _isMicMuted = false;
  bool _isVideoDisabled = false;
  bool _isSpeakerOn = true;
  bool _isHangingUp = false;
  bool _isInitializing = false;

  Timer? _ringTimer;
  Timer? _callTimer;
  int _durationSeconds = 0;
  final ValueNotifier<int> durationNotifier = ValueNotifier<int>(0);
  final ValueNotifier<bool> renderRevision = ValueNotifier<bool>(false);

  GlobalKey<NavigatorState>? _navigatorKey;

  bool get hasActiveCall => _hasActiveCall;
  bool get isMinimized => _hasActiveCall && _isMinimized;
  bool get isConnected => _isConnected;
  bool get isVideoCall => _isVideoCall;
  bool get isMicMuted => _isMicMuted;
  bool get isVideoDisabled => _isVideoDisabled;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isOutgoing => _isOutgoing;
  String? get roomId => _roomId;
  String get receiverName => _receiverName;
  String? get receiverId => _receiverId;
  String? get receiverProfilePic => _receiverProfilePic;
  RTCVideoRenderer? get localRenderer => _localRenderer;
  RTCVideoRenderer? get remoteRenderer => _remoteRenderer;
  int get durationSeconds => _durationSeconds;

  void attachNavigatorKey(GlobalKey<NavigatorState> key) {
    _navigatorKey = key;
  }

  /// Formats elapsed call duration as `MM:SS`.
  String formatDuration(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$secs';
  }

  void _notifySafely() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        notifyListeners();
      });
      return;
    }
    notifyListeners();
  }

  void _bumpRenderers() {
    renderRevision.value = !renderRevision.value;
    _notifySafely();
  }

  /// Starts or attaches a call session. Returns false if permission was denied
  /// or local media failed to initialize.
  Future<bool> startCall({
    required String? roomId,
    required bool isVideoCall,
    required String receiverName,
    required String? receiverId,
    Function(String)? onRoomCreated,
  }) async {
    // If the user is already in this call (e.g. restored from banner), reuse it.
    if (_hasActiveCall &&
        !_isHangingUp &&
        (roomId == null || roomId == _roomId) &&
        receiverId == _receiverId) {
      _isMinimized = false;
      _notifySafely();
      return true;
    }

    // Tear down any stale prior call cleanly before starting a new one.
    if (_hasActiveCall) {
      await endCall(silent: true);
    }

    if (_isInitializing) return false;
    _isInitializing = true;
    _isHangingUp = false;
    _roomId = roomId;
    _isVideoCall = isVideoCall;
    _receiverName = receiverName;
    _receiverId = receiverId;
    _receiverProfilePic = null;
    _isOutgoing = roomId == null;
    if (receiverId != null && receiverId.isNotEmpty) {
      unawaited(_loadReceiverProfile(receiverId));
    }
    _isMinimized = false;
    _isConnected = false;
    _isMicMuted = false;
    _isVideoDisabled = false;
    _isSpeakerOn = isVideoCall;
    _durationSeconds = 0;
    durationNotifier.value = 0;

    final signaling = SignalingService();
    final localRenderer = RTCVideoRenderer();
    final remoteRenderer = RTCVideoRenderer();
    _signaling = signaling;
    _localRenderer = localRenderer;
    _remoteRenderer = remoteRenderer;
    _hasActiveCall = true;
    _notifySafely();

    try {
      await localRenderer.initialize();
      await remoteRenderer.initialize();

      signaling.onConnectionConnected = () {
        _ringTimer?.cancel();
        _stopRingtone();
        _applySpeakerRouting();
        if (!_isConnected) {
          _isConnected = true;
          _startCallTimer();
        }
        _bumpRenderers();
      };

      signaling.onAddRemoteStream = (stream) {
        _remoteRenderer?.srcObject = stream;
        if (signaling.isPeerConnected && !_isConnected) {
          _ringTimer?.cancel();
          _stopRingtone();
          _applySpeakerRouting();
          _isConnected = true;
          _startCallTimer();
        }
        _bumpRenderers();
      };

      signaling.onCallEnded = () async {
        if (_isHangingUp || !_hasActiveCall) return;
        _showGlobalMessage('Call ended', type: SnackBarType.info);
        await endCall();
      };

      if (_isOutgoing && !kIsWeb) {
        try {
          FlutterRingtonePlayer().play(
            android: AndroidSounds.ringtone,
            ios: IosSounds.glass,
            looping: true,
            volume: 0.15,
          );
        } catch (e) {
          debugPrint('Ringtone player error: $e');
        }
      }

      final bool isGranted;
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux) {
        isGranted = true;
      } else if (isVideoCall) {
        final statuses = await [
          Permission.camera,
          Permission.microphone,
        ].request();
        isGranted =
            (statuses[Permission.camera]?.isGranted ?? false) &&
            (statuses[Permission.microphone]?.isGranted ?? false);
      } else {
        final micStatus = await Permission.microphone.request();
        isGranted = micStatus.isGranted;
      }

      if (!isGranted) {
        _showGlobalMessage(
          isVideoCall
              ? 'Camera and Microphone permissions are required'
              : 'Microphone permission is required',
          type: SnackBarType.error,
        );
        await endCall(silent: true);
        return false;
      }

      try {
        await signaling.initLocalStream(isVideoCall);
      } catch (e) {
        _showGlobalMessage(
          'Camera/Microphone access denied',
          type: SnackBarType.error,
        );
        await endCall(silent: true);
        return false;
      }

      if (!_hasActiveCall || _isHangingUp) {
        return false;
      }

      _localRenderer?.srcObject = signaling.localStream;
      _applySpeakerRouting();
      _bumpRenderers();

      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      if (_roomId != null) {
        await signaling.joinRoom(_roomId!, isVideoCall);
        if (currentUid != null && _hasActiveCall && !_isHangingUp) {
          final activeRef = FirebaseDatabase.instance.ref(
            'active_calls/$currentUid',
          );
          await activeRef.set({
            'roomId': _roomId,
            'timestamp': ServerValue.timestamp,
          });
          activeRef.onDisconnect().remove();
        }
      } else {
        // Busy-line check: do not ring or overwrite incoming_calls if the
        // callee is already in another active call.
        if (_receiverId != null && _receiverId!.isNotEmpty) {
          try {
            final busySnap = await FirebaseDatabase.instance
                .ref('active_calls/$_receiverId')
                .get();
            if (busySnap.exists) {
              _showGlobalMessage(
                '$_receiverName is on another call',
                type: SnackBarType.warning,
              );
              await endCall(silent: true);
              return false;
            }
          } catch (e) {
            debugPrint('Busy-line check skipped: $e');
          }
        }

        _roomId = await signaling.createRoom(isVideo: isVideoCall);
        if (!_hasActiveCall || _isHangingUp) {
          return false;
        }
        if (currentUid != null && _roomId != null) {
          final activeRef = FirebaseDatabase.instance.ref(
            'active_calls/$currentUid',
          );
          await activeRef.set({
            'roomId': _roomId,
            'timestamp': ServerValue.timestamp,
          });
          activeRef.onDisconnect().remove();
        }
        if (onRoomCreated != null && _roomId != null) {
          onRoomCreated(_roomId!);
        }

        if (_receiverId != null) {
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser != null) {
            String callerName = currentUser.displayName ?? 'Unknown';
            String callerPic = '';
            try {
              final userDoc = await FirebaseFirestore.instance
                  .collection('users')
                  .doc(currentUser.uid)
                  .get();
              if (userDoc.exists && userDoc.data() != null) {
                callerName =
                    userDoc.data()!['name'] ??
                    userDoc.data()!['username'] ??
                    currentUser.displayName ??
                    'Unknown';
                callerPic = userDoc.data()!['profilepic'] ?? '';
              }
            } catch (e) {
              debugPrint('Error fetching caller name: $e');
            }

            if (!_hasActiveCall || _isHangingUp || _roomId == null) {
              return false;
            }

            final incomingCallRef = FirebaseDatabase.instance.ref(
              'incoming_calls/$_receiverId',
            );
            await incomingCallRef.set({
              'roomId': _roomId,
              'callerId': currentUser.uid,
              'callerName': callerName,
              'callerPic': callerPic,
              'isVideo': isVideoCall,
              'timestamp': ServerValue.timestamp,
            });
            incomingCallRef.onDisconnect().remove();
          }
        }

        _ringTimer = Timer(const Duration(seconds: 35), () async {
          if (!_isConnected && _hasActiveCall && !_isHangingUp) {
            _showGlobalMessage(
              'Call ended: No answer (35s timeout)',
              type: SnackBarType.warning,
            );
            await endCall();
          }
        });
      }

      _bumpRenderers();
      return true;
    } catch (e) {
      debugPrint('[ActiveCallManager] startCall error: $e');
      await endCall(silent: true);
      return false;
    } finally {
      _isInitializing = false;
    }
  }

  void minimize() {
    if (!_hasActiveCall || _isHangingUp) return;
    _isMinimized = true;
    notifyListeners();
  }

  void restoreCallScreen() {
    if (!_hasActiveCall || _isHangingUp) return;
    _isMinimized = false;
    notifyListeners();

    final nav = _navigatorKey?.currentState;
    if (nav == null) return;

    nav.push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, _, _) => CallScreen(
          roomId: _roomId,
          isVideoCall: _isVideoCall,
          receiverName: _receiverName,
          receiverId: _receiverId,
          restoreActiveSession: true,
        ),
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  void toggleMic() {
    final stream = _signaling?.localStream;
    if (stream == null) return;
    final audioTracks = stream.getAudioTracks();
    if (audioTracks.isEmpty) return;
    final currentlyEnabled = audioTracks[0].enabled;
    for (final track in audioTracks) {
      track.enabled = !currentlyEnabled;
    }
    _isMicMuted = currentlyEnabled;
    notifyListeners();
  }

  void _applySpeakerRouting() {
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      Helper.setSpeakerphoneOn(_isSpeakerOn);
    } catch (e) {
      debugPrint('Error applying speaker routing: $e');
    }
  }

  void toggleSpeaker() {
    if (_isVideoCall) {
      // Video calls always route audio through loudspeaker.
      if (!_isSpeakerOn) {
        _isSpeakerOn = true;
        notifyListeners();
        _applySpeakerRouting();
      }
      return;
    }
    final nextState = !_isSpeakerOn;
    _isSpeakerOn = nextState;
    notifyListeners();
    _applySpeakerRouting();
  }

  void toggleCamera() {
    final stream = _signaling?.localStream;
    if (stream == null || !_isVideoCall) return;
    final videoTracks = stream.getVideoTracks();
    if (videoTracks.isEmpty) return;
    final enabled = videoTracks[0].enabled;
    videoTracks[0].enabled = !enabled;
    _isVideoDisabled = enabled;
    notifyListeners();
  }

  void switchCamera() {
    final stream = _signaling?.localStream;
    if (stream == null || !_isVideoCall) return;
    final videoTracks = stream.getVideoTracks();
    if (videoTracks.isEmpty) return;
    Helper.switchCamera(videoTracks[0]);
  }

  Future<void> endCall({bool silent = false}) async {
    if (_isHangingUp) return;
    _isHangingUp = true;

    _ringTimer?.cancel();
    _ringTimer = null;
    _callTimer?.cancel();
    _callTimer = null;
    _stopRingtone();

    final signaling = _signaling;
    final localRenderer = _localRenderer;
    final remoteRenderer = _remoteRenderer;
    final roomId = _roomId;
    final receiverId = _receiverId;
    final isOutgoing = _isOutgoing;
    final finalDuration = _durationSeconds;

    _hasActiveCall = false;
    _isMinimized = false;
    _isConnected = false;
    _signaling = null;
    _localRenderer = null;
    _remoteRenderer = null;
    notifyListeners();

    try {
      final stream = signaling?.localStream;
      if (stream != null) {
        for (final track in stream.getTracks()) {
          track.stop();
        }
      }
    } catch (e) {
      debugPrint('Error stopping tracks: $e');
    }

    try {
      localRenderer?.srcObject = null;
      await localRenderer?.dispose();
    } catch (_) {}
    try {
      remoteRenderer?.srcObject = null;
      await remoteRenderer?.dispose();
    } catch (_) {}

    if (signaling != null) {
      try {
        await signaling.hangUp();
      } catch (e) {
        debugPrint('Error hanging up signaling: $e');
      }
    }

    if (!silent) {
      await _updateCallDurationMessage(
        receiverId: receiverId,
        roomId: roomId,
        durationSeconds: finalDuration,
      );
    }

    try {
      if (receiverId != null && isOutgoing) {
        await FirebaseDatabase.instance
            .ref('incoming_calls/$receiverId')
            .remove();
      }
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        await FirebaseDatabase.instance
            .ref('active_calls/${currentUser.uid}')
            .remove();
      }
      if (!isOutgoing && currentUser != null) {
        await FirebaseDatabase.instance
            .ref('incoming_calls/${currentUser.uid}')
            .remove();
      }
    } catch (e) {
      debugPrint('Error removing incoming_calls node: $e');
    }

    _roomId = null;
    _receiverId = null;
    _receiverProfilePic = null;
    _receiverName = '';
    _durationSeconds = 0;
    durationNotifier.value = 0;
    _isHangingUp = false;
  }

  Future<void> _updateCallDurationMessage({
    required String? receiverId,
    required String? roomId,
    required int durationSeconds,
  }) async {
    if (receiverId == null || roomId == null) return;
    try {
      final currentUserId = FirebaseAuth.instance.currentUser?.uid;
      if (currentUserId == null) return;

      final chatId = currentUserId.compareTo(receiverId) > 0
          ? '${currentUserId}_$receiverId'
          : '${receiverId}_$currentUserId';

      final querySnapshot = await FirebaseFirestore.instance
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .where('text', isEqualTo: roomId)
          .limit(1)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        await querySnapshot.docs.first.reference.update({
          'duration': durationSeconds,
        });
      }
    } catch (e) {
      debugPrint('Error updating call duration: $e');
    }
  }

  Future<void> _loadReceiverProfile(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      if (!doc.exists || doc.data() == null || !_hasActiveCall) return;
      final data = doc.data()!;
      final pic = (data['profilepic'] ?? '').toString().trim();
      final name = (data['name'] ?? '').toString().trim();
      bool changed = false;
      if (pic.isNotEmpty && pic != _receiverProfilePic) {
        _receiverProfilePic = pic;
        changed = true;
      }
      if (name.isNotEmpty &&
          (_receiverName.isEmpty || _receiverName == 'Unknown') &&
          name != _receiverName) {
        _receiverName = name;
        changed = true;
      }
      if (changed) notifyListeners();
    } catch (e) {
      debugPrint('[ActiveCallManager] _loadReceiverProfile error: $e');
    }
  }

  void _startCallTimer() {
    if (_callTimer != null) return;
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_hasActiveCall && !_isHangingUp) {
        _durationSeconds++;
        durationNotifier.value = _durationSeconds;
      }
    });
  }

  void _stopRingtone() {
    if (kIsWeb) return;
    try {
      FlutterRingtonePlayer().stop();
    } catch (_) {}
  }

  void _showGlobalMessage(String text, {required SnackBarType type}) {
    final ctx = _navigatorKey?.currentContext;
    if (ctx != null && ctx.mounted) {
      showCustomSnackBar(ctx, text, type: type);
    }
  }
}

/// Wraps the app root inside [MaterialApp.builder] so a minimized call bar sits
/// cleanly at the very top above every screen's AppBar.
class ActiveCallBannerHost extends StatelessWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  const ActiveCallBannerHost({
    super.key,
    required this.child,
    required this.navigatorKey,
  });

  @override
  Widget build(BuildContext context) {
    final manager = ActiveCallManager.instance
      ..attachNavigatorKey(navigatorKey);

    return ListenableBuilder(
      listenable: manager,
      builder: (context, innerChild) {
        if (!manager.isMinimized) {
          return innerChild!;
        }

        return Column(
          children: [
            _MinimizedCallTopBar(manager: manager),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: innerChild!,
              ),
            ),
          ],
        );
      },
      child: child,
    );
  }
}

class _MinimizedCallTopBar extends StatelessWidget {
  final ActiveCallManager manager;

  const _MinimizedCallTopBar({required this.manager});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barBg = isDark
        ? AppColors.darkChatListSurface
        : AppColors.lightTextPrimary;
    final barBorder = isDark ? AppColors.darkModalBorder : Colors.black26;
    const fg = Colors.white;
    const fgMuted = Color(0xFFD4D4D8);

    return Material(
      color: barBg,
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: manager.restoreCallScreen,
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(minHeight: context.dp(56)),
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(14),
              vertical: context.dp(9),
            ),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: barBorder, width: 1)),
            ),
            child: Row(
              children: [
                // Left action control: Mute / Unmute
                _MiniBarIconButton(
                  tooltip: manager.isMicMuted ? 'Unmute' : 'Mute',
                  backgroundColor: manager.isMicMuted
                      ? Colors.white.withValues(alpha: 0.24)
                      : Colors.white.withValues(alpha: 0.12),
                  onTap: manager.toggleMic,
                  child: huge.HugeIcon(
                    icon: manager.isMicMuted
                        ? huge.HugeIcons.strokeRoundedMicOff01
                        : huge.HugeIcons.strokeRoundedMic01,
                    color: fg,
                    size: context.dp(19),
                  ),
                ),
                SizedBox(width: context.dp(10)),
                // Center: [●] Caller name · timer / ringing status
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const _PulsingLiveDot(),
                      SizedBox(width: context.dp(6)),
                      Flexible(
                        child: Text(
                          manager.receiverName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fg,
                            fontSize: context.sp(14),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(6),
                        ),
                        child: Text(
                          '·',
                          style: TextStyle(
                            color: fgMuted,
                            fontSize: context.sp(14),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (manager.isConnected)
                        ValueListenableBuilder<int>(
                          valueListenable: manager.durationNotifier,
                          builder: (context, secs, _) => Text(
                            manager.formatDuration(secs),
                            maxLines: 1,
                            style: TextStyle(
                              color: AppColors.onlineSuccess,
                              fontSize: context.sp(12.5),
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        )
                      else
                        Text(
                          manager.isOutgoing ? 'Ringing...' : 'Connecting...',
                          maxLines: 1,
                          style: TextStyle(
                            color: fgMuted,
                            fontSize: context.sp(12.5),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(width: context.dp(10)),
                // Right action control: End call
                _MiniBarIconButton(
                  tooltip: 'End call',
                  backgroundColor: AppColors.errorFailed,
                  onTap: () => manager.endCall(),
                  child: Transform.rotate(
                    angle: 2.356,
                    child: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedCall,
                      color: Colors.white,
                      size: context.dp(19),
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
}

class _MiniBarIconButton extends StatelessWidget {
  final String tooltip;
  final Color backgroundColor;
  final VoidCallback onTap;
  final Widget child;

  const _MiniBarIconButton({
    required this.tooltip,
    required this.backgroundColor,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: backgroundColor,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: context.dp(38),
            height: context.dp(38),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class _PulsingLiveDot extends StatefulWidget {
  const _PulsingLiveDot();

  @override
  State<_PulsingLiveDot> createState() => _PulsingLiveDotState();
}

class _PulsingLiveDotState extends State<_PulsingLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1.0).animate(_controller),
      child: Container(
        width: context.dp(8),
        height: context.dp(8),
        decoration: const BoxDecoration(
          color: AppColors.onlineSuccess,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
