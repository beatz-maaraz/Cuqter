import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/Screen/status/create_status_screen.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

class ShareIntentScreen extends StatefulWidget {
  final List<SharedMediaFile> sharedFiles;

  const ShareIntentScreen({super.key, required this.sharedFiles});

  @override
  State<ShareIntentScreen> createState() => _ShareIntentScreenState();
}

class _ShareIntentScreenState extends State<ShareIntentScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _searchController = TextEditingController();

  late final Stream<QuerySnapshot> _usersStream;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _usersStream = _firestore.collection('users').snapshots();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _canShareToStatus {
    if (widget.sharedFiles.isEmpty) return false;
    final type = widget.sharedFiles.first.type;
    return type == SharedMediaType.image || type == SharedMediaType.video;
  }

  String _fileNameFromPath(String path) {
    final sep = path.contains('\\') ? '\\' : '/';
    final idx = path.lastIndexOf(sep);
    if (idx >= 0 && idx < path.length - 1) {
      return path.substring(idx + 1);
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final dividerColor = AppColors.dividerColor(isDark);
    final currentUserId = _auth.currentUser?.uid;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: context.dp(19),
            color: textMain,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Share to Cuqter',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
            color: textMain,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                if (widget.sharedFiles.isNotEmpty)
                  _buildSharedPreviewCard(
                    cardBg: cardBg,
                    textMain: textMain,
                    textMuted: textMuted,
                    dividerColor: dividerColor,
                    isDark: isDark,
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    context.dp(12),
                    context.dp(4),
                    context.dp(12),
                    context.dp(8),
                  ),
                  child: SizedBox(
                    height: context.dp(40),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) =>
                          setState(() => _searchQuery = value.trim().toLowerCase()),
                      style: TextStyle(
                        fontSize: context.sp(13),
                        color: textMain,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search friends...',
                        hintStyle: TextStyle(
                          fontSize: context.sp(13),
                          color: textMuted,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: context.dp(18),
                          color: textMuted,
                        ),
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: context.dp(16),
                                  color: textMuted,
                                ),
                              ),
                        filled: true,
                        fillColor: cardBg,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: context.dp(12),
                          vertical: context.dp(8),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(context.dp(14)),
                          borderSide: BorderSide(color: dividerColor),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(context.dp(14)),
                          borderSide: BorderSide(color: textMain),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(14),
                    vertical: context.dp(4),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'SEND TO FRIEND',
                      style: TextStyle(
                        fontSize: context.sp(11),
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.9,
                        color: textMuted,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: StreamBuilder<DocumentSnapshot>(
                    stream: currentUserId != null
                        ? _firestore
                              .collection('users')
                              .doc(currentUserId)
                              .snapshots()
                        : null,
                    builder: (context, userSnapshot) {
                      if (userSnapshot.connectionState ==
                          ConnectionState.waiting) {
                        return Center(
                          child: CircularProgressIndicator(color: textMain),
                        );
                      }

                      List<dynamic> myContacts = [];
                      if (userSnapshot.hasData &&
                          userSnapshot.data?.exists == true) {
                        final myData =
                            userSnapshot.data!.data() as Map<String, dynamic>?;
                        if (myData != null) {
                          myContacts =
                              myData['contacts'] as List<dynamic>? ?? [];
                        }
                      }

                      return StreamBuilder<QuerySnapshot>(
                        stream: _usersStream,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return Center(
                              child: CircularProgressIndicator(color: textMain),
                            );
                          }

                          if (snapshot.hasError) {
                            return Center(
                              child: Text(
                                'Unable to load friends',
                                style: TextStyle(
                                  fontSize: context.sp(13),
                                  color: textMuted,
                                ),
                              ),
                            );
                          }

                          if (!snapshot.hasData ||
                              snapshot.data!.docs.isEmpty) {
                            return _buildEmptyFriends(
                              textMain: textMain,
                              textMuted: textMuted,
                            );
                          }

                          final users = snapshot.data!.docs.where((doc) {
                            if (currentUserId == null) return false;
                            if (doc.id == currentUserId) return false;
                            if (!myContacts.contains(doc.id)) return false;
                            if (_searchQuery.isEmpty) return true;
                            final data = doc.data() as Map<String, dynamic>;
                            final name =
                                (data['name'] ?? '').toString().toLowerCase();
                            final username = (data['username'] ?? '')
                                .toString()
                                .toLowerCase();
                            return name.contains(_searchQuery) ||
                                username.contains(_searchQuery);
                          }).toList();

                          if (users.isEmpty) {
                            return _buildEmptyFriends(
                              textMain: textMain,
                              textMuted: textMuted,
                              isFiltered: _searchQuery.isNotEmpty,
                            );
                          }

                          return GridView.builder(
                            padding: EdgeInsets.fromLTRB(
                              context.dp(12),
                              context.dp(6),
                              context.dp(12),
                              context.dp(12),
                            ),
                            gridDelegate:
                                SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: context.dp(116),
                                  crossAxisSpacing: context.dp(8),
                                  mainAxisSpacing: context.dp(8),
                                  mainAxisExtent: context.dp(106),
                                ),
                            itemCount: users.length,
                            itemBuilder: (context, index) {
                              final userData =
                                  users[index].data() as Map<String, dynamic>;
                              final userName =
                                  (userData['name'] ?? 'Unknown User')
                                      .toString();
                              final profilePic =
                                  userData['profilepic']?.toString() ?? '';
                              final userId = users[index].id;

                              return Material(
                                color: cardBg,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    context.dp(14),
                                  ),
                                  side: BorderSide(color: dividerColor),
                                ),
                                child: InkWell(
                                  onTap: () {
                                    Navigator.pushReplacement(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => ChatScreen(
                                          receiverId: userId,
                                          receiverName: userName,
                                          receiverProfilePic: profilePic,
                                          receiverIsOnline:
                                              userData['isOnline'] as bool?,
                                          sharedMedia: widget.sharedFiles,
                                        ),
                                      ),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(
                                    context.dp(14),
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: context.dp(6),
                                      vertical: context.dp(8),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        CircleAvatar(
                                          radius: context.dp(24),
                                          backgroundColor:
                                              AppColors.elevatedSurface(isDark),
                                          backgroundImage:
                                              profilePic.isNotEmpty &&
                                                  profilePic.startsWith('http')
                                              ? ResizeImage(
                                                  CachedNetworkImageProvider(
                                                    profilePic,
                                                  ),
                                                  width: 140,
                                                  height: 140,
                                                )
                                              : null,
                                          child:
                                              !(profilePic.isNotEmpty &&
                                                  profilePic.startsWith('http'))
                                              ? Icon(
                                                  Icons.person,
                                                  size: context.dp(22),
                                                  color: textMuted,
                                                )
                                              : null,
                                        ),
                                        SizedBox(height: context.dp(6)),
                                        Text(
                                          userName,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: context.sp(12),
                                            fontWeight: FontWeight.w600,
                                            color: textMain,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
                if (_canShareToStatus)
                  _buildStatusFooter(
                    isDark: isDark,
                    textMain: textMain,
                    dividerColor: dividerColor,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSharedPreviewCard({
    required Color cardBg,
    required Color textMain,
    required Color textMuted,
    required Color dividerColor,
    required bool isDark,
  }) {
    final first = widget.sharedFiles.first;
    final count = widget.sharedFiles.length;
    final label = _fileNameFromPath(first.path);

    String typeLabel;
    List<List<dynamic>> icon;
    switch (first.type) {
      case SharedMediaType.image:
        typeLabel = count > 1 ? '$count photos selected' : 'Photo ready to share';
        icon = huge.HugeIcons.strokeRoundedImage01;
      case SharedMediaType.video:
        typeLabel = count > 1 ? '$count videos selected' : 'Video ready to share';
        icon = huge.HugeIcons.strokeRoundedVideo01;
      case SharedMediaType.text:
      case SharedMediaType.url:
        typeLabel = 'Text / Link ready to share';
        icon = huge.HugeIcons.strokeRoundedLink01;
      case SharedMediaType.file:
        typeLabel = count > 1 ? '$count files selected' : 'File ready to share';
        icon = huge.HugeIcons.strokeRoundedDocumentCode;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        context.dp(4),
        context.dp(12),
        context.dp(6),
      ),
      child: Container(
        padding: EdgeInsets.all(context.dp(10)),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(context.dp(14)),
          border: Border.all(color: dividerColor),
        ),
        child: Row(
          children: [
            if (!kIsWeb && first.type == SharedMediaType.image)
              ClipRRect(
                borderRadius: BorderRadius.circular(context.dp(10)),
                child: Image.file(
                  File(first.path),
                  width: context.dp(42),
                  height: context.dp(42),
                  fit: BoxFit.cover,
                  cacheWidth: 160,
                  errorBuilder: (_, _, _) => _previewIconBox(
                    icon: icon,
                    isDark: isDark,
                    textMain: textMain,
                  ),
                ),
              )
            else
              _previewIconBox(icon: icon, isDark: isDark, textMain: textMain),
            SizedBox(width: context.dp(10)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    typeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(13),
                      fontWeight: FontWeight.bold,
                      color: textMain,
                    ),
                  ),
                  SizedBox(height: context.dp(2)),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: context.sp(11), color: textMuted),
                  ),
                ],
              ),
            ),
            if (count > 1)
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(8),
                  vertical: context.dp(3),
                ),
                decoration: BoxDecoration(
                  color: AppColors.elevatedSurface(isDark),
                  borderRadius: BorderRadius.circular(context.dp(12)),
                ),
                child: Text(
                  '+${count - 1}',
                  style: TextStyle(
                    fontSize: context.sp(11),
                    fontWeight: FontWeight.bold,
                    color: textMain,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _previewIconBox({
    required List<List<dynamic>> icon,
    required bool isDark,
    required Color textMain,
  }) {
    return Container(
      width: context.dp(42),
      height: context.dp(42),
      decoration: BoxDecoration(
        color: AppColors.elevatedSurface(isDark),
        borderRadius: BorderRadius.circular(context.dp(10)),
      ),
      child: Center(
        child: huge.HugeIcon(
          icon: icon,
          color: textMain,
          size: context.dp(20),
        ),
      ),
    );
  }

  Widget _buildStatusFooter({
    required bool isDark,
    required Color textMain,
    required Color dividerColor,
  }) {
    final actionFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return Container(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        context.dp(8),
        context.dp(12),
        context.dp(12),
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: dividerColor)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: context.dp(44),
        child: ElevatedButton.icon(
          onPressed: () {
            final media = widget.sharedFiles.first;
            final path = media.path;
            final isVideo = media.type == SharedMediaType.video;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => CreateStatusScreen(
                  sharedMediaPath: path,
                  isSharedMediaVideo: isVideo,
                ),
              ),
            );
          },
          icon: Icon(Icons.add_circle_outline_rounded, size: context.dp(18)),
          label: Text(
            'Share to Status',
            style: TextStyle(
              fontSize: context.sp(14),
              fontWeight: FontWeight.bold,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: textMain,
            foregroundColor: actionFg,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyFriends({
    required Color textMain,
    required Color textMuted,
    bool isFiltered = false,
  }) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.dp(24)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedUserGroup,
              size: context.dp(32),
              color: textMuted,
            ),
            SizedBox(height: context.dp(8)),
            Text(
              isFiltered ? 'No matching friends' : 'No friends found',
              style: TextStyle(
                fontSize: context.sp(14),
                fontWeight: FontWeight.bold,
                color: textMain,
              ),
            ),
            SizedBox(height: context.dp(4)),
            Text(
              isFiltered
                  ? 'Try another name or username.'
                  : 'Add friends to share media directly.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: context.sp(12), color: textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
