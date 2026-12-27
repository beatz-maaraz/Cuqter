import 'package:cuqter/utils/colors.dart';
import 'package:flutter/material.dart';

/// Filter options shown beneath the chat list search bar (or below Status).
enum ChatFilter { all, unread, groups }

extension ChatFilterX on ChatFilter {
  String get label {
    switch (this) {
      case ChatFilter.all:
        return 'All';
      case ChatFilter.unread:
        return 'Unread';
      case ChatFilter.groups:
        return 'Groups';
    }
  }

  IconData icon({required bool selected}) {
    switch (this) {
      case ChatFilter.all:
        return selected
            ? Icons.chat_bubble_rounded
            : Icons.chat_bubble_outline_rounded;
      case ChatFilter.unread:
        return selected
            ? Icons.mark_chat_unread_rounded
            : Icons.mark_chat_unread_outlined;
      case ChatFilter.groups:
        return selected ? Icons.group_rounded : Icons.group_outlined;
    }
  }

  String get emptyStateMessage {
    switch (this) {
      case ChatFilter.all:
        return 'No messages yet — Start the conversation';
      case ChatFilter.unread:
        return 'No unread messages — You\'re all caught up';
      case ChatFilter.groups:
        return 'No group chats yet — Start the conversation';
    }
  }
}

/// Horizontal scrollable row of compact pill-shaped filter chips for the
/// Cuqter chat list screen.
class ChatFilterChips extends StatelessWidget {
  final ChatFilter selectedFilter;
  final ValueChanged<ChatFilter> onSelected;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onAddFilter;

  const ChatFilterChips({
    super.key,
    required this.selectedFilter,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: 24.0),
    this.onAddFilter,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: padding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < ChatFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _FilterChipPill(
              filter: ChatFilter.values[i],
              isSelected: selectedFilter == ChatFilter.values[i],
              isDark: isDark,
              colorScheme: colorScheme,
              onTap: () => onSelected(ChatFilter.values[i]),
            ),
          ],
          if (onAddFilter != null) ...[
            const SizedBox(width: 8),
            _AddFilterChipButton(
              isDark: isDark,
              colorScheme: colorScheme,
              onTap: onAddFilter!,
            ),
          ],
        ],
      ),
    );
  }
}

class _AddFilterChipButton extends StatelessWidget {
  final bool isDark;
  final ColorScheme colorScheme;
  final VoidCallback onTap;

  const _AddFilterChipButton({
    required this.isDark,
    required this.colorScheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final backgroundColor = isDark
        ? AppColors.persistentBar.withValues(alpha: 0.72)
        : const Color(0xFFF3F4F6);
    final borderColor = isDark
        ? AppColors.interactiveContainer.withValues(alpha: 0.45)
        : const Color(0xFFE5E7EB);
    final foregroundColor = isDark
        ? AppColors.textPrimary.withValues(alpha: 0.86)
        : const Color(0xFF4B5563);

    return Tooltip(
      message: 'New filter (Coming soon)',
      child: Semantics(
        button: true,
        label: 'Create new filter, coming soon',
        child: Material(
          color: Colors.transparent,
          child: Builder(
            builder: (btnCtx) => InkWell(
              onTap: () => _showNearbyComingSoon(btnCtx),
              borderRadius: BorderRadius.circular(20),
              splashColor:
                  (isDark ? AppColors.accentHighlight : colorScheme.primary)
                      .withValues(alpha: 0.16),
              highlightColor: Colors.transparent,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 1),
                ),
                child: Icon(
                  Icons.add_rounded,
                  size: 16,
                  color: foregroundColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showNearbyComingSoon(BuildContext btnCtx) {
    final overlay = Overlay.of(btnCtx).context.findRenderObject() as RenderBox?;
    final box = btnCtx.findRenderObject() as RenderBox?;
    if (overlay == null || box == null) {
      onTap();
      return;
    }

    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = box.localToGlobal(
      box.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    final position = RelativeRect.fromLTRB(
      topLeft.dx,
      bottomRight.dy + 6,
      overlay.size.width - bottomRight.dx,
      overlay.size.height - bottomRight.dy,
    );

    showMenu<void>(
      context: btnCtx,
      position: position,
      elevation: 10,
      color: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.modalBorder(isDark), width: 1.1),
      ),
      constraints: const BoxConstraints(minWidth: 150, maxWidth: 210),
      items: [
        PopupMenuItem<void>(
          enabled: false,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 15,
                color: AppColors.textMain(isDark),
              ),
              const SizedBox(width: 8),
              Text(
                'Filters coming soon',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMain(isDark),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final ChatFilter filter;
  final bool isSelected;
  final bool isDark;
  final ColorScheme colorScheme;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.filter,
    required this.isSelected,
    required this.isDark,
    required this.colorScheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color backgroundColor;
    final Color borderColor;
    final Color foregroundColor;

    if (isSelected) {
      backgroundColor = isDark
          ? AppColors.accentHighlight
          : colorScheme.primary;
      borderColor = backgroundColor;
      foregroundColor = isDark ? AppColors.baseScreen : colorScheme.onPrimary;
    } else {
      backgroundColor = isDark
          ? AppColors.persistentBar.withValues(alpha: 0.72)
          : const Color(0xFFF3F4F6);
      borderColor = isDark
          ? AppColors.interactiveContainer.withValues(alpha: 0.45)
          : const Color(0xFFE5E7EB);
      foregroundColor = isDark
          ? AppColors.textPrimary.withValues(alpha: 0.86)
          : const Color(0xFF4B5563);
    }

    return Semantics(
      button: true,
      selected: isSelected,
      label: filter.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          splashColor:
              (isDark ? AppColors.accentHighlight : colorScheme.primary)
                  .withValues(alpha: 0.16),
          highlightColor: Colors.transparent,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  filter.icon(selected: isSelected),
                  size: 14,
                  color: foregroundColor,
                ),
                const SizedBox(width: 5),
                Text(
                  filter.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: foregroundColor,
                    height: 1.0,
                    letterSpacing: -0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
