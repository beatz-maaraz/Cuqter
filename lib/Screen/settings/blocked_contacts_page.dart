import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';

class BlockedContactsPage extends StatefulWidget {
  const BlockedContactsPage({super.key});

  @override
  State<BlockedContactsPage> createState() => _BlockedContactsPageState();
}

class _BlockedContactsPageState extends State<BlockedContactsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> _unblockUser(String peerId, String peerName) async {
    final currentUserId = _auth.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      await _firestore
          .collection('users')
          .doc(currentUserId)
          .collection('blocked_users')
          .doc(peerId)
          .delete();

      if (mounted) {
        showCustomSnackBar(context, 'Unblocked $peerName');
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(context, 'Error unblocking user: $e', isError: true);
      }
    }
  }

  Future<void> _blockUser(String peerId, String peerName) async {
    final currentUserId = _auth.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      await _firestore
          .collection('users')
          .doc(currentUserId)
          .collection('blocked_users')
          .doc(peerId)
          .set({'peerId': peerId, 'blockedAt': FieldValue.serverTimestamp()});

      if (mounted) {
        showCustomSnackBar(context, 'Blocked $peerName');
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(context, 'Error blocking user: $e', isError: true);
      }
    }
  }

  void _showAddBlockModal(
    BuildContext context,
    Set<String> currentlyBlockedIds,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentUserId = _auth.currentUser?.uid;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      barrierColor: AppColors.modalScrim(isDark),
      backgroundColor: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (sheetContext) {
        return Center(
          widthFactor: 1,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.7,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              builder: (context, scrollController) {
                return Column(
                  children: [
                    SizedBox(height: context.dp(10)),
                    Container(
                      width: context.dp(36),
                      height: context.dp(4),
                      decoration: BoxDecoration(
                        color: colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    SizedBox(height: context.dp(12)),
                    Text(
                      'Block a Contact',
                      style: TextStyle(
                        fontSize: context.sp(17),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: context.dp(8)),
                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: _firestore.collection('users').snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          final docs = snapshot.data?.docs ?? [];
                          final eligibleUsers = docs.where((doc) {
                            final id = doc.id;
                            return id != currentUserId &&
                                !currentlyBlockedIds.contains(id);
                          }).toList();

                          if (eligibleUsers.isEmpty) {
                            return Center(
                              child: Text(
                                'No contacts available to block',
                                style: TextStyle(fontSize: context.sp(13)),
                              ),
                            );
                          }

                          return ListView.builder(
                            controller: scrollController,
                            itemCount: eligibleUsers.length,
                            itemBuilder: (context, index) {
                              final data =
                                  eligibleUsers[index].data()
                                      as Map<String, dynamic>;
                              final peerId = eligibleUsers[index].id;
                              final name = data['name'] ?? 'User';
                              final username = data['username'] ?? '';
                              final profilePic = data['profilepic'] ?? '';

                              return ListTile(
                                dense: true,
                                visualDensity: const VisualDensity(
                                  vertical: -1,
                                ),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: context.dp(14),
                                  vertical: context.dp(2),
                                ),
                                leading: CircleAvatar(
                                  radius: context.dp(18),
                                  backgroundColor: colorScheme.primaryContainer,
                                  backgroundImage:
                                      profilePic.isNotEmpty &&
                                          profilePic.startsWith('http')
                                      ? ResizeImage(
                                          CachedNetworkImageProvider(
                                            profilePic,
                                          ),
                                          width: 120,
                                          height: 120,
                                        )
                                      : null,
                                ),
                                title: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: context.sp(14),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(
                                  '@$username',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: context.sp(12),
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                trailing: TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: context.dp(10),
                                      vertical: context.dp(6),
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.pop(sheetContext);
                                    _blockUser(peerId, name);
                                  },
                                  child: Text(
                                    'Block',
                                    style: TextStyle(
                                      fontSize: context.sp(13),
                                      color: Colors.red,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentUserId = _auth.currentUser?.uid;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedArrowLeft01,
            color: colorScheme.onSurface,
            size: 24,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Blocked Contacts',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: currentUserId != null
            ? _firestore
                .collection('users')
                .doc(currentUserId)
                .collection('blocked_users')
                .snapshots()
            : null,
        builder: (context, blockedSnapshot) {
          if (blockedSnapshot.connectionState == ConnectionState.waiting &&
              !blockedSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final blockedDocs = blockedSnapshot.data?.docs ?? [];
          final blockedIds = blockedDocs.map((d) => d.id).toSet();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -1),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(14),
                      vertical: context.dp(2),
                    ),
                    leading: Container(
                      padding: EdgeInsets.all(context.dp(7)),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedUserAdd01,
                        color: colorScheme.primary,
                        size: context.dp(18),
                      ),
                    ),
                    title: Text(
                      'Block a Friend or Contact',
                      style: TextStyle(
                        fontSize: context.sp(14),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      'Prevent unwanted messages and calls',
                      style: TextStyle(fontSize: context.sp(12)),
                    ),
                    onTap: () => _showAddBlockModal(context, blockedIds),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: blockedDocs.isEmpty
                        ? Center(
                            child: Padding(
                              padding: EdgeInsets.all(context.dp(20)),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  huge.HugeIcon(
                                    icon:
                                        huge.HugeIcons.strokeRoundedUserBlock01,
                                    size: context.dp(50),
                                    color: colorScheme.outline,
                                  ),
                                  SizedBox(height: context.dp(12)),
                                  Text(
                                    'No blocked contacts',
                                    style: TextStyle(
                                      color: colorScheme.onSurface.withValues(
                                        alpha: 0.6,
                                      ),
                                      fontSize: context.sp(15),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(6)),
                                  Text(
                                    'Blocked contacts will not be able to call you\nor send you messages.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: colorScheme.onSurface.withValues(
                                        alpha: 0.4,
                                      ),
                                      fontSize: context.sp(12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : StreamBuilder<QuerySnapshot>(
                            stream: _firestore.collection('users').snapshots(),
                            builder: (context, usersSnapshot) {
                              final userMap = <String, Map<String, dynamic>>{};
                              if (usersSnapshot.hasData) {
                                for (var doc in usersSnapshot.data!.docs) {
                                  userMap[doc.id] =
                                      doc.data() as Map<String, dynamic>;
                                }
                              }

                              return ListView.builder(
                                itemCount: blockedDocs.length,
                                itemBuilder: (context, index) {
                                  final peerId = blockedDocs[index].id;
                                  final userData = userMap[peerId];
                                  final peerName =
                                      userData?['name'] ?? 'Blocked User';
                                  final username = userData?['username'] ?? '';
                                  final profilePic =
                                      userData?['profilepic'] ?? '';

                                  return ListTile(
                                    dense: true,
                                    visualDensity: const VisualDensity(
                                      vertical: -1,
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: context.dp(14),
                                      vertical: context.dp(2),
                                    ),
                                    leading: CircleAvatar(
                                      radius: context.dp(19),
                                      backgroundColor:
                                          colorScheme.primaryContainer,
                                      backgroundImage:
                                          profilePic.isNotEmpty &&
                                              profilePic.startsWith('http')
                                          ? ResizeImage(
                                              CachedNetworkImageProvider(
                                                profilePic,
                                              ),
                                              width: 160,
                                              height: 160,
                                            )
                                          : null,
                                    ),
                                    title: Text(
                                      peerName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: context.sp(14),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: Text(
                                      username.isNotEmpty
                                          ? '@$username'
                                          : 'Blocked',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: context.sp(12),
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    trailing: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            colorScheme.surfaceContainerHighest,
                                        foregroundColor: colorScheme.onSurface,
                                        elevation: 0,
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        padding: EdgeInsets.symmetric(
                                          horizontal: context.dp(12),
                                          vertical: context.dp(6),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            context.dp(12),
                                          ),
                                        ),
                                      ),
                                      onPressed: () =>
                                          _unblockUser(peerId, peerName),
                                      child: Text(
                                        'Unblock',
                                        textScaler: context.clampedTextScaler(
                                          maxScale: 1.15,
                                        ),
                                        style: TextStyle(
                                          fontSize: context.sp(12),
                                        ),
                                      ),
                                    ),
                                  );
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
      ),
    );
  }
}
