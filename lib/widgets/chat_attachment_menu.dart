import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Shared attachment popup menu matching the DM chat `+` menu styling,
/// rendered consistently with [HugeIcons].
class ChatAttachmentMenu extends StatelessWidget {
  final VoidCallback? onGalleryTap;
  final VoidCallback? onAudioTap;
  final VoidCallback? onDocumentTap;
  final VoidCallback? onLocationTap;
  final VoidCallback? onContactsTap;
  final VoidCallback? onUserTap;
  final String? footerText;

  const ChatAttachmentMenu({
    super.key,
    this.onGalleryTap,
    this.onAudioTap,
    this.onDocumentTap,
    this.onLocationTap,
    this.onContactsTap,
    this.onUserTap,
    this.footerText,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);

    final items = <Widget>[
      if (onGalleryTap != null)
        _ChatAttachmentMenuItem(
          icon: huge.HugeIcons.strokeRoundedImage02,
          label: 'Gallery',
          color: fg,
          onTap: onGalleryTap!,
        ),
      if (onAudioTap != null)
        _ChatAttachmentMenuItem(
          icon: huge.HugeIcons.strokeRoundedMusicNote01,
          label: 'Audio',
          color: fg,
          onTap: onAudioTap!,
        ),
      if (onDocumentTap != null)
        _ChatAttachmentMenuItem(
          icon: huge.HugeIcons.strokeRoundedFile01,
          label: 'Document',
          color: fg,
          onTap: onDocumentTap!,
        ),
      if (onLocationTap != null)
        _ChatAttachmentMenuItem(
          icon: huge.HugeIcons.strokeRoundedLocation01,
          label: 'Location',
          color: fg,
          onTap: onLocationTap!,
        ),
      if (onContactsTap != null)
        _ChatAttachmentMenuItem(
          icon: huge.HugeIcons.strokeRoundedContactBook,
          label: 'Contacts',
          color: fg,
          onTap: onContactsTap!,
        ),
      if (onUserTap != null)
        _ChatAttachmentMenuItem(
          icon: huge.HugeIcons.strokeRoundedUser,
          label: 'User',
          color: fg,
          onTap: onUserTap!,
        ),
    ];

    final radius = context.dp(20);
    return Container(
      width: (MediaQuery.sizeOf(context).width * 0.56).clamp(176.0, 228.0),
      decoration: BoxDecoration(
        color: AppColors.modalSurface(isDark),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.modalBorder(isDark), width: 1.25),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Padding(
          padding: EdgeInsets.all(context.dp(6)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...items,
              if (footerText != null && footerText!.trim().isNotEmpty) ...[
                Divider(
                  height: context.dp(8),
                  color: AppColors.dividerColor(isDark),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.dp(8),
                    vertical: context.dp(4),
                  ),
                  child: Text(
                    footerText!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: context.sp(10.5)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatAttachmentMenuItem extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ChatAttachmentMenuItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(context.dp(14)),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: context.dp(12),
            vertical: context.dp(10),
          ),
          child: Row(
            children: [
              huge.HugeIcon(
                icon: icon,
                size: context.dp(20),
                color: color,
                strokeWidth: 1.85,
              ),
              SizedBox(width: context.dp(12)),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: context.sp(14),
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
