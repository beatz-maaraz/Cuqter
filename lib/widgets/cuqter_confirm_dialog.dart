import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';

/// Polished centered confirmation popup matching Cuqter's dark/light design
/// language (tinted circular icon badge, bold title, optional pill chip,
/// muted description, and side-by-side Cancel / Action buttons).
class CuqterConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  final Color? accentColor;
  final String? badgeLabel;
  final IconData? badgeIcon;
  final String cancelLabel;
  final String confirmLabel;
  final IconData? confirmIcon;
  final bool isDestructive;
  final VoidCallback? onConfirm;

  const CuqterConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    this.accentColor,
    this.badgeLabel,
    this.badgeIcon,
    this.cancelLabel = 'Cancel',
    this.confirmLabel = 'Confirm',
    this.confirmIcon,
    this.isDestructive = true,
    this.onConfirm,
  });

  /// Convenience helper that displays the dialog and resolves to `true` when
  /// confirmed, `false` when cancelled, or `null` when dismissed.
  static Future<bool?> show({
    required BuildContext context,
    required String title,
    required String message,
    IconData icon = Icons.delete_outline_rounded,
    Color? accentColor,
    String? badgeLabel,
    IconData? badgeIcon,
    String cancelLabel = 'Cancel',
    String confirmLabel = 'Delete',
    IconData? confirmIcon = Icons.delete_outline_rounded,
    bool isDestructive = true,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showDialog<bool>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => CuqterConfirmDialog(
        title: title,
        message: message,
        icon: icon,
        accentColor: accentColor,
        badgeLabel: badgeLabel,
        badgeIcon: badgeIcon,
        cancelLabel: cancelLabel,
        confirmLabel: confirmLabel,
        confirmIcon: confirmIcon,
        isDestructive: isDestructive,
        onConfirm: () => Navigator.of(dialogContext).pop(true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final surface = AppColors.modalSurface(isDark);
    final elevated = AppColors.elevatedSurface(isDark);
    final Color effectiveAccent =
        accentColor ??
        (isDestructive
            ? const Color(0xFFFF4545)
            : Theme.of(context).colorScheme.primary);

    return Dialog(
      backgroundColor: surface,
      insetPadding: EdgeInsets.symmetric(horizontal: context.dp(24)),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.dp(24)),
        side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.dp(22),
            context.dp(26),
            context.dp(22),
            context.dp(22),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Centered tinted circular icon badge
              Container(
                width: context.dp(60),
                height: context.dp(60),
                decoration: BoxDecoration(
                  color: effectiveAccent.withValues(alpha: isDark ? 0.16 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: effectiveAccent,
                  size: context.dp(28),
                ),
              ),
              SizedBox(height: context.dp(18)),

              // Bold centered title
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: context.sp(20),
                  fontWeight: FontWeight.w800,
                  color: fg,
                  letterSpacing: -0.3,
                ),
              ),

              // Optional info pill badge (e.g. "♡ rxt • 0 chats")
              if (badgeLabel != null && badgeLabel!.isNotEmpty) ...[
                SizedBox(height: context.dp(12)),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(14),
                    vertical: context.dp(7),
                  ),
                  decoration: BoxDecoration(
                    color: elevated,
                    borderRadius: BorderRadius.circular(context.dp(12)),
                    border: Border.all(color: divider),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (badgeIcon != null) ...[
                        Icon(badgeIcon, size: context.dp(14), color: muted),
                        SizedBox(width: context.dp(6)),
                      ],
                      Flexible(
                        child: Text(
                          badgeLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: context.sp(12.5),
                            fontWeight: FontWeight.w600,
                            color: fg.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              SizedBox(height: context.dp(14)),

              // Centered muted description
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: context.sp(13.5),
                  height: 1.42,
                  color: muted,
                ),
              ),

              SizedBox(height: context.dp(22)),

              // Equal-width side-by-side Cancel / Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: fg,
                        backgroundColor: Colors.transparent,
                        side: BorderSide(color: divider, width: 1.1),
                        padding: EdgeInsets.symmetric(vertical: context.dp(13)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(context.dp(12)),
                        ),
                      ),
                      child: Text(
                        cancelLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.sp(14),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: context.dp(12)),
                  Expanded(
                    child: FilledButton(
                      onPressed:
                          onConfirm ?? () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: effectiveAccent,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: context.dp(13)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(context.dp(12)),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (confirmIcon != null) ...[
                            Icon(confirmIcon, size: context.dp(16)),
                            SizedBox(width: context.dp(6)),
                          ],
                          Flexible(
                            child: Text(
                              confirmLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: context.sp(14),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
