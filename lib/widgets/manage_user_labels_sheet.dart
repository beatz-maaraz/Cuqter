import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/utils/chat_labels.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:flutter/material.dart';

/// Opens a monochrome modal bottom sheet to assign/remove labels on a user
/// profile or create/delete custom labels.
Future<void> showManageUserLabelsSheet({
  required BuildContext context,
  required String currentUserId,
  required String peerId,
  required String peerName,
  ChatLabelRepository? repository,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    barrierColor: AppColors.modalScrim(isDark),
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ManageUserLabelsSheet(
      currentUserId: currentUserId,
      peerId: peerId,
      peerName: peerName,
      repository: repository ?? ChatLabelRepository(),
    ),
  );
}

class _ManageUserLabelsSheet extends StatefulWidget {
  final String currentUserId;
  final String peerId;
  final String peerName;
  final ChatLabelRepository repository;

  const _ManageUserLabelsSheet({
    required this.currentUserId,
    required this.peerId,
    required this.peerName,
    required this.repository,
  });

  @override
  State<_ManageUserLabelsSheet> createState() => _ManageUserLabelsSheetState();
}

class _ManageUserLabelsSheetState extends State<_ManageUserLabelsSheet> {
  final TextEditingController _labelController = TextEditingController();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _userStream;
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _userStream = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.currentUserId)
        .snapshots();
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _handleToggleLabel(String label) async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorText = null;
    });
    try {
      await widget.repository.toggleLabel(
        currentUserId: widget.currentUserId,
        peerId: widget.peerId,
        label: label,
      );
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(
          context,
          'Failed to update label: $e',
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleAddCustomLabel() async {
    final raw = normalizeChatLabel(_labelController.text);
    if (raw.isEmpty) {
      setState(() => _errorText = 'Enter a label name');
      return;
    }
    if (raw.length > 24) {
      setState(() => _errorText = 'Keep labels to 24 characters or fewer');
      return;
    }
    if (_isSaving) return;

    setState(() {
      _isSaving = true;
      _errorText = null;
    });
    try {
      final created = await widget.repository.createCustomLabel(
        currentUserId: widget.currentUserId,
        rawLabel: raw,
        assignToPeerId: widget.peerId,
      );
      _labelController.clear();
      if (mounted) {
        showCustomSnackBar(
          context,
          'Added "$created" label',
          type: SnackBarType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = e.toString());
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleDeleteCustomLabel(String label) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await widget.repository.deleteCustomLabel(
        currentUserId: widget.currentUserId,
        label: label,
      );
      if (mounted) {
        showCustomSnackBar(
          context,
          'Deleted "$label" label',
          type: SnackBarType.info,
        );
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(
          context,
          'Failed to delete label: $e',
          type: SnackBarType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.modalSurface(isDark),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(
            color: AppColors.modalBorder(isDark),
            width: 1.25,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SafeArea(
          top: false,
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _userStream,
            builder: (context, snapshot) {
              final data = snapshot.data?.data();
              final availableLabels = collectAvailableLabels(data);
              final assignedLabels = parseUserLabels(data, widget.peerId)
                  .map((l) => l.toLowerCase())
                  .toSet();
              final defaultLower = kDefaultChatLabels
                  .map((l) => l.toLowerCase())
                  .toSet();

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.onSurface.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        Icons.label_outline_rounded,
                        size: 20,
                        color: colorScheme.onSurface,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Labels for ${widget.peerName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (_isSaving)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Organize chats with labels to filter them on the home screen.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textMuted(isDark),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final label in availableLabels)
                        _LabelSelectionChip(
                          label: label,
                          isSelected: assignedLabels.contains(
                            label.toLowerCase(),
                          ),
                          isCustom: !defaultLower.contains(label.toLowerCase()),
                          isDark: isDark,
                          onTap: () => _handleToggleLabel(label),
                          onDelete: !defaultLower.contains(label.toLowerCase())
                              ? () => _handleDeleteCustomLabel(label)
                              : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _labelController,
                          maxLength: 24,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _handleAddCustomLabel(),
                          decoration: InputDecoration(
                            hintText: 'Create custom label...',
                            counterText: '',
                            errorText: _errorText,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            filled: true,
                            fillColor: isDark
                                ? AppColors.persistentBar
                                : const Color(0xFFF4F4F5),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: AppColors.dividerColor(isDark),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: AppColors.dividerColor(isDark),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: isDark
                                    ? AppColors.accentHighlight
                                    : colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: 44,
                        child: FilledButton.icon(
                          onPressed: _isSaving ? null : _handleAddCustomLabel,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add'),
                          style: FilledButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LabelSelectionChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final bool isCustom;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _LabelSelectionChip({
    required this.label,
    required this.isSelected,
    required this.isCustom,
    required this.isDark,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = isSelected
        ? (isDark ? AppColors.accentHighlight : colorScheme.primary)
        : (isDark
              ? AppColors.persistentBar.withValues(alpha: 0.9)
              : const Color(0xFFF3F4F6));
    final fgColor = isSelected
        ? (isDark ? AppColors.baseScreen : colorScheme.onPrimary)
        : (isDark ? AppColors.textPrimary : const Color(0xFF3F3F46));
    final borderColor = isSelected
        ? bgColor
        : (isDark
              ? AppColors.interactiveContainer
              : const Color(0xFFE4E4E7));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.fromLTRB(12, 7, isCustom ? 6 : 12, 7),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                iconForChatLabel(label, selected: isSelected),
                size: 15,
                color: fgColor,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: fgColor,
                ),
              ),
              if (isCustom && onDelete != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: onDelete,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: fgColor.withValues(alpha: 0.75),
                    ),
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
