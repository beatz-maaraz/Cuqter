import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';

/// Segmented bottom drawer panel separating **Emojis** and **Stickers**
/// with smooth, strictly non-bouncing transitions (`Curves.easeInOut` and
/// `ClampingScrollPhysics`).
class EmojiStickerDrawer extends StatefulWidget {
  final Widget emojiView;
  final ValueChanged<String>? onStickerSelected;
  final int initialTab;

  const EmojiStickerDrawer({
    super.key,
    required this.emojiView,
    this.onStickerSelected,
    this.initialTab = 0,
  });

  @override
  State<EmojiStickerDrawer> createState() => _EmojiStickerDrawerState();
}

class _EmojiStickerDrawerState extends State<EmojiStickerDrawer> {
  static const List<({String glyph, String label})> _stickers = [
    (glyph: '👋', label: 'Hi'),
    (glyph: '😄', label: 'Happy'),
    (glyph: '❤️', label: 'Love'),
    (glyph: '🔥', label: 'Fire'),
    (glyph: '🎉', label: 'Party'),
    (glyph: '👍', label: 'Nice'),
    (glyph: '😂', label: 'Haha'),
    (glyph: '😍', label: 'Cute'),
    (glyph: '🙏', label: 'Thanks'),
    (glyph: '😎', label: 'Cool'),
    (glyph: '🥳', label: 'Cheers'),
    (glyph: '✨', label: 'Spark'),
  ];

  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final bg = AppColors.surfaceCard(isDark);
    final divider = AppColors.dividerColor(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);

    return ColoredBox(
      color: bg,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.dp(12),
              context.dp(8),
              context.dp(12),
              context.dp(6),
            ),
            child: Container(
              height: context.dp(36),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.elevatedSurface(isDark),
                borderRadius: BorderRadius.circular(context.dp(12)),
                border: Border.all(color: divider),
              ),
              child: Row(
                children: [
                  _SegmentedTab(
                    label: 'Emojis',
                    icon: Icons.emoji_emotions_outlined,
                    selected: _selectedTab == 0,
                    fg: fg,
                    muted: muted,
                    activeBg: colorScheme.primary,
                    activeFg: colorScheme.onPrimary,
                    onTap: () => setState(() => _selectedTab = 0),
                  ),
                  _SegmentedTab(
                    label: 'Stickers',
                    icon: Icons.sticky_note_2_outlined,
                    selected: _selectedTab == 1,
                    fg: fg,
                    muted: muted,
                    activeBg: colorScheme.primary,
                    activeFg: colorScheme.onPrimary,
                    onTap: () => setState(() => _selectedTab = 1),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeInOut,
              switchOutCurve: Curves.easeInOut,
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: _selectedTab == 0
                  ? KeyedSubtree(
                      key: const ValueKey('drawer_emojis'),
                      child: widget.emojiView,
                    )
                  : KeyedSubtree(
                      key: const ValueKey('drawer_stickers'),
                      child: GridView.builder(
                        physics: const ClampingScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          context.dp(12),
                          context.dp(4),
                          context.dp(12),
                          context.dp(12),
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: context.dp(10),
                          crossAxisSpacing: context.dp(10),
                          childAspectRatio: 1,
                        ),
                        itemCount: _stickers.length,
                        itemBuilder: (context, index) {
                          final sticker = _stickers[index];
                          return Material(
                            color: AppColors.elevatedSurface(isDark),
                            borderRadius: BorderRadius.circular(context.dp(14)),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                context.dp(14),
                              ),
                              onTap: () =>
                                  widget.onStickerSelected?.call(sticker.glyph),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    sticker.glyph,
                                    style: TextStyle(fontSize: context.sp(28)),
                                  ),
                                  SizedBox(height: context.dp(2)),
                                  Text(
                                    sticker.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: context.sp(10),
                                      fontWeight: FontWeight.w600,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentedTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color fg;
  final Color muted;
  final Color activeBg;
  final Color activeFg;
  final VoidCallback onTap;

  const _SegmentedTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.fg,
    required this.muted,
    required this.activeBg,
    required this.activeFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
          decoration: BoxDecoration(
            color: selected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(context.dp(9)),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: context.dp(15),
                color: selected ? activeFg : muted,
              ),
              SizedBox(width: context.dp(6)),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(12.5),
                  fontWeight: FontWeight.w700,
                  color: selected ? activeFg : fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
