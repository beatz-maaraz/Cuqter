import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

typedef StreamStateCallback = void Function(MediaStream stream);

class SignalingService {
  final FirebaseDatabase _database = FirebaseDatabase.instance;
  RTCPeerConnection? peerConnection;
  MediaStream? localStream;
  MediaStream? remoteStream;
  String? currentRoomId;
  StreamStateCallback? onAddRemoteStream;
  Function(String)? onRoomCreated;
  Function()? onCallEnded;
  VoidCallback? onConnectionConnected;

  bool _callEndedFired = false;
  bool _connectionNotified = false;
  bool _remoteDescriptionSet = false;

  final List<RTCIceCandidate> _pendingRemoteCandidates = [];
  StreamSubscription<DatabaseEvent>? _roomValueSub;
  StreamSubscription<DatabaseEvent>? _remoteCandidatesSub;

  bool get isPeerConnected =>
      peerConnection?.connectionState ==
          RTCPeerConnectionState.RTCPeerConnectionStateConnected ||
      peerConnection?.iceConnectionState ==
          RTCIceConnectionState.RTCIceConnectionStateConnected ||
      peerConnection?.iceConnectionState ==
          RTCIceConnectionState.RTCIceConnectionStateCompleted;

  void _fireCallEnded() {
    if (_callEndedFired) return;
    _callEndedFired = true;
    onCallEnded?.call();
  }

  void _fireConnectedOnce() {
    if (_connectionNotified || _callEndedFired) return;
    _connectionNotified = true;
    onConnectionConnected?.call();
  }

  Future<void> _flushPendingCandidates() async {
    final pc = peerConnection;
    if (pc == null || !_remoteDescriptionSet || _callEndedFired) return;
    if (_pendingRemoteCandidates.isEmpty) return;

    final queued = List<RTCIceCandidate>.from(_pendingRemoteCandidates);
    _pendingRemoteCandidates.clear();
    for (final candidate in queued) {
      try {
        await pc.addCandidate(candidate);
      } catch (e) {
        debugPrint('Error adding queued ICE candidate: $e');
      }
    }
  }

  Future<void> _addRemoteCandidateSafely(Map<dynamic, dynamic> data) async {
    final rawCandidate = data['candidate'];
    if (rawCandidate == null || rawCandidate.toString().isEmpty) return;
    final candidate = RTCIceCandidate(
      rawCandidate.toString(),
      data['sdpMid']?.toString(),
      data['sdpMLineIndex'] is int
          ? data['sdpMLineIndex'] as int
          : int.tryParse(data['sdpMLineIndex']?.toString() ?? ''),
    );

    final pc = peerConnection;
    if (pc == null || _callEndedFired) return;

    if (!_remoteDescriptionSet) {
      _pendingRemoteCandidates.add(candidate);
      return;
    }

    try {
      await pc.addCandidate(candidate);
    } catch (e) {
      debugPrint('Error adding ICE candidate: $e');
    }
  }

  Future<void> _cancelSubscriptions() async {
    await _roomValueSub?.cancel();
    _roomValueSub = null;
    await _remoteCandidatesSub?.cancel();
    _remoteCandidatesSub = null;
  }

