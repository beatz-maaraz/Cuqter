import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cuqter/Screen/settings/blocked_contacts_page.dart';
import 'package:cuqter/Screen/settings/generate_phone_number_page.dart';
import 'package:cuqter/services/virtual_number_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/compact_switch.dart';

class ProfileManage extends StatefulWidget {
  const ProfileManage({super.key});

  @override
  State<ProfileManage> createState() => _ProfileManageState();
}

class _ProfileManageState extends State<ProfileManage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Privacy Settings State
  bool _isPrivateProfile = false;
  String _profilePhotoPrivacy = 'Everyone';
  String _lastSeenPrivacy = 'Everyone';
  String _aboutPrivacy = 'Everyone';
  String _statusPrivacy = 'My Contacts';
  String _phonePrivacy = 'Everyone';
  bool _hasVirtualNumber = false;

  @override
  void initState() {
    super.initState();
    _loadPrivacySettings();
  }

  Future<void> _loadPrivacySettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localPrivate = prefs.getBool('privacy_is_private') ?? false;
      if (mounted) {
        setState(() {
          _isPrivateProfile = localPrivate;
          _profilePhotoPrivacy =
              prefs.getString('privacy_profile_pic') ?? 'Everyone';
          _lastSeenPrivacy = prefs.getString('privacy_last_seen') ?? 'Everyone';
          _aboutPrivacy = prefs.getString('privacy_about') ?? 'Everyone';
          _statusPrivacy = prefs.getString('privacy_status') ?? 'My Contacts';
          _phonePrivacy = prefs.getString('privacy_phone') ?? 'Everyone';
        });
      }

      // Sync with Firestore so account privacy stays consistent across devices
      final user = _auth.currentUser;
      if (user != null) {
        final doc = await _firestore.collection('users').doc(user.uid).get();
        final data = doc.data();
        if (data != null && mounted) {
          final remotePrivate =
              (data['isPrivate'] as bool?) ??
              (data['privacy_is_private'] as bool?) ??
              localPrivate;
          final remotePhoto =
              (data['privacy_profile_pic'] as String?) ?? _profilePhotoPrivacy;
          final remoteLastSeen =
              (data['privacy_last_seen'] as String?) ?? _lastSeenPrivacy;
          final remoteAbout =
              (data['privacy_about'] as String?) ?? _aboutPrivacy;
          final remoteStatus =
              (data['privacy_status'] as String?) ?? _statusPrivacy;
          final remotePhone =
              (data['privacy_phone'] as String?) ?? _phonePrivacy;
          final hasNumber =
              VirtualNumberService.readAssignedNumber(data) != null;

          setState(() {
            _isPrivateProfile = remotePrivate;
            _profilePhotoPrivacy = remotePhoto;
            _lastSeenPrivacy = remoteLastSeen;
            _aboutPrivacy = remoteAbout;
            _statusPrivacy = remoteStatus;
            _phonePrivacy = remotePhone;
            _hasVirtualNumber = hasNumber;
          });

          await prefs.setBool('privacy_is_private', remotePrivate);
          await prefs.setString('privacy_profile_pic', remotePhoto);
          await prefs.setString('privacy_last_seen', remoteLastSeen);
          await prefs.setString('privacy_about', remoteAbout);
          await prefs.setString('privacy_status', remoteStatus);
          await prefs.setString('privacy_phone', remotePhone);
        }
      }
    } catch (e) {
      debugPrint('Error loading privacy settings: $e');
    }
  }

  Future<void> _togglePrivateProfile(bool isPrivate) async {
    setState(() => _isPrivateProfile = isPrivate);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('privacy_is_private', isPrivate);
      final user = _auth.currentUser;
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).set({
          'isPrivate': isPrivate,
          'privacy_is_private': isPrivate,
        }, SetOptions(merge: true));
      }
      if (mounted) {
        showCustomSnackBar(
          context,
          isPrivate
              ? 'Private profile on — hidden from search'
              : 'Public profile on — visible in search',
          type: SnackBarType.info,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      debugPrint('Error updating profile privacy: $e');
      if (mounted) {
        setState(() => _isPrivateProfile = !isPrivate);
        showCustomSnackBar(
          context,
          'Could not update profile privacy',
          type: SnackBarType.error,
        );
      }
    }
  }

  Future<void> _updatePrivacyPref(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
      final user = _auth.currentUser;
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).set({
          key: value,
        }, SetOptions(merge: true));
      }
      if (mounted) {
        showCustomSnackBar(
          context,
          'Privacy setting updated to $value',
          type: SnackBarType.info,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      debugPrint('Error updating privacy setting ($key): $e');
      if (mounted) {
        showCustomSnackBar(
          context,
          'Could not save privacy setting',
          type: SnackBarType.error,
        );
      }
    }
  }

  void _showVisibilityPicker(
    String title,
    String prefKey,
    String currentValue,
    ValueChanged<String> onSelected,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final options = ['Everyone', 'My Contacts', 'Nobody'];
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
      builder: (context) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: Responsive.dialogConstraints(
              context,
              maxWidth: 540,
              maxHeightFraction: 0.75,
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                vertical: context.dp(14),
                horizontal: context.dp(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: context.dp(36),
                      height: context.dp(4),
                      decoration: BoxDecoration(
                        color: colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  SizedBox(height: context.dp(12)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: context.dp(10)),
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: context.sp(17),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  SizedBox(height: context.dp(8)),
                  ...options.map((opt) {
                    final isSelected = opt == currentValue;
                    return ListTile(
                      dense: true,
                      visualDensity: const VisualDensity(vertical: -1),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: context.dp(10),
                        vertical: context.dp(2),
                      ),
                      title: Text(
                        opt,
                        style: TextStyle(
                          fontSize: context.sp(14),
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      trailing: isSelected
                          ? Icon(
                              Icons.check_circle,
                              color: colorScheme.primary,
                              size: context.dp(20),
                            )
                          : null,
                      onTap: () {
                        Navigator.pop(context);
                        onSelected(opt);
                        _updatePrivacyPref(prefKey, opt);
                      },
                    );
                  }),
                  SizedBox(height: context.dp(6)),
                ],
              ),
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
            size: 22,
            strokeWidth: 1.8,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Profile Manage',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: EdgeInsets.symmetric(
              horizontal: context.dp(12),
              vertical: context.dp(10),
            ),
            children: [
              // Section 1: ACCOUNT DISCOVERABILITY (Private / Public Profile)
              _buildSectionHeader('PROFILE TYPE'),
              SizedBox(height: context.dp(6)),
              _buildCardGroup([_buildPrivateProfileTile(colorScheme)]),

              SizedBox(height: context.dp(16)),

              // Section 2: PRIVACY & VISIBILITY
              _buildSectionHeader('PRIVACY & VISIBILITY'),
              SizedBox(height: context.dp(6)),
              _buildCardGroup([
                _buildOptionTile(
                  title: 'Profile Photo',
                  subtitle: _profilePhotoPrivacy,
                  icon: huge.HugeIcons.strokeRoundedUser,
                  onTap: () {
                    _showVisibilityPicker(
                      'Profile Photo Visibility',
                      'privacy_profile_pic',
                      _profilePhotoPrivacy,
                      (val) {
                        setState(() => _profilePhotoPrivacy = val);
                      },
                    );
                  },
                ),
                Divider(height: 1, indent: context.dp(48)),
                _buildOptionTile(
                  title: 'Last Seen & Online',
                  subtitle: _lastSeenPrivacy,
                  icon: huge.HugeIcons.strokeRoundedClock01,
                  onTap: () {
                    _showVisibilityPicker(
                      'Last Seen & Online',
                      'privacy_last_seen',
                      _lastSeenPrivacy,
                      (val) {
                        setState(() => _lastSeenPrivacy = val);
                      },
                    );
                  },
                ),
                Divider(height: 1, indent: context.dp(48)),
                _buildOptionTile(
                  title: 'About / Bio',
                  subtitle: _aboutPrivacy,
                  icon: huge.HugeIcons.strokeRoundedInformationCircle,
                  onTap: () {
                    _showVisibilityPicker(
                      'About Visibility',
                      'privacy_about',
                      _aboutPrivacy,
                      (val) {
                        setState(() => _aboutPrivacy = val);
                      },
                    );
                  },
                ),
                Divider(height: 1, indent: context.dp(48)),
                _buildOptionTile(
                  title: 'Status Updates',
                  subtitle: _statusPrivacy,
                  icon: huge.HugeIcons.strokeRoundedView,
                  onTap: () {
                    _showVisibilityPicker(
                      'Status Updates Visibility',
                      'privacy_status',
                      _statusPrivacy,
                      (val) {
                        setState(() => _statusPrivacy = val);
                      },
                    );
                  },
                ),
                Divider(height: 1, indent: context.dp(48)),
                _buildOptionTile(
                  title: 'Phone Number',
                  subtitle: _hasVirtualNumber
                      ? _phonePrivacy
                      : 'No number yet · Tap to generate',
                  icon: huge.HugeIcons.strokeRoundedCall02,
                  onTap: () async {
                    if (!_hasVirtualNumber) {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const GeneratePhoneNumberPage(),
                        ),
                      );
                      if (mounted) _loadPrivacySettings();
                      return;
                    }
                    _showVisibilityPicker(
                      'Phone Number Visibility',
                      'privacy_phone',
                      _phonePrivacy,
                      (val) {
                        setState(() => _phonePrivacy = val);
                        final uid = _auth.currentUser?.uid;
                        if (uid != null) {
                          _firestore
                              .collection('users')
                              .doc(uid)
                              .update({'showVirtualNumber': val != 'Nobody'})
                              .catchError((_) {});
                        }
                      },
                    );
                  },
                ),
              ]),

              SizedBox(height: context.dp(16)),

              // Section 3: BLOCKED FRIENDS
              _buildSectionHeader('BLOCKED FRIENDS'),
              SizedBox(height: context.dp(6)),
              _buildCardGroup([
                StreamBuilder<QuerySnapshot>(
                  stream: currentUserId != null
                      ? _firestore
                            .collection('users')
                            .doc(currentUserId)
                            .collection('blocked_users')
                            .snapshots()
                      : null,
                  builder: (context, snapshot) {
                    final blockedCount = snapshot.data?.docs.length ?? 0;
                    return _buildOptionTile(
                      title: 'Blocked Friends & Contacts',
                      subtitle:
                          '$blockedCount contact${blockedCount == 1 ? '' : 's'} blocked',
                      icon: huge.HugeIcons.strokeRoundedUserBlock01,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const BlockedContactsPage(),
                          ),
                        );
                      },
                    );
                  },
                ),
              ]),
              SizedBox(height: context.dp(20)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4), bottom: context.dp(2)),
      child: Text(
        title,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.bold,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  Widget _buildCardGroup(List<Widget> children) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.onSurface.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(context.dp(18)),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(context.dp(18)),
          border: Border.all(
            color: colorScheme.onSurface.withValues(alpha: 0.08),
          ),
        ),
        child: Column(children: children),
      ),
    );
  }

  Widget _buildPrivateProfileTile(ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      contentPadding: EdgeInsets.symmetric(
        horizontal: context.dp(12),
        vertical: context.dp(4),
      ),
      onTap: () => _togglePrivateProfile(!_isPrivateProfile),
      leading: Container(
        width: context.dp(32),
        height: context.dp(32),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colorScheme.primary.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: huge.HugeIcon(
          icon: _isPrivateProfile
              ? huge.HugeIcons.strokeRoundedLockPassword
              : huge.HugeIcons.strokeRoundedGlobe02,
          size: context.dp(17),
          strokeWidth: 1.8,
          color: colorScheme.primary,
        ),
      ),
      title: Text(
        'Private Profile',
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: context.sp(14)),
      ),
      subtitle: Text(
        _isPrivateProfile
            ? 'Private · Hidden from search & others'
            : 'Public · Visible in search & discovery',
        style: TextStyle(
          fontSize: context.sp(12),
          color: AppColors.textMuted(isDark),
        ),
      ),
      trailing: CompactSwitch(
        value: _isPrivateProfile,
        onChanged: _togglePrivateProfile,
      ),
    );
  }

  Widget _buildOptionTile({
    required String title,
    required String subtitle,
    required List<List<dynamic>> icon,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      contentPadding: EdgeInsets.symmetric(
        horizontal: context.dp(12),
        vertical: context.dp(2),
      ),
      onTap: onTap,
      leading: Container(
        width: context.dp(32),
        height: context.dp(32),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colorScheme.primary.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: huge.HugeIcon(
          icon: icon,
          size: context.dp(17),
          strokeWidth: 1.8,
          color: colorScheme.primary,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: context.sp(14)),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: context.sp(12),
          color: colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      trailing: huge.HugeIcon(
        icon: huge.HugeIcons.strokeRoundedArrowRight01,
        size: context.dp(16),
        strokeWidth: 1.8,
        color: colorScheme.onSurface.withValues(alpha: 0.3),
      ),
    );
  }
}
