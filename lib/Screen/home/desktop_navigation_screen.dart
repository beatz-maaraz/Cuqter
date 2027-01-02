import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/services/active_call_manager.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/Screen/chat/chatai.dart';
import 'package:cuqter/Screen/status/create_status_screen.dart';
import 'package:cuqter/Screen/status/status_page.dart';
import 'package:cuqter/Screen/home/homepage.dart';
import 'package:cuqter/Screen/profile/profile_screen.dart';
import 'package:cuqter/Screen/profile/userprofile.dart';
import 'package:cuqter/Screen/status/status_view_screen.dart';
import 'package:cuqter/Screen/calls/calls_history_page.dart';
import 'package:cuqter/modules/status.dart';
import 'package:cuqter/providers/theme_provider.dart';
import 'package:cuqter/services/status_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cuqter/widgets/resizable_sidebar.dart';
import 'package:cuqter/services/notification_service.dart';
import 'package:cuqter/services/update_service.dart';
import 'package:cuqter/widgets/update_dialog.dart';
import 'package:cuqter/widgets/whats_new_dialog.dart';
import 'package:cuqter/Screen/settings/appearance_settings_page.dart';
import 'package:cuqter/Screen/settings/chat_settings_page.dart';
import 'package:cuqter/Screen/settings/notification_settings_page.dart';
import 'package:cuqter/Screen/settings/security_settings_page.dart';
import 'package:cuqter/Screen/settings/storage_settings_page.dart';
import 'package:cuqter/Screen/settings/network_usage_page.dart';
import 'package:cuqter/Screen/settings/about_page.dart';
import 'package:cuqter/Screen/profile/profilemanage.dart';
import 'package:cuqter/utils/responsive.dart';

class DesktopNavigationScreen extends StatefulWidget {
  const DesktopNavigationScreen({super.key});

  @override
  State<DesktopNavigationScreen> createState() =>
      _DesktopNavigationScreenState();
}

class _DesktopNavigationScreenState extends State<DesktopNavigationScreen> {
  int _selectedIndex = 0;
  String? _selectedUserId;
  String? _selectedUserName;
  String? _selectedUserProfilePic;
  bool? _selectedUserIsOnline;

  // Contact profile inspector pane state (for side-by-side view)
  Map<String, String>? _viewingContactProfile;

  // Settings pane state (for side-by-side list-detail view)
  int _selectedSettingIndex = 4; // Default to Appearance

  final StatusService _statusService = StatusService();
  Stream<List<Status>>? _statusesStream;
  StreamSubscription<DatabaseEvent>? _incomingCallSubscription;
  StreamSubscription<dynamic>? _remoteConfigSub;
  String? _currentRingingRoomId;

  Stream<DocumentSnapshot>? _currentUserStream;

