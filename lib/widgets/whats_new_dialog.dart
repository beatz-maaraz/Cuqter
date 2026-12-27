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

      final isDark = Theme.of(context).brightness == Brightness.dark;
      await Navigator.of(context, rootNavigator: true).push<void>(
        PageRouteBuilder<void>(
          opaque: false,
          fullscreenDialog: true,
          barrierDismissible: false,
          barrierColor: AppColors.modalScrim(isDark),
          transitionDuration: const Duration(milliseconds: 240),
          reverseTransitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (_, _, _) => WhatsNewDialog(
            version: installedVersion,
            changes: resolvedChanges,
          ),
          transitionsBuilder: (_, animation, _, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
                child: child,
              ),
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
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final divider = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return PopScope(
      canPop: false,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(20),
            vertical: context.dp(24),
          ),
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: Responsive.dialogConstraints(
                context,
                maxWidth: 360,
                maxHeightFraction: 0.78,
              ),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: AppColors.modalDecoration(
                  context,
                  borderRadius: context.dp(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Header
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(18),
                        vertical: context.dp(16),
                      ),
                      decoration: BoxDecoration(
                        color: elevatedBg,
                        border: Border(bottom: BorderSide(color: divider)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: context.dp(40),
                            height: context.dp(40),
                            decoration: BoxDecoration(
                              color: fg,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: huge.HugeIcon(
                                icon: huge.HugeIcons.strokeRoundedSparkles,
                                color: inverseFg,
                                size: context.dp(20),
                                strokeWidth: 2.0,
                              ),
                            ),
                          ),
                          SizedBox(width: context.dp(12)),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "What's New",
                                  style: TextStyle(
                                    color: fg,
                                    fontSize: context.sp(17),
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                SizedBox(height: context.dp(2)),
                                Text(
                                  'Cuqter v$version',
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: context.sp(12),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Ordered release notes (emoji-aware parser)
                    Flexible(
                      child: Builder(
                        builder: (context) {
                          final parsedNotes = parseWhatsNewNotes(changes);
                          return ListView.separated(
                            shrinkWrap: true,
                            padding: EdgeInsets.symmetric(
                              horizontal: context.dp(18),
                              vertical: context.dp(14),
                            ),
                            itemCount: parsedNotes.length,
                            separatorBuilder: (_, _) =>
                                SizedBox(height: context.dp(10)),
                            itemBuilder: (context, index) {
                              final note = parsedNotes[index];
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: context.dp(24),
                                    height: context.dp(24),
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
                                          note.emoji != null ? 12.5 : 10.5,
                                        ),
                                        fontWeight: FontWeight.w700,
                                        color: fg,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: context.dp(10)),
                                  Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        top: context.dp(2),
                                      ),
                                      child: Text(
                                        note.text,
                                        style: TextStyle(
                                          fontSize: context.sp(13),
                                          height: 1.38,
                                          color: fg.withValues(alpha: 0.9),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),

                    // Action footer
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        context.dp(16),
                        context.dp(6),
                        context.dp(16),
                        context.dp(16),
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: context.dp(44),
                        child: FilledButton(
                          onPressed: () => _dismissAndPersist(context),
                          style: FilledButton.styleFrom(
                            backgroundColor: fg,
                            foregroundColor: inverseFg,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                context.dp(14),
                              ),
                            ),
                          ),
                          child: Text(
                            'Got It',
                            style: TextStyle(
                              fontSize: context.sp(14),
                              fontWeight: FontWeight.w700,
                            ),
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
