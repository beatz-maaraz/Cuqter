import 'package:cuqter/data/app_release_history.dart';
import 'package:cuqter/services/update_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Post-install "What's New" dialog shown once immediately on the first launch
/// following an app update installation.
///
/// Tapping **Got It** persists the installed version under
/// `last_seen_whats_new_version` so it never reappears automatically for that
/// version.
class WhatsNewDialog extends StatelessWidget {
  final String version;
  final List<String> changes;

  static const String _seenVersionKey = 'last_seen_whats_new_version';
  static bool _isShowing = false;

  const WhatsNewDialog({
    super.key,
    required this.version,
    required this.changes,
  });

  /// Checks if the currently installed version differs from the last seen
  /// "What's New" version, and shows the dialog once if so.
  static Future<void> showIfUpdated(BuildContext context) async {
    if (_isShowing || !context.mounted) return;
    _isShowing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final info = await PackageInfo.fromPlatform();
      final installedVersion = info.version.trim();
      if (installedVersion.isEmpty) return;

      final lastSeen = prefs.getString(_seenVersionKey);
      if (lastSeen == installedVersion) return;

      final remoteNotes = await UpdateService.getReleaseNotes();
      final List<String> resolvedChanges;
      if (remoteNotes.isNotEmpty) {
        resolvedChanges = [remoteNotes];
      } else {
        final matchingEntry = kAppReleaseHistory.firstWhere(
          (entry) => entry.version == installedVersion,
          orElse: () => kAppReleaseHistory.first,
        );
        resolvedChanges = matchingEntry.changes;
      }

      if (!context.mounted) return;

      await Navigator.of(context, rootNavigator: true).push<void>(
        PageRouteBuilder<void>(
          opaque: true,
          fullscreenDialog: true,
          transitionDuration: const Duration(milliseconds: 260),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (_, _, _) => WhatsNewDialog(
            version: installedVersion,
            changes: resolvedChanges,
          ),
          transitionsBuilder: (_, animation, _, child) {
            return FadeTransition(
              opacity: CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              ),
              child: child,
            );
          },
        ),
      );
    } catch (e) {
      debugPrint('[WhatsNewDialog] Failed to check version: $e');
    } finally {
      _isShowing = false;
    }
  }

  Future<void> _dismissAndPersist(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_seenVersionKey, version);
    } catch (_) {}
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final divider = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    final parsedNotes = parseWhatsNewNotes(changes);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  context.dp(20),
                  context.dp(20),
                  context.dp(20),
                  context.dp(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header (matches AppUpdateScreen)
                    Column(
                      children: [
                        Container(
                          width: context.dp(60),
                          height: context.dp(60),
                          decoration: BoxDecoration(
                            color: fg,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.45 : 0.14,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Center(
                            child: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedSparkles,
                              color: inverseFg,
                              size: context.dp(26),
                              strokeWidth: 2.0,
                            ),
                          ),
                        ),
                        SizedBox(height: context.dp(16)),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(10),
                            vertical: context.dp(4),
                          ),
                          decoration: BoxDecoration(
                            color: fg.withValues(alpha: isDark ? 0.12 : 0.08),
                            borderRadius: BorderRadius.circular(context.dp(20)),
                            border: Border.all(color: divider),
                          ),
                          child: Text(
                            'UPDATED',
                            style: TextStyle(
                              fontSize: context.sp(10),
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                              color: fg,
                            ),
                          ),
                        ),
                        SizedBox(height: context.dp(10)),
                        Text(
                          "What's New",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: context.sp(22),
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: fg,
                          ),
                        ),
                        SizedBox(height: context.dp(6)),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: context.dp(12),
                            vertical: context.dp(5),
                          ),
                          decoration: BoxDecoration(
                            color: elevatedBg,
                            borderRadius: BorderRadius.circular(context.dp(20)),
                            border: Border.all(color: divider),
                          ),
                          child: Text(
                            'Cuqter v$version',
                            style: TextStyle(
                              fontSize: context.sp(12.5),
                              fontWeight: FontWeight.w700,
                              color: fg,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    SizedBox(height: context.dp(22)),

                    // Ordered release notes card (emoji-aware parser)
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(context.dp(18)),
                          border: Border.all(color: divider),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                context.dp(16),
                                context.dp(14),
                                context.dp(16),
                                context.dp(10),
                              ),
                              child: Text(
                                "WHAT'S NEW",
                                style: TextStyle(
                                  fontSize: context.sp(11),
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.0,
                                  color: muted,
                                ),
                              ),
                            ),
                            Divider(height: 1, color: divider),
                            Expanded(
                              child: ListView.separated(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(16),
                                  vertical: context.dp(14),
                                ),
                                itemCount: parsedNotes.length,
                                separatorBuilder: (_, _) =>
                                    SizedBox(height: context.dp(12)),
                                itemBuilder: (context, index) {
                                  final note = parsedNotes[index];
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: context.dp(26),
                                        height: context.dp(26),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: elevatedBg,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: divider),
                                        ),
                                        child: Text(
                                          note.emoji ?? '${index + 1}',
                                          style: TextStyle(
                                            fontSize: context.sp(
                                              note.emoji != null ? 13 : 11,
                                            ),
                                            fontWeight: FontWeight.w700,
                                            color: fg,
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: context.dp(12)),
                                      Expanded(
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            top: context.dp(3),
                                          ),
                                          child: Text(
                                            note.text,
                                            style: TextStyle(
                                              fontSize: context.sp(13.5),
                                              height: 1.4,
                                              color: fg.withValues(alpha: 0.9),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: context.dp(18)),

                    // Action footer
                    SizedBox(
                      width: double.infinity,
                      height: context.dp(46),
                      child: FilledButton(
                        onPressed: () => _dismissAndPersist(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: fg,
                          foregroundColor: inverseFg,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(context.dp(14)),
                          ),
                        ),
                        child: Text(
                          'Got It',
                          style: TextStyle(
                            fontSize: context.sp(14.5),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
