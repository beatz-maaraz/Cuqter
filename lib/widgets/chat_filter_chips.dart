import 'package:cuqter/utils/chat_labels.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Filter options shown beneath the chat list search bar (or below Status).
enum ChatFilter { all, unread, favorites, groups }

extension ChatFilterX on ChatFilter {
  String get label {
    switch (this) {
      case ChatFilter.all:
        return 'All';
      case ChatFilter.unread:
        return 'Unread';
      case ChatFilter.favorites:
        return 'Favorites';
      case ChatFilter.groups:
        return 'Groups';
    }
  }

  List<List<dynamic>> hugeIcon() {
    switch (this) {
      case ChatFilter.all:
        return huge.HugeIcons.strokeRoundedBubbleChat;
      case ChatFilter.unread:
        return huge.HugeIcons.strokeRoundedMessage02;
      case ChatFilter.favorites:
        return huge.HugeIcons.strokeRoundedFavourite;
      case ChatFilter.groups:
        return huge.HugeIcons.strokeRoundedUserGroup;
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
      case ChatFilter.favorites:
        return selected
            ? Icons.favorite_rounded
            : Icons.favorite_border_rounded;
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
      case ChatFilter.favorites:
        return 'No favorite chats yet — Add Favorites from a profile';
      case ChatFilter.groups:
        return 'No group chats yet — Start the conversation';
    }
  }
}

/// Returns the empty-state copy for a selected dynamic chat label.
String chatLabelEmptyStateMessage(String label) {
  return 'No chats labeled "$label" yet — Add labels from a profile';
}

/// Horizontal scrollable row of compact pill-shaped filter chips for the
/// Cuqter chat list screen.
class ChatFilterChips extends StatelessWidget {
  final ChatFilter selectedFilter;
  final ValueChanged<ChatFilter> onSelected;
  final List<String> labels;
  final Map<String, String>? labelIcons;
  final String? selectedLabel;
  final ValueChanged<String?>? onLabelSelected;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onAddFilter;

  const ChatFilterChips({
    super.key,
    required this.selectedFilter,
    required this.onSelected,
    this.labels = const <String>[],
    this.labelIcons,
    this.selectedLabel,
    this.onLabelSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: 24.0),
    this.onAddFilter,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final activeLabelLower = selectedLabel?.toLowerCase();
    final hasActiveLabel =
        activeLabelLower != null && activeLabelLower.isNotEmpty;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const ClampingScrollPhysics(),
      padding: padding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final filter in ChatFilter.values.where(
            (f) => f != ChatFilter.groups,
          )) ...[
            if (filter != ChatFilter.all) const SizedBox(width: 8),
            _FilterChipPill(
              label: filter.label,
              icon: filter.hugeIcon(),
              isSelected: !hasActiveLabel && selectedFilter == filter,
              isDark: isDark,
              colorScheme: colorScheme,
              onTap: () => onSelected(filter),
            ),
          ],
          for (final label in labels) ...[
            const SizedBox(width: 8),
            _FilterChipPill(
              label: label,
              icon: hugeIconForChatLabel(label, customIcons: labelIcons),
              isSelected: activeLabelLower == label.toLowerCase(),
              isDark: isDark,
              colorScheme: colorScheme,
              onTap: () {
                if (onLabelSelected == null) return;
                if (activeLabelLower == label.toLowerCase()) {
                  onLabelSelected!(null);
                } else {
                  onLabelSelected!(label);
                }
              },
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
      message: 'Manage labels',
      child: Semantics(
        button: true,
        label: 'Add or manage labels',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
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
              child: Center(
                child: huge.HugeIcon(
                  icon: huge.HugeIcons.strokeRoundedAdd01,
                  size: 16,
                  color: foregroundColor,
                  strokeWidth: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final List<List<dynamic>> icon;
  final bool isSelected;
  final bool isDark;
  final ColorScheme colorScheme;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.icon,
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
      label: label,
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
                huge.HugeIcon(
                  icon: icon,
                  size: 14,
                  color: foregroundColor,
                  strokeWidth: isSelected ? 2.1 : 1.8,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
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
