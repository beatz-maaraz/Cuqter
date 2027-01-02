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
  Stream<DocumentSnapshot>? _userDocStream;

  @override
  void initState() {
    super.initState();
    final user = _auth.currentUser;
    _name = user?.displayName ?? '';
    if (user != null) {
      _userDocStream = _firestore.collection('users').doc(user.uid).snapshots();
    }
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
      return ResizeImage(
        CachedNetworkImageProvider(path),
        width: 256,
        height: 256,
      );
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
        stream: _userDocStream,
        builder: (context, snapshot) {
          var displayName = _name;
          var displayUsername = _username;
          var displayBio = _bio;
          var displayPic = _selectedProfilePic;
          var displayPublicId = _currentCloudinaryPublicId;
          var isPrivate = false;
          var displayVirtualNumber = '';
          var showVirtualNumber = false;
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
              isPrivate =
                  (data['isPrivate'] == true) ||
                  (data['privacy_is_private'] == true);
              displayVirtualNumber = (data['virtualPhoneNumber'] ?? '')
                  .toString()
                  .trim();
              showVirtualNumber = data['showVirtualNumber'] == true;
              contacts = data['contacts'] as List<dynamic>? ?? [];
            }
          }
          final visibleVirtualNumber =
              displayVirtualNumber.isNotEmpty && showVirtualNumber
              ? displayVirtualNumber
              : '';

          final friendCount = contacts
              .whereType<String>()
              .where((id) => id.trim().isNotEmpty && id != user?.uid)
              .toSet()
              .length;

          final effectiveName = displayName.trim().isNotEmpty
              ? displayName.trim()
              : 'Cuqter User';
          final initials = effectiveName[0].toUpperCase();

          final textMain = AppColors.textMain(isDark);
          final textMuted = AppColors.textMuted(isDark);
          final cardBg = AppColors.surfaceCard(isDark);
          final elevatedBg = AppColors.elevatedSurface(isDark);
          final dividerColor = AppColors.dividerColor(isDark);
          final inverseFg = isDark
              ? AppColors.darkBackground
              : AppColors.lightBackground;

          return SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top Bar
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        context.dp(16),
                        context.dp(10),
                        context.dp(16),
                        context.dp(4),
                      ),
                      child: Row(
                        children: [
                          Text(
                            'Profile',
                            style: TextStyle(
                              fontSize: context.sp(23),
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                              color: textMain,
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

                    // Centered Redesigned Profile Body
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            context.dp(16),
                            context.dp(8),
                            context.dp(16),
                            widget.isDesktop ? context.dp(16) : context.dp(74),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Identity Card (minimalist monochrome)
                              Container(
                                padding: EdgeInsets.fromLTRB(
                                  context.dp(18),
                                  context.dp(22),
                                  context.dp(18),
                                  context.dp(18),
                                ),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(
                                    context.dp(22),
                                  ),
                                  border: Border.all(color: dividerColor),
                                ),
                                child: Column(
                                  children: [
                                    // Centered Avatar with monochrome ring + camera badge
                                    Stack(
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
                                              padding: EdgeInsets.all(
                                                context.dp(3),
                                              ),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: dividerColor,
                                                  width: 1.5,
                                                ),
                                              ),
                                              child: Hero(
                                                tag:
                                                    'profile_pic_hero_current_user',
                                                child: CircleAvatar(
                                                  radius: context.dp(42),
                                                  backgroundColor: elevatedBg,
                                                  backgroundImage:
                                                      _resolveImageProvider(
                                                        displayPic,
                                                      ),
                                                  onBackgroundImageError:
                                                      displayPic.isNotEmpty
                                                      ? (_, _) {}
                                                      : null,
                                                  child: displayPic.isEmpty
                                                      ? Text(
                                                          initials,
                                                          style: TextStyle(
                                                            fontSize: context
                                                                .sp(28),
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: textMain,
                                                          ),
                                                        )
                                                      : null,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 0,
                                          right: 0,
                                          child: Material(
                                            color: textMain,
                                            shape: CircleBorder(
                                              side: BorderSide(
                                                color: cardBg,
                                                width: 2.5,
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
                                                  padding: EdgeInsets.all(
                                                    context.dp(7),
                                                  ),
                                                  child: Icon(
                                                    Icons.camera_alt_rounded,
                                                    size: context.dp(14),
                                                    color: inverseFg,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: context.dp(14)),
                                    Text(
                                      effectiveName,
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: context.sp(21),
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.4,
                                        color: textMain,
                                      ),
                                    ),
                                    if (displayUsername.trim().isNotEmpty ||
                                        visibleVirtualNumber.isNotEmpty ||
                                        isPrivate) ...[
                                      SizedBox(height: context.dp(6)),
                                      Wrap(
                                        alignment: WrapAlignment.center,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: context.dp(6),
                                        runSpacing: context.dp(6),
                                        children: [
                                          if (displayUsername.trim().isNotEmpty)
                                            InkWell(
                                              onTap: () => _copyToClipboard(
                                                '@${displayUsername.trim()}',
                                                '@${displayUsername.trim()}',
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    context.dp(20),
                                                  ),
                                              child: Container(
                                                padding: EdgeInsets.symmetric(
                                                  horizontal: context.dp(11),
                                                  vertical: context.dp(4),
                                                ),
                                                decoration: BoxDecoration(
                                                  color: elevatedBg,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        context.dp(20),
                                                      ),
                                                  border: Border.all(
                                                    color: dividerColor,
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        '@${displayUsername.trim()}',
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: context.sp(
                                                            12,
                                                          ),
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: textMuted,
                                                        ),
                                                      ),
                                                    ),
                                                    SizedBox(
                                                      width: context.dp(5),
                                                    ),
                                                    huge.HugeIcon(
                                                      icon: huge
                                                          .HugeIcons
                                                          .strokeRoundedCopy01,
                                                      color: textMuted,
                                                      size: context.dp(12.5),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          if (visibleVirtualNumber.isNotEmpty)
                                            InkWell(
                                              onTap: () => _copyToClipboard(
                                                visibleVirtualNumber,
                                                visibleVirtualNumber,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    context.dp(20),
                                                  ),
                                              child: Container(
                                                padding: EdgeInsets.symmetric(
                                                  horizontal: context.dp(11),
                                                  vertical: context.dp(4),
                                                ),
                                                decoration: BoxDecoration(
                                                  color: elevatedBg,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        context.dp(20),
                                                      ),
                                                  border: Border.all(
                                                    color: dividerColor,
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    huge.HugeIcon(
                                                      icon: huge
                                                          .HugeIcons
                                                          .strokeRoundedCall02,
                                                      size: context.dp(12.5),
                                                      color: textMuted,
                                                      strokeWidth: 1.9,
                                                    ),
                                                    SizedBox(
                                                      width: context.dp(5),
                                                    ),
                                                    Flexible(
                                                      child: Text(
                                                        visibleVirtualNumber,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: context.sp(
                                                            12,
                                                          ),
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: textMuted,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          if (isPrivate)
                                            Container(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: context.dp(9),
                                                vertical: context.dp(4),
                                              ),
                                              decoration: BoxDecoration(
                                                color: textMain.withValues(
                                                  alpha: isDark ? 0.12 : 0.08,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      context.dp(20),
                                                    ),
                                                border: Border.all(
                                                  color: dividerColor,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  huge.HugeIcon(
                                                    icon: huge
                                                        .HugeIcons
                                                        .strokeRoundedLockPassword,
                                                    color: textMain,
                                                    size: context.dp(12),
                                                  ),
                                                  SizedBox(
                                                    width: context.dp(4),
                                                  ),
                                                  Text(
                                                    'Private',
                                                    style: TextStyle(
                                                      fontSize: context.sp(
                                                        11.5,
                                                      ),
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: textMain,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                    SizedBox(height: context.dp(10)),
                                    GestureDetector(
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
                                      child: Text(
                                        displayBio.trim().isNotEmpty
                                            ? displayBio.trim()
                                            : 'Tap to add a short bio',
                                        textAlign: TextAlign.center,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: context.sp(13),
                                          height: 1.4,
                                          fontStyle: displayBio.trim().isEmpty
                                              ? FontStyle.italic
                                              : FontStyle.normal,
                                          color: displayBio.trim().isNotEmpty
                                              ? textMain.withValues(alpha: 0.85)
                                              : textMuted,
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: context.dp(16)),
                                    SizedBox(
                                      width: double.infinity,
                                      height: context.dp(42),
                                      child: FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: textMain,
                                          foregroundColor: inverseFg,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              context.dp(13),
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
                                          color: inverseFg,
                                          size: context.dp(16),
                                        ),
                                        label: Text(
                                          'Edit Profile',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: context.sp(13),
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              SizedBox(height: context.dp(14)),

                              // Connections & Privacy Card
                              _GroupedCard(
                                isDark: isDark,
                                children: [
                                  _ProfileActionTile(
                                    icon: huge.HugeIcons.strokeRoundedUserGroup,
                                    iconColor: textMain,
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
                                    indent: context.dp(62),
                                    color: dividerColor,
                                  ),
                                  _ProfileActionTile(
                                    icon: huge
                                        .HugeIcons
                                        .strokeRoundedSecurityValidation,
                                    iconColor: textMain,
                                    title: 'Profile Privacy',
                                    subtitle: isPrivate
                                        ? 'Private · Hidden from search & others'
                                        : 'Public · Photo, last seen & blocked',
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
                    ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: AppColors.surfaceCard(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.dp(12)),
        side: BorderSide(color: AppColors.dividerColor(isDark)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(context.dp(12)),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: context.dp(38),
            height: context.dp(38),
            child: Center(
              child: huge.HugeIcon(
                icon: icon,
                color: AppColors.textMain(isDark),
                size: context.dp(18),
              ),
            ),
          ),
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
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard(isDark),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(color: AppColors.dividerColor(isDark)),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final dividerColor = AppColors.dividerColor(isDark);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(14),
          vertical: context.dp(11),
        ),
        child: Row(
          children: [
            Container(
              width: context.dp(36),
              height: context.dp(36),
              decoration: BoxDecoration(
                color: elevatedBg,
                borderRadius: BorderRadius.circular(context.dp(10)),
                border: Border.all(color: dividerColor),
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
                      fontSize: context.sp(14),
                      fontWeight: FontWeight.w700,
                      color: textMain,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(11.5),
                      color: textMuted,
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
                  color: elevatedBg,
                  borderRadius: BorderRadius.circular(context.dp(10)),
                  border: Border.all(color: dividerColor),
                ),
                child: Text(
                  trailingBadge!,
                  textScaler: context.clampedTextScaler(maxScale: 1.15),
                  style: TextStyle(
                    fontSize: context.sp(11.5),
                    fontWeight: FontWeight.w700,
                    color: textMain,
                  ),
                ),
              ),
              SizedBox(width: context.dp(6)),
            ],
            huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedArrowRight01,
              color: textMuted,
              size: context.dp(16),
            ),
          ],
        ),
      ),
    );
  }
}
