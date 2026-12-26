import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Account/login.dart';
import 'package:cuqter/main.dart';
import 'package:cuqter/resources/auth_method.dart';
import 'package:cuqter/services/biometric_service.dart';
import 'package:cuqter/services/session_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/Screen/settings/active_sessions_page.dart';
import 'package:cuqter/widgets/compact_switch.dart';

class SecuritySettingsPage extends StatefulWidget {
  const SecuritySettingsPage({super.key});

  @override
  State<SecuritySettingsPage> createState() => _SecuritySettingsPageState();
}

class _SecuritySettingsPageState extends State<SecuritySettingsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool _appLockEnabled = false;
  int _appLockTimeoutSeconds = 0;
  bool _twoStepEnabled = false;
  bool _loginAlertsEnabled = false;
  bool _showLastSeen = true;
  bool _showReadReceipts = true;
  bool _isLoading = true;
  bool _isSendingReset = false;
  bool _isSendingVerification = false;

  @override
  void initState() {
    super.initState();
    _loadSecurityPreferences();
  }

  Future<void> _loadSecurityPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _appLockEnabled = prefs.getBool('app_lock_enabled') ?? false;
      _appLockTimeoutSeconds =
          await BiometricService.getAppLockTimeoutSeconds();
      _twoStepEnabled = await BiometricService.isTwoStepVerificationEnabled();

      final user = _auth.currentUser;
      if (user != null) {
        // Try reloading user status in background without blocking
        user
            .reload()
            .then((_) {
              if (mounted) setState(() {});
            })
            .catchError((e) {
              debugPrint('User reload error: $e');
            });

        final userDoc = await _firestore
            .collection('users')
            .doc(user.uid)
            .get();
        if (userDoc.exists) {
          final data = userDoc.data();
          if (data != null) {
            _showLastSeen = data['showLastSeen'] ?? true;
            _showReadReceipts = data['showReadReceipts'] ?? true;
            _loginAlertsEnabled = data['loginAlertsEnabled'] ?? false;
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading security preferences: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _toggleAppLock(bool value) async {
    final bool authSuccess = await BiometricService.authenticate(
      reason: value
          ? 'Authenticate to enable App Lock'
          : 'Authenticate to disable App Lock',
    );

    if (!authSuccess) {
      if (mounted) {
        showCustomSnackBar(
          context,
          'Biometric authentication required to change App Lock',
          isError: true,
        );
      }
      return;
    }

    await BiometricService.setAppLockEnabled(value);
    if (mounted) {
      setState(() {
        _appLockEnabled = value;
      });
      showCustomSnackBar(
        context,
        value ? 'App Lock enabled' : 'App Lock disabled',
        type: SnackBarType.info,
        duration: const Duration(seconds: 2),
      );
    }
  }

  Future<void> _toggleLoginAlerts(bool value) async {
    final user = _auth.currentUser;
    if (user == null) return;
    setState(() {
      _loginAlertsEnabled = value;
    });
    try {
      await _firestore.collection('users').doc(user.uid).update({
        'loginAlertsEnabled': value,
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('login_alerts_enabled', value);
      if (mounted) {
        showCustomSnackBar(
          context,
          value
              ? 'Login alerts enabled. You will be notified of new logins.'
              : 'Login alerts disabled.',
        );
      }
    } catch (e) {
      debugPrint('Error updating login alerts setting: $e');
    }
  }

  void _showAutoLockTimeoutPicker() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final options = [
      {'label': 'Immediately', 'seconds': 0},
      {'label': 'After 1 minute', 'seconds': 60},
      {'label': 'After 5 minutes', 'seconds': 300},
      {'label': 'After 15 minutes', 'seconds': 900},
      {'label': 'After 30 minutes', 'seconds': 1800},
    ];

    showModalBottomSheet(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      backgroundColor: AppColors.modalSurface(isDark),
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (bottomSheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: Responsive.dialogConstraints(
              bottomSheetContext,
              maxWidth: 540,
              maxHeightFraction: 0.75,
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                vertical: context.dp(12),
                horizontal: context.dp(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.dp(12),
                      vertical: context.dp(6),
                    ),
                    child: Text(
                      'Auto-Lock Timeout',
                      style: TextStyle(
                        fontSize: context.sp(16),
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                  SizedBox(height: context.dp(4)),
                  ...options.map((option) {
                    final isSelected =
                        _appLockTimeoutSeconds == option['seconds'];
                    return ListTile(
                      dense: true,
                      visualDensity: const VisualDensity(vertical: -1),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: context.dp(12),
                        vertical: context.dp(2),
                      ),
                      title: Text(
                        option['label'] as String,
                        style: TextStyle(
                          fontSize: context.sp(14),
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurface,
                        ),
                      ),
                      trailing: isSelected
                          ? Icon(
                              Icons.check_circle,
                              color: colorScheme.primary,
                              size: context.dp(20),
                            )
                          : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(12)),
                      ),
                      onTap: () async {
                        final seconds = option['seconds'] as int;
                        await BiometricService.setAppLockTimeoutSeconds(
                          seconds,
                        );
                        if (bottomSheetContext.mounted) {
                          Navigator.pop(bottomSheetContext);
                        }
                        if (mounted) {
                          setState(() {
                            _appLockTimeoutSeconds = seconds;
                          });
                        }
                      },
                    );
                  }),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showTwoStepVerificationSetup() {
    final pinController = TextEditingController();
    final confirmController = TextEditingController();
    String? errorMessage;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final colorScheme = Theme.of(context).colorScheme;
            return AlertDialog(
              backgroundColor: AppColors.modalSurface(isDark),
              insetPadding: EdgeInsets.symmetric(
                horizontal: context.dp(20),
                vertical: context.dp(24),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(20)),
                side: BorderSide(color: AppColors.modalBorder(isDark)),
              ),
              title: Row(
                children: [
                  huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedSecurityValidation,
                    color: colorScheme.primary,
                    size: context.dp(22),
                  ),
                  SizedBox(width: context.dp(10)),
                  Expanded(
                    child: Text(
                      'Set Security PIN',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: context.sp(17),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: Responsive.dialogConstraints(
                  context,
                  maxWidth: 380,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Create a 6-digit PIN to protect sensitive actions and unlock the app.',
                        style: TextStyle(
                          fontSize: context.sp(13),
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      SizedBox(height: context.dp(14)),
                      TextField(
                        controller: pinController,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        obscureText: true,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.sp(18),
                          letterSpacing: context.dp(5),
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Enter 6-digit PIN',
                          labelStyle: TextStyle(fontSize: context.sp(13)),
                          counterText: '',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(context.dp(12)),
                          ),
                          contentPadding: EdgeInsets.symmetric(
                            vertical: context.dp(10),
                            horizontal: context.dp(14),
                          ),
                        ),
                      ),
                      SizedBox(height: context.dp(10)),
                      TextField(
                        controller: confirmController,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        obscureText: true,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.sp(18),
                          letterSpacing: context.dp(5),
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Confirm 6-digit PIN',
                          labelStyle: TextStyle(fontSize: context.sp(13)),
                          counterText: '',
                          errorText: errorMessage,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(context.dp(12)),
                          ),
                          contentPadding: EdgeInsets.symmetric(
                            vertical: context.dp(10),
                            horizontal: context.dp(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(context.dp(10)),
                    ),
                  ),
                  onPressed: () async {
                    final pin = pinController.text.trim();
                    final confirm = confirmController.text.trim();
                    if (pin.length != 6) {
                      setDialogState(() {
                        errorMessage = 'PIN must be exactly 6 digits';
                      });
                      return;
                    }
                    if (pin != confirm) {
                      setDialogState(() {
                        errorMessage = 'PINs do not match';
                      });
                      return;
                    }

                    await BiometricService.setTwoStepVerificationPin(pin);
                    final pinHash = BiometricService.hashPin(pin);
                    final user = _auth.currentUser;
                    if (user != null) {
                      await _firestore.collection('users').doc(user.uid).set({
                        'twoStepVerificationEnabled': true,
                        'twoStepPinHash': pinHash,
                      }, SetOptions(merge: true));
                    }

                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext);
                    }
                    if (mounted) {
                      setState(() {
                        _twoStepEnabled = true;
                      });
                      showCustomSnackBar(
                        this.context,
                        'Two-Step Verification PIN activated successfully',
                      );
                    }
                  },
                  child: const Text('Save PIN'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(() {
      pinController.dispose();
      confirmController.dispose();
    });
  }

  void _showTwoStepVerificationManage() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      backgroundColor: AppColors.modalSurface(isDark),
      isScrollControlled: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(22)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (bottomSheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: Responsive.dialogConstraints(
              bottomSheetContext,
              maxWidth: 540,
              maxHeightFraction: 0.6,
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                vertical: context.dp(12),
                horizontal: context.dp(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -1),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(10),
                      vertical: context.dp(2),
                    ),
                    leading: Container(
                      padding: EdgeInsets.all(context.dp(7)),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedEdit02,
                        color: colorScheme.primary,
                        size: context.dp(18),
                      ),
                    ),
                    title: Text(
                      'Change Security PIN',
                      style: TextStyle(fontSize: context.sp(14)),
                    ),
                    subtitle: Text(
                      'Update your existing 6-digit PIN',
                      style: TextStyle(fontSize: context.sp(12)),
                    ),
                    onTap: () {
                      Navigator.pop(bottomSheetContext);
                      _showTwoStepVerificationSetup();
                    },
                  ),
                  ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -1),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(10),
                      vertical: context.dp(2),
                    ),
                    leading: Container(
                      padding: EdgeInsets.all(context.dp(7)),
                      decoration: BoxDecoration(
                        color: colorScheme.error.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedCancel01,
                        color: colorScheme.error,
                        size: context.dp(18),
                      ),
                    ),
                    title: Text(
                      'Disable Two-Step Verification',
                      style: TextStyle(
                        fontSize: context.sp(14),
                        color: colorScheme.error,
                      ),
                    ),
                    subtitle: Text(
                      'Remove Security PIN protection',
                      style: TextStyle(fontSize: context.sp(12)),
                    ),
                    onTap: () async {
                      Navigator.pop(bottomSheetContext);
                      await BiometricService.disableTwoStepVerification();
                      final user = _auth.currentUser;
                      if (user != null) {
                        await _firestore.collection('users').doc(user.uid).set({
                          'twoStepVerificationEnabled': false,
                          'twoStepPinHash': FieldValue.delete(),
                        }, SetOptions(merge: true));
                      }
                      if (mounted) {
                        setState(() {
                          _twoStepEnabled = false;
                        });
                        showCustomSnackBar(
                          context,
                          'Two-Step Verification disabled',
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _toggleLastSeen(bool value) async {
    final user = _auth.currentUser;
    if (user == null) return;
    setState(() {
      _showLastSeen = value;
    });
    try {
      await _firestore.collection('users').doc(user.uid).update({
        'showLastSeen': value,
      });
    } catch (e) {
      debugPrint('Error updating last seen setting: $e');
    }
  }

  Future<void> _toggleReadReceipts(bool value) async {
    final user = _auth.currentUser;
    if (user == null) return;
    setState(() {
      _showReadReceipts = value;
    });
    try {
      await _firestore.collection('users').doc(user.uid).update({
        'showReadReceipts': value,
      });
    } catch (e) {
      debugPrint('Error updating read receipts setting: $e');
    }
  }

  Future<void> _sendPasswordReset() async {
    final user = _auth.currentUser;
    if (user == null || user.email == null || user.email!.isEmpty) {
      showCustomSnackBar(
        context,
        'No email address associated with this account',
        type: SnackBarType.warning,
      );
      return;
    }

    setState(() {
      _isSendingReset = true;
    });

    final res = await AuthMethod().resetPassword(email: user.email!);

    if (mounted) {
      setState(() {
        _isSendingReset = false;
      });
      showCustomSnackBar(
        context,
        res == 'success' ? 'Password reset link sent to ${user.email}' : res,
        type: res == 'success' ? SnackBarType.success : SnackBarType.error,
      );
    }
  }

  Future<void> _sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null) return;

    setState(() {
      _isSendingVerification = true;
    });

    try {
      await user.sendEmailVerification();
      if (mounted) {
        showCustomSnackBar(
          context,
          'Verification email sent to ${user.email}',
          type: SnackBarType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(
          context,
          'Failed to send verification email: $e',
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSendingVerification = false;
        });
      }
    }
  }

  void _showDeleteAccountDialog() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(20)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: colorScheme.error,
              size: context.dp(22),
            ),
            SizedBox(width: context.dp(8)),
            Expanded(
              child: Text(
                'Delete Account?',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(17),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: Text(
            'This action is permanent and cannot be undone. All your messages, profile data, and media will be permanently deleted.',
            style: TextStyle(fontSize: context.sp(13)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(10)),
              ),
            ),
            onPressed: () async {
              final scaffoldContext = this.context;
              Navigator.pop(context);
              final user = _auth.currentUser;
              if (user != null) {
                try {
                  await _firestore.collection('users').doc(user.uid).delete();
                  await user.delete();
                  await SessionService().clearLocalSession();
                  try {
                    await _auth.signOut();
                  } catch (_) {}

                  navigatorKey.currentState?.pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const Loginpage()),
                    (route) => false,
                  );

                  final navContext = navigatorKey.currentContext;
                  if (navContext != null && navContext.mounted) {
                    showCustomSnackBar(
                      navContext,
                      'Account deleted successfully',
                      type: SnackBarType.info,
                      duration: const Duration(seconds: 2),
                    );
                  }
                } catch (e) {
                  if (scaffoldContext.mounted) {
                    showCustomSnackBar(
                      scaffoldContext,
                      'Error deleting account: Re-authentication may be required.',
                      type: SnackBarType.error,
                    );
                  }
                }
              }
            },
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
  }

  String _formatTimeoutLabel(int seconds) {
    if (seconds == 0) return 'Immediately';
    if (seconds == 60) return 'After 1 minute';
    if (seconds == 300) return 'After 5 minutes';
    if (seconds == 900) return 'After 15 minutes';
    if (seconds == 1800) return 'After 30 minutes';
    return 'After ${seconds ~/ 60} mins';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final user = _auth.currentUser;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'Security',
          style: TextStyle(
            fontSize: context.sp(18),
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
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
                    _buildSecurityStatusHeader(colorScheme, user),
                    SizedBox(height: context.dp(16)),

                    _buildSectionLabel('LOGIN & AUTHENTICATION'),
                    SizedBox(height: context.dp(6)),
                    _buildGroupedSection([
                      _buildListTile(
                        icon: huge.HugeIcons.strokeRoundedLockPassword,
                        title: 'Change Password',
                        subtitle: 'Send password reset link to your email',
                        trailing: _isSendingReset
                            ? SizedBox(
                                width: context.dp(18),
                                height: context.dp(18),
                                child: const CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : null,
                        onTap: _sendPasswordReset,
                      ),
                      _buildListTile(
                        icon: huge.HugeIcons.strokeRoundedMail01,
                        title: 'Email Verification',
                        subtitle: user?.emailVerified == true
                            ? 'Email address is verified'
                            : 'Tap to send verification email',
                        trailing: user?.emailVerified == true
                            ? Icon(
                                Icons.check_circle,
                                color: colorScheme.primary,
                                size: context.dp(18),
                              )
                            : (_isSendingVerification
                                  ? SizedBox(
                                      width: context.dp(18),
                                      height: context.dp(18),
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      Icons.error_outline,
                                      color: colorScheme.error,
                                      size: context.dp(18),
                                    )),
                        onTap: user?.emailVerified == true
                            ? null
                            : _sendEmailVerification,
                      ),
                      _buildListTile(
                        icon: huge.HugeIcons.strokeRoundedSecurityValidation,
                        title: 'Two-Step Verification',
                        subtitle: _twoStepEnabled
                            ? '6-digit Security PIN is active'
                            : 'Add extra layer of protection with a PIN',
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _twoStepEnabled ? 'Enabled' : 'Off',
                              textScaler: context.clampedTextScaler(
                                maxScale: 1.15,
                              ),
                              style: TextStyle(
                                fontSize: context.sp(12),
                                fontWeight: FontWeight.w600,
                                color: _twoStepEnabled
                                    ? colorScheme.primary
                                    : colorScheme.onSurface.withValues(
                                        alpha: 0.4,
                                      ),
                              ),
                            ),
                            SizedBox(width: context.dp(4)),
                            huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedArrowRight01,
                              size: context.dp(16),
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.3,
                              ),
                            ),
                          ],
                        ),
                        onTap: _twoStepEnabled
                            ? _showTwoStepVerificationManage
                            : _showTwoStepVerificationSetup,
                      ),
                    ]),
                    SizedBox(height: context.dp(16)),

                    _buildSectionLabel('APP LOCK & TIMEOUT'),
                    SizedBox(height: context.dp(6)),
                    _buildGroupedSection([
                      _buildSwitchTile(
                        icon: huge.HugeIcons.strokeRoundedSecurityValidation,
                        title: 'App Lock',
                        subtitle: 'Require biometric / passcode to open app',
                        value: _appLockEnabled,
                        onChanged: _toggleAppLock,
                      ),
                      if (_appLockEnabled)
                        _buildListTile(
                          icon: huge.HugeIcons.strokeRoundedClock01,
                          title: 'Auto-Lock Timeout',
                          subtitle: 'Lock after app goes to background',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: context.wp(0.32),
                                ),
                                child: Text(
                                  _formatTimeoutLabel(_appLockTimeoutSeconds),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: context.clampedTextScaler(
                                    maxScale: 1.15,
                                  ),
                                  style: TextStyle(
                                    fontSize: context.sp(12),
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                              SizedBox(width: context.dp(4)),
                              huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedArrowRight01,
                                size: context.dp(16),
                                color: colorScheme.onSurface.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ],
                          ),
                          onTap: _showAutoLockTimeoutPicker,
                        ),
                    ]),
                    SizedBox(height: context.dp(16)),

                    _buildSectionLabel('DEVICES & SESSIONS'),
                    SizedBox(height: context.dp(6)),
                    _buildGroupedSection([
                      _buildListTile(
                        icon: huge.HugeIcons.strokeRoundedSmartPhone01,
                        title: 'Active Devices',
                        subtitle: 'View logged-in devices and remote logouts',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const ActiveSessionsPage(),
                            ),
                          );
                        },
                      ),
                      _buildSwitchTile(
                        icon: huge.HugeIcons.strokeRoundedNotification01,
                        title: 'Login Alerts',
                        subtitle:
                            'Notify when a new device logs into your account',
                        value: _loginAlertsEnabled,
                        onChanged: _toggleLoginAlerts,
                      ),
                    ]),
                    SizedBox(height: context.dp(16)),

                    _buildSectionLabel('PRIVACY & PRESENCE'),
                    SizedBox(height: context.dp(6)),
                    _buildGroupedSection([
                      _buildSwitchTile(
                        icon: huge.HugeIcons.strokeRoundedEye,
                        title: 'Show Last Seen',
                        subtitle: 'Allow contacts to see when you are active',
                        value: _showLastSeen,
                        onChanged: _toggleLastSeen,
                      ),
                      _buildSwitchTile(
                        icon: huge.HugeIcons.strokeRoundedTickDouble01,
                        title: 'Read Receipts',
                        subtitle: 'Show blue checks when messages are read',
                        value: _showReadReceipts,
                        onChanged: _toggleReadReceipts,
                      ),
                    ]),
                    SizedBox(height: context.dp(16)),

                    _buildSectionLabel('ACCOUNT & SESSION INFO'),
                    SizedBox(height: context.dp(6)),
                    _buildGroupedSection([
                      _buildInfoTile(
                        icon: huge.HugeIcons.strokeRoundedUser,
                        title: 'Account Email',
                        value: user?.email ?? 'N/A',
                      ),
                      _buildInfoTile(
                        icon: huge.HugeIcons.strokeRoundedSecurityValidation,
                        title: 'Auth Provider',
                        value: (user != null && user.providerData.isNotEmpty)
                            ? user.providerData
                                  .map((p) => p.providerId)
                                  .join(', ')
                            : 'Firebase Auth',
                      ),
                    ]),
                    SizedBox(height: context.dp(18)),

                    _buildDangerSection(colorScheme),
                    SizedBox(height: context.dp(20)),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSecurityStatusHeader(ColorScheme colorScheme, User? user) {
    int score = 0;
    if (user?.emailVerified == true) score++;
    if (_appLockEnabled) score++;
    if (_twoStepEnabled) score++;
    if (_loginAlertsEnabled) score++;

    final bool isFull = score >= 4;
    final bool isGood = score >= 2;

    final Color statusColor = isFull
        ? colorScheme.primary
        : (isGood ? colorScheme.tertiary : colorScheme.error);

    String title;
    String subtitle;

    if (score == 4) {
      title = 'Maximum Security (4/4)';
      subtitle = 'Your account has all security protections enabled.';
    } else if (score >= 2) {
      title = 'High Security ($score/4)';
      subtitle = 'Turn on remaining protections to maximize security.';
    } else {
      title = 'Security Attention ($score/4)';
      subtitle = 'Enable App Lock, Two-Step PIN, or verify your email.';
    }

    return Container(
      padding: EdgeInsets.all(context.dp(14)),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(color: statusColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(context.dp(9)),
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
            child: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedSecurityValidation,
              color: Colors.white,
              size: context.dp(22),
            ),
          ),
          SizedBox(width: context.dp(12)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: context.sp(15),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: context.dp(2)),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: context.sp(12),
                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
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

  Widget _buildGroupedSection(List<Widget> children) {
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

  Widget _buildListTile({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    Widget? trailing,
    VoidCallback? onTap,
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
          color: colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: context.sp(12),
          color: colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      trailing:
          trailing ??
          huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedArrowRight01,
            size: context.dp(16),
            color: colorScheme.onSurface.withValues(alpha: 0.3),
          ),
    );
  }

  Widget _buildSwitchTile({
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      contentPadding: EdgeInsets.symmetric(
        horizontal: context.dp(12),
        vertical: context.dp(2),
      ),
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
          color: colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: context.sp(12),
          color: colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
      onTap: () => onChanged(!value),
      trailing: CompactSwitch(value: value, onChanged: onChanged),
    );
  }

  Widget _buildInfoTile({
    required List<List<dynamic>> icon,
    required String title,
    required String value,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -1),
      contentPadding: EdgeInsets.symmetric(
        horizontal: context.dp(12),
        vertical: context.dp(2),
      ),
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
          color: colorScheme.onSurface,
        ),
      ),
      subtitle: Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: context.sp(12),
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurface.withValues(alpha: 0.8),
        ),
      ),
    );
  }

  Widget _buildDangerSection(ColorScheme colorScheme) {
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(context.dp(18)),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.2)),
      ),
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(12),
          vertical: context.dp(2),
        ),
        onTap: _showDeleteAccountDialog,
        leading: Container(
          padding: EdgeInsets.all(context.dp(7)),
          decoration: BoxDecoration(
            color: colorScheme.error.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedDelete02,
            size: context.dp(18),
            color: colorScheme.error,
          ),
        ),
        title: Text(
          'Delete Account',
          style: TextStyle(
            fontSize: context.sp(14),
            fontWeight: FontWeight.bold,
            color: colorScheme.error,
          ),
        ),
        subtitle: Text(
          'Permanently erase your account and all data',
          style: TextStyle(
            fontSize: context.sp(12),
            color: colorScheme.error.withValues(alpha: 0.7),
          ),
        ),
        trailing: huge.HugeIcon(
          icon: huge.HugeIcons.strokeRoundedArrowRight01,
          size: context.dp(16),
          color: colorScheme.error,
        ),
      ),
    );
  }
}
