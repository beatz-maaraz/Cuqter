import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/services/session_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';

class ActiveSessionsPage extends StatefulWidget {
  const ActiveSessionsPage({super.key});

  @override
  State<ActiveSessionsPage> createState() => _ActiveSessionsPageState();
}

typedef ActiveDevicesPage = ActiveSessionsPage;

class _ActiveSessionsPageState extends State<ActiveSessionsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String? _currentDeviceId;

  @override
  void initState() {
    super.initState();
    _loadCurrentDevice();
  }

  Future<void> _loadCurrentDevice() async {
    final id = await SessionService().getDeviceId();
    if (mounted) {
      setState(() => _currentDeviceId = id);
    }
  }

  Future<void> _logoutAllOtherDevices(List<DocumentSnapshot> devices) async {
    final user = _auth.currentUser;
    if (user == null || _currentDeviceId == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(20)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          'Log out of all other devices?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: Text(
            'This will immediately disconnect your account from all other logged-in devices and sessions.',
            style: TextStyle(fontSize: context.sp(13)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await SessionService().logoutAllOtherDevices(user.uid);
      if (mounted) {
        showCustomSnackBar(context, 'Logged out of all other devices');
      }
    }
  }

  Future<void> _logoutSingleDevice(String targetDeviceId) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(20)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          'Log out this device?',
          style: TextStyle(
            fontSize: context.sp(17),
            fontWeight: FontWeight.bold,
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: Text(
            'This session will be remotely terminated immediately.',
            style: TextStyle(fontSize: context.sp(13)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await SessionService().logoutDevice(user.uid, targetDeviceId);
      if (mounted) {
        showCustomSnackBar(context, 'Device logged out');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final user = _auth.currentUser;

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
          'Active Devices',
          style: TextStyle(
            fontSize: context.sp(18),
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
      ),
      body: user == null
          ? const Center(child: Text('Not logged in'))
          : StreamBuilder<QuerySnapshot>(
              stream: _firestore
                  .collection('users')
                  .doc(user.uid)
                  .collection('devices')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(child: Text('No active devices found.'));
                }

                final devices = snapshot.data!.docs;
                final otherDevices = devices
                    .where((doc) => doc.id != _currentDeviceId)
                    .toList();

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(12),
                        vertical: context.dp(10),
                      ),
                      children: [
                        Padding(
                          padding: EdgeInsets.only(bottom: context.dp(12)),
                          child: Text(
                            'These are the devices currently logged into your account. You can log out of any unfamiliar devices.',
                            style: TextStyle(
                              fontSize: context.sp(13),
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (otherDevices.isNotEmpty) ...[
                          Padding(
                            padding: EdgeInsets.only(bottom: context.dp(12)),
                            child: ElevatedButton.icon(
                              onPressed: () => _logoutAllOtherDevices(devices),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colorScheme.errorContainer,
                                foregroundColor: colorScheme.onErrorContainer,
                                padding: EdgeInsets.symmetric(
                                  vertical: context.dp(10),
                                  horizontal: context.dp(14),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    context.dp(14),
                                  ),
                                ),
                              ),
                              icon: Icon(Icons.logout, size: context.dp(18)),
                              label: Text(
                                'Log out of all other devices',
                                style: TextStyle(
                                  fontSize: context.sp(13),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                        _buildSectionHeader('THIS DEVICE', colorScheme),
                        ...devices
                            .where((doc) => doc.id == _currentDeviceId)
                            .map(
                              (doc) => _buildDeviceTile(
                                doc,
                                isCurrent: true,
                                colorScheme: colorScheme,
                              ),
                            ),

                        if (otherDevices.isNotEmpty) ...[
                          SizedBox(height: context.dp(16)),
                          _buildSectionHeader('OTHER DEVICES', colorScheme),
                          ...otherDevices.map(
                            (doc) => _buildDeviceTile(
                              doc,
                              isCurrent: false,
                              colorScheme: colorScheme,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildSectionHeader(String title, ColorScheme colorScheme) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4), bottom: context.dp(6)),
      child: Text(
        title,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.bold,
          letterSpacing: 0.9,
          color: isDark
              ? colorScheme.onSurface.withValues(alpha: 0.6)
              : colorScheme.onSurface.withValues(alpha: 0.75),
        ),
      ),
    );
  }

  Widget _buildDeviceTile(
    DocumentSnapshot doc, {
    required bool isCurrent,
    required ColorScheme colorScheme,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final data = doc.data() as Map<String, dynamic>;
    final deviceModel =
        data['deviceModel'] ?? data['deviceName'] ?? 'Unknown Device';
    final deviceOs =
        data['deviceOs'] ?? data['osVersion'] ?? 'Unknown OS';
    final lastActive =
        (data['lastActive'] ?? data['loginTimestamp']) as Timestamp?;

    String lastActiveText = isCurrent ? 'Active now' : 'Recently active';
    if (lastActive != null && !isCurrent) {
      final date = lastActive.toDate();
      final now = DateTime.now();
      final diff = now.difference(date);
      if (diff.inMinutes < 60) {
        lastActiveText = 'Active ${diff.inMinutes} mins ago';
      } else if (diff.inHours < 24) {
        lastActiveText = 'Active ${diff.inHours} hours ago';
      } else {
        lastActiveText = 'Last active: ${date.day}/${date.month}/${date.year}';
      }
    }

    final Color cardBg = isCurrent
        ? (isDark
            ? colorScheme.primaryContainer.withValues(alpha: 0.25)
            : colorScheme.primary.withValues(alpha: 0.08))
        : (isDark
            ? colorScheme.surfaceContainerHigh.withValues(alpha: 0.5)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.65));

    final Color borderColor = isCurrent
        ? colorScheme.primary.withValues(alpha: isDark ? 0.4 : 0.5)
        : (isDark
            ? colorScheme.outlineVariant.withValues(alpha: 0.25)
            : colorScheme.outlineVariant.withValues(alpha: 0.7));

    return Container(
      margin: EdgeInsets.only(bottom: context.dp(8)),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: borderColor,
          width: isCurrent ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.2)
                : Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(4),
        ),
        leading: Container(
          padding: EdgeInsets.all(context.dp(8)),
          decoration: BoxDecoration(
            color: isCurrent
                ? colorScheme.primary.withValues(alpha: isDark ? 0.15 : 0.12)
                : (isDark
                    ? colorScheme.surfaceContainerHighest
                    : colorScheme.surfaceContainerHighest.withValues(alpha: 0.8)),
            shape: BoxShape.circle,
            border: Border.all(
              color: isCurrent
                  ? colorScheme.primary.withValues(alpha: 0.25)
                  : colorScheme.outlineVariant.withValues(alpha: 0.4),
              width: 1,
            ),
          ),
          child: Icon(
            deviceOs.toLowerCase().contains('android')
                ? Icons.android
                : deviceOs.toLowerCase().contains('ios')
                ? Icons.phone_iphone
                : deviceOs.toLowerCase().contains('mac')
                ? Icons.laptop_mac
                : deviceOs.toLowerCase().contains('web')
                ? Icons.web
                : deviceOs.toLowerCase().contains('windows')
                ? Icons.desktop_windows
                : Icons.devices,
            size: context.dp(19),
            color: isCurrent
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                deviceModel,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                  fontSize: context.sp(14),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isCurrent)
              Container(
                margin: EdgeInsets.only(left: context.dp(6)),
                padding: EdgeInsets.symmetric(
                  horizontal: context.dp(7),
                  vertical: context.dp(2),
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(context.dp(8)),
                ),
                child: Text(
                  'This device',
                  textScaler: context.clampedTextScaler(maxScale: 1.15),
                  style: TextStyle(
                    color: colorScheme.onPrimary,
                    fontSize: context.sp(10),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: context.dp(2)),
            Text(
              deviceOs,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: context.sp(12),
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: context.dp(1)),
            Text(
              lastActiveText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark
                    ? colorScheme.onSurface.withValues(alpha: 0.6)
                    : colorScheme.onSurface.withValues(alpha: 0.7),
                fontSize: context.sp(11),
              ),
            ),
          ],
        ),
        trailing: isCurrent
            ? null
            : TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.error,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(8),
                    vertical: context.dp(6),
                  ),
                ),
                icon: Icon(Icons.logout, size: context.dp(16)),
                label: Text(
                  'Log out',
                  textScaler: context.clampedTextScaler(maxScale: 1.15),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: context.sp(12),
                  ),
                ),
                onPressed: () => _logoutSingleDevice(doc.id),
              ),
      ),
    );
  }
}
