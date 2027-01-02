import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/animated_send_button.dart';
import 'package:cuqter/widgets/chat_attachment_menu.dart';
import 'package:cuqter/widgets/emoji_sticker_drawer.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

export 'package:cuqter/widgets/chat_attachment_menu.dart';

/// Shared smooth GPU-friendly fade, slide, and scale transition used for both
/// inline and overlay `+` attachment popups across chat screens.
///
/// Expects a **linear** `0.0 → 1.0` [animation] (such as an
/// [AnimationController] or route animation) so curves are applied exactly
/// once with no double-easing snap.
class ChatAttachmentPopupTransition extends StatefulWidget {
  final Animation<double> animation;
  final bool ignorePointer;
  final Widget child;

  const ChatAttachmentPopupTransition({
    super.key,
    required this.animation,
    this.ignorePointer = false,
    required this.child,
  });

  @override
  State<ChatAttachmentPopupTransition> createState() =>
      _ChatAttachmentPopupTransitionState();
}

class _ChatAttachmentPopupTransitionState
    extends State<ChatAttachmentPopupTransition> {
  late CurvedAnimation _fadeCurve;
  late CurvedAnimation _scaleCurve;

  void _initCurves() {
    _fadeCurve = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _scaleCurve = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _initCurves();
  }

  @override
  void didUpdateWidget(covariant ChatAttachmentPopupTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _fadeCurve.dispose();
      _scaleCurve.dispose();
      _initCurves();
    }
  }

  @override
  void dispose() {
    _fadeCurve.dispose();
    _scaleCurve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: widget.ignorePointer,
      child: FadeTransition(
        opacity: _fadeCurve,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(_fadeCurve),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1.0).animate(_scaleCurve),
            alignment: Alignment.bottomLeft,
            child: RepaintBoundary(child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// Inline controller-driven animated wrapper around [ChatAttachmentMenu]
/// anchored above [ChatComposerBar].
class ChatAnimatedAttachmentMenu extends StatelessWidget {
  final Animation<double> animation;
  final bool isOpen;
  final VoidCallback? onGalleryTap;
  final VoidCallback? onAudioTap;
  final VoidCallback? onDocumentTap;
  final VoidCallback? onLocationTap;
  final VoidCallback? onContactsTap;
  final VoidCallback? onUserTap;
  final String? footerText;

  const ChatAnimatedAttachmentMenu({
    super.key,
    required this.animation,
    required this.isOpen,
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
    return Align(
      alignment: Alignment.centerLeft,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final isHidden = animation.value == 0.0 && !isOpen;
          return Offstage(offstage: isHidden, child: child);
        },
        child: ChatAttachmentPopupTransition(
          animation: animation,
          ignorePointer: !isOpen,
          child: Padding(
            padding: EdgeInsets.only(bottom: context.dp(8)),
            child: ChatAttachmentMenu(
              onGalleryTap: onGalleryTap,
              onAudioTap: onAudioTap,
              onDocumentTap: onDocumentTap,
              onLocationTap: onLocationTap,
              onContactsTap: onContactsTap,
              onUserTap: onUserTap,
              footerText: footerText,
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens [ChatAttachmentMenu] as a barrier-dismissible overlay popup using
/// the exact same [ChatAttachmentPopupTransition] curve as the inline menu.
Future<void> showChatAttachmentPopup(
  BuildContext context, {
  VoidCallback? onGalleryTap,
  VoidCallback? onAudioTap,
  VoidCallback? onDocumentTap,
  VoidCallback? onLocationTap,
  VoidCallback? onContactsTap,
  VoidCallback? onUserTap,
  String? footerText,
  double? leftOffset,
  double? bottomOffset,
}) {
  VoidCallback? wrap(BuildContext dialogContext, VoidCallback? callback) {
    if (callback == null) return null;
    return () {
      Navigator.of(dialogContext).pop();
      callback();
    };
  }

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close attachments',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) {
      return SafeArea(
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: EdgeInsets.only(
              left: leftOffset ?? context.dp(12),
              bottom: bottomOffset ?? context.dp(68),
            ),
            child: Material(
              color: Colors.transparent,
              child: ChatAttachmentMenu(
                onGalleryTap: wrap(dialogContext, onGalleryTap),
                onAudioTap: wrap(dialogContext, onAudioTap),
                onDocumentTap: wrap(dialogContext, onDocumentTap),
                onLocationTap: wrap(dialogContext, onLocationTap),
                onContactsTap: wrap(dialogContext, onContactsTap),
                onUserTap: wrap(dialogContext, onUserTap),
                footerText: footerText,
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      return ChatAttachmentPopupTransition(animation: animation, child: child);
    },
  );
}

/// Inserts [glyph] at the active cursor position (or replaces the current
/// selection) in one atomic [TextEditingValue] update.
void insertTextAtCursor(TextEditingController controller, String glyph) {
  final value = controller.value;
  final text = value.text;
  final selection = value.selection;
  final int start = selection.isValid ? selection.start : text.length;
  final int end = selection.isValid ? selection.end : text.length;
  final clampedStart = start.clamp(0, text.length);
  final clampedEnd = end.clamp(clampedStart, text.length);

  final nextText = text.replaceRange(clampedStart, clampedEnd, glyph);
  final nextOffset = clampedStart + glyph.length;
  controller.value = TextEditingValue(
    text: nextText,
    selection: TextSelection.collapsed(offset: nextOffset),
    composing: TextRange.empty,
  );
}

/// Deletes one full grapheme cluster before the cursor (handles multi-codepoint
/// emojis such as flags, family ZWJ, and skin-tone sequences) or deletes the
/// active selection in one atomic [TextEditingValue] update.
void backspaceGrapheme(TextEditingController controller) {
  final value = controller.value;
  final text = value.text;
  if (text.isEmpty) return;

  final selection = value.selection;
  final int start = selection.isValid ? selection.start : text.length;
  final int end = selection.isValid ? selection.end : text.length;
  final clampedStart = start.clamp(0, text.length);
  final clampedEnd = end.clamp(clampedStart, text.length);

  if (clampedEnd > clampedStart) {
    final nextText = text.replaceRange(clampedStart, clampedEnd, '');
    controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: clampedStart),
      composing: TextRange.empty,
    );
    return;
  }

  if (clampedStart == 0) return;
  final before = text
      .substring(0, clampedStart)
      .characters
      .skipLast(1)
      .toString();
  final after = text.substring(clampedStart);
  controller.value = TextEditingValue(
    text: '$before$after',
    selection: TextSelection.collapsed(offset: before.length),
    composing: TextRange.empty,
  );
}

/// Shared emoji & sticker bottom panel wrapping [EmojiStickerDrawer] and
/// [EmojiPicker] with cursor-aware insertion and grapheme-safe backspace.
class ChatEmojiStickerPanel extends StatelessWidget {
  final TextEditingController controller;
  final Config config;
  final VoidCallback? onChanged;
  final int initialTab;

  const ChatEmojiStickerPanel({
    super.key,
    required this.controller,
    required this.config,
    this.onChanged,
    this.initialTab = 0,
  });

  /// Builds the shared monochrome [Config] for Cuqter's emoji picker.
  static Config defaultConfig(BuildContext context, bool isDark) {
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);

    return Config(
      height: context.dp(260),
      emojiViewConfig: EmojiViewConfig(
        backgroundColor: AppColors.primaryBg(isDark),
        columns: 8,
        emojiSizeMax: 26,
      ),
      categoryViewConfig: CategoryViewConfig(
        backgroundColor: cardBg,
        iconColor: muted,
        iconColorSelected: fg,
        indicatorColor: fg,
      ),
      bottomActionBarConfig: const BottomActionBarConfig(enabled: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    return EmojiStickerDrawer(
      initialTab: initialTab,
      onBackspacePressed: () {
        backspaceGrapheme(controller);
        onChanged?.call();
      },
      onStickerSelected: (glyph) {
        insertTextAtCursor(controller, glyph);
        onChanged?.call();
      },
      emojiView: EmojiPicker(
        textEditingController: controller,
        onEmojiSelected: onChanged == null ? null : (_, _) => onChanged!(),
        config: config,
      ),
    );
  }
}

/// Standalone bottom composer bar shared across [ChatScreen] and
/// [GroupChatScreen], composed of three separately aligned floating pills
/// (`+`, input field capsule, and Send) with smooth animations.
class ChatComposerBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final Animation<double> attachmentPopupAnim;
  final bool isDark;
  final Color pillColor;
  final Color pillBorderColor;
  final bool isAttachmentMenuOpen;
  final bool showEmojiPicker;
  final bool alwaysShowSend;
  final bool isBusy;
  final String hintText;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onFieldTap;
  final KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent;
  final VoidCallback onToggleAttachments;
  final VoidCallback onToggleEmojiPicker;
  final VoidCallback onOpenCamera;
  final VoidCallback? onStartRecording;
  final VoidCallback? onMicTapHint;
  final VoidCallback onSend;

  const ChatComposerBar({
    super.key,
    required this.controller,
    required this.focusNode,
    this.attachmentPopupAnim = const AlwaysStoppedAnimation<double>(0.0),
    required this.isDark,
    required this.pillColor,
    required this.pillBorderColor,
    required this.isAttachmentMenuOpen,
    required this.showEmojiPicker,
    required this.alwaysShowSend,
    this.isBusy = false,
    this.hintText = 'Text a Message...',
    this.textInputAction = TextInputAction.newline,
    this.onSubmitted,
    this.onFieldTap,
    this.onKeyEvent,
    required this.onToggleAttachments,
    required this.onToggleEmojiPicker,
    required this.onOpenCamera,
    this.onStartRecording,
    this.onMicTapHint,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ChatAttachButton(
          animation: attachmentPopupAnim,
          isDark: isDark,
          pillColor: pillColor,
          pillBorderColor: pillBorderColor,
          isOpen: isAttachmentMenuOpen,
          onPressed: isBusy ? null : onToggleAttachments,
        ),
        SizedBox(width: context.dp(8)),
        Expanded(
          child: ChatMessageInputField(
            controller: controller,
            focusNode: focusNode,
            isDark: isDark,
            pillColor: pillColor,
            pillBorderColor: pillBorderColor,
            showEmojiPicker: showEmojiPicker,
            hintText: hintText,
            textInputAction: textInputAction,
            onSubmitted: onSubmitted,
            onFieldTap: onFieldTap,
            onKeyEvent: onKeyEvent,
            onToggleEmojiPicker: onToggleEmojiPicker,
            onOpenCamera: isBusy ? null : onOpenCamera,
            onStartRecording: onStartRecording,
            onMicTapHint: onMicTapHint,
          ),
        ),
        ChatComposerSendButton(
          controller: controller,
          isDark: isDark,
          alwaysShowSend: alwaysShowSend,
          onSend: onSend,
        ),
      ],
    );
  }
}

/// Shared floating `44dp` voice-recording bar aligned identically to
/// [ChatComposerBar] (Cancel trash pill · pulsing dot + `MM:SS` · Send pill).
class ChatRecordingBar extends StatefulWidget {
  final int elapsedSeconds;
  final bool isDark;
  final Color pillColor;
  final Color pillBorderColor;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  const ChatRecordingBar({
    super.key,
    required this.elapsedSeconds,
    required this.isDark,
    required this.pillColor,
    required this.pillBorderColor,
    required this.onCancel,
    required this.onSend,
  });

  @override
  State<ChatRecordingBar> createState() => _ChatRecordingBarState();
}

class _ChatRecordingBarState extends State<ChatRecordingBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dotPulse;

  @override
  void initState() {
    super.initState();
    _dotPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _dotPulse.dispose();
    super.dispose();
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fg = AppColors.textMain(widget.isDark);
    final size = context.dp(44);

    return Row(
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: widget.pillColor,
            shape: BoxShape.circle,
            border: Border.all(color: widget.pillBorderColor, width: 1.25),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: widget.isDark ? 0.3 : 0.08,
                ),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: IconButton(
            tooltip: 'Cancel recording',
            padding: EdgeInsets.zero,
            onPressed: widget.onCancel,
            icon: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedDelete02,
              color: colorScheme.error,
              size: context.dp(20),
            ),
          ),
        ),
        SizedBox(width: context.dp(8)),
        Expanded(
          child: Container(
            height: size,
            padding: EdgeInsets.symmetric(horizontal: context.dp(16)),
            decoration: BoxDecoration(
              color: widget.pillColor,
              borderRadius: BorderRadius.circular(context.dp(22)),
              border: Border.all(color: widget.pillBorderColor, width: 1.25),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.3 : 0.08,
                  ),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _dotPulse,
                  builder: (_, _) => Container(
                    width: context.dp(9),
                    height: context.dp(9),
                    decoration: BoxDecoration(
                      color: colorScheme.error.withValues(
                        alpha: 0.35 + (0.65 * _dotPulse.value),
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                SizedBox(width: context.dp(10)),
                Text(
                  'Recording  ${_formatDuration(widget.elapsedSeconds)}',
                  style: TextStyle(
                    color: fg,
                    fontSize: context.sp(14),
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: context.dp(8)),
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: widget.isDark
                ? AppColors.interactiveFocus
                : colorScheme.primary,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: widget.isDark ? 0.3 : 0.12,
                ),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: IconButton(
            tooltip: 'Send voice message',
            padding: EdgeInsets.zero,
            onPressed: widget.onSend,
            icon: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedSent,
              color: widget.isDark
                  ? AppColors.textPrimary
                  : colorScheme.onPrimary,
              size: context.dp(20),
            ),
          ),
        ),
      ],
    );
  }
}

/// Floating circular `+` attachment toggle pill aligned flush to the bottom.
class ChatAttachButton extends StatelessWidget {
  final Animation<double> animation;
  final bool isDark;
  final Color pillColor;
  final Color pillBorderColor;
  final bool isOpen;
  final VoidCallback? onPressed;

  const ChatAttachButton({
    super.key,
    required this.animation,
    required this.isDark,
    required this.pillColor,
    required this.pillBorderColor,
    required this.isOpen,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final size = context.dp(44);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final t = animation.value.clamp(0.0, 1.0);
            final bgColor = Color.lerp(
              pillColor,
              colorScheme.error.withValues(alpha: 0.16),
              t,
            )!;
            final borderColor = Color.lerp(
              pillBorderColor,
              colorScheme.error.withValues(alpha: 0.45),
              t,
            )!;
            final iconColor = Color.lerp(
              isDark ? AppColors.textSecondary : colorScheme.primary,
              colorScheme.error,
              t,
            )!;
            return Container(
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
                border: Border.all(color: borderColor, width: 1.25),
              ),
              child: Transform.rotate(
                angle: t * 0.7853981633974483,
                child: IconButton(
                  tooltip: isOpen ? 'Close attachments' : 'Attach media',
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size(size, size),
                    maximumSize: Size(size, size),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Center(
                    child: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedAdd01,
                      color: iconColor,
                      size: context.dp(20),
                      strokeWidth: 2.4,
                    ),
                  ),
                  onPressed: onPressed,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Floating rounded text field capsule containing the emoji/keyboard toggle,
/// auto-expanding [TextField], camera button, and hold-to-record mic control.
class ChatMessageInputField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isDark;
  final Color pillColor;
  final Color pillBorderColor;
  final bool showEmojiPicker;
  final String hintText;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onFieldTap;
  final KeyEventResult Function(FocusNode, KeyEvent)? onKeyEvent;
  final VoidCallback onToggleEmojiPicker;
  final VoidCallback? onOpenCamera;
  final VoidCallback? onStartRecording;
  final VoidCallback? onMicTapHint;

  const ChatMessageInputField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isDark,
    required this.pillColor,
    required this.pillBorderColor,
    required this.showEmojiPicker,
    this.hintText = 'Text a Message...',
    this.textInputAction = TextInputAction.newline,
    this.onSubmitted,
    this.onFieldTap,
    this.onKeyEvent,
    required this.onToggleEmojiPicker,
    required this.onOpenCamera,
    this.onStartRecording,
    this.onMicTapHint,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final actionColor = isDark ? AppColors.textSecondary : colorScheme.primary;
    final iconBtnSize = context.dp(38);
    final hasMic = onStartRecording != null || onMicTapHint != null;
    final mediaActionsWidth = hasMic ? (iconBtnSize * 2) : iconBtnSize;

    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, child) {
        final isFocused = focusNode.hasFocus;
        final double pillRadius = context.dp(22);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(pillRadius),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(pillRadius),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              constraints: BoxConstraints(minHeight: context.dp(44)),
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(4),
                vertical: context.dp(1.75),
              ),
              decoration: BoxDecoration(
                color: pillColor,
                borderRadius: BorderRadius.circular(pillRadius),
                border: Border.all(
                  color: isFocused
                      ? colorScheme.primary.withValues(alpha: 0.75)
                      : pillBorderColor,
                  width: 1.25,
                ),
              ),
              child: child,
            ),
          ),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: iconBtnSize,
            height: iconBtnSize,
            child: IconButton(
              tooltip: showEmojiPicker ? 'Show keyboard' : 'Show emojis',
              style: IconButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size(iconBtnSize, iconBtnSize),
                maximumSize: Size(iconBtnSize, iconBtnSize),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutBack,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.72,
                        end: 1.0,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: showEmojiPicker
                      ? huge.HugeIcon(
                          key: const ValueKey('keyboard_icon'),
                          icon: huge.HugeIcons.strokeRoundedKeyboard,
                          color: actionColor,
                          size: context.dp(20),
                          strokeWidth: 1.85,
                        )
                      : huge.HugeIcon(
                          key: const ValueKey('emoji_icon'),
                          icon: huge.HugeIcons.strokeRoundedSmile,
                          color: actionColor,
                          size: context.dp(20),
                          strokeWidth: 1.85,
                        ),
                ),
              ),
              onPressed: onToggleEmojiPicker,
            ),
          ),
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: iconBtnSize),
              child: Align(
                alignment: Alignment.centerLeft,
                heightFactor: 1.0,
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.centerLeft,
                  child: Builder(
                    builder: (_) {
                      final field = TextField(
                        focusNode: focusNode,
                        controller: controller,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: textInputAction,
                        keyboardType: TextInputType.multiline,
                        onSubmitted: onSubmitted,
                        onTap: onFieldTap,
                        textAlignVertical: TextAlignVertical.center,
                        strutStyle: StrutStyle(
                          fontSize: context.sp(14.5),
                          height: 1.25,
                          forceStrutHeight: true,
                          leading: 0.0,
                        ),
                        style: TextStyle(
                          color: isDark
                              ? AppColors.textPrimary
                              : colorScheme.onSurface,
                          fontSize: context.sp(14.5),
                          height: 1.25,
                          leadingDistribution: TextLeadingDistribution.even,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: hintText,
                          hintStyle: TextStyle(
                            color: isDark
                                ? AppColors.textSecondary
                                : colorScheme.onSurface.withValues(alpha: 0.45),
                            fontSize: context.sp(14.5),
                            height: 1.25,
                            leadingDistribution: TextLeadingDistribution.even,
                          ),
                          filled: false,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: context.dp(6),
                            vertical: context.dp(6),
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      );
                      if (onKeyEvent != null) {
                        return Focus(onKeyEvent: onKeyEvent, child: field);
                      }
                      return field;
                    },
                  ),
                ),
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final isEmpty = value.text.trim().isEmpty;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: isEmpty ? mediaActionsWidth : context.dp(6),
                height: iconBtnSize,
                alignment: Alignment.centerRight,
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.centerRight,
                    widthFactor: isEmpty ? 1.0 : 0.0,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      opacity: isEmpty ? 1.0 : 0.0,
                      child: AnimatedScale(
                        duration: const Duration(milliseconds: 200),
                        curve: isEmpty
                            ? Curves.easeOutBack
                            : Curves.easeInCubic,
                        scale: isEmpty ? 1.0 : 0.72,
                        child: IgnorePointer(
                          ignoring: !isEmpty,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: iconBtnSize,
                                height: iconBtnSize,
                                child: IconButton(
                                  tooltip: 'Take photo',
                                  style: IconButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size(iconBtnSize, iconBtnSize),
                                    maximumSize: Size(iconBtnSize, iconBtnSize),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  icon: Center(
                                    child: huge.HugeIcon(
                                      icon:
                                          huge.HugeIcons.strokeRoundedCamera01,
                                      color: actionColor,
                                      size: context.dp(20),
                                      strokeWidth: 1.85,
                                    ),
                                  ),
                                  onPressed: onOpenCamera,
                                ),
                              ),
                              if (hasMic)
                                Semantics(
                                  button: true,
                                  label: 'Voice message. Hold to record.',
                                  child: Tooltip(
                                    message: 'Hold to record voice message',
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onLongPress: onStartRecording,
                                      onTap: onMicTapHint,
                                      child: SizedBox(
                                        width: iconBtnSize,
                                        height: iconBtnSize,
                                        child: Center(
                                          child: huge.HugeIcon(
                                            icon: huge
                                                .HugeIcons
                                                .strokeRoundedMic01,
                                            color: actionColor,
                                            size: context.dp(20),
                                            strokeWidth: 1.85,
                                          ),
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
            },
          ),
        ],
      ),
    );
  }
}

