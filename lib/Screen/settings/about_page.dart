import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/Screen/settings/faq_page.dart';
import 'package:cuqter/Screen/settings/report_problem_page.dart';
import 'package:cuqter/services/update_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/update_dialog.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Future<void> _launchUrl(String urlString) async {
    final Uri url = Uri.parse(urlString);
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'About Cuqter',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: context.dp(16),
          vertical: context.dp(14),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(height: context.dp(6)),
                // Logo / Header with Glowing Gradients (3D look)
                Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Outer glowing 3D-styled ring
                      Container(
                        width: context.dp(106).clamp(88.0, 128.0),
                        height: context.dp(106).clamp(88.0, 128.0),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              colorScheme.primary,
                              colorScheme.primary.withValues(alpha: 0.5),
                              colorScheme.primaryContainer,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: colorScheme.primary.withValues(alpha: 0.3),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                      ),
                      // Inner container showing official brand icon cleanly clipped
                      Container(
                        width: context.dp(88).clamp(72.0, 108.0),
                        height: context.dp(88).clamp(72.0, 108.0),
                        decoration: BoxDecoration(
                          color: colorScheme.surface,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/icon/icon.png',
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.chat_bubble_rounded,
                              size: context.dp(42),
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: context.dp(16)),
                Text(
                  'Cuqter Messenger',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(22),
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                    letterSpacing: -0.4,
                  ),
                ),
                SizedBox(height: context.dp(6)),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snapshot) {
                    final versionText =
                        (snapshot.hasData && snapshot.data != null)
                            ? 'Version ${snapshot.data!.version} (${snapshot.data!.buildNumber})'
                            : 'Version 1.4.21'; // Fallback
                    return Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(10),
                        vertical: context.dp(4),
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(context.dp(16)),
                      ),
                      child: Text(
                        versionText,
                        textScaler: context.clampedTextScaler(maxScale: 1.15),
                        style: TextStyle(
                          fontSize: context.sp(11),
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    );
                  },
                ),
                SizedBox(height: context.dp(10)),
                const _CheckForUpdatesButton(),
                SizedBox(height: context.dp(16)),
                Text(
                  'Cuqter is a next-generation messaging platform built to prioritize your privacy, comfort, and interactive styling. Connect seamlessly with friends, personalize your chat experience, and explore built-in AI generators.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(13),
                    height: 1.5,
                    color: colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
                SizedBox(height: context.dp(22)),

                // Key Features Section
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'CORE FEATURES',
                    style: TextStyle(
                      fontSize: context.sp(11),
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.0,
                      color: colorScheme.onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                SizedBox(height: context.dp(8)),
                _buildFeatureCard(
                  context,
                  icon: huge.HugeIcons.strokeRoundedBubbleChat,
                  title: 'Cozy Interface',
                  description:
                      'Highly customized theme system with light/dark options and rich chat wallpapers.',
                ),
                SizedBox(height: context.dp(8)),
                _buildFeatureCard(
                  context,
                  icon: huge.HugeIcons.strokeRoundedSecurityValidation,
                  title: 'Secure Delivery',
                  description:
                      'Real-time database updates with message seen/unseen tick statuses.',
                ),
                SizedBox(height: context.dp(8)),
                _buildFeatureCard(
                  context,
                  icon: huge.HugeIcons.strokeRoundedAiBrain01,
                  title: 'AI Image Generator',
                  description:
                      'Create and generate artwork directly into your conversations.',
                ),
                SizedBox(height: context.dp(22)),

                // Support, Legal & Policy links
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: context.dp(8),
                  runSpacing: context.dp(2),
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(10),
                          vertical: context.dp(6),
                        ),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const FaqPage(),
                          ),
                        );
                      },
                      child: Text(
                        'FAQ',
                        style: TextStyle(
                          fontSize: context.sp(13),
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(10),
                          vertical: context.dp(6),
                        ),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const ReportProblemPage(),
                          ),
                        );
                      },
                      child: Text(
                        'Send Feedback',
                        style: TextStyle(
                          fontSize: context.sp(13),
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(10),
                          vertical: context.dp(6),
                        ),
                      ),
                      onPressed: () => _launchUrl('https://cuqter.com/terms'),
                      child: Text(
                        'Terms of Service',
                        style: TextStyle(
                          fontSize: context.sp(13),
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(10),
                          vertical: context.dp(6),
                        ),
                      ),
                      onPressed: () =>
                          _launchUrl('https://cuqter.com/privacy'),
                      child: Text(
                        'Privacy Policy',
                        style: TextStyle(
                          fontSize: context.sp(13),
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: context.dp(14)),
                Text(
                  '© 2026 Cuqter UI. All rights reserved.',
                  style: TextStyle(
                    fontSize: context.sp(11),
                    color: colorScheme.onSurface.withValues(alpha: 0.4),
                  ),
                ),
                SizedBox(height: context.dp(16)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureCard(
    BuildContext context, {
    required List<List<dynamic>> icon,
    required String title,
    required String description,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(context.dp(12)),
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(context.dp(8)),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: huge.HugeIcon(
              icon: icon,
              size: context.dp(19),
              color: colorScheme.primary,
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
                    fontSize: context.sp(14),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: context.dp(2)),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: context.sp(12),
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckForUpdatesButton extends StatefulWidget {
  const _CheckForUpdatesButton();

  @override
  State<_CheckForUpdatesButton> createState() => _CheckForUpdatesButtonState();
}

class _CheckForUpdatesButtonState extends State<_CheckForUpdatesButton> {
  bool _isChecking = false;

  Future<void> _onCheckPressed() async {
    if (_isChecking) return;
    setState(() => _isChecking = true);
    try {
      final info = await UpdateService.checkForUpdate(forceRefresh: true);
      if (!mounted) return;
      if (info != null) {
        await UpdateDialog.show(context, info);
      } else {
        showCustomSnackBar(
          context,
          'You are on the latest version',
          type: SnackBarType.success,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMain = AppColors.textMain(isDark);
    final textMuted = AppColors.textMuted(isDark);

    return Material(
      color: AppColors.elevatedSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.dp(18)),
        side: BorderSide(color: AppColors.dividerColor(isDark)),
      ),
      child: InkWell(
        onTap: _isChecking ? null : _onCheckPressed,
        borderRadius: BorderRadius.circular(context.dp(18)),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(10),
            vertical: context.dp(5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isChecking)
                SizedBox(
                  width: context.dp(12),
                  height: context.dp(12),
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: textMain,
                  ),
                )
              else
                Icon(
                  Icons.refresh_rounded,
                  size: context.dp(13),
                  color: textMain,
                ),
              SizedBox(width: context.dp(5)),
              Text(
                _isChecking ? 'Checking...' : 'Check for updates',
                textScaler: context.clampedTextScaler(maxScale: 1.15),
                style: TextStyle(
                  fontSize: context.sp(11),
                  fontWeight: FontWeight.w600,
                  color: _isChecking ? textMuted : textMain,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
