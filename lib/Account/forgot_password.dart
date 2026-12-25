import 'package:flutter/material.dart';
import 'package:cuqter/resources/auth_method.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/picker.dart';
import 'package:cuqter/utils/responsive.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final TextEditingController _emailController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _resetPassword() async {
    final String email = _emailController.text.trim();
    if (email.isEmpty) {
      showSnackBar('Please enter your email address', context);
      return;
    }

    setState(() {
      _isLoading = true;
    });

    String res = await AuthMethod().resetPassword(email: email);

    if (mounted) {
      setState(() {
        _isLoading = false;
      });

      if (res == 'success') {
        showSnackBar('Password reset link sent to your email', context);
        Navigator.pop(context);
      } else {
        showSnackBar(res, context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final textPrimary = AppColors.textMain(isDark);
    final textSecondary = AppColors.textMuted(isDark);
    final borderColor = AppColors.dividerColor(isDark);
    final fieldFill = AppColors.elevatedSurface(isDark);

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: context.clampedTextScaler(),
      ),
      child: Scaffold(
        backgroundColor: AppColors.primaryBg(isDark),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: context.dp(20),
              color: textPrimary,
            ),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewportConstraints) {
              return ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(scrollbars: false),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(16),
                    vertical: context.dp(16),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (viewportConstraints.maxHeight -
                              context.dp(32))
                          .clamp(0.0, double.infinity),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Brand Icon / Logo
                            Container(
                              padding: EdgeInsets.all(context.dp(14)),
                              decoration: BoxDecoration(
                                color: fieldFill,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.2,
                                ),
                              ),
                              child: Icon(
                                Icons.lock_reset_rounded,
                                size: context.dp(40),
                                color: colorScheme.primary,
                              ),
                            ),
                            SizedBox(height: context.dp(14)),
                            Text(
                              'Forgot Password',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: context.sp(26),
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                                letterSpacing: -0.5,
                              ),
                            ),
                            SizedBox(height: context.dp(6)),
                            Text(
                              'Enter your email address below to receive a password reset link',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: context.sp(13.5),
                                fontWeight: FontWeight.w500,
                                height: 1.4,
                                color: textSecondary,
                              ),
                            ),
                            SizedBox(height: context.dp(22)),

                            // Monochrome Card
                            RepaintBoundary(
                              child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.surfaceCard(isDark),
                                borderRadius: BorderRadius.circular(
                                  context.dp(22),
                                ),
                                border: Border.all(
                                  color: borderColor,
                                  width: 1.2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.45 : 0.07,
                                    ),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              padding: EdgeInsets.all(context.dp(20)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'EMAIL ADDRESS',
                                    style: TextStyle(
                                      fontSize: context.sp(10.5),
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.1,
                                      color: textSecondary,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(6)),
                                  TextField(
                                    controller: _emailController,
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [AutofillHints.email],
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) {
                                      if (!_isLoading) _resetPassword();
                                    },
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: context.sp(14.5),
                                    ),
                                    decoration: InputDecoration(
                                      prefixIcon: Icon(
                                        Icons.mail_outline_rounded,
                                        size: context.dp(20),
                                        color: textSecondary,
                                      ),
                                      prefixIconConstraints: BoxConstraints(
                                        minWidth: context.dp(42),
                                        minHeight: context.dp(40),
                                      ),
                                      hintText: "hello@example.com",
                                      hintStyle: TextStyle(
                                        fontSize: context.sp(14),
                                        color: textSecondary.withValues(
                                          alpha: 0.65,
                                        ),
                                      ),
                                      filled: true,
                                      fillColor: fieldFill,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: context.dp(16),
                                        vertical: context.dp(13),
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          context.dp(24),
                                        ),
                                        borderSide: BorderSide(
                                          color: borderColor,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          context.dp(24),
                                        ),
                                        borderSide: BorderSide(
                                          color: borderColor,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(
                                          context.dp(24),
                                        ),
                                        borderSide: BorderSide(
                                          color: colorScheme.primary,
                                          width: 1.4,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: context.dp(20)),

                                  // Monochrome Action Button
                                  SizedBox(
                                    width: double.infinity,
                                    height: context.dp(48),
                                    child: ElevatedButton(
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
                                          _isLoading ? null : _resetPassword,
                                      child: _isLoading
                                          ? SizedBox(
                                              width: context.dp(20),
                                              height: context.dp(20),
                                              child: CircularProgressIndicator(
                                                color: colorScheme.onPrimary,
                                                strokeWidth: 2.2,
                                              ),
                                            )
                                          : Text(
                                              'Send Reset Link',
                                              style: TextStyle(
                                                fontSize: context.sp(15.5),
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ),
                            SizedBox(height: context.dp(20)),

                            // Back to Login Footer
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => Navigator.pop(context),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(8),
                                  vertical: context.dp(6),
                                ),
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: context.dp(6),
                                  children: [
                                    Icon(
                                      Icons.arrow_back_rounded,
                                      size: context.dp(17),
                                      color: textPrimary,
                                    ),
                                    Text(
                                      "Back to Login",
                                      style: TextStyle(
                                        color: textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: context.sp(14),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
