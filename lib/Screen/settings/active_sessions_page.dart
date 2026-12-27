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
  Stream<QuerySnapshot>? _devicesStream;

  @override
  void initState() {
    super.initState();
    final user = _auth.currentUser;
    if (user != null) {
      _devicesStream = _firestore
          .collection('users')
          .doc(user.uid)
          .collection('devices')
          .snapshots();
    }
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
            color: AppColors.textMain(isDark),
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            child: Text(
              'This will immediately disconnect your account from all other logged-in devices and sessions.',
              style: TextStyle(
                fontSize: context.sp(13),
                height: 1.35,
                color: AppColors.textMuted(isDark),
              ),
            ),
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
              elevation: 0,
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
            color: AppColors.textMain(isDark),
          ),
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            child: Text(
              'This session will be remotely terminated immediately.',
              style: TextStyle(
                fontSize: context.sp(13),
                height: 1.35,
                color: AppColors.textMuted(isDark),
              ),
            ),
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
              elevation: 0,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = _auth.currentUser;

    return Scaffold(
      backgroundColor: AppColors.primaryBg(isDark),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        leading: IconButton(
          icon: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedArrowLeft01,
            color: AppColors.textMain(isDark),
            size: context.dp(22),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Active Devices',
          style: TextStyle(
            fontSize: context.sp(18.5),
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(isDark),
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: user == null
            ? const Center(child: Text('Not logged in'))
            : StreamBuilder<QuerySnapshot>(
                stream: _devicesStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.all(context.dp(24)),
                        child: Text(
                          'Unable to load active devices',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: context.sp(14),
                            color: AppColors.textMuted(isDark),
                          ),
                        ),
                      ),
                    );
                  }

                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: EdgeInsets.all(context.dp(24)),
                        child: Text(
                          'No active devices found.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: context.sp(14),
                            color: AppColors.textMuted(isDark),
                          ),
                        ),
                      ),
                    );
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
                          horizontal: context.dp(14),
                          vertical: context.dp(10),
                        ),
                        children: [
                          Padding(
                            padding: EdgeInsets.only(bottom: context.dp(14)),
                            child: Text(
                              'These are the devices currently logged into your account. You can log out of any unfamiliar devices.',
                              style: TextStyle(
                                fontSize: context.sp(13),
                                height: 1.35,
                                color: AppColors.textMuted(isDark),
                              ),
                            ),
                          ),
                          if (otherDevices.isNotEmpty) ...[
                            Padding(
                              padding: EdgeInsets.only(bottom: context.dp(14)),
                              child: SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      _logoutAllOtherDevices(devices),
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: colorScheme.error
                                        .withValues(alpha: 0.08),
                                    foregroundColor: colorScheme.error,
                                    side: BorderSide(
                                      color: colorScheme.error.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                    padding: EdgeInsets.symmetric(
                                      vertical: context.dp(11),
                                      horizontal: context.dp(14),
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(14),
                                      ),
                                    ),
                                  ),
                                  icon: Icon(
                                    Icons.logout,
                                    size: context.dp(18),
                                  ),
                                  label: Flexible(
                                    child: Text(
                                      'Log out of all other devices',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: context.sp(13.5),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          _buildSectionHeader('THIS DEVICE', isDark),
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
                            SizedBox(height: context.dp(14)),
                            _buildSectionHeader('OTHER DEVICES', isDark),
                            ...otherDevices.map(
                              (doc) => _buildDeviceTile(
                                doc,
                                isCurrent: false,
                                colorScheme: colorScheme,
                              ),
                            ),
                          ],
                          SizedBox(height: context.dp(12)),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4), bottom: context.dp(6)),
      child: Text(
        title,
        style: TextStyle(
          fontSize: context.sp(11),
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: AppColors.textMuted(isDark),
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
        (data['deviceModel'] ?? data['deviceName'] ?? 'Unknown Device')
            .toString();
    final deviceOs =
        (data['deviceOs'] ?? data['osVersion'] ?? 'Unknown OS').toString();
    final lastActive =
        (data['lastActive'] ?? data['loginTimestamp']) as Timestamp?;

    String lastActiveText = isCurrent ? 'Active now' : 'Recently active';
    if (lastActive != null && !isCurrent) {
      final date = lastActive.toDate();
      final now = DateTime.now();
      final diff = now.difference(date);
      if (diff.inMinutes < 1) {
        lastActiveText = 'Active just now';
      } else if (diff.inMinutes < 60) {
        lastActiveText =
            'Active ${diff.inMinutes} min${diff.inMinutes == 1 ? '' : 's'} ago';
      } else if (diff.inHours < 24) {
        lastActiveText =
            'Active ${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
      } else {
        final d = date.day.toString().padLeft(2, '0');
        final m = date.month.toString().padLeft(2, '0');
        lastActiveText = 'Last active $d/$m/${date.year}';
      }
    }

    final Color cardBg = isCurrent
        ? AppColors.elevatedSurface(isDark)
        : AppColors.surfaceCard(isDark);
    final Color borderColor = isCurrent
        ? colorScheme.primary.withValues(alpha: 0.75)
        : AppColors.dividerColor(isDark);
    final osLower = deviceOs.toLowerCase();

    return RepaintBoundary(
      child: Container(
        margin: EdgeInsets.only(bottom: context.dp(8)),
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(10),
        ),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(context.dp(16)),
          border: Border.all(
            color: borderColor,
            width: isCurrent ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: context.dp(38),
              height: context.dp(38),
              decoration: BoxDecoration(
                color: isCurrent
                    ? colorScheme.primary.withValues(alpha: 0.14)
                    : AppColors.primaryBg(isDark),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isCurrent
                      ? colorScheme.primary.withValues(alpha: 0.35)
                      : AppColors.dividerColor(isDark),
                  width: 1,
                ),
              ),
              child: Icon(
                osLower.contains('android')
                    ? Icons.android
                    : osLower.contains('ios')
                    ? Icons.phone_iphone
                    : osLower.contains('mac')
                    ? Icons.laptop_mac
                    : osLower.contains('web')
                    ? Icons.web
                    : osLower.contains('windows')
                    ? Icons.desktop_windows
                    : Icons.devices,
                size: context.dp(19),
                color: isCurrent
                    ? colorScheme.primary
                    : AppColors.textMuted(isDark),
              ),
            ),
            SizedBox(width: context.dp(12)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: context.dp(6),
                    runSpacing: context.dp(3),
                    children: [
                      Text(
                        deviceModel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textMain(isDark),
                          fontSize: context.sp(14),
                        ),
                      ),
                      if (isCurrent)
                        Container(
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
                            textScaler: context.clampedTextScaler(
                              maxScale: 1.1,
                            ),
                            style: TextStyle(
                              color: colorScheme.onPrimary,
                              fontSize: context.sp(10),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: context.dp(2)),
                  Text(
                    deviceOs,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textMuted(isDark),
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
                      color: AppColors.textMuted(isDark).withValues(alpha: 0.8),
                      fontSize: context.sp(11),
                    ),
                  ),
                ],
              ),
            ),
            if (!isCurrent) ...[
              SizedBox(width: context.dp(8)),
              Material(
                color: colorScheme.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(context.dp(10)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(context.dp(10)),
                  onTap: () => _logoutSingleDevice(doc.id),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.dp(9),
                      vertical: context.dp(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.logout,
                          size: context.dp(15),
                          color: colorScheme.error,
                        ),
                        SizedBox(width: context.dp(4)),
                        Text(
                          'Log out',
                          textScaler: context.clampedTextScaler(maxScale: 1.1),
                          style: TextStyle(
                            color: colorScheme.error,
                            fontWeight: FontWeight.w700,
                            fontSize: context.sp(11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
