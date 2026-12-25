import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Screen/chat/chat_screen.dart';
import 'package:cuqter/Screen/profile/qr_scanner_page.dart';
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

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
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
            size: 24,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Friends',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: context.sp(20),
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedQrCodeScan,
              color: colorScheme.onSurface,
              size: 24,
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
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(14),
              vertical: context.dp(6),
            ),
            child: TextField(
              controller: _searchController,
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
                  borderRadius: BorderRadius.circular(context.dp(20)),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close, size: 20),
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

          Expanded(
            child: StreamBuilder<DocumentSnapshot>(
              stream: _firestore
                  .collection('users')
                  .doc(currentUserId)
                  .snapshots(),
              builder: (context, userSnapshot) {
                if (userSnapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                List<dynamic> myContacts = [];
                if (userSnapshot.hasData && userSnapshot.data?.exists == true) {
                  var myData =
                      userSnapshot.data!.data() as Map<String, dynamic>?;
                  if (myData != null) {
                    myContacts = myData['contacts'] as List<dynamic>? ?? [];
                  }
                }

                return StreamBuilder<QuerySnapshot>(
                  stream: _firestore.collection('users').snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    var allUsers =
                        snapshot.data?.docs.where((doc) {
                          if (doc.id == currentUserId) return false;
                          return myContacts.contains(doc.id);
                        }).toList() ??
                        [];

                    // Group by first letter
                    Map<String, List<QueryDocumentSnapshot>> groupedContacts =
                        {};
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
                        return (dataA?['name'] ?? '').toString().compareTo(
                          (dataB?['name'] ?? '').toString(),
                        );
                      });
                    }

                    if (groupedContacts.isEmpty) {
                      return Center(
                        child: Text(
                          _searchQuery.isNotEmpty
                              ? 'No friends found'
                              : 'You have no friends yet',
                          style: TextStyle(
                            color: colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      );
                    }

                    return Stack(
                      children: [
                        ListView.builder(
                          controller: _scrollController,
                          physics: const BouncingScrollPhysics(),
                          padding: EdgeInsets.only(
                            right: context.dp(28),
                            left: context.dp(12),
                            top: context.dp(4),
                            bottom: context.dp(16),
                          ),
                          itemCount: sortedKeys.length,
                          itemBuilder: (context, sectionIndex) {
                            String letter = sortedKeys[sectionIndex];
                            List<QueryDocumentSnapshot> sectionUsers =
                                groupedContacts[letter]!;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    vertical: context.dp(4),
                                    horizontal: context.dp(6),
                                  ),
                                  child: Text(
                                    letter,
                                    style: TextStyle(
                                      fontSize: context.sp(13.5),
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                                ...sectionUsers.map((userDoc) {
                                  var data =
                                      userDoc.data() as Map<String, dynamic>;
                                  String name = data['name'] ?? 'Unknown User';
                                  String profilePic = data['profilepic'] ?? '';
                                  String userId = userDoc.id;

                                  return GestureDetector(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => ChatScreen(
                                            receiverId: userId,
                                            receiverName: name,
                                            receiverProfilePic: profilePic,
                                            receiverIsOnline:
                                                data['isOnline'] as bool?,
                                          ),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      margin: EdgeInsets.only(
                                        bottom: context.dp(4),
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
                                      child: ListTile(
                                        dense: true,
                                        visualDensity: const VisualDensity(
                                          vertical: -2,
                                        ),
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: context.dp(10),
                                          vertical: context.dp(1),
                                        ),
                                        leading: CircleAvatar(
                                          radius: context.dp(19),
                                          backgroundColor: colorScheme.primary
                                              .withValues(alpha: 0.1),
                                          backgroundImage: profilePic.isNotEmpty
                                              ? (profilePic.startsWith('http')
                                                        ? ResizeImage(
                                                            CachedNetworkImageProvider(
                                                              profilePic,
                                                            ),
                                                            width: 160,
                                                            height: 160,
                                                          )
                                                        : AssetImage(
                                                            profilePic,
                                                          ))
                                                    as ImageProvider
                                              : null,
                                          child: !(profilePic.isNotEmpty)
                                              ? Icon(
                                                  Icons.person,
                                                  color: Colors.grey,
                                                  size: context.dp(18),
                                                )
                                              : null,
                                        ),
                                        title: Text(
                                          name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: context.sp(14.5),
                                            color: colorScheme.onSurface,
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

                        // Alphabet Scrollbar
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: context.dp(6),
                              top: context.dp(4),
                              bottom: context.dp(4),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: _alphabet.map((letter) {
                                  bool isActive = sortedKeys.contains(letter);
                                  return Padding(
                                    padding: EdgeInsets.symmetric(
                                      vertical: context.dp(1.5),
                                    ),
                                    child: Text(
                                      letter,
                                      textScaler: context.clampedTextScaler(
                                        maxScale: 1.05,
                                      ),
                                      style: TextStyle(
                                        fontSize: context.sp(9.5),
                                        fontWeight: isActive
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: isActive
                                            ? colorScheme.primary
                                            : colorScheme.onSurface.withValues(
                                                alpha: 0.3,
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
    );
  }
}