/// Floating circular Send pill that glides and pops in smoothly with zero clipping.
class ChatComposerSendButton extends StatelessWidget {
  final TextEditingController controller;
  final bool isDark;
  final bool alwaysShowSend;
  final VoidCallback onSend;

  const ChatComposerSendButton({
    super.key,
    required this.controller,
    required this.isDark,
    required this.alwaysShowSend,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final size = context.dp(44);
    final gap = context.dp(8);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final showSend = alwaysShowSend || value.text.trim().isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: showSend ? (size + gap) : 0,
          height: size,
          alignment: Alignment.centerRight,
          child: ClipRect(
            child: Align(
              alignment: Alignment.centerRight,
              widthFactor: showSend ? 1.0 : 0.0,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                opacity: showSend ? 1.0 : 0.0,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 240),
                  curve: showSend ? Curves.easeOutBack : Curves.easeInCubic,
                  scale: showSend ? 1.0 : 0.6,
                  child: Padding(
                    padding: EdgeInsets.only(left: gap),
                    child: IgnorePointer(
                      ignoring: !showSend,
                      child: Semantics(
                        button: true,
                        label: 'Send message',
                        child: Tooltip(
                          message: 'Send message',
                          child: Container(
                            width: size,
                            height: size,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.interactiveFocus
                                  : colorScheme.primary,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.3 : 0.12,
                                  ),
                                  blurRadius: 12,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: AnimatedSendButton(
                              onTap: onSend,
                              backgroundColor: Colors.transparent,
                              pressedColor: isDark
                                  ? AppColors.interactiveContainer
                                  : null,
                              iconColor: isDark
                                  ? AppColors.textPrimary
                                  : colorScheme.onPrimary,
                              iconSize: context.dp(20),
                              radius: context.dp(22),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
