import 'package:cuqter/Account/login.dart';
import 'package:cuqter/main.dart';
import 'package:cuqter/Screen/profile/profilemanage.dart';
import 'package:flutter/material.dart';
import 'package:cuqter/resources/auth_method.dart';
import 'package:cuqter/services/session_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cuqter/Screen/profile/edit_profile_screen.dart';
import 'package:cuqter/Screen/settings/chat_settings_page.dart';
import 'package:cuqter/Screen/settings/security_settings_page.dart';
import 'package:cuqter/Screen/settings/notification_settings_page.dart';
import 'package:cuqter/Screen/settings/about_page.dart';
import 'package:cuqter/Screen/settings/app_update_hub_page.dart';
import 'package:cuqter/Screen/settings/storage_settings_page.dart';
import 'package:cuqter/Screen/settings/appearance_settings_page.dart';
import 'package:cuqter/Screen/settings/network_usage_page.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

class SettingsPage extends StatefulWidget {
  final bool isDialog;
  final bool isDesktop;
  const SettingsPage({
    super.key,
    this.isDialog = false,
    this.isDesktop = false,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _name = 'User';
  String _email = '';
  String _profilepic = '';
  String _username = '';
  String _bio = '';
  String? _cloudinaryPublicId;
  final bool _isLoading = false;
  int _selectedSettingIndex = 4; // Default to Appearance
  late final Future<PackageInfo> _packageInfoFuture;

  @override
  void initState() {
    super.initState();
    _packageInfoFuture = PackageInfo.fromPlatform();
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _name = user.displayName ?? 'User';
      _email = user.email ?? '';
    }
    _loadCachedProfile();
    _loadUserData();
  }

  Future<void> _loadCachedProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? cachedName = prefs.getString('cached_profile_name');
      final String? cachedPic = prefs.getString('cached_profile_pic');
      final String? cachedBio = prefs.getString('cached_profile_bio');
      final String? cachedPublicId = prefs.getString(
        'cached_cloudinary_public_id',
      );

      if (mounted) {
        setState(() {
          if (cachedName != null && cachedName.isNotEmpty) {
            _name = cachedName;
          }
          if (cachedPic != null && cachedPic.isNotEmpty) {
            _profilepic = cachedPic;
          }
          if (cachedBio != null) {
            _bio = cachedBio;
          }
          if (cachedPublicId != null) {
            _cloudinaryPublicId = cachedPublicId;
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading cached profile in settings: $e');
    }
  }

  Future<void> _loadUserData() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (mounted) {
          setState(() {
            if (doc.exists) {
              _name = doc.data()?['name'] ?? 'User';
              _profilepic = doc.data()?['profilepic'] ?? '';
              _username = doc.data()?['username'] ?? '';
              _bio = doc.data()?['bio'] ?? '';
              _cloudinaryPublicId = doc.data()?['cloudinary_public_id'];
            }
            _email = user.email ?? '';
          });
        }

        // Cache the latest Firestore data
        if (doc.exists) {
          final String name = doc.data()?['name'] ?? 'User';
          final String profilepic = doc.data()?['profilepic'] ?? '';
          final String bio = doc.data()?['bio'] ?? '';
          final String? cloudinaryPublicId = doc
              .data()?['cloudinary_public_id'];

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('cached_profile_name', name);
          await prefs.setString('cached_profile_bio', bio);
          await prefs.setString('cached_profile_pic', profilepic);
          if (cloudinaryPublicId != null) {
            await prefs.setString(
              'cached_cloudinary_public_id',
              cloudinaryPublicId,
            );
          } else {
            await prefs.remove('cached_cloudinary_public_id');
          }
        }
      }
    } catch (e) {
      // Handle error conceptually
    }
  }