  final Map<String, dynamic> configuration = {
    'iceServers': [
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
          'stun:stun2.l.google.com:19302',
          'stun:stun3.l.google.com:19302',
          'stun:stun4.l.google.com:19302',
        ],
      },
    ],
    'sdpSemantics': 'unified-plan',
    'iceCandidatePoolSize': 10,
  };

  Future<void> initLocalStream(bool isVideo) async {
    final Map<String, dynamic> mediaConstraints = {
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': isVideo
          ? {
              'facingMode': 'user',
              'mandatory': {
                'minWidth': '640',
                'minHeight': '480',
                'minFrameRate': '30',
              },
              'optional': [],
            }
          : false,
    };

    localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
  }

  Future<String> createRoom({bool isVideo = false}) async {
    await _cancelSubscriptions();
    _pendingRemoteCandidates.clear();
    _callEndedFired = false;
    _connectionNotified = false;
    _remoteDescriptionSet = false;

    final DatabaseReference roomRef = _database.ref('calls').push();
    currentRoomId = roomRef.key;
    roomRef.onDisconnect().remove();

    final pc = await createPeerConnection(configuration);
    peerConnection = pc;
    registerPeerConnectionListeners();

    localStream?.getTracks().forEach((track) {
      pc.addTrack(track, localStream!);
    });

    // Collect local ICE candidates
    final DatabaseReference callerCandidatesRef = roomRef.child(
      'callerCandidates',
    );
    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (_callEndedFired || candidate.candidate == null) return;
      callerCandidatesRef.push().set(candidate.toMap());
    };

    // Create and publish SDP offer
    final Map<String, dynamic> offerOptions = {
      'mandatory': {
        'OfferToReceiveAudio': true,
        'OfferToReceiveVideo': isVideo,
      },
      'optional': [],
    };
    final RTCSessionDescription offer = await pc.createOffer(offerOptions);
    await pc.setLocalDescription(offer);

    await roomRef.update({
      'offer': {'type': offer.type, 'sdp': offer.sdp},
    });

    onRoomCreated?.call(currentRoomId!);

    // Listen for remote answer or room deletion
    _roomValueSub = roomRef.onValue.listen((event) async {
      if (_callEndedFired) return;
      if (event.snapshot.value == null) {
        _fireCallEnded();
        return;
      }
      if (_remoteDescriptionSet || peerConnection == null) return;
      final value = event.snapshot.value;
      if (value is! Map) return;
      final answer = value['answer'];
      if (answer is! Map) return;

      final sdp = answer['sdp']?.toString();
      final type = answer['type']?.toString();
      if (sdp == null || type == null || sdp.isEmpty) return;

      try {
        await peerConnection?.setRemoteDescription(
          RTCSessionDescription(sdp, type),
        );
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();
      } catch (e) {
        debugPrint('Error setting remote answer description: $e');
      }
    });

    // Listen for remote ICE candidates (buffered until answer is set)
    _remoteCandidatesSub = roomRef
        .child('calleeCandidates')
        .onChildAdded
        .listen((event) async {
          final value = event.snapshot.value;
          if (value is! Map) return;
          await _addRemoteCandidateSafely(value);
        });

    return currentRoomId!;
  }

  Future<void> joinRoom(String roomId, bool isVideo) async {
    await _cancelSubscriptions();
    _pendingRemoteCandidates.clear();
    _callEndedFired = false;
    _connectionNotified = false;
    _remoteDescriptionSet = false;
    currentRoomId = roomId;

    final DatabaseReference roomRef = _database.ref('calls/$roomId');
    final roomSnapshot = await roomRef.get();

    if (!roomSnapshot.exists || roomSnapshot.value is! Map) {
      debugPrint('Room not found: $roomId');
      _fireCallEnded();
      return;
    }

    final pc = await createPeerConnection(configuration);
    peerConnection = pc;
    registerPeerConnectionListeners();

    localStream?.getTracks().forEach((track) {
      pc.addTrack(track, localStream!);
    });

    // Collect local ICE candidates
    final DatabaseReference calleeCandidatesRef = roomRef.child(
      'calleeCandidates',
    );
    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (_callEndedFired || candidate.candidate == null) return;
      calleeCandidatesRef.push().set(candidate.toMap());
    };

    // Set remote description from offer
    final roomData = roomSnapshot.value as Map<dynamic, dynamic>;
    final offer = roomData['offer'];
    if (offer is! Map || offer['sdp'] == null || offer['type'] == null) {
      debugPrint('Room offer missing or invalid: $roomId');
      _fireCallEnded();
      return;
    }

    await pc.setRemoteDescription(
      RTCSessionDescription(offer['sdp'].toString(), offer['type'].toString()),
    );
    _remoteDescriptionSet = true;

    // Create and publish Answer
    final RTCSessionDescription answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);

    await roomRef.update({
      'answer': {'type': answer.type, 'sdp': answer.sdp},
    });

    // Listen for remote ICE candidates
    _remoteCandidatesSub = roomRef
        .child('callerCandidates')
        .onChildAdded
        .listen((event) async {
          final value = event.snapshot.value;
          if (value is! Map) return;
          await _addRemoteCandidateSafely(value);
        });

    // Flush any candidates queued before subscription settled
    await _flushPendingCandidates();

    // Listen for room deletion
    _roomValueSub = roomRef.onValue.listen((event) {
      if (_callEndedFired) return;
      if (event.snapshot.value == null) {
        _fireCallEnded();
      }
    });
  }

  void registerPeerConnectionListeners() {
    peerConnection?.onIceGatheringState = (RTCIceGatheringState state) {
      debugPrint('ICE gathering state changed: $state');
    };

    peerConnection?.onIceConnectionState = (RTCIceConnectionState state) {
      debugPrint('ICE connection state change: $state');
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _fireConnectedOnce();
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed ||
          state == RTCIceConnectionState.RTCIceConnectionStateClosed) {
        _fireCallEnded();
      }
    };

    peerConnection?.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint('Connection state change: $state');
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _fireConnectedOnce();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        // Note: intentionally ignore brief Disconnected blips on mobile
        // networks so WebRTC can recover naturally.
        _fireCallEnded();
      }
    };

    peerConnection?.onSignalingState = (RTCSignalingState state) {
      debugPrint('Signaling state change: $state');
    };

    peerConnection?.onAddStream = (MediaStream stream) {
      debugPrint('Add remote stream');
      remoteStream = stream;
      onAddRemoteStream?.call(stream);
    };

    peerConnection?.onTrack = (RTCTrackEvent event) {
      debugPrint('Track added');
      if (event.streams.isNotEmpty) {
        remoteStream = event.streams[0];
        onAddRemoteStream?.call(remoteStream!);
      }
    };
  }

  Future<void> hangUp() async {
    _callEndedFired = true; // Prevent onCallEnded from firing on local hang-up
    _remoteDescriptionSet = false;
    _pendingRemoteCandidates.clear();

    try {
      await _cancelSubscriptions();

      if (currentRoomId != null) {
        final db = _database.ref('calls/$currentRoomId');
        await db.remove();
        currentRoomId = null;
      }

      // Stop every track explicitly — turns off OS mic/camera indicator
      if (localStream != null) {
        for (final track in localStream!.getTracks()) {
          await track.stop();
        }
        await localStream!.dispose();
        localStream = null;
      }

      if (remoteStream != null) {
        for (final track in remoteStream!.getTracks()) {
          await track.stop();
        }
        await remoteStream!.dispose();
        remoteStream = null;
      }

      await peerConnection?.close();
      peerConnection = null;
    } catch (e) {
      debugPrint('hangUp error: $e');
    }
  }
}
