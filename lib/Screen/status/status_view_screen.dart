import 'dart:async';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:cuqter/modules/status.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/services/status_service.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cuqter/Screen/profile/userprofile.dart';
import 'package:video_player/video_player.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';

class StatusViewScreen extends StatefulWidget {
  final List<Status>? statuses;
  final List<List<Status>>? groupedStatusesList;
  final int initialUserIndex;
  final int initialIndex;

  const StatusViewScreen({
    super.key,
    this.statuses,
    this.groupedStatusesList,
    this.initialUserIndex = 0,
    this.initialIndex = 0,
  }) : assert(statuses != null || groupedStatusesList != null);

  @override
  State<StatusViewScreen> createState() => _StatusViewScreenState();
}

class _StatusViewScreenState extends State<StatusViewScreen>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late List<List<Status>> _allGroups;
  late int _currentUserIndex;
  late int _currentIndex;
  final String? _currentUserId = FirebaseAuth.instance.currentUser?.uid;
  final StatusService _statusService = StatusService();
  final MessageService _messageService = MessageService();
  final TextEditingController _messageController = TextEditingController();
  final FocusNode _replyFocusNode = FocusNode();
  final Set<String> _viewedStatuses = {};
  DateTime? _tapDownTime;
  late AnimationController _animationController;
  VideoPlayerController? _videoController;

  final List<List<Color>> _statusGradients = [
    [const Color(0xFF8A2387), const Color(0xFFE94057), const Color(0xFFF27121)],
    [const Color(0xFF00C6FF), const Color(0xFF0072FF)],
    [const Color(0xFF1D976C), const Color(0xFF93F9B9)],
    [const Color(0xFFEB5757), const Color(0xFF000000)],
    [const Color(0xFFC33764), const Color(0xFF1D2671)],
    [const Color(0xFF11998E), const Color(0xFF38EF7D)],
  ];

  List<Status> get _currentGroup => _allGroups[_currentUserIndex];

  @override
  void initState() {
    super.initState();
    _allGroups = widget.groupedStatusesList ?? [widget.statuses!];
    _currentUserIndex = widget.initialUserIndex;
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _currentIndex);
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    );
    _animationController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        _nextStatus();
      }
    });

    _replyFocusNode.addListener(() {
      if (mounted) {
        setState(() {});
      }
      if (_replyFocusNode.hasFocus) {
        _pauseStatus();
      } else {
        _resumeStatus();
      }
    });

    _markCurrentAsSeen();
    _setupCurrentStatus();
  }

  void _setupCurrentStatus() {
    _animationController.reset();
    final oldController = _videoController;
    if (oldController != null) {
      _videoController = null;
      Future.delayed(const Duration(milliseconds: 500), () {
        oldController.dispose();
      });
    }

    if (_currentGroup.isEmpty) return;

    final status = _currentGroup[_currentIndex];

    if (status.mediaType == 'video') {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(status.mediaUrl),
      );
      _videoController = controller;

      controller
          .initialize()
          .then((_) {
            if (mounted && _videoController == controller) {
              setState(() {});
              controller.play();

              _animationController.duration = controller.value.duration;
              _animationController.forward(from: 0.0);

              controller.addListener(() {
                if (!mounted || _videoController != controller) return;
                if (controller.value.isInitialized) {
                  if (controller.value.isPlaying &&
                      !_animationController.isAnimating) {
                    _animationController.forward();
                  } else if (!controller.value.isPlaying &&
                      _animationController.isAnimating) {
                    _animationController.stop();
                  }

                  final videoPos = controller.value.position.inMilliseconds;
                  final duration = controller.value.duration.inMilliseconds;
                  if (duration > 0) {
                    final animPos = _animationController.value * duration;
                    if ((videoPos - animPos).abs() > 250) {
                      _animationController.value = videoPos / duration;
                    }
                  }
                }
              });
            }
          })
          .catchError((error) {
            debugPrint('Error initializing video: $error');
            if (mounted && _videoController == controller) {
              _animationController.duration = const Duration(seconds: 10);
              _animationController.forward();
            }
          });
    } else {
      _animationController.duration = const Duration(seconds: 10);
      _animationController.forward();
    }
  }

  void _pauseStatus() {
    if (_videoController != null && _videoController!.value.isPlaying) {
      _videoController!.pause();
    }
    if (_animationController.isAnimating) {
      _animationController.stop();
    }
  }

  void _resumeStatus() {
    if (_videoController != null && _videoController!.value.isInitialized) {
      _videoController!.play();
    } else {
      _animationController.forward();
    }
  }

  void _markCurrentAsSeen() async {
    if (_currentGroup.isEmpty) return;
    final status = _currentGroup[_currentIndex];
    if (_currentUserId != null &&
        status.uid != _currentUserId &&
        !_viewedStatuses.contains(status.statusId)) {
      _viewedStatuses.add(status.statusId);

      bool alreadyViewed = status.viewers.any((v) => v.uid == _currentUserId);
      if (alreadyViewed) return;

      String currentUserName = 'User';
      String currentUserPic = '';
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(_currentUserId)
            .get();
        if (doc.exists) {
          final data = doc.data() as Map<String, dynamic>;
          currentUserName = data['name'] ?? 'User';
          currentUserPic = data['profilepic'] ?? '';
        }
      } catch (e) {
        debugPrint('Error fetching user info for status viewer: $e');
      }

      final viewer = StatusViewer(
        uid: _currentUserId,
        username: currentUserName,
        profilePic: currentUserPic,
        viewedAt: DateTime.now(),
      );

      _statusService.markStatusAsSeen(status.statusId, viewer);
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _pageController.dispose();
    _messageController.dispose();
    _replyFocusNode.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  void _sendReply(Status status, {String? messageOverride}) {
    final message = messageOverride ?? _messageController.text.trim();
    if (message.isEmpty || _currentUserId == null) {
      return;
    }

    String chatId = _currentUserId.compareTo(status.uid) > 0
        ? '${_currentUserId}_${status.uid}'
        : '${status.uid}_$_currentUserId';

    _messageService.sendMessage(
      chatId: chatId,
      senderId: _currentUserId,
      receiverId: status.uid,
      text: message,
    );

    if (messageOverride == null) {
      _messageController.clear();
      _replyFocusNode.unfocus();
    }

    // Show quick feedback
    showCustomSnackBar(
      context,
      'Reply sent',
      type: SnackBarType.info,
      duration: const Duration(seconds: 1),
    );
    _resumeStatus();
  }

  String _formatTimeAgo(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inHours >= 1) {
      final hour = dateTime.hour > 12
          ? dateTime.hour - 12
          : (dateTime.hour == 0 ? 12 : dateTime.hour);
      final minute = dateTime.minute.toString().padLeft(2, '0');
      final amPm = dateTime.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $amPm';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  void _nextStatus() {
    if (_currentIndex < _currentGroup.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      if (_currentUserIndex < _allGroups.length - 1) {
        setState(() {
          _currentUserIndex++;
          _currentIndex = 0;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pageController.hasClients) {
            _pageController.jumpToPage(0);
          }
        });
        _markCurrentAsSeen();
        _setupCurrentStatus();
      } else {
        Navigator.pop(context);
      }
    }
  }

  void _previousStatus() {
    if (_currentIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      if (_currentUserIndex > 0) {
        setState(() {
          _currentUserIndex--;
          _currentIndex = _allGroups[_currentUserIndex].length - 1;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pageController.hasClients) {
            _pageController.jumpToPage(_currentIndex);
          }
        });
        _markCurrentAsSeen();
        _setupCurrentStatus();
      }
    }
  }

  bool _showHeartOverlay = false;

  void _triggerHeartOverlay() {
    setState(() {
      _showHeartOverlay = true;
    });
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() {
          _showHeartOverlay = false;
        });
      }
    });
  }

  void _toggleLike(Status status) async {
    if (_currentUserId == null) return;
    final isLiked = status.likes.any((l) => l.uid == _currentUserId);

    if (!isLiked) {
      _triggerHeartOverlay();
    }

    String currentUserName = 'User';
    String currentUserPic = '';
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_currentUserId)
          .get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        currentUserName = data['name'] ?? data['username'] ?? 'User';
        currentUserPic = data['profilepic'] ?? '';
      }
    } catch (e) {
      debugPrint('Error fetching user info for like: $e');
    }

    final liker = StatusLiker(
      uid: _currentUserId,
      username: currentUserName,
      profilePic: currentUserPic,
      likedAt: DateTime.now(),
    );

    setState(() {
      if (isLiked) {
        status.likes.removeWhere((l) => l.uid == _currentUserId);
      } else {
        status.likes.removeWhere((l) => l.uid == _currentUserId);
        status.likes.add(liker);
      }
    });

    await _statusService.toggleLikeStatus(
      statusId: status.statusId,
      statusOwnerUid: status.uid,
      liker: liker,
      isLiking: !isLiked,
    );
  }

  void _showStatusDetailsSheet(Status status) async {
    _pauseStatus();
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.modalScrim(true),
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: Responsive.dialogConstraints(
                sheetContext,
                maxWidth: 520,
                maxHeightFraction: 0.65,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(sheetContext.dp(24)),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.modalSurface(true),
                    border: const Border(
                      top: BorderSide(
                        color: AppColors.darkModalBorder,
                        width: 1.2,
                      ),
                    ),
                  ),
                  padding: EdgeInsets.only(top: sheetContext.dp(10)),
                  child: Column(
                    children: [
                      Container(
                        width: sheetContext.dp(36),
                        height: sheetContext.dp(4),
                        margin: EdgeInsets.only(bottom: sheetContext.dp(10)),
                        decoration: BoxDecoration(
                          color: AppColors.darkTextSecondary.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: sheetContext.dp(6),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedView,
                              size: sheetContext.dp(18),
                              color: AppColors.darkTextPrimary,
                            ),
                            SizedBox(width: sheetContext.dp(8)),
                            Text(
                              'Views (${status.viewers.map((v) => v.uid).toSet().length})',
                              style: TextStyle(
                                color: AppColors.darkTextPrimary,
                                fontSize: sheetContext.sp(15),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: sheetContext.dp(6)),
                      Expanded(child: _buildViewersTab(status)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (mounted) _resumeStatus();
  }

  Widget _buildViewersTab(Status status) {
    final uniqueViewers = <String, StatusViewer>{};
    for (var v in status.viewers) {
      uniqueViewers.putIfAbsent(v.uid, () => v);
    }
    final viewersList = uniqueViewers.values.toList();

    if (viewersList.isEmpty) {
      return Center(
        child: Text(
          'No views yet',
          style: TextStyle(
            color: AppColors.darkTextSecondary,
            fontSize: context.sp(13),
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: viewersList.length,
      padding: EdgeInsets.only(bottom: context.dp(16)),
      itemBuilder: (context, index) {
        final viewer = viewersList[index];
        final viewerLiked = status.likes.any((l) => l.uid == viewer.uid);

        return FutureBuilder<DocumentSnapshot>(
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(viewer.uid)
              .get(),
          builder: (context, snapshot) {
            String name =
                viewer.username != 'User' && viewer.username != 'Unknown User'
                ? viewer.username
                : 'Loading...';
            String pic = viewer.profilePic;
            String bio = '';
            String username = viewer.username;

            if (snapshot.hasData && snapshot.data!.exists) {
              final data = snapshot.data!.data() as Map<String, dynamic>?;
              if (data != null) {
                name = data['name'] ?? data['username'] ?? 'User';
                pic = data['profilepic'] ?? pic;
                bio = data['bio'] ?? '';
                username = data['username'] ?? username;
              }
            }

            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(12),
                vertical: context.dp(4),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.darkChatListSurface,
                  borderRadius: BorderRadius.circular(context.dp(14)),
                  border: Border.all(
                    color: AppColors.darkDivider,
                    width: 1,
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -1),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(12),
                      vertical: context.dp(2),
                    ),
                    leading: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.darkModalBorder,
                          width: 1.5,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: context.dp(19),
                        backgroundColor: AppColors.darkSurfaceContainerHigh,
                        backgroundImage: pic.isNotEmpty
                            ? (pic.startsWith('http')
                                      ? ResizeImage(
                                          CachedNetworkImageProvider(pic),
                                          width: 140,
                                          height: 140,
                                        )
                                      : AssetImage(pic))
                                  as ImageProvider
                            : null,
                        child: pic.isEmpty
                            ? Icon(
                                Icons.person,
                                size: context.dp(18),
                                color: AppColors.darkTextSecondary,
                              )
                            : null,
                      ),
                    ),
                    title: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: context.sp(13),
                        color: AppColors.darkTextPrimary,
                      ),
                    ),
                    subtitle: Text(
                      _formatTimeAgo(viewer.viewedAt),
                      style: TextStyle(
                        color: AppColors.darkTextSecondary,
                        fontSize: context.sp(11),
                      ),
                    ),
                    trailing: viewerLiked
                        ? Container(
                            padding: EdgeInsets.all(context.dp(6)),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedFavourite,
                              color: Colors.redAccent,
                              size: context.dp(16),
                            ),
                          )
                        : null,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => UserProfilePage(
                            userId: viewer.uid,
                            name: name,
                            username: username,
                            bio: bio,
                            profilepic: pic,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_currentGroup.isEmpty) return const Scaffold();

    final currentStatus = _currentGroup[_currentIndex];
    final isLikedByMe =
        _currentUserId != null &&
        currentStatus.likes.any((l) => l.uid == _currentUserId);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: _currentGroup.length,
              onPageChanged: (index) {
                if (_currentIndex == index) return;
                setState(() {
                  _currentIndex = index;
                });
                _markCurrentAsSeen();
                _setupCurrentStatus();
              },
              itemBuilder: (context, index) {
                final status = _currentGroup[index];
                final isCurrentUser =
                    _currentUserId != null && status.uid == _currentUserId;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) {
                    _tapDownTime = DateTime.now();
                    _pauseStatus();
                  },
                  onTapCancel: () {
                    _tapDownTime = null;
                    _resumeStatus();
                  },
                  onTapUp: (details) {
                    bool shouldNavigate = false;
                    bool isNext = false;
                    if (_tapDownTime != null) {
                      final duration = DateTime.now().difference(_tapDownTime!);
                      _tapDownTime = null;
                      if (duration.inMilliseconds < 300) {
                        shouldNavigate = true;
                        final screenWidth = MediaQuery.of(context).size.width;
                        isNext = details.localPosition.dx >= screenWidth / 2;
                      }
                    }

                    if (shouldNavigate) {
                      if (isNext) {
                        if (_currentIndex == _currentGroup.length - 1) {
                          _resumeStatus();
                        }
                        _nextStatus();
                      } else {
                        if (_currentIndex == 0) {
                          _resumeStatus();
                        }
                        if (!(_currentIndex == 0 && _currentUserIndex == 0)) {
                          _previousStatus();
                        }
                      }
                    } else {
                      _resumeStatus();
                    }
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (status.mediaType == 'video')
                        SizedBox.expand(
                          child:
                              index == _currentIndex &&
                                  _videoController != null &&
                                  _videoController!.value.isInitialized
                              ? FittedBox(
                                  fit: BoxFit.contain,
                                  child: SizedBox(
                                    width: _videoController!.value.size.width,
                                    height: _videoController!.value.size.height,
                                    child: VideoPlayer(_videoController!),
                                  ),
                                )
                              : const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                ),
                        )
                      else if (status.mediaType == 'image')
                        CachedNetworkImage(
                          imageUrl: status.mediaUrl,
                          fit: BoxFit.contain,
                          placeholder: (context, url) => const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                          errorWidget: (context, url, error) => const Center(
                            child: Icon(
                              Icons.broken_image,
                              color: Colors.white,
                              size: 50,
                            ),
                          ),
                        )
                      else if (status.mediaType == 'text' ||
                          status.mediaUrl.isEmpty)
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors:
                                  _statusGradients[status.colorIndex %
                                      _statusGradients.length],
                            ),
                          ),
                          child: Center(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(24),
                                vertical: context.dp(80),
                              ),
                              child: Text(
                                status.caption,
                                style: TextStyle(
                                  fontSize: context.sp(22),
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                  height: 1.35,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),

                      if (status.caption.isNotEmpty &&
                          (status.mediaType == 'image' ||
                              status.mediaType == 'video'))
                        Positioned(
                          bottom: isCurrentUser
                              ? context.dp(84)
                              : context.dp(82),
                          left: context.dp(16),
                          right: context.dp(16),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: context.hp(0.26),
                            ),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(14),
                                vertical: context.dp(10),
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.56),
                                borderRadius: BorderRadius.circular(
                                  context.dp(14),
                                ),
                              ),
                              child: SingleChildScrollView(
                                child: Text(
                                  status.caption,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: context.sp(14),
                                    fontWeight: FontWeight.w500,
                                    height: 1.35,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            // Top Gradient Overlay for Readability
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: context.dp(106),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
              ),
            ),
            Positioned(
              top: context.dp(6),
              left: context.dp(10),
              right: context.dp(10),
              child: Row(
                children: List.generate(
                  _currentGroup.length,
                  (barIndex) => Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: context.dp(2)),
                      child: _buildProgressBar(barIndex),
                    ),
                  ),
                ),
              ),
            ),
            // Header with Profile Pic and Name
            Positioned(
              top: context.dp(16),
              left: context.dp(6),
              right: context.dp(12),
              child: Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.arrow_back,
                      color: Colors.white,
                      size: context.dp(22),
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        _pauseStatus();
                        final doc = await FirebaseFirestore.instance
                            .collection('users')
                            .doc(_currentGroup[_currentIndex].uid)
                            .get();
                        String name = _currentGroup[_currentIndex].username;
                        String bio = '';
                        String profilePic =
                            _currentGroup[_currentIndex].profilePic;
                        if (doc.exists) {
                          final data = doc.data();
                          if (data != null) {
                            name =
                                data['name'] ??
                                _currentGroup[_currentIndex].username;
                            bio = data['bio'] ?? '';
                            profilePic =
                                data['profilepic'] ??
                                _currentGroup[_currentIndex].profilePic;
                          }
                        }
                        if (context.mounted) {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => UserProfilePage(
                                userId: _currentGroup[_currentIndex].uid,
                                name: name,
                                username: _currentGroup[_currentIndex].username,
                                bio: bio,
                                profilepic: profilePic,
                              ),
                            ),
                          );
                          if (mounted) _resumeStatus();
                        }
                      },
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: context.dp(18),
                            backgroundColor: AppColors.darkSurfaceContainerHigh,
                            backgroundImage:
                                _currentGroup.last.profilePic.isNotEmpty
                                ? (_currentGroup.last.profilePic.startsWith(
                                            'http',
                                          )
                                          ? ResizeImage(
                                              CachedNetworkImageProvider(
                                                _currentGroup.last.profilePic,
                                              ),
                                              width: 140,
                                              height: 140,
                                            )
                                          : AssetImage(
                                              _currentGroup.last.profilePic,
                                            ))
                                      as ImageProvider
                                : null,
                            child: _currentGroup.last.profilePic.isEmpty
                                ? Icon(
                                    Icons.person,
                                    size: context.dp(18),
                                    color: AppColors.darkTextSecondary,
                                  )
                                : null,
                          ),
                          SizedBox(width: context.dp(10)),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _currentGroup.last.username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: context.sp(15),
                                  ),
                                ),
                                Text(
                                  _formatTimeAgo(
                                    _currentGroup[_currentIndex].createdAt,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: context.sp(11.5),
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
            // Bottom Bar for current user (Status Owner)
            if (_currentUserId != null &&
                _currentGroup[_currentIndex].uid == _currentUserId)
              Positioned(
                bottom: context.dp(16),
                left: context.dp(14),
                right: context.dp(14),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        vertical: context.dp(4),
                        horizontal: context.dp(8),
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.darkModalSurface.withValues(
                          alpha: 0.88,
                        ),
                        borderRadius: BorderRadius.circular(context.dp(28)),
                        border: Border.all(
                          color: AppColors.darkModalBorder,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          TextButton.icon(
                            onPressed: () => _showStatusDetailsSheet(
                              _currentGroup[_currentIndex],
                            ),
                            icon: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedView,
                              color: Colors.white,
                              size: context.dp(18),
                            ),
                            label: Text(
                              '${_currentGroup[_currentIndex].viewers.map((v) => v.uid).toSet().length}',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: context.sp(13),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedShare01,
                              color: Colors.white,
                              size: context.dp(18),
                            ),
                            onPressed: () {
                              final status = _currentGroup[_currentIndex];
                              String shareText =
                                  'Check out my status on Cuqter!';
                              if (status.caption.isNotEmpty) {
                                shareText += '\n"${status.caption}"';
                              }
                              if (status.mediaUrl.isNotEmpty) {
                                shareText += '\n${status.mediaUrl}';
                              }
                              SharePlus.instance.share(
                                ShareParams(text: shareText),
                              );
                            },
                          ),
                          IconButton(
                            icon: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedDelete02,
                              color: Colors.redAccent,
                              size: context.dp(18),
                            ),
                            onPressed: () async {
                              await _statusService.deleteStatus(
                                _currentGroup[_currentIndex],
                              );
                              if (context.mounted) {
                                Navigator.pop(context);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Reply field & Like button for other users
            if (_currentUserId == null ||
                _currentGroup[_currentIndex].uid != _currentUserId)
              Positioned(
                bottom: context.dp(16),
                left: context.dp(14),
                right: context.dp(14),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: GestureDetector(
                      onTap: () {}, // Prevent tap from bubbling to next status
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_replyFocusNode.hasFocus)
                            Padding(
                              padding: EdgeInsets.only(bottom: context.dp(8)),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(10),
                                  vertical: context.dp(5),
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.darkModalSurface.withValues(
                                    alpha: 0.92,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    context.dp(20),
                                  ),
                                  border: Border.all(
                                    color: AppColors.darkModalBorder,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: ['😂', '😍', '😢', '🔥', '👏']
                                      .map(
                                        (emoji) => InkWell(
                                          borderRadius: BorderRadius.circular(
                                            context.dp(14),
                                          ),
                                          onTap: () => _sendReply(
                                            _currentGroup[_currentIndex],
                                            messageOverride: emoji,
                                          ),
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: context.dp(7),
                                              vertical: context.dp(2),
                                            ),
                                            child: Text(
                                              emoji,
                                              style: TextStyle(
                                                fontSize: context.sp(18),
                                              ),
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  focusNode: _replyFocusNode,
                                  controller: _messageController,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: context.sp(14),
                                  ),
                                  onSubmitted: (_) =>
                                      _sendReply(_currentGroup[_currentIndex]),
                                  decoration: InputDecoration(
                                    hintText: 'Reply to status...',
                                    hintStyle: TextStyle(
                                      color: Colors.white70,
                                      fontSize: context.sp(13.5),
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(26),
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.darkModalBorder,
                                        width: 1,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(26),
                                      ),
                                      borderSide: const BorderSide(
                                        color: AppColors.darkModalBorder,
                                        width: 1,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(26),
                                      ),
                                      borderSide: const BorderSide(
                                        color: Colors.white,
                                        width: 1,
                                      ),
                                    ),
                                    filled: true,
                                    fillColor: AppColors.darkModalSurface
                                        .withValues(alpha: 0.88),
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: context.dp(16),
                                      vertical: context.dp(11),
                                    ),
                                    suffixIcon: IconButton(
                                      icon: huge.HugeIcon(
                                        icon:
                                            huge.HugeIcons.strokeRoundedSent,
                                        color: Colors.white,
                                        size: context.dp(18),
                                      ),
                                      onPressed: () => _sendReply(
                                        _currentGroup[_currentIndex],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: context.dp(8)),
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.darkModalSurface.withValues(
                                    alpha: 0.88,
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.darkModalBorder,
                                    width: 1,
                                  ),
                                ),
                                child: IconButton(
                                  padding: EdgeInsets.all(context.dp(10)),
                                  constraints: BoxConstraints(
                                    minWidth: context.dp(42),
                                    minHeight: context.dp(42),
                                  ),
                                  icon: TweenAnimationBuilder<double>(
                                    key: ValueKey(isLikedByMe),
                                    tween: Tween(begin: 0.7, end: 1.0),
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.elasticOut,
                                    builder: (context, scale, child) {
                                      return Transform.scale(
                                        scale: scale,
                                        child: huge.HugeIcon(
                                          icon: huge
                                              .HugeIcons
                                              .strokeRoundedFavourite,
                                          color: isLikedByMe
                                              ? Colors.redAccent
                                              : Colors.white,
                                          size: context.dp(20),
                                        ),
                                      );
                                    },
                                  ),
                                  onPressed: () => _toggleLike(currentStatus),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showHeartOverlay)
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.3, end: 1.2),
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.elasticOut,
                  builder: (context, scale, child) {
                    return Transform.scale(
                      scale: scale,
                      child: const huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedFavourite,
                        color: Colors.redAccent,
                        size: 100,
                      ),
                    );
                  },
                ),
              ),
            // Navigation Arrows for Web/Windows
            if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) ...[
              if (!(_currentIndex == 0 && _currentUserIndex == 0))
                Positioned(
                  left: 20,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: IconButton(
                      icon: const huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                        color: Colors.white,
                        size: 28,
                      ),
                      onPressed: _previousStatus,
                    ),
                  ),
                ),
              Positioned(
                right: 20,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    icon: const huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedArrowRight01,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: _nextStatus,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar(int barIndex) {
    if (barIndex < _currentIndex) {
      return Container(
        height: 3,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(1.5),
        ),
      );
    } else if (barIndex > _currentIndex) {
      return Container(
        height: 3,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(1.5),
        ),
      );
    } else {
      return LayoutBuilder(
        builder: (context, constraints) {
          return Container(
            height: 3,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(1.5),
            ),
            alignment: Alignment.centerLeft,
            child: AnimatedBuilder(
              animation: _animationController,
              builder: (context, child) {
                return Container(
                  width:
                      constraints.maxWidth *
                      _animationController.value.clamp(0.0, 1.0),
                  height: 3,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                );
              },
            ),
          );
        },
      );
    }
  }
}