  Future<T?> _pushSmoothRoute<T>(Widget targetPage) {
    return Navigator.push<T>(
      context,
      PageRouteBuilder<T>(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, animation, secondaryAnimation) => targetPage,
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
  }

  Widget _buildDetailContent() {
    switch (_selectedSettingIndex) {
      case 0:
        return const ProfileManage();
      case 1:
        return const NotificationSettingsPage();
      case 2:
        return const SecuritySettingsPage(
          key: ValueKey('security_only'),
          initialTab: 1,
          singleSectionOnly: true,
        );
      case 9:
        return const SecuritySettingsPage(
          key: ValueKey('account_only'),
          initialTab: 0,
          singleSectionOnly: true,
        );
      case 3:
        return const ChatSettingsPage();
      case 4:
        return const AppearanceSettingsPage();
      case 5:
        return const StorageSettingsPage();
      case 6:
        return const NetworkUsagePage();
      case 7:
        return const AboutPage();
      case 8:
        return const AppUpdateHubPage();
      default:
        return const AppearanceSettingsPage();
    }
  }

  Widget _buildSettingsList(ColorScheme colorScheme, bool isDesktop) {
    return ListView(
      padding: EdgeInsets.symmetric(horizontal: context.dp(14)),
      children: [
        SizedBox(height: context.dp(12)),
        _buildProfileHeader(colorScheme),
        SizedBox(height: context.dp(18)),
        _buildSectionLabel(context, 'ACCOUNT PREFERENCES'),
        SizedBox(height: context.dp(6)),
        _buildGroupedSection(
          children: [
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedUser,
              title: 'Profile Manage',
              subtitle: 'Privacy, visibility & blocked contacts',
              settingIndex: 0,
              isDesktop: isDesktop,
              onTap: () {
                _pushSmoothRoute(
                  const ProfileManage(),
                ).then((_) => _loadUserData());
              },
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedNotification01,
              title: 'Notifications',
              subtitle: 'Tone and frequency control',
              settingIndex: 1,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(const NotificationSettingsPage()),
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedUserAccount,
              title: 'Account',
              subtitle: 'Privacy, virtual number & session info',
              settingIndex: 9,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(
                const SecuritySettingsPage(
                  initialTab: 0,
                  singleSectionOnly: true,
                ),
              ),
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedSecurityValidation,
              title: 'Security',
              subtitle: 'Password, two-step PIN & app lock',
              settingIndex: 2,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(
                const SecuritySettingsPage(
                  initialTab: 1,
                  singleSectionOnly: true,
                ),
              ),
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedBubbleChat,
              title: 'Chats',
              subtitle: 'Wallpaper, preferences and history',
              settingIndex: 3,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(const ChatSettingsPage()),
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedPaintBoard,
              title: 'Appearance',
              subtitle: 'Dark mode, custom colors, text size',
              settingIndex: 4,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(const AppearanceSettingsPage()),
            ),
          ],
        ),
        SizedBox(height: context.dp(18)),
        _buildSectionLabel(context, 'STORAGE & DATA'),
        SizedBox(height: context.dp(6)),
        _buildGroupedSection(
          children: [
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedHardDrive,
              title: 'Storage & Data',
              subtitle: 'Network usage, cache and downloads',
              settingIndex: 5,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(const StorageSettingsPage()),
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedUpload01,
              title: 'Network Usage',
              subtitle: 'Detailed messaging and calling statistics',
              settingIndex: 6,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(const NetworkUsagePage()),
            ),
          ],
        ),
        SizedBox(height: context.dp(18)),
        _buildSectionLabel(context, 'ABOUT'),
        SizedBox(height: context.dp(6)),
        _buildGroupedSection(
          children: [
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedHelpCircle,
              title: 'About Cuqter',
              subtitle: 'Help, FAQ, and app details',
              settingIndex: 7,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(const AboutPage()),
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedDownload04,
              title: 'App Update',
              subtitle: 'Check for updates & release notes',
              settingIndex: 8,
              isDesktop: isDesktop,
              onTap: () => _pushSmoothRoute(const AppUpdateHubPage()),
            ),
            _buildSettingsTile(
              icon: huge.HugeIcons.strokeRoundedShare01,
              title: 'Share Cuqter',
              subtitle: 'Invite friends to chat on Cuqter',
              onTap: () {
                SharePlus.instance.share(
                  ShareParams(
                    text:
                        'Hey! I am using Cuqter to chat and share media securely. Download it now to connect with me! https://cuqter.com',
                  ),
                );
              },
            ),
          ],
        ),
        SizedBox(height: context.dp(24)),
        _buildSignOutButton(context, colorScheme),
        SizedBox(height: context.dp(14)),
        Center(
          child: FutureBuilder<PackageInfo>(
            future: _packageInfoFuture,
            builder: (context, snapshot) {
              final version = (snapshot.hasData && snapshot.data != null)
                  ? snapshot.data!.version
                  : '1.4.21';
              return Text(
                'VERSION $version • CUQTER UI',
                style: TextStyle(
                  fontSize: 10,
                  color: colorScheme.onSurface.withValues(alpha: 0.4),
                  letterSpacing: 1.2,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktopMode = widget.isDesktop || constraints.maxWidth > 800;

        if (isDesktopMode) {
          return Scaffold(
            backgroundColor: colorScheme.surfaceContainerLowest,
            body: SafeArea(
              child: Row(
                children: [
                  // Pane 1: Master List
                  SizedBox(
                    width: (constraints.maxWidth * 0.32).clamp(240.0, 340.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainer,
                        border: Border(
                          right: BorderSide(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.3,
                            ),
                            width: 1,
                          ),
                        ),
                      ),
                      child: Column(
                        children: [
                          AppBar(
                            title: Text(
                              'Settings',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            centerTitle: false,
                            backgroundColor: Colors.transparent,
                            elevation: 0,
                            automaticallyImplyLeading: !widget.isDesktop,
                          ),
                          Expanded(
                            child: _isLoading
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : _buildSettingsList(colorScheme, true),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Pane 2: Detail
                  Expanded(
                    child: Container(
                      color: colorScheme.surfaceContainerLowest,
                      child: _buildDetailContent(),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Mobile layout
        return Scaffold(
          backgroundColor: colorScheme.surface,
          appBar: AppBar(
            title: Text(
              'Settings',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            centerTitle: true,
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: widget.isDialog
                ? IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () =>
                        Navigator.of(context, rootNavigator: true).pop(),
                  )
                : null,
            iconTheme: IconThemeData(color: colorScheme.onSurface),
          ),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: _buildSettingsList(colorScheme, false),
                  ),
                ),
        );
      },
    );
  }

  Widget _buildProfileHeader(ColorScheme colorScheme) {
    return GestureDetector(
      onTap: () {
        _pushSmoothRoute(
          EditProfileScreen(
            initialName: _name,
            initialUsername: _username,
            initialBio: _bio,
            initialProfilePic: _profilepic,
            initialCloudinaryPublicId: _cloudinaryPublicId,
          ),
        ).then((_) => _loadUserData());
      },
      child: Container(
        padding: EdgeInsets.all(context.dp(14)),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(context.dp(18)),
          border: Border.all(
            color: AppColors.dividerColor(
              Theme.of(context).brightness == Brightness.dark,
            ),
          ),
        ),
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: context.dp(28),
                  backgroundColor: colorScheme.primaryContainer,
                  backgroundImage: _profilepic.isNotEmpty
                      ? (_profilepic.startsWith('http')
                            ? ResizeImage(
                                CachedNetworkImageProvider(_profilepic),
                                width: 160,
                                height: 160,
                              )
                            : AssetImage(_profilepic) as ImageProvider)
                      : null,
                  child: _profilepic.isEmpty
                      ? Text(
                          _name.isNotEmpty ? _name[0].toUpperCase() : '?',
                          style: TextStyle(
                            fontSize: context.sp(20),
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        )
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: colorScheme.surface, width: 2),
                    ),
                    child: Icon(
                      Icons.edit,
                      size: context.dp(11),
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(width: context.dp(14)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(17),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    _email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: context.sp(12.5),
                      color: colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  SizedBox(height: context.dp(6)),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.dp(8),
                      vertical: context.dp(3),
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(context.dp(8)),
                    ),
                    child: Text(
                      'ACTIVE USER',
                      textScaler: context.clampedTextScaler(maxScale: 1.15),
                      style: TextStyle(
                        fontSize: context.sp(9.5),
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: context.dp(8)),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedQrCode01,
                color: colorScheme.primary,
                size: context.dp(24),
              ),
              onPressed: () {
                _showQrCodeDialog(context, colorScheme);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showQrCodeDialog(BuildContext context, ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    // Use username-based URL if available, fallback to uid
    final profileSlug = _username.isNotEmpty ? _username : uid;
    final qrData = 'https://cuqter.com/$profileSlug';
    final GlobalKey qrKey = GlobalKey();
    UniqueKey refreshKey = UniqueKey();

    final qrSize = (MediaQuery.sizeOf(context).shortestSide * 0.44).clamp(
      140.0,
      200.0,
    );

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          return Dialog(
            backgroundColor: AppColors.modalSurface(isDark),
            insetPadding: EdgeInsets.symmetric(
              horizontal: context.dp(20),
              vertical: context.dp(24),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(context.dp(22)),
              side: BorderSide(
                color: AppColors.modalBorder(isDark),
                width: 1.25,
              ),
            ),
            child: ConstrainedBox(
              constraints: Responsive.dialogConstraints(context, maxWidth: 400),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(context.dp(20)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'My QR Code',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: context.sp(18),
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.refresh, size: context.dp(20)),
                          onPressed: () {
                            setState(() {
                              refreshKey = UniqueKey();
                            });
                          },
                        ),
                      ],
                    ),
                    SizedBox(height: context.dp(6)),
                    Text(
                      'Scan this code to add me on Cuqter',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: context.sp(12),
                        color: colorScheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    SizedBox(height: context.dp(16)),
                    // QR Code container
                    RepaintBoundary(
                      key: qrKey,
                      child: Container(
                        padding: EdgeInsets.all(context.dp(12)),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(context.dp(20)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(context.dp(12)),
                          child: SizedBox(
                            key: refreshKey,
                            width: qrSize,
                            height: qrSize,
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
                                if (_profilepic.isNotEmpty)
                                  Container(
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                    ),
                                    padding: EdgeInsets.all(context.dp(3)),
                                    child: CircleAvatar(
                                      radius: context.dp(18),
                                      backgroundImage:
                                          _profilepic.startsWith('http')
                                          ? CachedNetworkImageProvider(
                                              _profilepic,
                                            )
                                          : AssetImage(_profilepic)
                                                as ImageProvider,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: context.dp(10)),
                    // Profile link
                    GestureDetector(
                      onTap: () async {
                        try {
                          final boundary =
                              qrKey.currentContext?.findRenderObject()
                                  as RenderRepaintBoundary?;
                          if (boundary != null) {
                            final image = await boundary.toImage(
                              pixelRatio: 3.0,
                            );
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
                                text: 'Add me on Cuqter! $qrData',
                              ),
                            );
                          } else {
                            SharePlus.instance.share(
                              ShareParams(text: 'Add me on Cuqter! $qrData'),
                            );
                          }
                        } catch (e) {
                          SharePlus.instance.share(
                            ShareParams(text: 'Add me on Cuqter! $qrData'),
                          );
                        }
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(12),
                          vertical: context.dp(8),
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.onSurface.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(context.dp(14)),
                          border: Border.all(
                            color: colorScheme.outline.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedLink01,
                              color: colorScheme.primary,
                              size: context.dp(15),
                            ),
                            SizedBox(width: context.dp(6)),
                            Flexible(
                              child: Text(
                                qrData.replaceFirst('https://', ''),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: context.sp(12),
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: context.dp(14)),
                    // Profile summary
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: context.dp(18),
                          backgroundColor: colorScheme.primaryContainer,
                          backgroundImage: _profilepic.isNotEmpty
                              ? (_profilepic.startsWith('http')
                                    ? CachedNetworkImageProvider(_profilepic)
                                    : AssetImage(_profilepic) as ImageProvider)
                              : null,
                          child: _profilepic.isEmpty
                              ? Text(
                                  _name.isNotEmpty
                                      ? _name[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    fontSize: context.sp(12),
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onPrimaryContainer,
                                  ),
                                )
                              : null,
                        ),
                        SizedBox(width: context.dp(10)),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: context.sp(14),
                                ),
                              ),
                              if (_username.isNotEmpty)
                                Text(
                                  '@$_username',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: context.sp(12),
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                )
                              else
                                Text(
                                  _email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: context.sp(12),
                                    color: colorScheme.onSurface.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: context.dp(18)),
                    // Action buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: EdgeInsets.symmetric(
                                vertical: context.dp(10),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  context.dp(24),
                                ),
                              ),
                              side: BorderSide(
                                color: colorScheme.outline.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            onPressed: () => Navigator.pop(context),
                            icon: Icon(Icons.close, size: context.dp(16)),
                            label: const Text(
                              'Close',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        SizedBox(width: context.dp(10)),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colorScheme.primary,
                              foregroundColor: colorScheme.onPrimary,
                              padding: EdgeInsets.symmetric(
                                vertical: context.dp(10),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  context.dp(24),
                                ),
                              ),
                            ),
                            onPressed: () {
                              Navigator.pop(context);
                              SharePlus.instance.share(
                                ShareParams(text: 'Add me on Cuqter! $qrData'),
                              );
                            },
                            icon: Icon(
                              Icons.share_rounded,
                              size: context.dp(16),
                            ),
                            label: const Text(
                              'Share',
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
          );
        },
      ),
    );
  }

  Widget _buildSectionLabel(BuildContext context, String label) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4)),
      child: Text(
        label,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.bold,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  Widget _buildGroupedSection({required List<Widget> children}) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.dividerColor(isDark)),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildSettingsTile({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    required VoidCallback onTap,
    Color? iconColor,
    int? settingIndex,
    bool isDesktop = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final isSelected =
        isDesktop &&
        settingIndex != null &&
        _selectedSettingIndex == settingIndex;
    final themeIconColor = iconColor ?? colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: isSelected
            ? colorScheme.primary.withValues(alpha: 0.12)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(14)),
          side: BorderSide(
            color: isSelected
                ? colorScheme.primary.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          visualDensity: const VisualDensity(vertical: -1),
          contentPadding: EdgeInsets.symmetric(
            horizontal: context.dp(12),
            vertical: context.dp(2),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(14)),
          ),
          onTap: () {
            if (isDesktop && settingIndex != null) {
              setState(() {
                _selectedSettingIndex = settingIndex;
              });
            } else {
              onTap();
            }
          },
          leading: Container(
            padding: EdgeInsets.all(context.dp(7)),
            decoration: BoxDecoration(
              color: isSelected
                  ? colorScheme.primary
                  : themeIconColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: huge.HugeIcon(
              icon: icon,
              size: context.dp(18),
              color: isSelected ? colorScheme.onPrimary : themeIconColor,
            ),
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.sp(14.5),
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              color: isSelected ? colorScheme.primary : colorScheme.onSurface,
            ),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.sp(11.5),
              color: colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          trailing:
              trailing ??
              huge.HugeIcon(
                icon: huge.HugeIcons.strokeRoundedArrowRight01,
                size: context.dp(18),
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.onSurface.withValues(alpha: 0.3),
              ),
        ),
      ),
    );
  }

  Widget _buildSignOutButton(BuildContext context, ColorScheme colorScheme) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.errorContainer.withValues(alpha: 0.3),
          foregroundColor: colorScheme.error,
          elevation: 0,
          padding: EdgeInsets.symmetric(vertical: context.dp(12)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(14)),
          ),
        ),
        onPressed: () => _showSignOutDialog(context),
        icon: huge.HugeIcon(
          icon: huge.HugeIcons.strokeRoundedLogout01,
          color: colorScheme.error,
          size: context.dp(18),
        ),
        label: Text(
          'Sign Out',
          style: TextStyle(
            fontSize: context.sp(14),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  void _showSignOutDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(22)),
          side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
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
                    color: colorScheme.errorContainer.withValues(alpha: 0.25),
                    shape: BoxShape.circle,
                  ),
                  child: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedLogout01,
                    color: colorScheme.error,
                    size: context.dp(26),
                  ),
                ),
                SizedBox(height: context.dp(16)),
                Text(
                  'Sign Out?',
                  style: TextStyle(
                    fontSize: context.sp(19),
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMain(isDark),
                  ),
                ),
                SizedBox(height: context.dp(8)),
                Text(
                  'You\'re about to end your session. You\'ll need to enter your credentials again to access your account.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(13),
                    color: AppColors.textMuted(isDark),
                  ),
                ),
                SizedBox(height: context.dp(20)),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(
                        0xFF8B2D26,
                      ), // Matching the red from design
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(24)),
                      ),
                    ),
                    onPressed: () async {
                      final user = FirebaseAuth.instance.currentUser;
                      SessionService.isLocalSignOutInProgress = true;
                      Navigator.of(context).pop();

                      if (user != null) {
                        try {
                          await FirebaseFirestore.instance
                              .collection('users')
                              .doc(user.uid)
                              .update({
                                'isOnline': false,
                                'lastSeen': FieldValue.serverTimestamp(),
                              })
                              .timeout(const Duration(seconds: 2));
                        } catch (_) {}
                      }

                      await AuthMethod().signOut();

                      navigatorKey.currentState?.pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const Loginpage()),
                        (route) => false,
                      );
                    },
                    child: const Text(
                      'Sign Out',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                SizedBox(height: context.dp(8)),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: colorScheme.onSurface.withValues(
                        alpha: 0.05,
                      ),
                      foregroundColor: colorScheme.onSurface,
                      padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(24)),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.bold),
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
}
