import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Screen/settings/blocked_contacts_page.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/compact_switch.dart';

class PrivacySettingsPage extends StatefulWidget {
  const PrivacySettingsPage({super.key});

  @override
  State<PrivacySettingsPage> createState() => _PrivacySettingsPageState();
}

class _PrivacySettingsPageState extends State<PrivacySettingsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String _profilePhotoPrivacy = 'Everyone';
  String _lastSeenPrivacy = 'Everyone';
  String _aboutPrivacy = 'Everyone';
  String _statusPrivacy = 'My Contacts';
  bool _readReceipts = true;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPrivacySettings();
  }

  Future<void> _loadPrivacySettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _profilePhotoPrivacy =
            prefs.getString('privacy_profile_pic') ?? 'Everyone';
        _lastSeenPrivacy = prefs.getString('privacy_last_seen') ?? 'Everyone';
        _aboutPrivacy = prefs.getString('privacy_about') ?? 'Everyone';
        _statusPrivacy = prefs.getString('privacy_status') ?? 'My Contacts';
        _readReceipts = prefs.getBool('privacy_read_receipts') ?? true;
      });
    } catch (e) {
      debugPrint('Error loading privacy settings: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updatePrivacyPref(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
    final user = _auth.currentUser;
    if (user != null) {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .update({key: value})
          .catchError((_) {});
    }
  }

  Future<void> _updateReadReceipts(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('privacy_read_receipts', value);
    setState(() {
      _readReceipts = value;
    });
    final user = _auth.currentUser;
    if (user != null) {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .update({'privacy_read_receipts': value})
          .catchError((_) {});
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
            size: context.dp(22),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Privacy & Visibility',
          style: TextStyle(
            fontSize: context.sp(18),
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(12),
                    vertical: context.dp(10),
                  ),
                  children: [
                    _buildSectionHeader('WHO CAN SEE MY PERSONAL INFO'),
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
                    ]),
                    SizedBox(height: context.dp(16)),
                    _buildSectionHeader('READ RECEIPTS & CONTACTS'),
                    SizedBox(height: context.dp(6)),
                    _buildCardGroup([
                      ListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -1),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: context.dp(12),
                          vertical: context.dp(2),
                        ),
                        onTap: () => _updateReadReceipts(!_readReceipts),
                        leading: Container(
                          padding: EdgeInsets.all(context.dp(7)),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: huge.HugeIcon(
                            icon: huge.HugeIcons.strokeRoundedTickDouble01,
                            size: context.dp(18),
                            color: colorScheme.primary,
                          ),
                        ),
                        title: Text(
                          'Read Receipts',
                          style: TextStyle(
                            fontSize: context.sp(14),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'If turned off, you won\'t send or receive read receipts.',
                          style: TextStyle(
                            fontSize: context.sp(12),
                            color: colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        trailing: CompactSwitch(
                          value: _readReceipts,
                          onChanged: _updateReadReceipts,
                        ),
                      ),
                      Divider(height: 1, indent: context.dp(48)),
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
                                  builder: (context) =>
                                      const BlockedContactsPage(),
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
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
      child: Column(children: children),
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
        padding: EdgeInsets.all(context.dp(7)),
        decoration: BoxDecoration(
          color: colorScheme.primary.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: huge.HugeIcon(
          icon: icon,
          size: context.dp(18),
          color: colorScheme.primary,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: context.sp(14),
          fontWeight: FontWeight.w600,
        ),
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
        color: colorScheme.onSurface.withValues(alpha: 0.3),
      ),
    );
  }
}
