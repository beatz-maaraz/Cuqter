import 'package:cuqter/models/group_model.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';

/// Deterministic circular initials avatar tinted by [avatarColor].
/// Uses zero cloud storage or network images.
class GroupAvatar extends StatelessWidget {
  final String name;
  final String avatarColor;
  final double size;
  final bool showBorder;

  const GroupAvatar({
    super.key,
    required this.name,
    required this.avatarColor,
    this.size = 44,
    this.showBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = parseGroupAvatarColor(avatarColor);
    final initials = groupInitialsFromName(name);
    final fontSize = (size * 0.36).clamp(11.0, 32.0);
    final luminance = bgColor.computeLuminance();
    final fgColor = luminance > 0.65 ? Colors.black87 : Colors.white;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: showBorder
            ? Border.all(
                color: Colors.white.withValues(alpha: 0.18),
                width: 1.5,
              )
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        maxLines: 1,
        style: TextStyle(
          color: fgColor,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          height: 1.0,
        ),
      ),
    );
  }
}

/// Compact pill badge displaying a member's [GroupRole] (`Admin` / `Member`).
class RoleBadge extends StatelessWidget {
  final GroupRole role;

  const RoleBadge({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAdmin = role == GroupRole.admin;

    final Color bg = isAdmin
        ? (isDark ? const Color(0xFF1D4ED8) : const Color(0xFF2563EB))
        : AppColors.elevatedSurface(isDark);
    final Color fg = isAdmin ? Colors.white : AppColors.textMuted(isDark);
    final Color borderColor = isAdmin
        ? Colors.transparent
        : AppColors.dividerColor(isDark);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.dp(8),
        vertical: context.dp(3),
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(context.dp(20)),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        role.label,
        maxLines: 1,
        style: TextStyle(
          color: fg,
          fontSize: context.sp(10.5),
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          height: 1.0,
        ),
      ),
    );
  }
}

/// Reusable list tile displaying a resolved [GroupMember] with initials avatar,
/// optional `(You)` highlight, subtitle, and [RoleBadge].
class MemberTile extends StatelessWidget {
  final GroupMember member;
  final bool isCurrentUser;
  final bool showRoleBadge;
  final Widget? trailing;
  final VoidCallback? onTap;

  const MemberTile({
    super.key,
    required this.member,
    this.isCurrentUser = false,
    this.showRoleBadge = true,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final colorIndex = member.uid.hashCode.abs() % kGroupAvatarColors.length;
    final avatarHex = member.isMissingProfile
        ? '#52525B'
        : kGroupAvatarColors[colorIndex];

    return Material(
      color: Colors.transparent,
      child: ListTile(
        onTap: onTap,
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(14),
          vertical: context.dp(2),
        ),
        leading: GroupAvatar(
          name: member.displayName,
          avatarColor: avatarHex,
          size: context.dp(40),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                member.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: member.isMissingProfile ? muted : fg,
                  fontSize: context.sp(14.5),
                  fontWeight: isCurrentUser ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            if (isCurrentUser) ...[
              SizedBox(width: context.dp(5)),
              Text(
                '(You)',
                style: TextStyle(
                  color: muted,
                  fontSize: context.sp(12.5),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        subtitle: member.subtitle.isNotEmpty
            ? Text(
                member.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: muted, fontSize: context.sp(12)),
              )
            : null,
        trailing:
            trailing ?? (showRoleBadge ? RoleBadge(role: member.role) : null),
      ),
    );
  }
}
