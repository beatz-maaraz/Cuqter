import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/Screen/profile/contact_screen.dart';
import 'package:cuqter/Screen/profile/edit_profile_screen.dart';
import 'package:cuqter/Screen/profile/profilemanage.dart';
import 'package:cuqter/Screen/settings/settings_page.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/widgets/full_screen_profile_pic_page.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:path_provider/path_provider.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cuqter/utils/responsive.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback? onNavigateToSettings;
  final bool isDesktop;

  const ProfileScreen({
    super.key,
    this.onNavigateToSettings,
    this.isDesktop = false,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String _name = '';
  String _username = '';
  String _bio = '';
  String _selectedProfilePic = '';
  String? _currentCloudinaryPublicId;

  @override
  void initState() {
    super.initState();
    _name = _auth.currentUser?.displayName ?? '';
    _loadCachedProfile();
    _loadUserData();
  }

  Future<void> _loadCachedProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedName = prefs.getString('cached_profile_name');
      final cachedUsername = prefs.getString('cached_profile_username');
      final cachedBio = prefs.getString('cached_profile_bio');
      final cachedPic = prefs.getString('cached_profile_pic');
      final cachedPublicId = prefs.getString('cached_cloudinary_public_id');

      if (!mounted) return;
      setState(() {
        if (cachedName != null && cachedName.isNotEmpty) {
          _name = cachedName;
        }
        if (cachedUsername != null && cachedUsername.isNotEmpty) {
          _username = cachedUsername;
        }
        if (cachedBio != null) {
          _bio = cachedBio;
        }
        if (cachedPic != null && cachedPic.isNotEmpty) {
          _selectedProfilePic = cachedPic;
        }
        if (cachedPublicId != null) {
          _currentCloudinaryPublicId = cachedPublicId;
        }
      });
    } catch (e) {
      debugPrint('Error loading cached profile: $e');
    }
  }

  Future<void> _loadUserData() async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      final snap = await _firestore.collection('users').doc(user.uid).get();
      if (snap.exists && snap.data() != null) {
        final data = snap.data()!;
        final name = (data['name'] ?? '') as String;
        final username = (data['username'] ?? '') as String;
        final bio = (data['bio'] ?? '') as String;
        final profilepic = (data['profilepic'] ?? '') as String;
        final cloudinaryPublicId = data['cloudinary_public_id'] as String?;

        if (mounted) {
          setState(() {
            _name = name;
            _username = username;
            _bio = bio;
            _selectedProfilePic = profilepic;
            _currentCloudinaryPublicId = cloudinaryPublicId;
          });
        }

        await _cacheProfile(
          name: name,
          username: username,
          bio: bio,
          profilepic: profilepic,
          cloudinaryPublicId: cloudinaryPublicId,
        );
      }
    } catch (e) {
      debugPrint('Error loading user data: $e');
    }
  }

  Future<void> _cacheProfile({
    required String name,
    required String username,
    required String bio,
    required String profilepic,
    String? cloudinaryPublicId,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_profile_name', name);
      await prefs.setString('cached_profile_username', username);
      await prefs.setString('cached_profile_bio', bio);
      await prefs.setString('cached_profile_pic', profilepic);
      if (cloudinaryPublicId != null && cloudinaryPublicId.isNotEmpty) {
        await prefs.setString(
          'cached_cloudinary_public_id',
          cloudinaryPublicId,
        );
      } else {
        await prefs.remove('cached_cloudinary_public_id');
      }
    } catch (_) {}
  }

  void _copyToClipboard(String value, String label) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    Clipboard.setData(ClipboardData(text: trimmed));
    showCustomSnackBar(
      context,
      'Copied $label to clipboard',
      type: SnackBarType.info,
      duration: const Duration(seconds: 2),
    );
  }

  void _openSettings() {
    if (widget.onNavigateToSettings != null) {
      widget.onNavigateToSettings!();
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const SettingsPage()),
      );
    }
  }

  Future<void> _navigateToEditProfileScreen({
    required String name,
    required String username,
    required String bio,
    required String profilePic,
    String? cloudinaryPublicId,
  }) async {
    final result = await Navigator.push<bool>(
      context,
      PageRouteBuilder<bool>(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondaryAnimation) =>
            EditProfileScreen(
              initialName: name,
              initialUsername: username,
              initialBio: bio,
              initialProfilePic: profilePic,
              initialCloudinaryPublicId: cloudinaryPublicId,
            ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curvedAnimation = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.05, 0.0),
              end: Offset.zero,
            ).animate(curvedAnimation),
            child: FadeTransition(opacity: curvedAnimation, child: child),
          );
        },
      ),
    );
    if (result == true) {
      _loadUserData();
    }
  }

  void _showQrCodeDialog({
    required String name,
    required String username,
    required String profilePic,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final uid = _auth.currentUser?.uid ?? '';
    final profileSlug = username.isNotEmpty ? username : uid;
    final qrData = 'https://cuqter.com/$profileSlug';
    final qrKey = GlobalKey();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'My QR Code',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: colorScheme.onSurface,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Scan to connect on Cuqter',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                RepaintBoundary(
                  key: qrKey,
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                    child: SizedBox(
                      width: 196,
                      height: 196,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          PrettyQrView.data(
                            data: qrData,
                            errorCorrectLevel: QrErrorCorrectLevel.H,
                            decoration: PrettyQrDecoration(
                              shape: PrettyQrSmoothSymbol(
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                          if (profilePic.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                              child: CircleAvatar(
                                radius: 20,
                                backgroundImage: _resolveImageProvider(
                                  profilePic,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () => _copyToClipboard(qrData, 'profile link'),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedLink01,
                          color: colorScheme.primary,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            qrData.replaceFirst('https://', ''),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedCopy01,
                          color: colorScheme.onSurfaceVariant,
                          size: 15,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      if (kIsWeb) {
                        await SharePlus.instance.share(
                          ShareParams(text: 'Add me on Cuqter! $qrData'),
                        );
                        return;
                      }
                      try {
                        final boundary =
                            qrKey.currentContext?.findRenderObject()
                                as RenderRepaintBoundary?;
                        if (boundary != null) {
                          final image = await boundary.toImage(pixelRatio: 3.0);
                          final byteData = await image.toByteData(
                            format: ui.ImageByteFormat.png,
                          );
                          final pngBytes = byteData!.buffer.asUint8List();
                          final tempDir = await getTemporaryDirectory();
                          final file = File('${tempDir.path}/cuqter_qr.png');
                          await file.writeAsBytes(pngBytes);
                          await SharePlus.instance.share(
                            ShareParams(
                              files: [XFile(file.path)],
                              text:
                                  'Add ${name.isNotEmpty ? name : 'me'} on Cuqter! $qrData',
                            ),
                          );
                          return;
                        }
                      } catch (_) {}
                      await SharePlus.instance.share(
                        ShareParams(text: 'Add me on Cuqter! $qrData'),
                      );
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedShare01,
                      color: colorScheme.onPrimary,
                      size: 18,
                    ),
                    label: const Text(
                      'Share Profile',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  ImageProvider? _resolveImageProvider(String path) {
    if (path.isEmpty) return null;
    if (path.startsWith('http')) {
      return CachedNetworkImageProvider(path);
    }
    return AssetImage(path);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final user = _auth.currentUser;

    return Scaffold(
      backgroundColor: widget.isDesktop
          ? colorScheme.surfaceContainerLowest
          : theme.scaffoldBackgroundColor,
      body: StreamBuilder<DocumentSnapshot>(
        stream: user != null
            ? _firestore.collection('users').doc(user.uid).snapshots()
            : null,
        builder: (context, snapshot) {
          var displayName = _name;
          var displayUsername = _username;
          var displayBio = _bio;
          var displayPic = _selectedProfilePic;
          var displayPublicId = _currentCloudinaryPublicId;
          List<dynamic> contacts = [];

          if (snapshot.hasData && snapshot.data?.exists == true) {
            final data = snapshot.data!.data() as Map<String, dynamic>?;
            if (data != null) {
              displayName = (data['name'] ?? displayName) as String;
              displayUsername = (data['username'] ?? displayUsername) as String;
              displayBio = (data['bio'] ?? displayBio) as String;
              displayPic = (data['profilepic'] ?? displayPic) as String;
              displayPublicId =
                  (data['cloudinary_public_id'] as String?) ?? displayPublicId;
              contacts = data['contacts'] as List<dynamic>? ?? [];
            }
          }

          final friendCount = contacts
              .whereType<String>()
              .where((id) => id.trim().isNotEmpty && id != user?.uid)
              .toSet()
              .length;

          final effectiveName = displayName.trim().isNotEmpty
              ? displayName.trim()
              : 'Cuqter User';
          final initials = effectiveName[0].toUpperCase();
          final email = user?.email ?? '';
          final profileSlug = displayUsername.isNotEmpty
              ? displayUsername
              : (user?.uid ?? '');

          return SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: CustomScrollView(
                  physics: kIsWeb
                      ? const ClampingScrollPhysics(
                          parent: RangeMaintainingScrollPhysics(),
                        )
                      : const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                  slivers: [
                    // Top Bar
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          context.dp(16),
                          context.dp(10),
                          context.dp(16),
                          context.dp(6),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Profile',
                              style: TextStyle(
                                fontSize: context.sp(22),
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const Spacer(),
                            _HeaderIconButton(
                              tooltip: 'My QR Code',
                              icon: huge.HugeIcons.strokeRoundedQrCode01,
                              onPressed: () => _showQrCodeDialog(
                                name: effectiveName,
                                username: displayUsername,
                                profilePic: displayPic,
                              ),
                            ),
                            SizedBox(width: context.dp(8)),
                            _HeaderIconButton(
                              tooltip: 'Settings',
                              icon: huge.HugeIcons.strokeRoundedSettings01,
                              onPressed: _openSettings,
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Hero Identity Card
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          context.dp(16),
                          context.dp(8),
                          context.dp(16),
                          context.dp(14),
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(context.dp(22)),
                            border: Border.all(
                              color: AppColors.dividerColor(isDark),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.22 : 0.04,
                                ),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              // Subtle Header Banner + Overlapping Avatar
                              Stack(
                                alignment: Alignment.bottomCenter,
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    height: context.dp(72),
                                    margin: EdgeInsets.only(
                                      bottom: context.dp(42),
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: isDark
                                            ? [
                                                AppColors.darkSurfaceContainerHigh,
                                                AppColors.darkChatListSurface,
                                              ]
                                            : [
                                                AppColors.lightSurfaceContainerHighest,
                                                AppColors.lightChatListSurface,
                                              ],
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Semantics(
                                          button: true,
                                          label: displayPic.isNotEmpty
                                              ? 'View profile photo'
                                              : 'Add profile photo',
                                          child: GestureDetector(
                                            onTap: () {
                                              if (displayPic.isNotEmpty) {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (context) =>
                                                        FullScreenProfilePicPage(
                                                          imageUrl: displayPic,
                                                          heroTag:
                                                              'profile_pic_hero_current_user',
                                                        ),
                                                  ),
                                                );
                                              } else {
                                                _navigateToEditProfileScreen(
                                                  name: displayName,
                                                  username: displayUsername,
                                                  bio: displayBio,
                                                  profilePic: displayPic,
                                                  cloudinaryPublicId:
                                                      displayPublicId,
                                                );
                                              }
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color:
                                                    colorScheme.surfaceContainer,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: colorScheme.primary
                                                        .withValues(
                                                          alpha: 0.18,
                                                        ),
                                                    blurRadius: 18,
                                                    offset: const Offset(0, 6),
                                                  ),
                                                ],
                                              ),
                                              child: Hero(
                                                tag:
                                                    'profile_pic_hero_current_user',
                                                child: CircleAvatar(
                                                  radius: context.dp(40),
                                                  backgroundColor: colorScheme
                                                      .primaryContainer,
                                                  backgroundImage:
                                                      _resolveImageProvider(
                                                        displayPic,
                                                      ),
                                                  child: displayPic.isEmpty
                                                      ? Text(
                                                          initials,
                                                          style: TextStyle(
                                                            fontSize: context
                                                                .sp(28),
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: colorScheme
                                                                .onPrimaryContainer,
                                                          ),
                                                        )
                                                      : null,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 2,
                                          right: 2,
                                          child: Material(
                                            color: colorScheme.primary,
                                            shape: CircleBorder(
                                              side: BorderSide(
                                                color: colorScheme
                                                    .surfaceContainer,
                                                width: 3,
                                              ),
                                            ),
                                            child: InkWell(
                                              customBorder:
                                                  const CircleBorder(),
                                              onTap: () =>
                                                  _navigateToEditProfileScreen(
                                                    name: displayName,
                                                    username: displayUsername,
                                                    bio: displayBio,
                                                    profilePic: displayPic,
                                                    cloudinaryPublicId:
                                                        displayPublicId,
                                                  ),
                                              child: Tooltip(
                                                message: 'Edit profile photo',
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    8,
                                                  ),
                                                  child: Icon(
                                                    Icons.camera_alt_rounded,
                                                    size: 16,
                                                    color:
                                                        colorScheme.onPrimary,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  context.dp(16),
                                  context.dp(10),
                                  context.dp(16),
                                  context.dp(16),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      effectiveName,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: context.sp(20),
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    if (displayUsername.trim().isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      InkWell(
                                        onTap: () => _copyToClipboard(
                                          '@${displayUsername.trim()}',
                                          '@${displayUsername.trim()}',
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          20,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme.primary
                                                .withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  '@${displayUsername.trim()}',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: colorScheme.primary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              huge.HugeIcon(
                                                icon: huge
                                                    .HugeIcons
                                                    .strokeRoundedCopy01,
                                                color: colorScheme.primary,
                                                size: 14,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    InkWell(
                                      onTap: displayBio.trim().isEmpty
                                          ? () => _navigateToEditProfileScreen(
                                              name: displayName,
                                              username: displayUsername,
                                              bio: displayBio,
                                              profilePic: displayPic,
                                              cloudinaryPublicId:
                                                  displayPublicId,
                                            )
                                          : null,
                                      borderRadius: BorderRadius.circular(14),
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colorScheme.surfaceContainerHigh
                                              .withValues(alpha: 0.65),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Text(
                                          displayBio.trim().isNotEmpty
                                              ? displayBio.trim()
                                              : 'Add a short bio so friends know a bit about you.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            height: 1.45,
                                            fontStyle: displayBio.trim().isEmpty
                                                ? FontStyle.italic
                                                : FontStyle.normal,
                                            color: displayBio.trim().isNotEmpty
                                                ? colorScheme.onSurface
                                                      .withValues(alpha: 0.88)
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 20),

                                    // Action Buttons Row
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 3,
                                          child: FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                              padding: EdgeInsets.symmetric(
                                                vertical: context.dp(12),
                                                horizontal: context.dp(10),
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      context.dp(14),
                                                    ),
                                              ),
                                            ),
                                            onPressed: () =>
                                                _navigateToEditProfileScreen(
                                                  name: displayName,
                                                  username: displayUsername,
                                                  bio: displayBio,
                                                  profilePic: displayPic,
                                                  cloudinaryPublicId:
                                                      displayPublicId,
                                                ),
                                            icon: huge.HugeIcon(
                                              icon: huge
                                                  .HugeIcons
                                                  .strokeRoundedEdit02,
                                              color: colorScheme.onPrimary,
                                              size: context.dp(17),
                                            ),
                                            label: Text(
                                              'Edit Profile',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: context.sp(14),
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: context.dp(8)),
                                        Expanded(
                                          flex: 2,
                                          child: FilledButton.tonalIcon(
                                            style: FilledButton.styleFrom(
                                              padding: EdgeInsets.symmetric(
                                                vertical: context.dp(12),
                                                horizontal: context.dp(10),
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      context.dp(14),
                                                    ),
                                              ),
                                            ),
                                            onPressed: () => _showQrCodeDialog(
                                              name: effectiveName,
                                              username: displayUsername,
                                              profilePic: displayPic,
                                            ),
                                            icon: huge.HugeIcon(
                                              icon: huge
                                                  .HugeIcons
                                                  .strokeRoundedQrCode01,
                                              color: colorScheme
                                                  .onSecondaryContainer,
                                              size: context.dp(17),
                                            ),
                                            label: Text(
                                              'Share',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: context.sp(14),
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Connections & Privacy Section
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionLabel(label: 'CONNECTIONS & PRIVACY'),
                            SizedBox(height: context.dp(6)),
                            _GroupedCard(
                              isDark: isDark,
                              children: [
                                _ProfileActionTile(
                                  icon: huge.HugeIcons.strokeRoundedUserGroup,
                                  iconColor: colorScheme.primary,
                                  title: 'Friends',
                                  subtitle: friendCount == 1
                                      ? '1 friend connected'
                                      : '$friendCount friends connected',
                                  trailingBadge: '$friendCount',
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const ContactScreen(),
                                      ),
                                    );
                                  },
                                ),
                                Divider(
                                  height: 1,
                                  indent: context.dp(60),
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                                _ProfileActionTile(
                                  icon: huge
                                      .HugeIcons
                                      .strokeRoundedSecurityValidation,
                                  iconColor: AppColors.onlineSuccess,
                                  title: 'Profile Privacy',
                                  subtitle:
                                      'Photo, last seen, about & blocked contacts',
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            const ProfileManage(),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    SliverToBoxAdapter(child: SizedBox(height: context.dp(14))),

                    // Account Details Section
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionLabel(label: 'ACCOUNT'),
                            SizedBox(height: context.dp(6)),
                            _GroupedCard(
                              isDark: isDark,
                              children: [
                                if (email.isNotEmpty) ...[
                                  _ProfileInfoTile(
                                    icon: huge.HugeIcons.strokeRoundedMail01,
                                    label: 'Email',
                                    value: email,
                                    onTap: () =>
                                        _copyToClipboard(email, 'email'),
                                  ),
                                  Divider(
                                    height: 1,
                                    indent: context.dp(60),
                                    color: colorScheme.outlineVariant
                                        .withValues(alpha: 0.5),
                                  ),
                                ],
                                _ProfileInfoTile(
                                  icon: huge.HugeIcons.strokeRoundedLink01,
                                  label: 'Profile Link',
                                  value: 'cuqter.com/$profileSlug',
                                  onTap: () => _copyToClipboard(
                                    'https://cuqter.com/$profileSlug',
                                    'profile link',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    SliverToBoxAdapter(child: SizedBox(height: context.dp(88))),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final String tooltip;
  final dynamic icon;
  final VoidCallback onPressed;

  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: huge.HugeIcon(
          icon: icon,
          color: colorScheme.onSurface,
          size: 20,
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _GroupedCard extends StatelessWidget {
  final List<Widget> children;
  final bool isDark;

  const _GroupedCard({required this.children, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.45 : 0.85,
          ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _ProfileActionTile extends StatelessWidget {
  final dynamic icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String? trailingBadge;
  final VoidCallback onTap;

  const _ProfileActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.trailingBadge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(14),
          vertical: context.dp(10),
        ),
        child: Row(
          children: [
            Container(
              width: context.dp(36),
              height: context.dp(36),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
              child: Center(
                child: huge.HugeIcon(
                  icon: icon,
                  color: iconColor,
                  size: context.dp(18),
                ),
              ),
            ),
            SizedBox(width: context.dp(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(14.5),
                      fontWeight: FontWeight.w700,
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
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (trailingBadge != null) ...[
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(8),
                  vertical: context.dp(3),
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(context.dp(10)),
                ),
                child: Text(
                  trailingBadge!,
                  textScaler: context.clampedTextScaler(maxScale: 1.15),
                  style: TextStyle(
                    fontSize: context.sp(12),
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ),
              SizedBox(width: context.dp(6)),
            ],
            huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedArrowRight01,
              color: colorScheme.onSurfaceVariant,
              size: context.dp(17),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileInfoTile extends StatelessWidget {
  final dynamic icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _ProfileInfoTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(14),
          vertical: context.dp(10),
        ),
        child: Row(
          children: [
            Container(
              width: context.dp(36),
              height: context.dp(36),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
              child: Center(
                child: huge.HugeIcon(
                  icon: icon,
                  color: colorScheme.onSurfaceVariant,
                  size: context.dp(18),
                ),
              ),
            ),
            SizedBox(width: context.dp(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: context.sp(11.5),
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(14),
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedCopy01,
              color: colorScheme.onSurfaceVariant,
              size: context.dp(16),
            ),
          ],
        ),
      ),
    );
  }
}
