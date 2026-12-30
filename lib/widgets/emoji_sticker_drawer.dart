import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:hugeicons/hugeicons.dart' as huge;

/// Bottom drawer panel combining **Emojis** and compact **Stickers** in a
/// continuous, strictly non-bouncing scrollable layout (`ClampingScrollPhysics`
/// and `Curves.easeInOut`).
class EmojiStickerDrawer extends StatefulWidget {
  final Widget emojiView;
  final ValueChanged<String>? onStickerSelected;
  final VoidCallback? onSearchPressed;
  final VoidCallback? onBackspacePressed;
  final int initialTab;

  const EmojiStickerDrawer({
    super.key,
    required this.emojiView,
    this.onStickerSelected,
    this.onSearchPressed,
    this.onBackspacePressed,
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
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<Emoji> _searchResults = const [];

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
    _pageController = PageController(initialPage: _selectedTab);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _onSearchChanged(String raw) async {
    final query = raw.trim();
    if (query.isEmpty) {
      if (mounted) setState(() => _searchResults = const []);
      return;
    }
    final matches = await EmojiPickerUtils().searchEmoji(
      query,
      defaultEmojiSet,
    );
    if (!mounted || _searchController.text.trim() != query) return;
    setState(() => _searchResults = matches);
  }

  void _toggleSearch() {
    if (widget.onSearchPressed != null) {
      widget.onSearchPressed!();
      return;
    }
    setState(() {
      _isSearching = !_isSearching;
      if (_isSearching) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocusNode.requestFocus();
        });
      } else {
        _searchController.clear();
        _searchResults = const [];
        _searchFocusNode.unfocus();
      }
    });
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
    final muted = AppColors.textMuted(isDark);

