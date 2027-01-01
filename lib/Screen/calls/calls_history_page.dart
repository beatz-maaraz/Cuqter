import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/widgets/full_screen_profile_pic_page.dart';
import 'package:cuqter/Screen/calls/call_screen.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/services/message_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

class GroupedCallLog {
  final String peerId;
  final List<QueryDocumentSnapshot> docs;

  GroupedCallLog({required this.peerId, required this.docs});

  QueryDocumentSnapshot get latestDoc => docs.first;

  int get count => docs.length;

  bool get hasMissedCall => docs.any((doc) {
    final status =
        (doc.data() as Map<String, dynamic>)['status']?.toString() ?? '';
    return status == 'missed' || status == 'declined';
  });
}

class CallsHistoryPage extends StatefulWidget {
  final bool isActive;
  const CallsHistoryPage({super.key, required this.isActive});

  @override
  State<CallsHistoryPage> createState() => _CallsHistoryPageState();
}

class _CallsHistoryPageState extends State<CallsHistoryPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final MessageService _messageService = MessageService();

  String _activeFilter = 'All'; // 'All' or 'Missed'
  bool _isSelectionMode = false;
  bool _isProgrammaticPageChange = false;
  final Set<String> _selectedDocIds = {};
  late PageController _pageController;
  late final Stream<QuerySnapshot> _usersStream;
  Stream<QuerySnapshot>? _callHistoryStream;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    _usersStream = _firestore.collection('users').snapshots();
    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      _callHistoryStream = _firestore
          .collection('users')
          .doc(uid)
          .collection('call_history')
          .orderBy('timestamp', descending: true)
          .limit(150)
          .snapshots();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _formatTimestamp(Timestamp? timestamp) {
    if (timestamp == null) return '';
    DateTime date = timestamp.toDate();
    DateTime now = DateTime.now();

    String timeStr = TimeOfDay.fromDateTime(date).format(context);

    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return timeStr;
    }
    return '${DateFormat('MMM d').format(date)}, $timeStr';
  }

  void _startNewCall(
    BuildContext context,
    String peerId,
    String peerName,
    bool isVideo,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CallScreen(
          isVideoCall: isVideo,
          receiverName: peerName,
          receiverId: peerId,
          onRoomCreated: (roomId) async {
            String chatId = peerId.compareTo(_auth.currentUser!.uid) > 0
                ? '${peerId}_${_auth.currentUser!.uid}'
                : '${_auth.currentUser!.uid}_$peerId';

            await _messageService.sendMessage(
              chatId: chatId,
              senderId: _auth.currentUser!.uid,
              receiverId: peerId,
              text: roomId,
              type: isVideo ? 'video_call' : 'voice_call',
            );

            await _messageService.logCall(
              currentUserId: _auth.currentUser!.uid,
              peerId: peerId,
              type: isVideo ? 'video' : 'voice',
              status: 'outgoing',
              roomId: roomId,
            );

            await _messageService.logCall(
              currentUserId: peerId,
              peerId: _auth.currentUser!.uid,
              type: isVideo ? 'video' : 'voice',
              status: 'incoming',
              roomId: roomId,
            );
          },
        ),
      ),
    );
  }

  Future<void> _deleteSelectedLogs() async {
    if (_selectedDocIds.isEmpty) return;
    try {
      final batch = _firestore.batch();
      for (var id in _selectedDocIds) {
        final ref = _firestore
            .collection('users')
            .doc(_auth.currentUser!.uid)
            .collection('call_history')
            .doc(id);
        batch.delete(ref);
      }
      await batch.commit();

      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Deleted ${_selectedDocIds.length} call log(s)',
        type: SnackBarType.info,
      );

      setState(() {
        _selectedDocIds.clear();
        _isSelectionMode = false;
      });
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Error deleting logs: $e',
        type: SnackBarType.error,
      );
    }
  }

  void _showClearAllConfirmDialog() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogCtx) => Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(20)),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        backgroundColor: AppColors.modalSurface(isDark),
        child: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(context.dp(20)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(context.dp(12)),
                  decoration: BoxDecoration(
                    color: colorScheme.error.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedDelete02,
                    color: colorScheme.error,
                    size: context.dp(26),
                  ),
                ),
                SizedBox(height: context.dp(14)),
                Text(
                  'Clear Call History?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(18),
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMain(isDark),
                  ),
                ),
                SizedBox(height: context.dp(8)),
                Text(
                  'Are you sure you want to delete all call logs? This action cannot be undone.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(13.5),
                    color: AppColors.textMuted(isDark),
                  ),
                ),
                SizedBox(height: context.dp(20)),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                            vertical: context.dp(10),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(context.dp(14)),
                          ),
                          side: BorderSide(color: colorScheme.outlineVariant),
                        ),
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: Text(
                          'Cancel',
                          style: TextStyle(color: colorScheme.onSurface),
                        ),
                      ),
                    ),
                    SizedBox(width: context.dp(10)),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colorScheme.error,
                          foregroundColor: colorScheme.onError,
                          padding: EdgeInsets.symmetric(
                            vertical: context.dp(10),
                          ),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(context.dp(14)),
                          ),
                        ),
                        onPressed: () async {
                          Navigator.pop(dialogCtx);
                          await _clearAllHistory();
                        },
                        child: const Text(
                          'Clear All',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _clearAllHistory() async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(_auth.currentUser!.uid)
          .collection('call_history')
          .get();

      final batch = _firestore.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Call history cleared',
        type: SnackBarType.info,
      );
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Error clearing history: $e',
        type: SnackBarType.error,
      );
    }
  }

  void _showCallDetailsModal(
    BuildContext context,
    GroupedCallLog groupedLog,
    String peerName,
    String profilePic,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierColor: AppColors.modalScrim(isDark),
      backgroundColor: AppColors.modalSurface(isDark),
      constraints: const BoxConstraints(maxWidth: 600),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
      ),
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.85,
          builder: (_, scrollController) {
            return Column(
              children: [
                SizedBox(height: context.dp(10)),
                Container(
                  width: context.dp(36),
                  height: context.dp(4),
                  decoration: BoxDecoration(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(height: context.dp(10)),
                GestureDetector(
                  onTap: () {
                    if (profilePic.isNotEmpty) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => FullScreenProfilePicPage(
                            imageUrl: profilePic,
                            heroTag: 'modal_profile_${groupedLog.peerId}',
                          ),
                        ),
                      );
                    }
                  },
                  child: Hero(
                    tag: 'modal_profile_${groupedLog.peerId}',
                    child: CircleAvatar(
                      radius: context.dp(30),
                      backgroundColor: colorScheme.primaryContainer,
                      backgroundImage:
                          profilePic.isNotEmpty && profilePic.startsWith('http')
                          ? ResizeImage(
                              CachedNetworkImageProvider(profilePic),
                              width: 160,
                              height: 160,
                            )
                          : null,
                      onBackgroundImageError:
                          profilePic.isNotEmpty && profilePic.startsWith('http')
                          ? (_, _) {}
                          : null,
                      child: profilePic.isEmpty
                          ? Icon(
                              Icons.person,
                              size: context.dp(26),
                              color: colorScheme.onPrimaryContainer,
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: context.dp(16)),
                  child: Text(
                    peerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(19),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${groupedLog.count} call log${groupedLog.count > 1 ? 's' : ''}',
                  style: TextStyle(
                    fontSize: context.sp(13),
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: context.dp(16)),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: context.dp(10),
                    runSpacing: context.dp(8),
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colorScheme.primaryContainer,
                          foregroundColor: colorScheme.onPrimaryContainer,
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(16),
                            vertical: context.dp(10),
                          ),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _startNewCall(
                            context,
                            groupedLog.peerId,
                            peerName,
                            false,
                          );
                        },
                        icon: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedCall02,
                          color: colorScheme.onPrimaryContainer,
                          size: context.dp(17),
                        ),
                        label: Text(
                          'Voice Call',
                          style: TextStyle(
                            fontSize: context.sp(13.5),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(16),
                            vertical: context.dp(10),
                          ),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _startNewCall(
                            context,
                            groupedLog.peerId,
                            peerName,
                            true,
                          );
                        },
                        icon: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedVideo01,
                          color: colorScheme.onPrimary,
                          size: context.dp(17),
                        ),
                        label: Text(
                          'Video Call',
                          style: TextStyle(
                            fontSize: context.sp(13.5),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
                Expanded(
                  child: SafeArea(
                    top: false,
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: groupedLog.docs.length,
                      itemBuilder: (context, idx) {
                        final doc = groupedLog.docs[idx];
                        final data = doc.data() as Map<String, dynamic>;
                        final type = data['type'] ?? 'voice';
                        final status = data['status'] ?? 'incoming';
                        final timestamp = data['timestamp'] as Timestamp?;

                        final isVideo = type == 'video';
                        final isOutgoing = status == 'outgoing';
                        final isMissed =
                            status == 'missed' || status == 'declined';

                        IconData iconData;
                        Color iconColor;
                        String statusLabel;

                        if (isMissed) {
                          iconData = Icons.call_missed;
                          iconColor = Colors.red;
                          statusLabel = isVideo
                              ? 'Missed Video Call'
                              : 'Missed Voice Call';
                        } else if (isOutgoing) {
                          iconData = Icons.call_made;
                          iconColor = Colors.green;
                          statusLabel = isVideo
                              ? 'Outgoing Video Call'
                              : 'Outgoing Voice Call';
                        } else {
                          iconData = Icons.call_received;
                          iconColor = colorScheme.onSurfaceVariant;
                          statusLabel = isVideo
                              ? 'Incoming Video Call'
                              : 'Incoming Voice Call';
                        }

                        return ListTile(
                          dense: true,
                          visualDensity: const VisualDensity(vertical: -2),
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: context.dp(14),
                            vertical: context.dp(2),
                          ),
                          leading: CircleAvatar(
                            radius: context.dp(18),
                            backgroundColor: iconColor.withValues(alpha: 0.12),
                            child: Icon(
                              iconData,
                              color: iconColor,
                              size: context.dp(18),
                            ),
                          ),
                          title: Text(
                            statusLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(14),
                              fontWeight: FontWeight.w600,
                              color: isMissed
                                  ? Colors.red
                                  : colorScheme.onSurface,
                            ),
                          ),
                          subtitle: Text(
                            _formatTimestamp(timestamp),
                            style: TextStyle(
                              fontSize: context.sp(12),
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          trailing: IconButton(
                            icon: const huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedDelete02,
                              color: Colors.grey,
                              size: 18,
                            ),
                            onPressed: () async {
                              await _firestore
                                  .collection('users')
                                  .doc(_auth.currentUser!.uid)
                                  .collection('call_history')
                                  .doc(doc.id)
                                  .delete();
                              if (context.mounted) {
                                Navigator.pop(sheetContext);
                              }
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildFilterPills() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pillTrackColor = colorScheme.surfaceContainerHighest.withValues(
      alpha: isDark ? 0.85 : 0.7,
    );

    return Container(
      width: context.dp(126),
      height: context.dp(32),
      padding: EdgeInsets.all(context.dp(3)),
      decoration: BoxDecoration(
        color: pillTrackColor,
        borderRadius: BorderRadius.circular(context.dp(16)),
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
                  ? (_pageController.page ??
                        (_activeFilter == 'All' ? 0.0 : 1.0))
                  : (_activeFilter == 'All' ? 0.0 : 1.0);
              final double alignX = (-1.0 + page * 2.0).clamp(-1.0, 1.0);
              return Align(alignment: Alignment(alignX, 0), child: child);
            },
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(context.dp(13)),
                ),
              ),
            ),
          ),
          Row(
            children: [
              _buildFilterPillTab('All', _activeFilter == 'All', colorScheme),
              _buildFilterPillTab(
                'Missed',
                _activeFilter == 'Missed',
                colorScheme,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPillTab(
    String label,
    bool isSelected,
    ColorScheme colorScheme,
  ) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _setFilter(label),
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            style: TextStyle(
              color: isSelected
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
              fontSize: context.sp(11.5),
              height: 1.15,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: context.clampedTextScaler(maxScale: 1.1),
            ),
          ),
        ),
      ),
    );
  }

  void _setFilter(String label) {
    if (_activeFilter == label) return;
    HapticFeedback.selectionClick();
    final page = label == 'All' ? 0 : 1;
    setState(() {
      _activeFilter = label;
      _isProgrammaticPageChange = true;
    });
    if (_pageController.hasClients) {
      _pageController
          .animateToPage(
            page,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted) {
              _isProgrammaticPageChange = false;
            }
          });
    } else {
      _isProgrammaticPageChange = false;
    }
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    List<String> allCurrentDocIds,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_isSelectionMode) {
      final bool allSelected =
          allCurrentDocIds.isNotEmpty &&
          allCurrentDocIds.every((id) => _selectedDocIds.contains(id));

      return AppBar(
        backgroundColor: colorScheme.surface,
        surfaceTintColor: colorScheme.surface,
        elevation: 0,
        leading: IconButton(
          icon: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedCancel01,
            color: colorScheme.onSurface,
            size: 22,
          ),
          onPressed: () {
            setState(() {
              _isSelectionMode = false;
              _selectedDocIds.clear();
            });
          },
        ),
        title: Text(
          '${_selectedDocIds.length} selected',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: huge.HugeIcon(
              icon: allSelected
                  ? huge.HugeIcons.strokeRoundedCancel01
                  : huge.HugeIcons.strokeRoundedTick01,
              color: colorScheme.onSurface,
              size: 22,
            ),
            tooltip: allSelected ? 'Deselect All' : 'Select All',
            onPressed: () {
              setState(() {
                if (allSelected) {
                  _selectedDocIds.clear();
                  _isSelectionMode = false;
                } else {
                  _selectedDocIds.addAll(allCurrentDocIds);
                }
              });
            },
          ),
          if (_selectedDocIds.isNotEmpty)
            IconButton(
              icon: const huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedDelete02,
                color: Colors.red,
                size: 22,
              ),
              onPressed: _deleteSelectedLogs,
            ),
        ],
      );
    }

    return AppBar(
      backgroundColor: colorScheme.surface,
      surfaceTintColor: colorScheme.surface,
      elevation: 0,
      title: Row(
        children: [
          Expanded(
            child: Text(
              'Call History',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: context.sp(19),
              ),
            ),
          ),
          SizedBox(width: context.dp(8)),
          _buildFilterPills(),
        ],
      ),
      actions: [
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert, color: colorScheme.onSurface),
          color: AppColors.modalSurface(
            Theme.of(context).brightness == Brightness.dark,
          ),
          elevation: 12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: AppColors.modalBorder(
                Theme.of(context).brightness == Brightness.dark,
              ),
              width: 1.2,
            ),
          ),
          onSelected: (value) {
            if (value == 'select') {
              setState(() {
                _isSelectionMode = true;
                _selectedDocIds.clear();
              });
            } else if (value == 'clear_all') {
              _showClearAllConfirmDialog();
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'select',
              child: Row(
                children: [
                  huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedTick01,
                    color: colorScheme.onSurface,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  const Text('Select Calls'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'clear_all',
              child: Row(
                children: [
                  huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedDelete02,
                    color: Colors.red,
                    size: 20,
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Clear All History',
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = Theme.of(context).colorScheme;

    return StreamBuilder<QuerySnapshot>(
      stream: _usersStream,
      builder: (context, usersSnapshot) {
        final userMap = <String, Map<String, dynamic>>{};
        if (usersSnapshot.hasData) {
          for (var doc in usersSnapshot.data!.docs) {
            userMap[doc.id] = doc.data() as Map<String, dynamic>;
          }
        }

        return StreamBuilder<QuerySnapshot>(
          stream: _callHistoryStream ?? const Stream.empty(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return Scaffold(
                backgroundColor: colorScheme.surface,
                appBar: _buildAppBar(context, const []),
                body: const Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Scaffold(
                backgroundColor: colorScheme.surface,
                appBar: _buildAppBar(context, const []),
                body: const Center(child: Text('Error loading call history')),
              );
            }

            final docs = snapshot.data?.docs ?? [];

            // Wait, to keep Select All working, we pass the current active filter's docs to AppBar:
            var filteredDocs = docs;
            if (_activeFilter == 'Missed') {
              filteredDocs = docs.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                final status = data['status']?.toString() ?? '';
                return status == 'missed' || status == 'declined';
              }).toList();
            }
            final allFilteredDocIdsForAppBar = filteredDocs
                .map((d) => d.id)
                .toList();

            return Scaffold(
              backgroundColor: colorScheme.surface,
              appBar: _buildAppBar(context, allFilteredDocIdsForAppBar),
              body: Column(
                children: [
                  _buildTopFavoritesAndDialerBar(context, userMap, colorScheme),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      allowImplicitScrolling: false,
                      physics: kIsWeb
                          ? const NeverScrollableScrollPhysics()
                          : const BouncingScrollPhysics(),
                      onPageChanged: (index) {
                        final newFilter = index == 0 ? 'All' : 'Missed';
                        if (_isProgrammaticPageChange) {
                          if (_activeFilter == newFilter) {
                            _isProgrammaticPageChange = false;
                          }
                          return;
                        }
                        if (_activeFilter != newFilter) {
                          setState(() {
                            _activeFilter = newFilter;
                          });
                        }
                      },
                      children: [
                        RepaintBoundary(
                          child: _buildCallList(
                            docs,
                            'All',
                            userMap,
                            colorScheme,
                          ),
                        ),
                        RepaintBoundary(
                          child: _buildCallList(
                            docs,
                            'Missed',
                            userMap,
                            colorScheme,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTopFavoritesAndDialerBar(
    BuildContext context,
    Map<String, Map<String, dynamic>> userMap,
    ColorScheme colorScheme,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final divider = AppColors.dividerColor(isDark);
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.dp(14),
        context.dp(6),
        context.dp(14),
        context.dp(8),
      ),
      child: Row(
        children: [
          // Favorites pill button
          Expanded(
            child: Material(
              color: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(20)),
                side: BorderSide(color: divider),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: currentUid == null
                    ? null
                    : () => _showFavoritesSheet(context, currentUid, userMap),
                child: SizedBox(
                  height: context.dp(40),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.star_rounded, size: context.dp(17), color: fg),
                      SizedBox(width: context.dp(6)),
                      Text(
                        'Favorites',
                        style: TextStyle(
                          color: fg,
                          fontSize: context.sp(13),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: context.dp(10)),
          // Dialer pill button
          Expanded(
            child: Material(
              color: fg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(20)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _showDialerSheet(context, userMap),
                child: SizedBox(
                  height: context.dp(40),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.dialpad_rounded,
                        size: context.dp(17),
                        color: isDark
                            ? AppColors.darkBackground
                            : AppColors.lightBackground,
                      ),
                      SizedBox(width: context.dp(6)),
                      Text(
                        'Dialer',
                        style: TextStyle(
                          color: isDark
                              ? AppColors.darkBackground
                              : AppColors.lightBackground,
                          fontSize: context.sp(13),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFavoritesSheet(
    BuildContext context,
    String currentUid,
    Map<String, Map<String, dynamic>> userMap,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final divider = AppColors.dividerColor(isDark);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.modalSurface(isDark),
      barrierColor: AppColors.modalScrim(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(24)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.dp(16),
            context.dp(12),
            context.dp(16),
            context.dp(20),
          ),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(currentUid)
                .snapshots(),
            builder: (context, snap) {
              final rawFavs =
                  snap.data?.data()?['favorite_contacts'] as List<dynamic>? ??
                  const [];
              final favIds = rawFavs
                  .map((e) => e.toString())
                  .where((id) => id.isNotEmpty)
                  .toList();

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: context.dp(38),
                    height: context.dp(4),
                    decoration: BoxDecoration(
                      color: divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  SizedBox(height: context.dp(14)),
                  Row(
                    children: [
                      Icon(Icons.star_rounded, size: 19, color: fg),
                      SizedBox(width: context.dp(8)),
                      Text(
                        'Favorite Contacts',
                        style: TextStyle(
                          color: fg,
                          fontSize: context.sp(16),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: context.dp(12)),
                  if (favIds.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: context.dp(24)),
                      child: Text(
                        'No favorites yet. Star a friend from their profile.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: muted,
                          fontSize: context.sp(13),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: favIds.length,
                        separatorBuilder: (_, _) =>
                            SizedBox(height: context.dp(6)),
                        itemBuilder: (_, idx) {
                          final favId = favIds[idx];
                          final favData = userMap[favId];
                          final favName =
                              (favData?['name'] ??
                                      favData?['username'] ??
                                      'Friend')
                                  .toString();
                          final favPic = (favData?['profilepic'] ?? '')
                              .toString()
                              .trim();
                          final initials = favName.trim().isNotEmpty
                              ? favName.trim()[0].toUpperCase()
                              : 'F';
                          return Material(
                            color: cardBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(14),
                              ),
                              side: BorderSide(color: divider),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: context.dp(19),
                                backgroundColor: AppColors.elevatedSurface(
                                  isDark,
                                ),
                                backgroundImage:
                                    favPic.isNotEmpty &&
                                        favPic.startsWith('http')
                                    ? ResizeImage(
                                        CachedNetworkImageProvider(favPic),
                                        width: 128,
                                        height: 128,
                                      )
                                    : null,
                                onBackgroundImageError:
                                    favPic.isNotEmpty &&
                                        favPic.startsWith('http')
                                    ? (_, _) {}
                                    : null,
                                child: favPic.isEmpty
                                    ? Text(
                                        initials,
                                        style: TextStyle(
                                          color: fg,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      )
                                    : null,
                              ),
                              title: Text(
                                favName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: fg,
                                  fontSize: context.sp(14),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: huge.HugeIcon(
                                      icon: huge.HugeIcons.strokeRoundedCall02,
                                      color: fg,
                                      size: context.dp(19),
                                    ),
                                    onPressed: () {
                                      Navigator.of(sheetCtx).pop();
                                      _startNewCall(
                                        context,
                                        favId,
                                        favName,
                                        false,
                                      );
                                    },
                                  ),
                                  IconButton(
                                    icon: huge.HugeIcon(
                                      icon: huge.HugeIcons.strokeRoundedVideo01,
                                      color: fg,
                                      size: context.dp(19),
                                    ),
                                    onPressed: () {
                                      Navigator.of(sheetCtx).pop();
                                      _startNewCall(
                                        context,
                                        favId,
                                        favName,
                                        true,
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _showDialerSheet(
    BuildContext context,
    Map<String, Map<String, dynamic>> userMap,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final divider = AppColors.dividerColor(isDark);

    String dialed = '';
    const keys = [
      ('1', ''),
      ('2', 'ABC'),
      ('3', 'DEF'),
      ('4', 'GHI'),
      ('5', 'JKL'),
      ('6', 'MNO'),
      ('7', 'PQRS'),
      ('8', 'TUV'),
      ('9', 'WXYZ'),
      ('*', ''),
      ('0', '+'),
      ('#', ''),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.modalSurface(isDark),
      barrierColor: AppColors.modalScrim(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(28)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          MapEntry<String, Map<String, dynamic>>? matched;
          final currentUid = _auth.currentUser?.uid;
          if (dialed.isNotEmpty) {
            final query = dialed.toLowerCase().trim();
            final queryDigits = query.replaceAll(RegExp(r'\D'), '');
            for (final entry in userMap.entries) {
              if (entry.key == currentUid) continue;
              final data = entry.value;
              final rawVirtual = (data['virtualPhoneNumber'] ?? '').toString();
              final virtualDigits = rawVirtual.replaceAll(RegExp(r'\D'), '');
              final rawPhone = (data['phone'] ?? data['phoneNumber'] ?? '')
                  .toString();
              final phoneDigits = rawPhone.replaceAll(RegExp(r'\D'), '');
              final name = (data['name'] ?? '').toString().toLowerCase();
              final username = (data['username'] ?? '')
                  .toString()
                  .toLowerCase();

              final matchesVirtual =
                  queryDigits.isNotEmpty &&
                  virtualDigits.isNotEmpty &&
                  virtualDigits.contains(queryDigits);
              final matchesPhone =
                  queryDigits.isNotEmpty &&
                  phoneDigits.isNotEmpty &&
                  phoneDigits.contains(queryDigits);
              final matchesText =
                  name.contains(query) || username.contains(query);

              if (matchesVirtual || matchesPhone || matchesText) {
                matched = entry;
                break;
              }
            }
          }

          void triggerCall(bool isVideo) {
            if (matched == null) {
              showCustomSnackBar(
                context,
                dialed.isEmpty
                    ? 'Enter a Cuqter number to call.'
                    : 'No user found for that number.',
                type: SnackBarType.info,
              );
              return;
            }
            final peerId = matched.key;
            final peerName =
                (matched.value['name'] ?? matched.value['username'] ?? 'User')
                    .toString();
            Navigator.of(sheetCtx).pop();
            _startNewCall(context, peerId, peerName, isVideo);
          }

          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                context.dp(22),
                context.dp(10),
                context.dp(22),
                context.dp(22),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: context.dp(38),
                    height: context.dp(4),
                    decoration: BoxDecoration(
                      color: divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  SizedBox(height: context.dp(14)),
                  // Live matched contact preview card
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: matched != null
                        ? Padding(
                            padding: EdgeInsets.only(bottom: context.dp(12)),
                            child: Material(
                              color: cardBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  context.dp(16),
                                ),
                                side: BorderSide(color: divider),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () {
                                  final peerId = matched!.key;
                                  final peerName =
                                      (matched.value['name'] ??
                                              matched.value['username'] ??
                                              'User')
                                          .toString();
                                  final peerPic =
                                      (matched.value['profilepic'] ?? '')
                                          .toString()
                                          .trim();
                                  HapticFeedback.selectionClick();
                                  Navigator.of(sheetCtx).pop();
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ChatScreen(
                                        receiverId: peerId,
                                        receiverName: peerName,
                                        receiverProfilePic: peerPic.isNotEmpty
                                            ? peerPic
                                            : null,
                                      ),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.dp(12),
                                    vertical: context.dp(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Builder(
                                        builder: (_) {
                                          final mPic =
                                              (matched!.value['profilepic'] ??
                                                      '')
                                                  .toString()
                                                  .trim();
                                          final mName =
                                              (matched.value['name'] ??
                                                      matched
                                                          .value['username'] ??
                                                      'User')
                                                  .toString();
                                          return CircleAvatar(
                                            radius: context.dp(18),
                                            backgroundColor: elevatedBg,
                                            backgroundImage:
                                                mPic.isNotEmpty &&
                                                    mPic.startsWith('http')
                                                ? ResizeImage(
                                                    CachedNetworkImageProvider(
                                                      mPic,
                                                    ),
                                                    width: 128,
                                                    height: 128,
                                                  )
                                                : null,
                                            onBackgroundImageError:
                                                mPic.isNotEmpty &&
                                                    mPic.startsWith('http')
                                                ? (_, _) {}
                                                : null,
                                            child: mPic.isEmpty
                                                ? Text(
                                                    mName.trim().isNotEmpty
                                                        ? mName
                                                              .trim()[0]
                                                              .toUpperCase()
                                                        : 'U',
                                                    style: TextStyle(
                                                      color: fg,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  )
                                                : null,
                                          );
                                        },
                                      ),
                                      SizedBox(width: context.dp(10)),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              (matched.value['name'] ??
                                                      matched
                                                          .value['username'] ??
                                                      'Contact')
                                                  .toString(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: fg,
                                                fontSize: context.sp(14),
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Builder(
                                              builder: (_) {
                                                final vNum =
                                                    (matched!.value['virtualPhoneNumber'] ??
                                                            '')
                                                        .toString()
                                                        .trim();
                                                final showVNum =
                                                    matched
                                                        .value['showVirtualNumber'] ==
                                                    true;
                                                final uname =
                                                    (matched.value['username'] ??
                                                            '')
                                                        .toString()
                                                        .trim();
                                                final subtitle =
                                                    (vNum.isNotEmpty &&
                                                        showVNum)
                                                    ? vNum
                                                    : (uname.isNotEmpty
                                                          ? '@$uname'
                                                          : '');
                                                if (subtitle.isEmpty) {
                                                  return const SizedBox.shrink();
                                                }
                                                return Text(
                                                  subtitle,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: muted,
                                                    fontSize: context.sp(11.5),
                                                  ),
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                      huge.HugeIcon(
                                        icon: huge
                                            .HugeIcons
                                            .strokeRoundedArrowRight01,
                                        color: muted,
                                        size: context.dp(19),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  // Large tabular number readout + Clear button
                  Container(
                    width: double.infinity,
                    height: context.dp(50),
                    padding: EdgeInsets.symmetric(horizontal: context.dp(4)),
                    child: Row(
                      children: [
                        if (dialed.isNotEmpty) SizedBox(width: context.dp(36)),
                        Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                dialed.isEmpty ? 'Enter number' : dialed,
                                maxLines: 1,
                                style: TextStyle(
                                  color: dialed.isEmpty ? muted : fg,
                                  fontSize: context.sp(
                                    dialed.isEmpty ? 18 : 30,
                                  ),
                                  fontWeight: dialed.isEmpty
                                      ? FontWeight.w500
                                      : FontWeight.w800,
                                  letterSpacing: dialed.isEmpty ? 0 : 1.8,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (dialed.isNotEmpty)
                          Tooltip(
                            message: 'Clear',
                            child: Material(
                              color: cardBg,
                              shape: CircleBorder(
                                side: BorderSide(color: divider),
                              ),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  setSheetState(() => dialed = '');
                                },
                                child: SizedBox(
                                  width: context.dp(32),
                                  height: context.dp(32),
                                  child: Center(
                                    child: huge.HugeIcon(
                                      icon:
                                          huge.HugeIcons.strokeRoundedCancel01,
                                      color: muted,
                                      size: context.dp(16),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(height: context.dp(12)),
                  // Animated T9 Keypad grid
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: context.dp(10),
                      crossAxisSpacing: context.dp(14),
                      childAspectRatio: 1.48,
                    ),
                    itemCount: keys.length,
                    itemBuilder: (_, idx) {
                      final (digit, letters) = keys[idx];
                      return _DialerKeyButton(
                        digit: digit,
                        letters: letters,
                        cardBg: cardBg,
                        pressedBg: elevatedBg,
                        divider: divider,
                        fg: fg,
                        muted: muted,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setSheetState(() => dialed += digit);
                        },
                        onLongPress: digit == '0'
                            ? () {
                                HapticFeedback.mediumImpact();
                                setSheetState(() => dialed += '+');
                              }
                            : null,
                      );
                    },
                  ),
                  SizedBox(height: context.dp(18)),
                  // Bottom flagship action row: Video | Call | Backspace
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Material(
                        color: cardBg,
                        shape: CircleBorder(side: BorderSide(color: divider)),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => triggerCall(true),
                          child: SizedBox(
                            width: context.dp(50),
                            height: context.dp(50),
                            child: Center(
                              child: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedVideo01,
                                color: fg,
                                size: context.dp(22),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Material(
                        color: AppColors.onlineSuccess,
                        shape: const CircleBorder(),
                        elevation: 2,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => triggerCall(false),
                          child: SizedBox(
                            width: context.dp(64),
                            height: context.dp(64),
                            child: Center(
                              child: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedCall02,
                                color: Colors.white,
                                size: context.dp(27),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Material(
                        color: Colors.transparent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: dialed.isEmpty
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  setSheetState(() {
                                    dialed = dialed.substring(
                                      0,
                                      dialed.length - 1,
                                    );
                                  });
                                },
                          onLongPress: dialed.isEmpty
                              ? null
                              : () {
                                  HapticFeedback.mediumImpact();
                                  setSheetState(() => dialed = '');
                                },
                          child: SizedBox(
                            width: context.dp(50),
                            height: context.dp(50),
                            child: Center(
                              child: Icon(
                                Icons.backspace_outlined,
                                color: dialed.isEmpty ? divider : muted,
                                size: context.dp(22),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCallList(
    List<QueryDocumentSnapshot> docs,
    String filterType,
    Map<String, Map<String, dynamic>> userMap,
    ColorScheme colorScheme,
  ) {
    var filteredDocs = docs;
    if (filterType == 'Missed') {
      filteredDocs = docs.where((doc) {
        final data = doc.data() as Map<String, dynamic>;
        final status = data['status']?.toString() ?? '';
        return status == 'missed' || status == 'declined';
      }).toList();
    }

    if (filteredDocs.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.dp(24)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedCall02,
                size: context.dp(52),
                color: colorScheme.outline,
              ),
              SizedBox(height: context.dp(12)),
              Text(
                filterType == 'Missed'
                    ? 'No missed calls'
                    : 'No call history yet',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                  fontSize: context.sp(15),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final dateGroups = <String, List<GroupedCallLog>>{};

    for (var doc in filteredDocs) {
      final data = doc.data() as Map<String, dynamic>;
      final timestamp = data['timestamp'] as Timestamp?;
      final peerId = data['peerId'] ?? '';

      String dateLabel = 'Unknown';
      if (timestamp != null) {
        DateTime date = timestamp.toDate();
        DateTime now = DateTime.now();
        DateTime yesterday = now.subtract(const Duration(days: 1));
        if (date.year == now.year &&
            date.month == now.month &&
            date.day == now.day) {
          dateLabel = 'Today';
        } else if (date.year == yesterday.year &&
            date.month == yesterday.month &&
            date.day == yesterday.day) {
          dateLabel = 'Yesterday';
        } else {
          dateLabel = DateFormat('MMMM d, yyyy').format(date);
        }
      }

      if (!dateGroups.containsKey(dateLabel)) {
        dateGroups[dateLabel] = [];
      }

      final listForDate = dateGroups[dateLabel]!;
      if (listForDate.isNotEmpty && listForDate.last.peerId == peerId) {
        listForDate.last.docs.add(doc);
      } else {
        listForDate.add(GroupedCallLog(peerId: peerId, docs: [doc]));
      }
    }

    final listItems = [];
    for (var dateLabel in dateGroups.keys) {
      listItems.add(dateLabel);
      listItems.addAll(dateGroups[dateLabel]!);
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView.builder(
          key: ValueKey('list_$filterType'),
          scrollCacheExtent: const ScrollCacheExtent.pixels(300),
          physics: const ClampingScrollPhysics(
            parent: RangeMaintainingScrollPhysics(),
          ),
          padding: EdgeInsets.only(top: context.dp(4), bottom: context.dp(84)),
          itemCount: listItems.length,
          itemBuilder: (context, index) {
            final item = listItems[index];

            if (item is String) {
              return Padding(
                padding: EdgeInsets.only(
                  left: context.dp(16),
                  top: context.dp(10),
                  bottom: context.dp(4),
                  right: context.dp(16),
                ),
                child: Text(
                  item,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: context.sp(12),
                    color: colorScheme.primary,
                    letterSpacing: 0.4,
                  ),
                ),
              );
            }

            final groupedLog = item as GroupedCallLog;
            final latestData =
                groupedLog.latestDoc.data() as Map<String, dynamic>;
            final peerId = groupedLog.peerId;
            final latestStatus = latestData['status'] ?? 'incoming';
            final latestType = (latestData['type'] ?? 'voice')
                .toString()
                .toLowerCase();
            final isVideoCall = latestType.contains('video');
            final latestTimestamp = latestData['timestamp'] as Timestamp?;

            final allDocIds = groupedLog.docs.map((d) => d.id).toSet();
            final isGroupSelected = allDocIds.every(
              (id) => _selectedDocIds.contains(id),
            );

            final userData = userMap[peerId];
            final peerName = userData?['name'] ?? 'User';
            final profilePic = userData?['profilepic'] ?? '';
            final isOutgoing = latestStatus == 'outgoing';
            final isMissed =
                latestStatus == 'missed' || latestStatus == 'declined';

            IconData statusIcon;
            Color statusColor;
            if (isMissed) {
              statusIcon = Icons.call_missed;
              statusColor = Colors.red;
            } else if (isOutgoing) {
              statusIcon = Icons.call_made;
              statusColor = Colors.green;
            } else {
              statusIcon = Icons.call_received;
              statusColor = colorScheme.onSurfaceVariant;
            }

            return RepaintBoundary(
              child: Container(
                margin: EdgeInsets.symmetric(
                  horizontal: context.dp(8),
                  vertical: context.dp(1.5),
                ),
                decoration: BoxDecoration(
                  color: isGroupSelected
                      ? colorScheme.primaryContainer.withValues(alpha: 0.25)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(context.dp(14)),
                  border: Border.all(
                    color: isGroupSelected
                        ? colorScheme.primary
                        : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onSecondaryTap: () {
                    setState(() {
                      _isSelectionMode = true;
                      _selectedDocIds.addAll(allDocIds);
                    });
                  },
                  child: ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(10),
                      vertical: context.dp(1),
                    ),
                    onTap: () {
                      if (_isSelectionMode) {
                        setState(() {
                          if (isGroupSelected) {
                            _selectedDocIds.removeAll(allDocIds);
                            if (_selectedDocIds.isEmpty) {
                              _isSelectionMode = false;
                            }
                          } else {
                            _selectedDocIds.addAll(allDocIds);
                          }
                        });
                      } else {
                        _showCallDetailsModal(
                          context,
                          groupedLog,
                          peerName,
                          profilePic,
                        );
                      }
                    },
                    onLongPress: () {
                      setState(() {
                        _isSelectionMode = true;
                        _selectedDocIds.addAll(allDocIds);
                      });
                    },
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_isSelectionMode)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                if (isGroupSelected) {
                                  _selectedDocIds.removeAll(allDocIds);
                                  if (_selectedDocIds.isEmpty) {
                                    _isSelectionMode = false;
                                  }
                                } else {
                                  _selectedDocIds.addAll(allDocIds);
                                }
                              });
                            },
                            child: Container(
                              margin: EdgeInsets.only(right: context.dp(8)),
                              width: context.dp(20),
                              height: context.dp(20),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isGroupSelected
                                    ? colorScheme.primary
                                    : Colors.transparent,
                                border: Border.all(
                                  color: isGroupSelected
                                      ? colorScheme.primary
                                      : colorScheme.onSurface.withValues(
                                          alpha: 0.35,
                                        ),
                                  width: 2,
                                ),
                              ),
                              child: isGroupSelected
                                  ? Icon(
                                      Icons.check,
                                      size: context.dp(13),
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                        GestureDetector(
                          onTap: () {
                            if (profilePic.isNotEmpty) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      FullScreenProfilePicPage(
                                        imageUrl: profilePic,
                                        heroTag:
                                            'call_profile_pic_${peerId}_$index',
                                      ),
                                ),
                              );
                            }
                          },
                          child: CircleAvatar(
                            radius: context.dp(20),
                            backgroundColor: colorScheme.primaryContainer,
                            backgroundImage:
                                profilePic.isNotEmpty &&
                                    profilePic.startsWith('http')
                                ? ResizeImage(
                                    CachedNetworkImageProvider(profilePic),
                                    width: 160,
                                    height: 160,
                                  )
                                : null,
                            onBackgroundImageError:
                                profilePic.isNotEmpty &&
                                    profilePic.startsWith('http')
                                ? (_, _) {}
                                : null,
                            child: profilePic.isEmpty
                                ? Icon(
                                    Icons.person,
                                    size: context.dp(18),
                                    color: colorScheme.onPrimaryContainer,
                                  )
                                : null,
                          ),
                        ),
                      ],
                    ),
                    title: Text(
                      groupedLog.count > 1
                          ? '$peerName (${groupedLog.count})'
                          : peerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: context.sp(15),
                        color: isMissed ? Colors.red : colorScheme.onSurface,
                      ),
                    ),
                    subtitle: Row(
                      children: [
                        Icon(
                          statusIcon,
                          size: context.dp(14),
                          color: statusColor,
                        ),
                        SizedBox(width: context.dp(5)),
                        Expanded(
                          child: Text(
                            '${isVideoCall ? 'Video call' : 'Voice call'} · ${_formatTimestamp(latestTimestamp)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(12.5),
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    trailing: _isSelectionMode
                        ? null
                        : IconButton(
                            tooltip: isVideoCall ? 'Video call' : 'Voice call',
                            constraints: BoxConstraints(
                              minWidth: context.dp(38),
                              minHeight: context.dp(38),
                            ),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            icon: huge.HugeIcon(
                              icon: isVideoCall
                                  ? huge.HugeIcons.strokeRoundedVideo01
                                  : huge.HugeIcons.strokeRoundedCall02,
                              color: colorScheme.primary,
                              size: context.dp(20),
                            ),
                            onPressed: () {
                              _startNewCall(
                                context,
                                peerId,
                                peerName,
                                isVideoCall,
                              );
                            },
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DialerKeyButton extends StatefulWidget {
  final String digit;
  final String letters;
  final Color cardBg;
  final Color pressedBg;
  final Color divider;
  final Color fg;
  final Color muted;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _DialerKeyButton({
    required this.digit,
    required this.letters,
    required this.cardBg,
    required this.pressedBg,
    required this.divider,
    required this.fg,
    required this.muted,
    required this.onTap,
    this.onLongPress,
  });

  @override
  State<_DialerKeyButton> createState() => _DialerKeyButtonState();
}

class _DialerKeyButtonState extends State<_DialerKeyButton> {
  bool _isPressed = false;

  void _setPressed(bool pressed) {
    if (_isPressed != pressed) {
      setState(() => _isPressed = pressed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: GestureDetector(
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        child: AnimatedScale(
          scale: _isPressed ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: _isPressed ? widget.pressedBg : widget.cardBg,
              borderRadius: BorderRadius.circular(context.dp(20)),
              border: Border.all(
                color: _isPressed
                    ? widget.fg.withValues(alpha: 0.35)
                    : widget.divider,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.digit,
                      style: TextStyle(
                        color: widget.fg,
                        fontSize: context.sp(23),
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                      ),
                    ),
                    if (widget.letters.isNotEmpty) ...[
                      SizedBox(height: context.dp(2)),
                      Text(
                        widget.letters,
                        style: TextStyle(
                          color: widget.muted,
                          fontSize: context.sp(9.5),
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          height: 1.0,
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
}
