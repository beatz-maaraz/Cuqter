import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Screen/profile/profilemanage.dart';
import 'package:cuqter/Screen/status/create_status_screen.dart';
import 'package:cuqter/Screen/status/status_view_screen.dart';
import 'package:cuqter/modules/status.dart';
import 'package:cuqter/services/status_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:intl/intl.dart';

class StatusPage extends StatefulWidget {
  const StatusPage({super.key});

  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final StatusService _statusService = StatusService();

  Stream<DocumentSnapshot>? _currentUserStream;
  late final Stream<List<Status>> _statusesStream;

  @override
  void initState() {
    super.initState();
    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      _currentUserStream = _firestore.collection('users').doc(uid).snapshots();
    }
    _statusesStream = _statusService.getActiveStatuses();
  }

  String _formatStatusTime(DateTime createdAt) {
    final now = DateTime.now();
    final diff = now.difference(createdAt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (createdAt.year == now.year &&
        createdAt.month == now.month &&
        createdAt.day == now.day) {
      return 'Today, ${TimeOfDay.fromDateTime(createdAt).format(context)}';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (createdAt.year == yesterday.year &&
        createdAt.month == yesterday.month &&
        createdAt.day == yesterday.day) {
      return 'Yesterday, ${TimeOfDay.fromDateTime(createdAt).format(context)}';
    }
    return DateFormat('MMM d, h:mm a').format(createdAt);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUserId = _auth.currentUser?.uid;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Status',
          style: TextStyle(
            fontSize: context.sp(22),
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(isDark),
            letterSpacing: -0.5,
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: Icon(
              Icons.more_vert_rounded,
              color: AppColors.textMain(isDark),
              size: context.dp(22),
            ),
            color: AppColors.modalSurface(isDark),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: AppColors.modalBorder(isDark)),
            ),
            onSelected: (value) {
              if (value == 'add_status') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const CreateStatusScreen(),
                  ),
                );
              } else if (value == 'privacy') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ProfileManage(),
                  ),
                );
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'add_status',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_circle_outline_rounded,
                      size: context.dp(18),
                      color: AppColors.textMain(isDark),
                    ),
                    SizedBox(width: context.dp(10)),
                    Text(
                      'New status',
                      style: TextStyle(color: AppColors.textMain(isDark)),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'privacy',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: context.dp(18),
                      color: AppColors.textMain(isDark),
                    ),
                    SizedBox(width: context.dp(10)),
                    Text(
                      'Status privacy',
                      style: TextStyle(color: AppColors.textMain(isDark)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: context.dp(68)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton.small(
              heroTag: 'status_text_fab',
              tooltip: 'Text status',
              backgroundColor: AppColors.surfaceCard(isDark),
              foregroundColor: AppColors.textMain(isDark),
              elevation: 3,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const CreateStatusScreen(),
                  ),
                );
              },
              child: Icon(Icons.edit_rounded, size: context.dp(20)),
            ),
            SizedBox(height: context.dp(12)),
            FloatingActionButton(
              heroTag: 'status_camera_fab',
              tooltip: 'Camera status',
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              elevation: 4,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const CreateStatusScreen(),
                  ),
                );
              },
              child: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedCamera01,
                color: colorScheme.onPrimary,
                size: context.dp(24),
              ),
            ),
          ],
        ),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: _currentUserStream ?? const Stream.empty(),
        builder: (context, userSnapshot) {
          List<dynamic> myContacts = [];
          String myProfilePic = '';
          if (userSnapshot.hasData && userSnapshot.data?.exists == true) {
            final myData = userSnapshot.data!.data() as Map<String, dynamic>?;
            if (myData != null) {
              myContacts = myData['contacts'] as List<dynamic>? ?? [];
              myProfilePic = (myData['profilepic'] ?? '').toString();
            }
          }

          return StreamBuilder<List<Status>>(
            stream: _statusesStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final statuses = snapshot.data ?? const <Status>[];
              final groupedStatuses = <String, List<Status>>{};
              for (final s in statuses) {
                if (s.uid == currentUserId || myContacts.contains(s.uid)) {
                  groupedStatuses.putIfAbsent(s.uid, () => []).add(s);
                }
              }

              final myStatuses = currentUserId != null
                  ? (groupedStatuses.remove(currentUserId) ?? <Status>[])
                  : <Status>[];

              final allOtherStatuses = groupedStatuses.values.toList();
              final recentUpdates = <List<Status>>[];
              final viewedUpdates = <List<Status>>[];

              for (final userStatuses in allOtherStatuses) {
                final isAllViewed =
                    currentUserId != null &&
                    userStatuses.every(
                      (s) => s.viewers.any((v) => v.uid == currentUserId),
                    );
                if (isAllViewed) {
                  viewedUpdates.add(userStatuses);
                } else {
                  recentUpdates.add(userStatuses);
                }
              }

              int compareLatest(List<Status> a, List<Status> b) =>
                  b.last.createdAt.compareTo(a.last.createdAt);
              recentUpdates.sort(compareLatest);
              viewedUpdates.sort(compareLatest);

              final combinedOrdered = [...recentUpdates, ...viewedUpdates];

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView(
                    physics: const ClampingScrollPhysics(
                      parent: RangeMaintainingScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      context.dp(12),
                      context.dp(4),
                      context.dp(12),
                      context.dp(92),
                    ),
                    children: [
                      _buildMyStatusTile(
                        context,
                        myStatuses: myStatuses,
                        profilePic: myProfilePic,
                        isDark: isDark,
                        colorScheme: colorScheme,
                      ),
                      if (recentUpdates.isNotEmpty) ...[
                        SizedBox(height: context.dp(14)),
                        _buildSectionHeader(context, 'RECENT UPDATES', isDark),
                        SizedBox(height: context.dp(4)),
                        ...recentUpdates.map((group) {
                          final idx = combinedOrdered.indexOf(group);
                          return _buildContactStatusTile(
                            context,
                            statuses: group,
                            allGrouped: combinedOrdered,
                            userIndex: idx,
                            isViewed: false,
                            isDark: isDark,
                            colorScheme: colorScheme,
                          );
                        }),
                      ],
                      if (viewedUpdates.isNotEmpty) ...[
                        SizedBox(height: context.dp(14)),
                        _buildSectionHeader(context, 'VIEWED UPDATES', isDark),
                        SizedBox(height: context.dp(4)),
                        ...viewedUpdates.map((group) {
                          final idx = combinedOrdered.indexOf(group);
                          return _buildContactStatusTile(
                            context,
                            statuses: group,
                            allGrouped: combinedOrdered,
                            userIndex: idx,
                            isViewed: true,
                            isDark: isDark,
                            colorScheme: colorScheme,
                          );
                        }),
                      ],
                      if (recentUpdates.isEmpty && viewedUpdates.isEmpty) ...[
                        SizedBox(height: context.dp(44)),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedUserStory,
                                size: context.dp(44),
                                color: colorScheme.outline,
                              ),
                              SizedBox(height: context.dp(10)),
                              Text(
                                'No status updates yet',
                                style: TextStyle(
                                  fontSize: context.sp(15),
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted(isDark),
                                ),
                              ),
                              SizedBox(height: context.dp(4)),
                              Text(
                                'Tap My Status above to share a photo, video, or note.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: context.sp(12.5),
                                  color: AppColors.textMuted(
                                    isDark,
                                  ).withValues(alpha: 0.75),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String label, bool isDark) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(8),
        vertical: context.dp(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: AppColors.textMuted(isDark),
        ),
      ),
    );
  }

  Widget _buildMyStatusTile(
    BuildContext context, {
    required List<Status> myStatuses,
    required String profilePic,
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
    final hasMyStatus = myStatuses.isNotEmpty;
    final hasPic = profilePic.isNotEmpty;

    return RepaintBoundary(
      child: Material(
        color: AppColors.surfaceCard(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(18)),
          side: BorderSide(color: AppColors.dividerColor(isDark)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: EdgeInsets.symmetric(
            horizontal: context.dp(12),
            vertical: context.dp(4),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(18)),
          ),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => hasMyStatus
                    ? StatusViewScreen(statuses: myStatuses)
                    : const CreateStatusScreen(),
              ),
            );
          },
          leading: Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: hasMyStatus
                        ? colorScheme.primary
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: CircleAvatar(
                  radius: context.dp(23),
                  backgroundColor: AppColors.elevatedSurface(isDark),
                  backgroundImage: hasPic
                      ? (profilePic.startsWith('http')
                            ? ResizeImage(
                                CachedNetworkImageProvider(profilePic),
                                width: 160,
                                height: 160,
                              )
                            : AssetImage(profilePic) as ImageProvider)
                      : null,
                  onBackgroundImageError: hasPic ? (_, _) {} : null,
                  child: !hasPic
                      ? Icon(
                          Icons.person,
                          color: AppColors.textMuted(isDark),
                          size: context.dp(22),
                        )
                      : null,
                ),
              ),
              if (!hasMyStatus)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.surfaceCard(isDark),
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      Icons.add,
                      size: context.dp(13),
                      color: colorScheme.onPrimary,
                    ),
                  ),
                ),
            ],
          ),
          title: Text(
            'My Status',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.sp(15.5),
              fontWeight: FontWeight.w700,
              color: AppColors.textMain(isDark),
            ),
          ),
          subtitle: Text(
            hasMyStatus
                ? '${myStatuses.length} update${myStatuses.length > 1 ? 's' : ''} • ${_formatStatusTime(myStatuses.last.createdAt)}'
                : 'Tap to add status update',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.sp(12.5),
              color: AppColors.textMuted(isDark),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContactStatusTile(
    BuildContext context, {
    required List<Status> statuses,
    required List<List<Status>> allGrouped,
    required int userIndex,
    required bool isViewed,
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
    final latestStatus = statuses.last;
    final hasPic = latestStatus.profilePic.isNotEmpty;
    final ringColor = isViewed
        ? AppColors.dividerColor(isDark)
        : colorScheme.primary;

    return RepaintBoundary(
      child: ListTile(
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(10),
          vertical: context.dp(3),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(14)),
        ),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => StatusViewScreen(
                groupedStatusesList: allGrouped,
                initialUserIndex: userIndex,
              ),
            ),
          );
        },
        leading: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ringColor, width: 2),
          ),
          child: CircleAvatar(
            radius: context.dp(22),
            backgroundColor: AppColors.elevatedSurface(isDark),
            backgroundImage: hasPic
                ? (latestStatus.profilePic.startsWith('http')
                      ? ResizeImage(
                          CachedNetworkImageProvider(latestStatus.profilePic),
                          width: 160,
                          height: 160,
                        )
                      : AssetImage(latestStatus.profilePic) as ImageProvider)
                : null,
            onBackgroundImageError: hasPic ? (_, _) {} : null,
            child: !hasPic
                ? Icon(
                    Icons.person,
                    color: AppColors.textMuted(isDark),
                    size: context.dp(20),
                  )
                : null,
          ),
        ),
        title: Text(
          latestStatus.username,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: context.sp(15),
            fontWeight: FontWeight.w600,
            color: AppColors.textMain(isDark),
          ),
        ),
        subtitle: Text(
          _formatStatusTime(latestStatus.createdAt),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: context.sp(12.5),
            color: AppColors.textMuted(isDark),
          ),
        ),
      ),
    );
  }
}