    return ColoredBox(
      color: bg,
      child: Column(
        children: [
          // Top bar: Search (left) | Icon-only Emojis/Stickers pill (center) | Clear/Backspace (right)
          Padding(
            padding: EdgeInsets.fromLTRB(
              context.dp(8),
              context.dp(7),
              context.dp(8),
              context.dp(6),
            ),
            child: Row(
              children: [
                _TopActionIcon(
                  tooltip: _isSearching ? 'Close search' : 'Search emoji',
                  icon: _isSearching
                      ? huge.HugeIcons.strokeRoundedCancel01
                      : huge.HugeIcons.strokeRoundedSearch01,
                  color: muted,
                  onTap: _toggleSearch,
                ),
                const Spacer(),
                Container(
                  width: context.dp(116),
                  height: context.dp(34),
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.elevatedSurface(isDark),
                    borderRadius: BorderRadius.circular(context.dp(18)),
                    border: Border.all(color: divider),
                  ),
                  child: AnimatedBuilder(
                    animation: _pageController,
                    builder: (context, _) {
                      final double page = _pageController.hasClients
                          ? (_pageController.page ?? _selectedTab.toDouble())
                                .clamp(0.0, 1.0)
                          : _selectedTab.toDouble();
                      final double alignmentX = (page * 2.0) - 1.0;

                      return Stack(
                        children: [
                          Align(
                            alignment: Alignment(alignmentX, 0),
                            child: FractionallySizedBox(
                              widthFactor: 0.5,
                              heightFactor: 1.0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  borderRadius: BorderRadius.circular(
                                    context.dp(14),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              _SegmentedIconTab(
                                tooltip: 'Emojis',
                                icon: huge.HugeIcons.strokeRoundedSmile,
                                t: (1.0 - page).clamp(0.0, 1.0),
                                fg: muted,
                                activeFg: colorScheme.onPrimary,
                                onTap: () => _selectTab(0),
                              ),
                              _SegmentedIconTab(
                                tooltip: 'Stickers',
                                icon: huge.HugeIcons.strokeRoundedNote01,
                                t: page.clamp(0.0, 1.0),
                                fg: muted,
                                activeFg: colorScheme.onPrimary,
                                onTap: () => _selectTab(1),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const Spacer(),
                if (widget.onBackspacePressed != null)
                  Tooltip(
                    message: 'Backspace',
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: widget.onBackspacePressed,
                        child: SizedBox(
                          width: context.dp(34),
                          height: context.dp(34),
                          child: Center(
                            child: Icon(
                              Icons.backspace_outlined,
                              size: context.dp(18),
                              color: muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(width: context.dp(34)),
              ],
            ),
          ),
          Divider(height: 1, color: divider.withValues(alpha: 0.6)),
          if (_isSearching)
            Padding(
              padding: EdgeInsets.fromLTRB(
                context.dp(10),
                context.dp(6),
                context.dp(10),
                context.dp(4),
              ),
              child: Container(
                height: context.dp(36),
                decoration: BoxDecoration(
                  color: AppColors.elevatedSurface(isDark),
                  borderRadius: BorderRadius.circular(context.dp(12)),
                  border: Border.all(color: divider),
                ),
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  onChanged: _onSearchChanged,
                  textAlignVertical: TextAlignVertical.center,
                  style: TextStyle(
                    color: AppColors.textMain(isDark),
                    fontSize: context.sp(13.5),
                  ),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: context.dp(12),
                      vertical: context.dp(8),
                    ),
                    hintText: 'Search emoji...',
                    hintStyle: TextStyle(
                      color: muted,
                      fontSize: context.sp(13.5),
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            padding: EdgeInsets.zero,
                            icon: huge.HugeIcon(
                              icon: huge.HugeIcons.strokeRoundedCancel01,
                              size: context.dp(15),
                              color: muted,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchResults = const []);
                            },
                          )
                        : null,
                  ),
                ),
              ),
            ),
          // Swipeable non-bouncing content pane between Emojis & Stickers grids
          Expanded(
            child: _isSearching && _searchController.text.trim().isNotEmpty
                ? (_searchResults.isEmpty
                      ? Center(
                          child: Text(
                            'No emoji found',
                            style: TextStyle(
                              color: muted,
                              fontSize: context.sp(13),
                            ),
                          ),
                        )
                      : GridView.builder(
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.all(context.dp(10)),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 8,
                                mainAxisSpacing: context.dp(4),
                                crossAxisSpacing: context.dp(4),
                              ),
                          itemCount: _searchResults.length,
                          itemBuilder: (_, idx) {
                            final e = _searchResults[idx];
                            return InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () =>
                                  widget.onStickerSelected?.call(e.emoji),
                              child: Center(
                                child: Text(
                                  e.emoji,
                                  style: TextStyle(fontSize: context.sp(24)),
                                ),
                              ),
                            );
                          },
                        ))
                : PageView(
                    controller: _pageController,
                    allowImplicitScrolling: true,
                    physics: const ClampingScrollPhysics(),
                    onPageChanged: (index) {
                      if (index != _selectedTab) {
                        setState(() => _selectedTab = index);
                      }
                    },
                    children: [
                      _KeepAlivePane(
                        child: RepaintBoundary(
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(physics: const ClampingScrollPhysics()),
                            child: widget.emojiView,
                          ),
                        ),
                      ),
                      _KeepAlivePane(
                        child: RepaintBoundary(
                          child: GridView.builder(
                            physics: const ClampingScrollPhysics(),
                            scrollCacheExtent: const ScrollCacheExtent.pixels(
                              240,
                            ),
                            padding: EdgeInsets.fromLTRB(
                              context.dp(12),
                              context.dp(8),
                              context.dp(12),
                              context.dp(12),
                            ),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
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
                                borderRadius: BorderRadius.circular(
                                  context.dp(10),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(
                                    context.dp(10),
                                  ),
                                  onTap: () => widget.onStickerSelected?.call(
                                    sticker.glyph,
                                  ),
                                  child: Center(
                                    child: Text(
                                      sticker.glyph,
                                      style: TextStyle(
                                        fontSize: context.sp(22),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Keeps each drawer page alive so swiping between Emojis and Stickers never
/// unmounts or re-parses the emoji grid.
class _KeepAlivePane extends StatefulWidget {
  final Widget child;
  const _KeepAlivePane({required this.child});

  @override
  State<_KeepAlivePane> createState() => _KeepAlivePaneState();
}

class _KeepAlivePaneState extends State<_KeepAlivePane>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _TopActionIcon extends StatelessWidget {
  final String tooltip;
  final List<List<dynamic>> icon;
  final Color color;
  final VoidCallback onTap;

  const _TopActionIcon({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: context.dp(34),
            height: context.dp(34),
            child: Center(
              child: huge.HugeIcon(
                icon: icon,
                size: context.dp(18),
                color: color,
                strokeWidth: 1.9,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentedIconTab extends StatelessWidget {
  final String tooltip;
  final List<List<dynamic>> icon;
  final double t;
  final Color fg;
  final Color activeFg;
  final VoidCallback onTap;

  const _SegmentedIconTab({
    required this.tooltip,
    required this.icon,
    required this.t,
    required this.fg,
    required this.activeFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(fg, activeFg, t) ?? fg;
    final scale = 0.94 + (0.10 * t);

    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: Transform.scale(
              scale: scale,
              child: huge.HugeIcon(
                icon: icon,
                size: context.dp(18),
                color: color,
                strokeWidth: 1.8 + (0.4 * t),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
