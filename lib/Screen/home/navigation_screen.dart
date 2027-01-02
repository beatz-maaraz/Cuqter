import 'package:cuqter/utils/colors.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:cuqter/Screen/chat/chatai.dart';
import 'package:cuqter/Screen/profile/profile_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cuqter/services/update_service.dart';
import 'package:cuqter/services/active_call_manager.dart';
import 'package:cuqter/services/notification_service.dart';
import 'package:cuqter/widgets/update_dialog.dart';
import 'package:cuqter/widgets/whats_new_dialog.dart';
import 'package:cuqter/Screen/calls/calls_history_page.dart';
import 'package:cuqter/Screen/status/status_page.dart';
import 'package:cuqter/providers/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:provider/provider.dart';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:cuqter/Screen/home/homepage.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/services/web_lifecycle.dart';
import 'package:cuqter/utils/responsive.dart';

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({super.key});

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  int _selectedIndex = 0;
  late PageController _pageController;
  bool _isProgrammaticChange = false;
  late final AppLifecycleListener _lifecycleListener;
  StreamSubscription<DatabaseEvent>? _incomingCallSubscription;
  StreamSubscription<dynamic>? _remoteConfigSub;
  String? _currentRingingRoomId;

  Stream<DocumentSnapshot>? _currentUserStream;
  bool? _lastStatusInNav;

  static const List<Widget> _pagesWithoutStatus = [
    RepaintBoundary(child: Homepage()),
    RepaintBoundary(child: CallsHistoryPage(isActive: true)),
    RepaintBoundary(child: ProfileScreen()),
  ];

  static const List<Widget> _pagesWithStatus = [
    RepaintBoundary(child: Homepage()),
    RepaintBoundary(child: StatusPage()),
    RepaintBoundary(child: CallsHistoryPage(isActive: true)),
    RepaintBoundary(child: ProfileScreen()),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedIndex);

    // Initialize push notification service
    NotificationService().initialize();

    // Check for updates after the first frame so context is ready
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForUpdate());
    _remoteConfigSub = UpdateService.listenForUpdates((info) {
      if (mounted) {
        UpdateDialog.show(context, info);
      }
    });

    _lifecycleListener = AppLifecycleListener(
      onStateChange: _onStateChanged,
      onExitRequested: () async {
        await _setUserStatus(false);
        return AppExitResponse.exit;
      },
    );

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      _currentUserStream = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots();
      setupWebLifecycle(currentUser.uid);
      _listenForIncomingCalls(currentUser.uid);
    }

    _setUserStatus(true);
  }

  void _listenForIncomingCalls(String uid) {
    _incomingCallSubscription = FirebaseDatabase.instance
        .ref('incoming_calls/$uid')
        .onValue
        .listen((event) {
          if (event.snapshot.value != null) {
            final data = event.snapshot.value as Map<dynamic, dynamic>;
            final roomId = data['roomId'] as String? ?? '';
            final callerName = data['callerName'] as String? ?? 'Unknown';
            final callerId = data['callerId'] as String? ?? '';
            final callerPic = data['callerPic'] as String?;
            final isVideoCall = data['isVideo'] as bool? ?? false;

            if (roomId.isEmpty) return;

            // Busy-line auto-decline: if already in a different active call,
            // clear the incoming call & room so the caller stops ringing.
            final callManager = ActiveCallManager.instance;
            if (callManager.hasActiveCall && callManager.roomId != roomId) {
              FirebaseDatabase.instance.ref('incoming_calls/$uid').remove();
              FirebaseDatabase.instance.ref('calls/$roomId').remove();
              return;
            }

            _currentRingingRoomId = roomId;

            NotificationService.handleIncomingCall(
              callerName: callerName,
              roomId: roomId,
              callerId: callerId,
              isVideoCall: isVideoCall,
              callerPic: callerPic,
            );
          } else {
            if (_currentRingingRoomId != null) {
              NotificationService.cancelCallNotification(
                _currentRingingRoomId!,
              );
              _currentRingingRoomId = null;
            }
          }
        });
  }

  Future<void> _checkForUpdate() async {
    final info = await UpdateService.checkForUpdate();
    if (info != null) {
      if (mounted) {
        await UpdateDialog.show(context, info);
      }
      return;
    }
    if (mounted) {
      await WhatsNewDialog.showIfUpdated(context);
    }
  }

  @override
  void dispose() {
    _remoteConfigSub?.cancel();
    _incomingCallSubscription?.cancel();
    _lifecycleListener.dispose();
    _setUserStatus(false);
    _pageController.dispose();
    super.dispose();
  }

  void _onStateChanged(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _setUserStatus(true);
      NotificationService.checkPendingCallOnResume();
    } else {
      _setUserStatus(false);
    }
  }

  Future<void> _setUserStatus(bool isOnline) async {
    final auth = FirebaseAuth.instance;
    final firestore = FirebaseFirestore.instance;
    if (auth.currentUser != null) {
      await firestore
          .collection('users')
          .doc(auth.currentUser!.uid)
          .update({
            'isOnline': isOnline,
            'lastSeen': FieldValue.serverTimestamp(),
          })
          .catchError((e) {
            // Handle error conceptually
          });
    }
  }

  void _onTabSelected(int index) {
    if (_selectedIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedIndex = index;
      _isProgrammaticChange = true;
    });
    if (_pageController.hasClients) {
      _pageController
          .animateToPage(
            index,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted && _isProgrammaticChange && _selectedIndex == index) {
              _isProgrammaticChange = false;
            }
          });
    }
  }

  Widget _buildNavItem(
    int index,
    String label,
    dynamic icon,
    dynamic activeIcon,
    bool showLabels,
  ) {
    final isSelected = _selectedIndex == index;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final unselectedColor = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Expanded(
      child: Tooltip(
        message: showLabels ? '' : label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _onTabSelected(index),
            borderRadius: BorderRadius.circular(context.dp(22)),
            splashColor: colorScheme.primary.withValues(alpha: 0.08),
            highlightColor: Colors.transparent,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: context.dp(4),
                horizontal: context.dp(4),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: context.dp(24),
                      height: context.dp(showLabels ? 22 : 24),
                      child: Center(
                        child: huge.HugeIcon(
                          icon: isSelected ? activeIcon : icon,
                          color: isSelected
                              ? (isDark
                                    ? AppColors.textPrimary
                                    : colorScheme.primary)
                              : unselectedColor,
                          size: context.dp(showLabels ? 19 : 21),
                        ),
                      ),
                    ),
                    if (showLabels) ...[
                      SizedBox(height: context.dp(2)),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        style: TextStyle(
                          fontSize: context.sp(9.5),
                          height: 1.15,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isSelected
                              ? (isDark
                                    ? AppColors.textPrimary
                                    : colorScheme.primary)
                              : unselectedColor,
                          letterSpacing: 0.25,
                        ),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textScaler: context.clampedTextScaler(maxScale: 1.15),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileItem(int index, bool showLabels) {
    final isSelected = _selectedIndex == index;
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final unselectedColor = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Expanded(
      child: Tooltip(
        message: showLabels ? '' : 'PROFILE',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _onTabSelected(index),
            borderRadius: BorderRadius.circular(context.dp(22)),
            splashColor: colorScheme.primary.withValues(alpha: 0.08),
            highlightColor: Colors.transparent,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: context.dp(4),
                horizontal: context.dp(4),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: context.dp(24),
                      height: context.dp(showLabels ? 22 : 24),
                      child: Center(
                        child: StreamBuilder<DocumentSnapshot>(
                          stream: _currentUserStream,
                          builder: (context, snapshot) {
                            String profilePic = '';
                            if (snapshot.hasData && snapshot.data!.exists) {
                              var data =
                                  snapshot.data!.data()
                                      as Map<String, dynamic>?;
                              if (data != null) {
                                profilePic = data['profilepic'] ?? '';
                              }
                            }
                            return Container(
                              padding: const EdgeInsets.all(1.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? (isDark
                                            ? AppColors.interactiveFocus
                                            : colorScheme.primary)
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: context.dp(showLabels ? 8 : 9.5),
                                backgroundColor: colorScheme.primary.withValues(
                                  alpha: 0.1,
                                ),
                                backgroundImage: profilePic.isNotEmpty
                                    ? (profilePic.startsWith('http')
                                          ? ResizeImage(
                                              CachedNetworkImageProvider(
                                                profilePic,
                                              ),
                                              width: 120,
                                              height: 120,
                                            )
                                          : AssetImage(profilePic)
                                                as ImageProvider)
                                    : null,
                                child: profilePic.isEmpty
                                    ? Icon(
                                        Icons.person,
                                        color: Colors.grey,
                                        size: context.dp(
                                          showLabels ? 12 : 13.5,
                                        ),
                                      )
                                    : null,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    if (showLabels) ...[
                      SizedBox(height: context.dp(2)),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        style: TextStyle(
                          fontSize: context.sp(9.5),
                          height: 1.15,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isSelected
                              ? (isDark
                                    ? AppColors.textPrimary
                                    : colorScheme.primary)
                              : unselectedColor,
                          letterSpacing: 0.25,
                        ),
                        child: Text(
                          'PROFILE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textScaler: context.clampedTextScaler(maxScale: 1.15),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavPill(
    BuildContext context,
    bool isDark,
    ColorScheme colorScheme,
    bool statusInNav,
    bool showLabels,
  ) {
    final pillColor = isDark
        ? AppColors.interactiveContainer
        : colorScheme.primary.withValues(alpha: 0.12);
    final int tabCount = statusInNav ? 4 : 3;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      height: context.dp(showLabels ? 58 : 50),
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(5),
        vertical: context.dp(4),
      ),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkChatListSurface.withValues(alpha: 0.97)
            : AppColors.lightChatListSurface.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(context.dp(28)),
        border: Border.all(
          color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 16,
            spreadRadius: 0,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _pageController,
            builder: (context, child) {
              final double page =
                  (_pageController.hasClients &&
                      _pageController.position.haveDimensions)
                  ? (_pageController.page ?? _selectedIndex.toDouble())
                  : _selectedIndex.toDouble();
              final double alignX = tabCount <= 1
                  ? 0.0
                  : (-1.0 + (page / (tabCount - 1)) * 2.0).clamp(-1.0, 1.0);
              return Align(alignment: Alignment(alignX, 0), child: child);
            },
            child: FractionallySizedBox(
              widthFactor: 1 / tabCount,
              heightFactor: 1.0,
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: context.dp(2)),
                decoration: BoxDecoration(
                  color: pillColor,
                  borderRadius: BorderRadius.circular(context.dp(22)),
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.max,
            children: statusInNav
                ? [
                    _buildNavItem(
                      0,
                      'CHATS',
                      huge.HugeIcons.strokeRoundedChat01,
                      huge.HugeIcons.strokeRoundedBubbleChat,
                      showLabels,
                    ),
                    _buildNavItem(
                      1,
                      'STATUS',
                      huge.HugeIcons.strokeRoundedUserStory,
                      huge.HugeIcons.strokeRoundedOrbit01,
                      showLabels,
                    ),
                    _buildNavItem(
                      2,
                      'CALLS',
                      huge.HugeIcons.strokeRoundedCall,
                      huge.HugeIcons.strokeRoundedCalling,
                      showLabels,
                    ),
                    _buildProfileItem(3, showLabels),
                  ]
                : [
                    _buildNavItem(
                      0,
                      'CHATS',
                      huge.HugeIcons.strokeRoundedChat01,
                      huge.HugeIcons.strokeRoundedBubbleChat,
                      showLabels,
                    ),
                    _buildNavItem(
                      1,
                      'CALLS',
                      huge.HugeIcons.strokeRoundedCall,
                      huge.HugeIcons.strokeRoundedCalling,
                      showLabels,
                    ),
                    _buildProfileItem(2, showLabels),
                  ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfileAvatar(
    bool isSelected,
    bool isDark,
    ColorScheme colorScheme,
  ) {
    final unselectedColor = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return StreamBuilder<DocumentSnapshot>(
      stream: _currentUserStream,
      builder: (context, snapshot) {
        String profilePic = '';
        if (snapshot.hasData && snapshot.data!.exists) {
          var data = snapshot.data!.data() as Map<String, dynamic>?;
          if (data != null) profilePic = data['profilepic'] ?? '';
        }
        return SizedBox(
          width: 24,
          height: 24,
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? (isDark
                            ? AppColors.interactiveFocus
                            : colorScheme.primary)
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: CircleAvatar(
                radius: 9,
                backgroundColor: colorScheme.primary.withValues(alpha: 0.1),
                backgroundImage: profilePic.isNotEmpty
                    ? (profilePic.startsWith('http')
                          ? ResizeImage(
                              CachedNetworkImageProvider(profilePic),
                              width: 120,
                              height: 120,
                            )
                          : AssetImage(profilePic) as ImageProvider)
                    : null,
                child: profilePic.isEmpty
                    ? Icon(Icons.person, color: unselectedColor, size: 13)
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final statusInNav = context.select<ThemeProvider, bool>(
      (provider) => provider.statusInNavigation,
    );
    final showLabels = context.select<ThemeProvider, bool>(
      (provider) => provider.showNavigationLabels,
    );
    if (_lastStatusInNav != null && _lastStatusInNav != statusInNav) {
      if (statusInNav) {
        if (_selectedIndex >= 1) {
          _selectedIndex += 1;
        }
      } else {
        if (_selectedIndex == 1) {
          _selectedIndex = 0;
        } else if (_selectedIndex > 1) {
          _selectedIndex -= 1;
        }
      }
      final targetPage = _selectedIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) {
          _pageController.jumpToPage(targetPage);
        }
      });
    }
    _lastStatusInNav = statusInNav;
    final activePages = statusInNav ? _pagesWithStatus : _pagesWithoutStatus;
    final safeIndex = _selectedIndex.clamp(0, activePages.length - 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        // Wide screen / desktop / tablet layout: Replace full-screen navigation with Row
        if (constraints.maxWidth >= 640) {
          return Scaffold(
            backgroundColor: isDark
                ? AppColors.baseScreen
                : colorScheme.surface,
            body: Row(
              children: [
                // Navigation rail on the left
                NavigationRail(
                  selectedIndex: safeIndex,
                  onDestinationSelected: _onTabSelected,
                  backgroundColor: isDark
                      ? AppColors.darkChatListSurface
                      : AppColors.lightChatListSurface,
                  indicatorColor: isDark
                      ? AppColors.darkSurfaceContainerHigh
                      : AppColors.lightSurfaceContainerHighest,
                  labelType: showLabels
                      ? NavigationRailLabelType.all
                      : NavigationRailLabelType.none,
                  minWidth: 72,
                  selectedIconTheme: IconThemeData(
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                    size: 22,
                  ),
                  unselectedIconTheme: IconThemeData(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                    size: 22,
                  ),
                  selectedLabelTextStyle: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.lightTextPrimary,
                    letterSpacing: 0.3,
                  ),
                  unselectedLabelTextStyle: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                    letterSpacing: 0.3,
                  ),
                  destinations: [
                    NavigationRailDestination(
                      icon: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedChat01,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                        size: 22,
                      ),
                      selectedIcon: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedBubbleChat,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                        size: 22,
                      ),
                      label: const Text('CHATS'),
                    ),
                    if (statusInNav)
                      NavigationRailDestination(
                        icon: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedUserStory,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                          size: 22,
                        ),
                        selectedIcon: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedOrbit01,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.lightTextPrimary,
                          size: 22,
                        ),
                        label: const Text('STATUS'),
                      ),
                    NavigationRailDestination(
                      icon: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedCall,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                        size: 22,
                      ),
                      selectedIcon: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedCalling,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.lightTextPrimary,
                        size: 22,
                      ),
                      label: const Text('CALLS'),
                    ),
                    NavigationRailDestination(
                      icon: _buildProfileAvatar(false, isDark, colorScheme),
                      selectedIcon: _buildProfileAvatar(
                        true,
                        isDark,
                        colorScheme,
                      ),
                      label: const Text('PROFILE'),
                    ),
                  ],
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: isDark
                      ? AppColors.darkDivider
                      : AppColors.lightDivider,
                ),
                // Expanded widget on the right to display active screen content dynamically
                Expanded(
                  child: IndexedStack(index: safeIndex, children: activePages),
                ),
              ],
            ),
          );
        }

        // Mobile compact layout: Full-screen PageView with strict horizontal axis locking
        return Scaffold(
          extendBody: true,
          body: _StrictHorizontalPager(
            controller: _pageController,
            enableSwipe: !kIsWeb,
            onPageChanged: (index) {
              if (_isProgrammaticChange) {
                if (index == _selectedIndex) {
                  setState(() => _isProgrammaticChange = false);
                }
                return;
              }
              if (_selectedIndex != index) {
                setState(() => _selectedIndex = index);
              }
            },
            children: activePages,
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                context.dp(12),
                context.dp(6),
                context.dp(16),
                context.dp(10),
              ),
              child: SizedBox(
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Nav pill pinned dead-center
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth:
                            (constraints.maxWidth * (statusInNav ? 0.72 : 0.62))
                                .clamp(
                                  statusInNav ? 236.0 : 196.0,
                                  statusInNav ? 340.0 : 290.0,
                                ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(context.dp(28)),
                        child: _buildBottomNavPill(
                          context,
                          isDark,
                          colorScheme,
                          statusInNav,
                          showLabels,
                        ),
                      ),
                    ),
                    // Separate floating AI Chat button closer to the nav pill
                    Positioned(
                      left: context.dp(14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        width: context.dp(showLabels ? 48 : 44),
                        height: context.dp(showLabels ? 48 : 44),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.darkChatListSurface.withValues(
                                  alpha: 0.97,
                                )
                              : AppColors.lightChatListSurface.withValues(
                                  alpha: 0.97,
                                ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? AppColors.darkDivider
                                : AppColors.lightDivider,
                            width: 1.25,
                          ),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              Navigator.push(
                                context,
                                PageRouteBuilder<void>(
                                  pageBuilder: (_, _, _) =>
                                      const AIChatScreen(),
                                  transitionsBuilder:
                                      (_, animation, _, child) =>
                                          FadeTransition(
                                            opacity: animation,
                                            child: child,
                                          ),
                                  transitionDuration: const Duration(
                                    milliseconds: 220,
                                  ),
                                ),
                              );
                            },
                            child: Center(
                              child: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedSparkles,
                                color: AppColors.textMain(isDark),
                                size: context.dp(19),
                                strokeWidth: 1.9,
                              ),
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
      },
    );
  }
}

enum _SwipeAxis { undecided, horizontal, vertical }

/// Wraps a [PageView] with strict directional axis locking so vertical
/// scrolling inside inner lists can never trigger or interfere with
/// horizontal page switching.
class _StrictHorizontalPager extends StatefulWidget {
  final PageController controller;
  final bool enableSwipe;
  final ValueChanged<int> onPageChanged;
  final List<Widget> children;

  const _StrictHorizontalPager({
    required this.controller,
    required this.enableSwipe,
    required this.onPageChanged,
    required this.children,
  });

  @override
  State<_StrictHorizontalPager> createState() => _StrictHorizontalPagerState();
}

class _StrictHorizontalPagerState extends State<_StrictHorizontalPager> {
  static const double _axisLockThreshold = 10.0;
  static const double _horizontalBiasRatio = 1.4;

  int? _activePointer;
  Offset? _startPosition;
  _SwipeAxis _lockedAxis = _SwipeAxis.undecided;

  void _resetPointer(int pointerId) {
    if (_activePointer != pointerId) return;
    _activePointer = null;
    _startPosition = null;
    if (_lockedAxis != _SwipeAxis.undecided) {
      setState(() => _lockedAxis = _SwipeAxis.undecided);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool allowHorizontal =
        widget.enableSwipe && _lockedAxis != _SwipeAxis.vertical;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (!widget.enableSwipe) return;
        if (_activePointer != null) return;
        _activePointer = event.pointer;
        _startPosition = event.position;
        if (_lockedAxis != _SwipeAxis.undecided) {
          setState(() => _lockedAxis = _SwipeAxis.undecided);
        }
      },
      onPointerMove: (event) {
        if (!widget.enableSwipe ||
            event.pointer != _activePointer ||
            _startPosition == null ||
            _lockedAxis != _SwipeAxis.undecided) {
          return;
        }
        final double dx = (event.position.dx - _startPosition!.dx).abs();
        final double dy = (event.position.dy - _startPosition!.dy).abs();

        if (dx < _axisLockThreshold && dy < _axisLockThreshold) {
          return;
        }

        // Enforce strict horizontal bias before allowing pager movement.
        final nextAxis = dx > (dy * _horizontalBiasRatio)
            ? _SwipeAxis.horizontal
            : _SwipeAxis.vertical;
        if (nextAxis != _lockedAxis) {
          setState(() => _lockedAxis = nextAxis);
        }
      },
      onPointerUp: (event) => _resetPointer(event.pointer),
      onPointerCancel: (event) => _resetPointer(event.pointer),
      child: PageView(
        controller: widget.controller,
        allowImplicitScrolling: false,
        physics: allowHorizontal
            ? const PageScrollPhysics(parent: ClampingScrollPhysics())
            : const NeverScrollableScrollPhysics(),
        onPageChanged: widget.onPageChanged,
        children: widget.children,
      ),
    );
  }
}
