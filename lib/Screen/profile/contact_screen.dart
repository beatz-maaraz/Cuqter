import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:provider/provider.dart';
import 'package:cuqter/providers/theme_provider.dart';
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/Screen/groups/create_group_screen.dart';
import 'package:cuqter/Screen/home/search_screen.dart';
import 'package:cuqter/Screen/profile/qr_scanner_page.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final ScrollController _scrollController = ScrollController();

  final List<String> _alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("");
  final Map<String, GlobalKey> _sectionKeys = {};

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSection(String letter, List<String> sortedKeys) {
    final key = _sectionKeys[letter];
    final targetContext = key?.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: 0.0,
      );
      return;
    }

    if (!_scrollController.hasClients || sortedKeys.isEmpty) return;
    final idx = sortedKeys.indexOf(letter);
    if (idx < 0) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    final fraction = sortedKeys.length <= 1
        ? 0.0
        : idx / (sortedKeys.length - 1);
    _scrollController.animateTo(
      (maxExtent * fraction).clamp(0.0, maxExtent),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentUserId = _auth.currentUser?.uid;

    if (currentUserId == null) {
      return const Scaffold(body: Center(child: Text("Not logged in")));
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedArrowLeft01,
            color: colorScheme.onSurface,
            size: context.dp(22),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Friends',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: context.sp(18),
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedQrCodeScan,
              color: colorScheme.onSurface,
              size: context.dp(22),
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const QrScannerPage()),
              );
            },
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            children: [
              // Search Bar
              Padding(
                padding: EdgeInsets.fromLTRB(
                  context.dp(12),
                  context.dp(6),
                  context.dp(12),
                  context.dp(6),
                ),
                child: TextField(
                  controller: _searchController,
                  style: TextStyle(fontSize: context.sp(14)),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search friends...',
                    hintStyle: TextStyle(fontSize: context.sp(14)),
                    prefixIcon: Icon(
                      Icons.search,
                      color: Colors.grey,
                      size: context.dp(20),
                    ),
                    filled: true,
                    fillColor: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.3,
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(12),
                      vertical: context.dp(9),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(context.dp(18)),
                      borderSide: BorderSide.none,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.close, size: context.dp(18)),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = "";
                              });
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) {
                    setState(() {
                      _searchQuery = value.trim().toLowerCase();
                    });
                  },
                ),
              ),

              // Quick action rows directly below the search bar
              FriendsQuickActions(
                onNewContact: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SearchScreen(),
                    ),
                  );
                },
                onNewGroup: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const CreateGroupScreen(),
                    ),
                  );
                },
              ),

              Expanded(
                child: StreamBuilder<DocumentSnapshot>(
                  stream: _firestore
                      .collection('users')
                      .doc(currentUserId)
                      .snapshots(),
                  builder: (context, userSnapshot) {
                    if (userSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    List<dynamic> myContacts = [];
                    if (userSnapshot.hasData &&
                        userSnapshot.data?.exists == true) {
                      var myData =
                          userSnapshot.data!.data() as Map<String, dynamic>?;
                      if (myData != null) {
                        myContacts = myData['contacts'] as List<dynamic>? ?? [];
                      }
                    }

                    return StreamBuilder<QuerySnapshot>(
                      stream: _firestore.collection('users').snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        var allUsers =
                            snapshot.data?.docs.where((doc) {
                              if (doc.id == currentUserId) return false;
                              return myContacts.contains(doc.id);
                            }).toList() ??
                            [];

                        // Group by first letter
                        Map<String, List<QueryDocumentSnapshot>>
                        groupedContacts = {};
                        for (var user in allUsers) {
                          var data = user.data() as Map<String, dynamic>?;
                          String name = (data?['name'] ?? '').toString();
                          if (_searchQuery.isNotEmpty &&
                              !name.toLowerCase().contains(_searchQuery)) {
                            continue; // Skip if it doesn't match search
                          }

                          String firstLetter = name.isNotEmpty
                              ? name[0].toUpperCase()
                              : "#";
                          if (!RegExp(r'[A-Z]').hasMatch(firstLetter)) {
                            firstLetter = "#";
                          }
                          groupedContacts
                              .putIfAbsent(firstLetter, () => [])
                              .add(user);
                        }

                        // Sort groups and items within groups
                        var sortedKeys = groupedContacts.keys.toList()..sort();
                        for (var key in sortedKeys) {
                          groupedContacts[key]!.sort((a, b) {
                            var dataA = a.data() as Map<String, dynamic>?;
                            var dataB = b.data() as Map<String, dynamic>?;
                            return (dataA?['name'] ?? '')
                                .toString()
                                .toLowerCase()
                                .compareTo(
                                  (dataB?['name'] ?? '')
                                      .toString()
                                      .toLowerCase(),
                                );
                          });
                        }

                        if (groupedContacts.isEmpty) {
                          return Center(
                            child: Padding(
                              padding: EdgeInsets.all(context.dp(24)),
                              child: Text(
                                _searchQuery.isNotEmpty
                                    ? 'No friends found'
                                    : 'You have no friends yet',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: context.sp(15),
                                  color: colorScheme.onSurface.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        final showAlphabet = context
                            .select<ThemeProvider, bool>(
                              (provider) => provider.showFriendsAlphabet,
                            );

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: ListView.builder(
                                controller: _scrollController,
                                physics: const ClampingScrollPhysics(
                                  parent: RangeMaintainingScrollPhysics(),
                                ),
                                padding: EdgeInsets.fromLTRB(
                                  context.dp(12),
                                  context.dp(4),
                                  showAlphabet ? context.dp(4) : context.dp(12),
                                  context.dp(16),
                                ),
                                itemCount: sortedKeys.length,
                                itemBuilder: (context, sectionIndex) {
                                  final letter = sortedKeys[sectionIndex];
                                  final sectionUsers = groupedContacts[letter]!;
                                  final sectionKey = _sectionKeys.putIfAbsent(
                                    letter,
                                    () => GlobalKey(),
                                  );

                                  return Column(
                                    key: sectionKey,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (showAlphabet)
                                        Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: context.dp(4),
                                            horizontal: context.dp(6),
                                          ),
                                          child: Text(
                                            letter,
                                            style: TextStyle(
                                              fontSize: context.sp(13),
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      ...sectionUsers.map((userDoc) {
                                        final data =
                                            userDoc.data()
                                                as Map<String, dynamic>;
                                        final name =
                                            (data['name'] ?? 'Unknown User')
                                                .toString();
                                        final username =
                                            (data['username'] ?? '').toString();
                                        final profilePic =
                                            (data['profilepic'] ?? '')
                                                .toString();
                                        final userId = userDoc.id;

                                        return Container(
                                          margin: EdgeInsets.only(
                                            bottom: context.dp(5),
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.3),
                                            borderRadius: BorderRadius.circular(
                                              context.dp(14),
                                            ),
                                            border: Border.all(
                                              color: colorScheme.onSurface
                                                  .withValues(alpha: 0.05),
                                            ),
                                          ),
                                          child: Material(
                                            color: Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                              context.dp(14),
                                            ),
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    context.dp(14),
                                                  ),
                                              onTap: () {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (context) =>
                                                        ChatScreen(
                                                          receiverId: userId,
                                                          receiverName: name,
                                                          receiverProfilePic:
                                                              profilePic,
                                                          receiverIsOnline:
                                                              data['isOnline']
                                                                  as bool?,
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
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.center,
                                                  children: [
                                                    CircleAvatar(
                                                      radius: context.dp(18),
                                                      backgroundColor:
                                                          colorScheme.primary
                                                              .withValues(
                                                                alpha: 0.1,
                                                              ),
                                                      backgroundImage:
                                                          profilePic.isNotEmpty
                                                          ? (profilePic.startsWith(
                                                                      'http',
                                                                    )
                                                                    ? ResizeImage(
                                                                        CachedNetworkImageProvider(
                                                                          profilePic,
                                                                        ),
                                                                        width:
                                                                            160,
                                                                        height:
                                                                            160,
                                                                      )
                                                                    : AssetImage(
                                                                        profilePic,
                                                                      ))
                                                                as ImageProvider
                                                          : null,
                                                      child:
                                                          !(profilePic
                                                              .isNotEmpty)
                                                          ? Icon(
                                                              Icons.person,
                                                              color:
                                                                  Colors.grey,
                                                              size: context.dp(
                                                                17,
                                                              ),
                                                            )
                                                          : null,
                                                    ),
                                                    SizedBox(
                                                      width: context.dp(12),
                                                    ),
                                                    Expanded(
                                                      child: Column(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            name,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              fontSize: context
                                                                  .sp(14.5),
                                                              color: colorScheme
                                                                  .onSurface,
                                                            ),
                                                          ),
                                                          if (username
                                                              .isNotEmpty) ...[
                                                            const SizedBox(
                                                              height: 1,
                                                            ),
                                                            Text(
                                                              '@$username',
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize:
                                                                    context.sp(
                                                                      12,
                                                                    ),
                                                                color: colorScheme
                                                                    .onSurface
                                                                    .withValues(
                                                                      alpha:
                                                                          0.55,
                                                                    ),
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                    ),
                                                    SizedBox(
                                                      width: context.dp(6),
                                                    ),
                                                    huge.HugeIcon(
                                                      icon: huge
                                                          .HugeIcons
                                                          .strokeRoundedArrowRight01,
                                                      size: context.dp(16),
                                                      color: colorScheme
                                                          .onSurface
                                                          .withValues(
                                                            alpha: 0.3,
                                                          ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                    ],
                                  );
                                },
                              ),
                            ),

                            // Alphabet Scrollbar
                            if (showAlphabet)
                              Padding(
                                padding: EdgeInsets.only(
                                  right: context.dp(6),
                                  left: context.dp(2),
                                  top: context.dp(4),
                                  bottom: context.dp(8),
                                ),
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: _alphabet.map((letter) {
                                        final isActive = sortedKeys.contains(
                                          letter,
                                        );
                                        return GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: isActive
                                              ? () => _scrollToSection(
                                                  letter,
                                                  sortedKeys,
                                                )
                                              : null,
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: context.dp(4),
                                              vertical: context.dp(1.5),
                                            ),
                                            child: Text(
                                              letter,
                                              textScaler: context
                                                  .clampedTextScaler(
                                                    maxScale: 1.05,
                                                  ),
                                              style: TextStyle(
                                                fontSize: context.sp(9.5),
                                                fontWeight: isActive
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                                color: isActive
                                                    ? colorScheme.primary
                                                    : colorScheme.onSurface
                                                          .withValues(
                                                            alpha: 0.3,
                                                          ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Action rows displayed directly below the Friends search bar:
/// an active "New contact" row and an in-development "New group" row with a
/// "Coming Soon" badge.
class FriendsQuickActions extends StatelessWidget {
  final VoidCallback onNewContact;
  final VoidCallback onNewGroup;

  const FriendsQuickActions({
    super.key,
    required this.onNewContact,
    required this.onNewGroup,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        context.dp(2),
        context.dp(12),
        context.dp(4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _QuickActionRow(
            icon: huge.HugeIcons.strokeRoundedUserAdd01,
            title: 'New contact',
            subtitle: 'Find & add friends by name or @username',
            colorScheme: colorScheme,
            isDark: isDark,
            semanticLabel: 'New contact',
            onTap: onNewContact,
          ),
          _QuickActionRow(
            icon: huge.HugeIcons.strokeRoundedUserGroup,
            title: 'New group',
            subtitle: 'Create group chats with friends',
            colorScheme: colorScheme,
            isDark: isDark,
            isComingSoon: false,
            semanticLabel: 'New group',
            onTap: onNewGroup,
          ),
        ],
      ),
    );
  }
}

class _QuickActionRow extends StatelessWidget {
  final dynamic icon;
  final String title;
  final String subtitle;
  final ColorScheme colorScheme;
  final bool isDark;
  final bool isComingSoon;
  final String semanticLabel;
  final VoidCallback onTap;

  const _QuickActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colorScheme,
    required this.isDark,
    this.isComingSoon = false,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(context.dp(14));
    final contentOpacity = isComingSoon ? 0.7 : 1.0;

    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        margin: EdgeInsets.only(bottom: context.dp(5)),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(
            alpha: isComingSoon ? 0.2 : 0.3,
          ),
          borderRadius: radius,
          border: Border.all(
            color: colorScheme.onSurface.withValues(alpha: 0.05),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(12),
                vertical: context.dp(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Opacity(
                    opacity: contentOpacity,
                    child: CircleAvatar(
                      radius: context.dp(18),
                      backgroundColor: colorScheme.primary.withValues(
                        alpha: isComingSoon ? 0.08 : 0.12,
                      ),
                      child: huge.HugeIcon(
                        icon: icon,
                        size: context.dp(17),
                        color: isComingSoon
                            ? colorScheme.onSurface.withValues(alpha: 0.7)
                            : colorScheme.onSurface,
                      ),
                    ),
                  ),
                  SizedBox(width: context.dp(12)),
                  Expanded(
                    child: Opacity(
                      opacity: contentOpacity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: context.sp(14.5),
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(12),
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.55,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: context.dp(8)),
                  if (isComingSoon)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(9),
                        vertical: context.dp(4),
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.elevatedSurface(isDark),
                        borderRadius: BorderRadius.circular(context.dp(20)),
                        border: Border.all(
                          color: AppColors.dividerColor(isDark),
                        ),
                      ),
                      child: Text(
                        'Coming Soon',
                        style: TextStyle(
                          fontSize: context.sp(10.5),
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.1,
                          color: AppColors.textMuted(isDark),
                        ),
                      ),
                    )
                  else
                    huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedArrowRight01,
                      size: context.dp(16),
                      color: colorScheme.onSurface.withValues(alpha: 0.3),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
