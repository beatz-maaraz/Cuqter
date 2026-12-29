import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:flutter/material.dart';

/// Bottom drawer panel combining **Emojis** and compact **Stickers** in a
/// continuous, strictly non-bouncing scrollable layout (`ClampingScrollPhysics`
/// and `Curves.easeInOut`).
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
    (glyph: '💯', label: '100'),
    (glyph: '🤝', label: 'Deal'),
    (glyph: '🎯', label: 'Goal'),
    (glyph: '🚀', label: 'Go'),
    (glyph: '🌟', label: 'Star'),
    (glyph: '💬', label: 'Chat'),
  ];

  late final PageController _pageController;
  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
    _pageController = PageController(initialPage: _selectedTab);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    if (_selectedTab == index) return;
    setState(() => _selectedTab = index);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
      );
    }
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
          // Top segmented bar for Emojis / Stickers
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.dp(12),
              context.dp(8),
              context.dp(12),
              context.dp(6),
            ),
            child: Container(
              height: context.dp(34),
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
                    onTap: () => _selectTab(0),
                  ),
                  _SegmentedTab(
                    label: 'Stickers',
                    icon: Icons.sticky_note_2_outlined,
                    selected: _selectedTab == 1,
                    fg: fg,
                    muted: muted,
                    activeBg: colorScheme.primary,
                    activeFg: colorScheme.onPrimary,
                    onTap: () => _selectTab(1),
                  ),
                ],
              ),
            ),
          ),
          // Continuous horizontal quick-sticker strip directly inside the drawer
          SizedBox(
            height: context.dp(40),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.symmetric(horizontal: context.dp(12)),
              itemCount: _stickers.length,
              separatorBuilder: (_, _) => SizedBox(width: context.dp(6)),
              itemBuilder: (context, index) {
                final sticker = _stickers[index];
                return Material(
                  color: AppColors.elevatedSurface(isDark),
                  borderRadius: BorderRadius.circular(context.dp(10)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(context.dp(10)),
                    onTap: () => widget.onStickerSelected?.call(sticker.glyph),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.dp(9),
                        vertical: context.dp(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            sticker.glyph,
                            style: TextStyle(fontSize: context.sp(18)),
                          ),
                          SizedBox(width: context.dp(4)),
                          Text(
                            sticker.label,
                            style: TextStyle(
                              fontSize: context.sp(10.5),
                              fontWeight: FontWeight.w600,
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: context.dp(6)),
          Divider(height: 1, color: divider.withValues(alpha: 0.6)),
          // Swipeable non-bouncing content pane between Emojis & Stickers grids
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const ClampingScrollPhysics(),
              onPageChanged: (index) {
                if (index != _selectedTab) {
                  setState(() => _selectedTab = index);
                }
              },
              children: [
                ScrollConfiguration(
                  behavior: ScrollConfiguration.of(
                    context,
                  ).copyWith(physics: const ClampingScrollPhysics()),
                  child: widget.emojiView,
                ),
                GridView.builder(
                  physics: const ClampingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    context.dp(12),
                    context.dp(8),
                    context.dp(12),
                    context.dp(12),
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 6,
                    mainAxisSpacing: context.dp(8),
                    crossAxisSpacing: context.dp(8),
                    childAspectRatio: 1,
                  ),
                  itemCount: _stickers.length,
                  itemBuilder: (context, index) {
                    final sticker = _stickers[index];
                    return Material(
                      color: AppColors.elevatedSurface(isDark),
                      borderRadius: BorderRadius.circular(context.dp(10)),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(context.dp(10)),
                        onTap: () =>
                            widget.onStickerSelected?.call(sticker.glyph),
                        child: Center(
                          child: Text(
                            sticker.glyph,
                            style: TextStyle(fontSize: context.sp(22)),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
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
                size: context.dp(14),
                color: selected ? activeFg : muted,
              ),
              SizedBox(width: context.dp(5)),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: context.sp(12),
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
