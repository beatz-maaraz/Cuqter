import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/services/biometric_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

class AppLockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const AppLockScreen({super.key, required this.onUnlocked});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  bool _isAuthenticating = false;
  String _errorMessage = '';
  bool _hasPin = false;

  @override
  void initState() {
    super.initState();
    _checkPinAvailability();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _authenticate();
    });
  }

  Future<void> _checkPinAvailability() async {
    final hasPin = await BiometricService.isTwoStepVerificationEnabled();
    if (mounted) {
      setState(() => _hasPin = hasPin);
    }
  }

  Future<void> _authenticate() async {
    if (_isAuthenticating) return;
    if (mounted) {
      setState(() {
        _isAuthenticating = true;
        _errorMessage = '';
      });
    }

    final bool authenticated = await BiometricService.authenticate(
      reason: 'Unlock Cuqter',
    );

    if (mounted) {
      if (authenticated) {
        widget.onUnlocked();
      } else {
        setState(() {
          _isAuthenticating = false;
          _errorMessage = 'Authentication failed. Please try again.';
        });
      }
    }
  }

  void _showPinUnlockDialog() {
    final pinController = TextEditingController();
    String? pinError;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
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
                    icon: huge.HugeIcons.strokeRoundedLockPassword,
                    color: colorScheme.primary,
                    size: context.dp(22),
                  ),
                  SizedBox(width: context.dp(10)),
                  Expanded(
                    child: Text(
                      'Enter Security PIN',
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
                  maxWidth: 360,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Enter your 6-digit Security PIN to unlock the app.',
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
                        autofocus: true,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: context.sp(20),
                          letterSpacing: context.dp(6),
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '••••••',
                          errorText: pinError,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(context.dp(14)),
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
                    final enteredPin = pinController.text.trim();
                    if (enteredPin.length != 6) {
                      setDialogState(() {
                        pinError = 'PIN must be 6 digits';
                      });
                      return;
                    }
                    final isValid =
                        await BiometricService.verifySecurityPin(enteredPin);
                    if (isValid) {
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      widget.onUnlocked();
                    } else {
                      setDialogState(() {
                        pinError = 'Incorrect PIN. Please try again.';
                      });
                    }
                  },
                  child: const Text('Unlock'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(pinController.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false, // Prevent back button bypassing lock screen
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(24),
                          vertical: context.dp(20),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Logo or Lock Icon
                            Container(
                              padding: EdgeInsets.all(context.dp(18)),
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer.withValues(
                                  alpha: 0.3,
                                ),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colorScheme.primary.withValues(
                                    alpha: 0.2,
                                  ),
                                  width: 2,
                                ),
                              ),
                              child: huge.HugeIcon(
                                icon: huge.HugeIcons
                                    .strokeRoundedSecurityValidation,
                                size: context.dp(50),
                                color: colorScheme.primary,
                              ),
                            ),
                            SizedBox(height: context.dp(22)),

                            Text(
                              'Cuqter Locked',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: context.sp(24),
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.5,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            SizedBox(height: context.dp(8)),

                            Text(
                              'Use your fingerprint, Face ID, or Security PIN to unlock your application.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: context.sp(13),
                                color: colorScheme.onSurface.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                            SizedBox(height: context.dp(18)),

                            if (_errorMessage.isNotEmpty) ...[
                              Text(
                                _errorMessage,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: context.sp(13),
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.error,
                                ),
                              ),
                              SizedBox(height: context.dp(14)),
                            ],

                            SizedBox(height: context.dp(20)),

                            // Unlock with Biometrics Button
                            SizedBox(
                              width: double.infinity,
                              height: context.dp(48),
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colorScheme.primary,
                                  foregroundColor: colorScheme.onPrimary,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      context.dp(24),
                                    ),
                                  ),
                                ),
                                onPressed:
                                    _isAuthenticating ? null : _authenticate,
                                icon: _isAuthenticating
                                    ? SizedBox(
                                        width: context.dp(18),
                                        height: context.dp(18),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: colorScheme.onPrimary,
                                        ),
                                      )
                                    : huge.HugeIcon(
                                        icon: huge.HugeIcons
                                            .strokeRoundedSecurityValidation,
                                        size: context.dp(20),
                                        color: colorScheme.onPrimary,
                                      ),
                                label: Text(
                                  _isAuthenticating
                                      ? 'Authenticating...'
                                      : 'Unlock Now',
                                  style: TextStyle(
                                    fontSize: context.sp(15),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),

                            if (_hasPin) ...[
                              SizedBox(height: context.dp(10)),
                              TextButton.icon(
                                onPressed: _showPinUnlockDialog,
                                icon: huge.HugeIcon(
                                  icon:
                                      huge.HugeIcons.strokeRoundedLockPassword,
                                  size: context.dp(18),
                                  color: colorScheme.primary,
                                ),
                                label: Text(
                                  'Unlock with Security PIN',
                                  style: TextStyle(
                                    fontSize: context.sp(14),
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
