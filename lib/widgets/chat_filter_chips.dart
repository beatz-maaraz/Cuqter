import 'package:cuqter/utils/colors.dart';
import 'package:flutter/material.dart';

/// Filter options shown beneath the chat list search bar.
enum ChatFilter { all, unread, groups, calls }

extension ChatFilterX on ChatFilter {
  String get label {
    switch (this) {
      case ChatFilter.all:
        return 'All';
      case ChatFilter.unread:
        return 'Unread';
      case ChatFilter.groups:
        return 'Groups';
      case ChatFilter.calls:
        return 'Calls';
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
      case ChatFilter.calls:
        return selected ? Icons.call_rounded : Icons.call_outlined;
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
      case ChatFilter.calls:
        return 'No calls yet — Start the conversation';
    }
  }
}

/// Horizontal scrollable row of compact pill-shaped filter chips for the
/// Cuqter chat list screen.
class ChatFilterChips extends StatelessWidget {
  final ChatFilter selectedFilter;
  final ValueChanged<ChatFilter> onSelected;
  final EdgeInsetsGeometry padding;

  const ChatFilterChips({
    super.key,
    required this.selectedFilter,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: 24.0),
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
        ],
      ),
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
      backgroundColor =
          isDark ? AppColors.accentHighlight : colorScheme.primary;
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
          splashColor: (isDark ? AppColors.accentHighlight : colorScheme.primary)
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
