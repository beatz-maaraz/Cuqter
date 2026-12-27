import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Screen/profile/userprofile.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  late final Stream<DocumentSnapshot> _currentUserStream;
  late final Stream<QuerySnapshot> _friendRequestsStream;
  late final Stream<QuerySnapshot> _usersStream;

  @override
  void initState() {
    super.initState();
    final uid = _auth.currentUser?.uid;
    _currentUserStream = uid != null
        ? _firestore.collection('users').doc(uid).snapshots()
        : const Stream.empty();
    _friendRequestsStream = uid != null
        ? _firestore
              .collection('friend_requests')
              .where('senderId', isEqualTo: uid)
              .snapshots()
        : const Stream.empty();
    _usersStream = _firestore.collection('users').snapshots();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Custom Search Bar Header
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(12),
                vertical: context.dp(6),
              ),
              child: Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedArrowLeft01,
                      color: colorScheme.onSurface,
                      size: context.dp(22),
                      strokeWidth: 1.9,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      textAlignVertical: TextAlignVertical.center,
                      style: TextStyle(fontSize: context.sp(14.5), height: 1.2),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Search...',
                        hintStyle: TextStyle(
                          fontSize: context.sp(14),
                          height: 1.2,
                        ),
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(
                            left: context.dp(14),
                            right: context.dp(10),
                          ),
                          child: huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedSearch01,
                            size: context.dp(18),
                            color: colorScheme.onSurface.withValues(alpha: 0.6),
                            strokeWidth: 1.9,
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 0,
                          minHeight: 0,
                        ),
                        filled: true,
                        fillColor: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.3),
                        contentPadding: EdgeInsets.only(
                          right: context.dp(12),
                          top: context.dp(10),
                          bottom: context.dp(10),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(context.dp(20)),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: huge.HugeIcon(
                                  icon: huge.HugeIcons.strokeRoundedCancel01,
                                  size: context.dp(18),
                                  color: colorScheme.onSurface.withValues(
                                    alpha: 0.7,
                                  ),
                                  strokeWidth: 1.9,
                                ),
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
                ],
              ),
            ),

            // Search Results Grid
            Expanded(
              child: StreamBuilder<DocumentSnapshot>(
                stream: _currentUserStream,
                builder: (context, userSnapshot) {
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
                    stream: _friendRequestsStream,
                    builder: (context, requestSnapshot) {
                      Set<String> requestedUserIds = {};
                      if (requestSnapshot.hasData) {
                        requestedUserIds = requestSnapshot.data!.docs
                            .map((doc) => doc['receiverId'] as String)
                            .toSet();
                      }

                      return StreamBuilder<QuerySnapshot>(
                        stream: _usersStream,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          var users =
                              snapshot.data?.docs.where((doc) {
                                if (_auth.currentUser == null) return false;
                                if (doc.id == _auth.currentUser!.uid) {
                                  return false;
                                }
                                if (myContacts.contains(doc.id)) {
                                  return false; // Filter out existing friends
                                }

                                var data = doc.data() as Map<String, dynamic>?;
                                final bool isPrivate =
                                    (data?['isPrivate'] == true) ||
                                    (data?['privacy_is_private'] == true);
                                if (isPrivate) {
                                  return false; // Hide private profiles from search
                                }

                                String username = (data?['username'] ?? '')
                                    .toString()
                                    .toLowerCase();
                                String name = (data?['name'] ?? '')
                                    .toString()
                                    .toLowerCase();

                                // Exclude users without a valid name or username (e.g., deleted accounts)
                                if (name.isEmpty || username.isEmpty) {
                                  return false;
                                }

                                if (_searchQuery.isEmpty) {
                                  return true; // Show suggested public profiles
                                }
                                return username.contains(_searchQuery) ||
                                    name.contains(_searchQuery);
                              }).toList() ??
                              [];

                          if (users.isEmpty) {
                            return Center(
                              child: Text(
                                'No users found',
                                style: TextStyle(
                                  color: colorScheme.onSurface.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_searchQuery.isEmpty)
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    context.dp(16),
                                    context.dp(6),
                                    context.dp(16),
                                    context.dp(2),
                                  ),
                                  child: Text(
                                    'SUGGESTED PROFILES',
                                    style: TextStyle(
                                      fontSize: context.sp(11),
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.9,
                                      color: colorScheme.onSurface.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: GridView.builder(
                                  keyboardDismissBehavior:
                                      ScrollViewKeyboardDismissBehavior.onDrag,
                                  padding: EdgeInsets.all(context.dp(12)),
                                  gridDelegate:
                                      SliverGridDelegateWithMaxCrossAxisExtent(
                                        maxCrossAxisExtent: context.dp(195),
                                        crossAxisSpacing: context.dp(10),
                                        mainAxisSpacing: context.dp(10),
                                        mainAxisExtent: context.dp(174),
                                      ),
                                  itemCount: users.length,
                                  itemBuilder: (context, index) {
                                    var userData =
                                        users[index].data()
                                            as Map<String, dynamic>;
                                    String name =
                                        userData['name'] ?? 'Unknown User';
                                    String username =
                                        userData['username'] ?? '';
                                    String profilePic =
                                        userData['profilepic'] ?? '';
                                    String bio = userData['bio'] ?? '';

                                    return RepaintBoundary(
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          GestureDetector(
                                            onTap: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      UserProfilePage(
                                                        userId: users[index].id,
                                                        name: name,
                                                        username: username,
                                                        bio: bio,
                                                        profilepic: profilePic,
                                                        isFriend:
                                                            false, // Already filtered out
                                                        isRequested:
                                                            requestedUserIds
                                                                .contains(
                                                                  users[index]
                                                                      .id,
                                                                ),
                                                      ),
                                                ),
                                              );
                                            },
                                            child: Container(
                                              width: double.infinity,
                                              padding: EdgeInsets.symmetric(
                                                horizontal: context.dp(10),
                                                vertical: context.dp(12),
                                              ),
                                              decoration: BoxDecoration(
                                                color: colorScheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.3),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      context.dp(18),
                                                    ),
                                                border: Border.all(
                                                  color: colorScheme.onSurface
                                                      .withValues(alpha: 0.05),
                                                ),
                                              ),
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Hero(
                                                    tag:
                                                        'profile_pic_hero_${users[index].id}',
                                                    child: CircleAvatar(
                                                      radius: context.dp(28),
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
                                                      onBackgroundImageError:
                                                          profilePic.isNotEmpty
                                                          ? (_, _) {}
                                                          : null,
                                                      child:
                                                          !(profilePic
                                                              .isNotEmpty)
                                                          ? Icon(
                                                              Icons.person,
                                                              color:
                                                                  Colors.grey,
                                                              size: context.dp(
                                                                24,
                                                              ),
                                                            )
                                                          : null,
                                                    ),
                                                  ),
                                                  SizedBox(
                                                    height: context.dp(8),
                                                  ),
                                                  Text(
                                                    name,
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: context.sp(
                                                        14.5,
                                                      ),
                                                      color:
                                                          colorScheme.onSurface,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    textAlign: TextAlign.center,
                                                  ),
                                                  SizedBox(
                                                    height: context.dp(8),
                                                  ),
                                                  Container(
                                                    padding:
                                                        EdgeInsets.symmetric(
                                                          horizontal: context
                                                              .dp(16),
                                                          vertical: context.dp(
                                                            5,
                                                          ),
                                                        ),
                                                    decoration: BoxDecoration(
                                                      border: Border.all(
                                                        color:
                                                            colorScheme.primary,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            20,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      'View',
                                                      textScaler: context
                                                          .clampedTextScaler(
                                                            maxScale: 1.15,
                                                          ),
                                                      style: TextStyle(
                                                        fontSize: context.sp(
                                                          12,
                                                        ),
                                                        color:
                                                            colorScheme.primary,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            right: context.dp(8),
                                            top: context.dp(8),
                                            child: Center(
                                              child: GestureDetector(
                                                onTap: () async {
                                                  if (_auth.currentUser ==
                                                      null) {
                                                    return;
                                                  }
                                                  String currentUserId =
                                                      _auth.currentUser!.uid;
                                                  String targetUserId =
                                                      users[index].id;

                                                  if (requestedUserIds.contains(
                                                    targetUserId,
                                                  )) {
                                                    return; // Already requested
                                                  }

                                                  String requestId =
                                                      '${currentUserId}_$targetUserId';

                                                  try {
                                                    DocumentSnapshot myDoc =
                                                        await _firestore
                                                            .collection('users')
                                                            .doc(currentUserId)
                                                            .get();
                                                    String myName =
                                                        (myDoc.data()
                                                            as Map<
                                                              String,
                                                              dynamic
                                                            >?)?['name'] ??
                                                        'Unknown User';
                                                    String myPic =
                                                        (myDoc.data()
                                                            as Map<
                                                              String,
                                                              dynamic
                                                            >?)?['profilepic'] ??
                                                        '';

                                                    await _firestore
                                                        .collection(
                                                          'friend_requests',
                                                        )
                                                        .doc(requestId)
                                                        .set({
                                                          'senderId':
                                                              currentUserId,
                                                          'receiverId':
                                                              targetUserId,
                                                          'status': 'pending',
                                                          'senderName': myName,
                                                          'senderProfilePic':
                                                              myPic,
                                                          'timestamp':
                                                              FieldValue.serverTimestamp(),
                                                        });

                                                    await _firestore
                                                        .collection(
                                                          'notifications',
                                                        )
                                                        .doc(
                                                          'friend_request_$requestId',
                                                        )
                                                        .set({
                                                          'notificationId':
                                                              'friend_request_$requestId',
                                                          'type':
                                                              'friend_request',
                                                          'requestId':
                                                              requestId,
                                                          'senderId':
                                                              currentUserId,
                                                          'receiverId':
                                                              targetUserId,
                                                          'senderName': myName,
                                                          'senderProfilePic':
                                                              myPic,
                                                          'title':
                                                              'Friend Request',
                                                          'body':
                                                              '$myName sent you a friend request',
                                                          'timestamp':
                                                              FieldValue.serverTimestamp(),
                                                          'isRead': false,
                                                        });

                                                    if (context.mounted) {
                                                      showCustomSnackBar(
                                                        context,
                                                        'Friend request sent to $name!',
                                                        type: SnackBarType
                                                            .success,
                                                      );
                                                    }
                                                  } catch (e) {
                                                    if (context.mounted) {
                                                      showCustomSnackBar(
                                                        context,
                                                        'Failed to send request',
                                                        type:
                                                            SnackBarType.error,
                                                      );
                                                    }
                                                  }
                                                },
                                                child: AnimatedContainer(
                                                  duration: const Duration(
                                                    milliseconds: 300,
                                                  ),
                                                  curve: Curves.easeInOut,
                                                  padding: const EdgeInsets.all(
                                                    4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        requestedUserIds
                                                            .contains(
                                                              users[index].id,
                                                            )
                                                        ? colorScheme.primary
                                                        : colorScheme.surface,
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color:
                                                          colorScheme.primary,
                                                      width: 1.5,
                                                    ),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: Colors.black
                                                            .withValues(
                                                              alpha: 0.1,
                                                            ),
                                                        blurRadius: 4,
                                                        offset: const Offset(
                                                          0,
                                                          2,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  child: AnimatedSwitcher(
                                                    duration: const Duration(
                                                      milliseconds: 300,
                                                    ),
                                                    transitionBuilder:
                                                        (child, animation) =>
                                                            ScaleTransition(
                                                              scale: animation,
                                                              child: child,
                                                            ),
                                                    child: Icon(
                                                      requestedUserIds.contains(
                                                            users[index].id,
                                                          )
                                                          ? Icons.check
                                                          : Icons.add,
                                                      key: ValueKey(
                                                        requestedUserIds
                                                            .contains(
                                                              users[index].id,
                                                            ),
                                                      ),
                                                      size: 20,
                                                      color:
                                                          requestedUserIds
                                                              .contains(
                                                                users[index].id,
                                                              )
                                                          ? colorScheme
                                                                .onPrimary
                                                          : colorScheme.primary,
                                                    ),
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
                              ),
                            ],
                          );
                        },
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
  }
}