  @override
  void initState() {
    super.initState();
    NotificationService().initialize();
    _statusesStream = _statusService.getActiveStatuses();

    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForUpdate());
    _remoteConfigSub = UpdateService.listenForUpdates((info) {
      if (mounted) {
        UpdateDialog.show(context, info);
      }
    });

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      _currentUserStream = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots();
      _listenForIncomingCalls(currentUser.uid);
    }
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surfaceContainerLowest,
      body: Row(
        children: [
          // Pane 1: Navigation Rail adhering to Material 3
          _buildNavigationRail(context, colorScheme),

          // Main Content Panes (Side-by-side architecture)
          Expanded(child: _buildMainContent(context, colorScheme)),
        ],
      ),
    );
  }

  Widget _buildNavigationRail(BuildContext context, ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final railTheme = Theme.of(context).navigationRailTheme;
    final statusInNav = context.select<ThemeProvider, bool>(
      (provider) => provider.statusInNavigation,
    );
    final showLabels = context.select<ThemeProvider, bool>(
      (provider) => provider.showNavigationLabels,
    );

    return Container(
      width: context.dp(72),
      margin: EdgeInsets.only(right: context.dp(4)),
      decoration: BoxDecoration(
        color: railTheme.backgroundColor ?? colorScheme.surfaceContainerLowest,
        border: Border(
          right: BorderSide(
            color: colorScheme.outlineVariant.withValues(
              alpha: isDark ? 0.3 : 0.6,
            ),
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          // FAB / Status Action
          SizedBox(
            width: 44,
            height: 44,
            child: FloatingActionButton(
              heroTag: 'desktop_fab',
              elevation: 1,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const CreateStatusScreen(),
                  ),
                );
              },
              backgroundColor: colorScheme.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.add, color: colorScheme.onPrimary, size: 22),
            ),
          ),
          const SizedBox(height: 14),
          // Navigation Items with tightly fitted Material 3 pill indicators
          _buildNavItem(
            icon: huge.HugeIcons.strokeRoundedChat01,
            activeIcon: huge.HugeIcons.strokeRoundedBubbleChat,
            label: 'CHATS',
            index: 0,
            colorScheme: colorScheme,
            showLabels: showLabels,
          ),
          const SizedBox(height: 4),
          _buildNavItem(
            icon: huge.HugeIcons.strokeRoundedAiBrain01,
            activeIcon: huge.HugeIcons.strokeRoundedAiBrain03,
            label: 'AI BOT',
            index: 1,
            colorScheme: colorScheme,
            showLabels: showLabels,
          ),
          const SizedBox(height: 4),
          _buildNavItem(
            icon: huge.HugeIcons.strokeRoundedCall,
            activeIcon: huge.HugeIcons.strokeRoundedCalling,
            label: 'CALLS',
            index: 2,
            colorScheme: colorScheme,
            showLabels: showLabels,
          ),
          const SizedBox(height: 4),
          _buildNavItem(
            icon: huge.HugeIcons.strokeRoundedUser,
            activeIcon: huge.HugeIcons.strokeRoundedUserCircle02,
            label: 'PROFILE',
            index: 3,
            colorScheme: colorScheme,
            showLabels: showLabels,
          ),
          const SizedBox(height: 4),
          _buildNavItem(
            icon: huge.HugeIcons.strokeRoundedSettings01,
            activeIcon: huge.HugeIcons.strokeRoundedSettings02,
            label: 'SETTINGS',
            index: 4,
            colorScheme: colorScheme,
            showLabels: showLabels,
          ),
          if (statusInNav) ...[
            const SizedBox(height: 4),
            _buildNavItem(
              icon: huge.HugeIcons.strokeRoundedUserStory,
              activeIcon: huge.HugeIcons.strokeRoundedOrbit01,
              label: 'STATUS',
              index: 5,
              colorScheme: colorScheme,
              showLabels: showLabels,
            ),
          ],
          const Spacer(),
          // Profile avatar at bottom of rail (switches to Profile side-by-side)
          StreamBuilder<DocumentSnapshot>(
            stream: _currentUserStream,
            builder: (context, snapshot) {
              String profilePic = '';
              if (snapshot.hasData &&
                  snapshot.data != null &&
                  snapshot.data!.exists) {
                var data = snapshot.data!.data() as Map<String, dynamic>?;
                if (data != null) {
                  profilePic = data['profilepic'] ?? '';
                }
              }
              final isProfileSelected = _selectedIndex == 3;
              return Tooltip(
                message: 'Your Profile',
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedIndex = 3;
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: Container(
                      padding: const EdgeInsets.all(2.0),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isProfileSelected
                              ? colorScheme.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: colorScheme.primary.withValues(
                          alpha: 0.15,
                        ),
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
                            ? Icon(
                                Icons.person,
                                color: colorScheme.primary,
                                size: 20,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required dynamic icon,
    required dynamic activeIcon,
    required String label,
    required int index,
    required ColorScheme colorScheme,
    required bool showLabels,
  }) {
    final isSelected = _selectedIndex == index;
    final railTheme = Theme.of(context).navigationRailTheme;
    final indicatorColor =
        railTheme.indicatorColor ?? colorScheme.secondaryContainer;

    return Tooltip(
      message: showLabels ? '' : label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          setState(() {
            _selectedIndex = index;
          });
        },
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: showLabels ? 4.0 : 6.0,
            horizontal: 4.0,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Material 3 tightly fitted destination indicator pill
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: 48,
                height: 30,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  color: isSelected ? indicatorColor : Colors.transparent,
                ),
                alignment: Alignment.center,
                child: Center(
                  child: huge.HugeIcon(
                    icon: isSelected ? activeIcon : icon,
                    color: isSelected
                        ? (railTheme.selectedIconTheme?.color ??
                              colorScheme.primary)
                        : (railTheme.unselectedIconTheme?.color ??
                              colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              )),
                    size: 21,
                  ),
                ),
              ),
              if (showLabels) ...[
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? (railTheme.selectedLabelTextStyle?.color ??
                              colorScheme.primary)
                        : (railTheme.unselectedLabelTextStyle?.color ??
                              colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              )),
                    letterSpacing: 0.2,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(BuildContext context, ColorScheme colorScheme) {
    final statusInNav = context.select<ThemeProvider, bool>(
      (provider) => provider.statusInNavigation,
    );
    final maxIndex = statusInNav ? 5 : 4;
    final activeIndex = _selectedIndex > maxIndex ? 0 : _selectedIndex;

    return IndexedStack(
      index: activeIndex,
      children: [
        // Index 0: Chats View (Side-by-side: Chat List + Active Chat + Supporting Profile/Status Pane)
        _buildChatsSideBySideView(context, colorScheme),

        // Index 1: AI Bot Pane
        _buildAIBotView(context, colorScheme),

        // Index 2: Calls Pane
        CallsHistoryPage(isActive: activeIndex == 2),

        // Index 3: Profile Screen (Side-by-side, no full-screen overlays)
        _buildProfileSideBySideView(context, colorScheme),

        // Index 4: Settings Screens (Side-by-side List-Detail, no full-screen overlays)
        _buildSettingsSideBySideView(context, colorScheme),

        // Index 5: Dedicated Status Page when enabled in Appearance settings
        if (statusInNav) const StatusPage(),
      ],
    );
  }

  // -------------------------------------------------------------
  // Index 0: CHATS (Side-by-side multi-pane)
  // -------------------------------------------------------------
  Widget _buildChatsSideBySideView(
    BuildContext context,
    ColorScheme colorScheme,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Row(
        children: [
          // Pane 2: Chat List (Distinct chat list surface: #1E293B dark / #FFFFFF light)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final availWidth = constraints.maxWidth;
                final statusInNav = context.select<ThemeProvider, bool>(
                  (provider) => provider.statusInNavigation,
                );
                final showStatusSidebar = availWidth >= 980 && !statusInNav;
                final sidebarWidth = (availWidth * 0.30).clamp(250.0, 360.0);
                final maxSidebarWidth = (availWidth * 0.42).clamp(280.0, 440.0);
                final contactPaneWidth = (availWidth * 0.28).clamp(
                  260.0,
                  360.0,
                );

                return Row(
                  children: [
                    ResizableSidebar(
                      initialWidth: sidebarWidth,
                      minWidth: 230.0,
                      maxWidth: maxSidebarWidth,
                      child: RepaintBoundary(
                        child: Container(
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: isDark ? 0.3 : 0.6,
                              ),
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.2 : 0.04,
                                ),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Homepage(
                            isDesktop: true,
                            selectedUserId: _selectedUserId,
                            onChatSelected:
                                (userId, userName, profilePic, isOnline) {
                                  setState(() {
                                    _selectedUserId = userId;
                                    _selectedUserName = userName;
                                    _selectedUserProfilePic = profilePic;
                                    _selectedUserIsOnline = isOnline;
                                    _viewingContactProfile = null;
                                  });
                                },
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 10),

                    // Pane 3: Active Chat (Primary background: #0F172A dark / #F8FAFC light)
                    Expanded(
                      flex: 7,
                      child: RepaintBoundary(
                        child: Container(
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerLowest,
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: isDark ? 0.3 : 0.6,
                              ),
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.2 : 0.04,
                                ),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child:
                              _selectedUserId != null &&
                                  _selectedUserName != null
                              ? ChatScreen(
                                  key: ValueKey(_selectedUserId),
                                  receiverId: _selectedUserId!,
                                  receiverName: _selectedUserName!,
                                  receiverProfilePic: _selectedUserProfilePic,
                                  receiverIsOnline: _selectedUserIsOnline,
                                  isDesktop: true,
                                  onViewProfile:
                                      (
                                        userId,
                                        name,
                                        username,
                                        bio,
                                        profilepic,
                                      ) {
                                        setState(() {
                                          _viewingContactProfile = {
                                            'userId': userId,
                                            'name': name,
                                            'username': username ?? '',
                                            'bio': bio ?? '',
                                            'profilepic': profilepic ?? '',
                                          };
                                        });
                                      },
                                )
                              : Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(18),
                                          decoration: BoxDecoration(
                                            color: colorScheme.primary
                                                .withValues(alpha: 0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: huge.HugeIcon(
                                            icon: huge
                                                .HugeIcons
                                                .strokeRoundedBubbleChat,
                                            color: colorScheme.primary,
                                            size: 48,
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          'Select a chat to start messaging',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: context.sp(17),
                                            fontWeight: FontWeight.w600,
                                            color: colorScheme.onSurface
                                                .withValues(alpha: 0.7),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Conversations will appear here side-by-side',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: context.sp(13),
                                            color: colorScheme.onSurface
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),

                    if (_viewingContactProfile != null) ...[
                      const SizedBox(width: 10),
                      RepaintBoundary(
                        child: Container(
                          width: contactPaneWidth,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: isDark ? 0.3 : 0.6,
                              ),
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.2 : 0.04,
                                ),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: colorScheme.outlineVariant
                                          .withValues(
                                            alpha: isDark ? 0.3 : 0.6,
                                          ),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.account_circle_outlined,
                                      color: colorScheme.primary,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Contact Info',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: context.sp(15),
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 20,
                                      ),
                                      tooltip: 'Close Info',
                                      onPressed: () {
                                        setState(() {
                                          _viewingContactProfile = null;
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: UserProfilePage(
                                  key: ValueKey(
                                    _viewingContactProfile!['userId'],
                                  ),
                                  userId: _viewingContactProfile!['userId']!,
                                  name: _viewingContactProfile!['name']!,
                                  username:
                                      _viewingContactProfile!['username']!,
                                  bio: _viewingContactProfile!['bio']!,
                                  profilepic:
                                      _viewingContactProfile!['profilepic']!,
                                  onOpenChat: () {
                                    setState(() {
                                      _viewingContactProfile = null;
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else if (showStatusSidebar) ...[
                      const SizedBox(width: 10),
                      RepaintBoundary(
                        child: Container(
                          width: 104,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: isDark ? 0.3 : 0.6,
                              ),
                              width: 1,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.2 : 0.04,
                                ),
                                blurRadius: 15,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: _buildStatusSidebar(context),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------
  // Index 1: AI Bot View
  // -------------------------------------------------------------
  Widget _buildAIBotView(BuildContext context, ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(
              alpha: isDark ? 0.3 : 0.6,
            ),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: const AIChatScreen(isDesktop: true),
      ),
    );
  }

  // -------------------------------------------------------------
  // Index 3: Profile Screen (Side-by-side, no modal dialog)
  // -------------------------------------------------------------
  Widget _buildProfileSideBySideView(
    BuildContext context,
    ColorScheme colorScheme,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(
              alpha: isDark ? 0.3 : 0.6,
            ),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: ProfileScreen(
          isDesktop: true,
          onNavigateToSettings: () {
            setState(() {
              _selectedIndex = 4;
            });
          },
        ),
      ),
    );
  }

  // -------------------------------------------------------------
  // Index 4: Settings (Side-by-side List-Detail architecture)
  // -------------------------------------------------------------
  Widget _buildSettingsSideBySideView(
    BuildContext context,
    ColorScheme colorScheme,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final settingsCategories = [
      {
        'title': 'Profile Manage',
        'subtitle': 'Privacy, visibility & blocked contacts',
        'icon': huge.HugeIcons.strokeRoundedUser,
      },
      {
        'title': 'Notifications',
        'subtitle': 'Tone and frequency control',
        'icon': huge.HugeIcons.strokeRoundedNotification01,
      },
      {
        'title': 'Security',
        'subtitle': 'Authentication and privacy',
        'icon': huge.HugeIcons.strokeRoundedSecurityValidation,
      },
      {
        'title': 'Chats',
        'subtitle': 'Wallpaper, preferences and history',
        'icon': huge.HugeIcons.strokeRoundedBubbleChat,
      },
      {
        'title': 'Appearance',
        'subtitle': 'Dark mode, custom colors, text size',
        'icon': huge.HugeIcons.strokeRoundedPaintBoard,
      },
      {
        'title': 'Storage & Data',
        'subtitle': 'Network usage, cache and downloads',
        'icon': huge.HugeIcons.strokeRoundedHardDrive,
      },
      {
        'title': 'Network Usage',
        'subtitle': 'Detailed messaging and calling statistics',
        'icon': huge.HugeIcons.strokeRoundedUpload01,
      },
      {
        'title': 'About Cuqter',
        'subtitle': 'Version, terms and licensing',
        'icon': huge.HugeIcons.strokeRoundedHelpCircle,
      },
    ];

    Widget detailContent;
    switch (_selectedSettingIndex) {
      case 0:
        detailContent = const ProfileManage();
        break;
      case 1:
        detailContent = const NotificationSettingsPage();
        break;
      case 2:
        detailContent = const SecuritySettingsPage();
        break;
      case 3:
        detailContent = const ChatSettingsPage();
        break;
      case 4:
        detailContent = const AppearanceSettingsPage();
        break;
      case 5:
        detailContent = const StorageSettingsPage();
        break;
      case 6:
        detailContent = const NetworkUsagePage();
        break;
      case 7:
        detailContent = const AboutPage();
        break;
      default:
        detailContent = const AppearanceSettingsPage();
    }

    return Padding(
      padding: const EdgeInsets.all(10.0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final masterWidth = (constraints.maxWidth * 0.32).clamp(240.0, 340.0);

          return Row(
            children: [
              // Pane 2: Settings Categories Master List
              Container(
                width: masterWidth,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainer,
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(
                      alpha: isDark ? 0.3 : 0.6,
                    ),
                    width: 1,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.2 : 0.04,
                      ),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                      child: Text(
                        'Settings',
                        style: TextStyle(
                          fontSize: context.sp(22),
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        itemCount: settingsCategories.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 2),
                        itemBuilder: (context, idx) {
                          final item = settingsCategories[idx];
                          final isSelected = _selectedSettingIndex == idx;

                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              setState(() {
                                _selectedSettingIndex = idx;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? colorScheme.primary.withValues(
                                        alpha: 0.12,
                                      )
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? colorScheme.primary.withValues(
                                          alpha: 0.4,
                                        )
                                      : Colors.transparent,
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? colorScheme.primary
                                          : colorScheme.onSurface.withValues(
                                              alpha: 0.06,
                                            ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: huge.HugeIcon(
                                      icon: item['icon'] as List<List<dynamic>>,
                                      color: isSelected
                                          ? colorScheme.onPrimary
                                          : colorScheme.onSurface.withValues(
                                              alpha: 0.7,
                                            ),
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item['title'] as String,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: context.sp(14),
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.w600,
                                            color: isSelected
                                                ? colorScheme.primary
                                                : colorScheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          item['subtitle'] as String,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: context.sp(11.5),
                                            color: colorScheme.onSurface
                                                .withValues(alpha: 0.55),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: colorScheme.primary,
                                      size: 18,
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

              const SizedBox(width: 10),

              // Pane 3: Selected Settings Detail Screen (Side-by-side)
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLowest,
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(
                        alpha: isDark ? 0.3 : 0.6,
                      ),
                      width: 1,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.2 : 0.04,
                        ),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: detailContent,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatusSidebar(BuildContext context) {
    return StreamBuilder<List<Status>>(
      stream: _statusesStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final statuses = snapshot.data!;
        Map<String, List<Status>> groupedStatuses = {};
        for (var s in statuses) {
          groupedStatuses.putIfAbsent(s.uid, () => []).add(s);
        }

        final currentUser = FirebaseAuth.instance.currentUser;
        String? currentUserId = currentUser?.uid;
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

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Statuses',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: context.sp(14),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                itemCount: allOtherUserStatuses.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14.0),
                      child: _buildMyStatusAvatar(context, myStatuses),
                    );
                  }
                  List<Status> userStatuses = allOtherUserStatuses[index - 1];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14.0),
                    child: _buildUserStatusAvatar(
                      context,
                      userStatuses,
                      allOtherUserStatuses,
                      index - 1,
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMyStatusAvatar(BuildContext context, List<Status> myStatuses) {
    final colorScheme = Theme.of(context).colorScheme;

    return StreamBuilder<DocumentSnapshot>(
      stream: _currentUserStream,
      builder: (context, snapshot) {
        String profilePic = '';
        if (snapshot.hasData && snapshot.data!.exists) {
          var data = snapshot.data!.data() as Map<String, dynamic>?;
          if (data != null) {
            profilePic = data['profilepic'] ?? '';
          }
        }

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
          child: Column(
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
                      radius: 22,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      backgroundImage: profilePic.isNotEmpty
                          ? (profilePic.startsWith('http')
                                    ? ResizeImage(
                                        CachedNetworkImageProvider(profilePic),
                                        width: 140,
                                        height: 140,
                                      )
                                    : AssetImage(profilePic))
                                as ImageProvider
                          : null,
                      child: profilePic.isEmpty
                          ? Icon(
                              Icons.person,
                              color: colorScheme.onSurface,
                              size: 24,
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
                            size: 20,
                            color: colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'My status',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(11),
                  color: colorScheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUserStatusAvatar(
    BuildContext context,
    List<Status> statuses,
    List<List<Status>> allUserStatuses,
    int userIndex,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final latestStatus = statuses.last;

    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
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
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ringColor, width: 2),
            ),
            child: CircleAvatar(
              radius: 22,
              backgroundImage: latestStatus.profilePic.isNotEmpty
                  ? (latestStatus.profilePic.startsWith('http')
                            ? ResizeImage(
                                CachedNetworkImageProvider(
                                  latestStatus.profilePic,
                                ),
                                width: 140,
                                height: 140,
                              )
                            : AssetImage(latestStatus.profilePic))
                        as ImageProvider
                  : null,
              child: latestStatus.profilePic.isEmpty
                  ? Icon(Icons.person, color: colorScheme.onSurface, size: 24)
                  : null,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            latestStatus.username,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.sp(11),
              color: colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
