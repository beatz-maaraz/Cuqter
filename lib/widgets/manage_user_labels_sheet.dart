import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/utils/chat_labels.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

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

  Future<void> _handleEditLabel(
    String label,
    bool isCustom,
    Map<String, dynamic>? currentUserData,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    final nameController = TextEditingController(text: label);
    final labelsMap = parseChatLabelsMap(currentUserData);
    final targetLower = label.toLowerCase();

    final selectedPeerIds = <String>{
      for (final entry in labelsMap.entries)
        if (entry.value.any((l) => l.toLowerCase() == targetLower)) entry.key,
    };
    if (targetLower == 'favorites') {
      selectedPeerIds.addAll(parseFavoriteContacts(currentUserData));
    }

    final friendIds =
        ((currentUserData?['contacts'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toSet();

    List<QueryDocumentSnapshot<Map<String, dynamic>>> allUsers = const [];
    try {
      if (friendIds.isNotEmpty) {
        final snap = await FirebaseFirestore.instance.collection('users').get();
        allUsers = snap.docs
            .where(
              (doc) =>
                  doc.id != widget.currentUserId && friendIds.contains(doc.id),
            )
            .toList();
        allUsers.sort((a, b) {
          final nameA = (a.data()['name'] ?? a.data()['username'] ?? '')
              .toString()
              .toLowerCase();
          final nameB = (b.data()['name'] ?? b.data()['username'] ?? '')
              .toString()
              .toLowerCase();
          return nameA.compareTo(nameB);
        });
      }
    } catch (_) {}

    if (!mounted) {
      nameController.dispose();
      return;
    }

    String? renameError;
    bool savingDialog = false;

    await showDialog<void>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Dialog(
          backgroundColor: AppColors.modalSurface(isDark),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppColors.modalBorder(isDark)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 540),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedEdit02,
                        size: 19,
                        color: fg,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Edit "$label"',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (isCustom) ...[
                    TextField(
                      controller: nameController,
                      maxLength: 24,
                      style: TextStyle(color: fg, fontSize: 14),
                      decoration: InputDecoration(
                        labelText: 'Rename label',
                        counterText: '',
                        errorText: renameError,
                        isDense: true,
                        filled: true,
                        fillColor: isDark
                            ? AppColors.persistentBar
                            : const Color(0xFFF4F4F5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: AppColors.dividerColor(isDark),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: AppColors.dividerColor(isDark),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: isDark
                                ? AppColors.accentHighlight
                                : colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    'FRIENDS IN LABEL (${selectedPeerIds.length})',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: allUsers.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'No friends found.',
                                style: TextStyle(color: muted, fontSize: 13),
                              ),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: allUsers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, idx) {
                              final doc = allUsers[idx];
                              final data = doc.data();
                              final name =
                                  (data['name'] ?? data['username'] ?? 'User')
                                      .toString();
                              final username = (data['username'] ?? '')
                                  .toString();
                              final profilePic = (data['profilepic'] ?? '')
                                  .toString()
                                  .trim();
                              final checked = selectedPeerIds.contains(doc.id);
                              final initials = name.trim().isNotEmpty
                                  ? name.trim()[0].toUpperCase()
                                  : 'U';
                              return Material(
                                color: checked
                                    ? fg.withValues(alpha: isDark ? 0.1 : 0.06)
                                    : AppColors.elevatedSurface(isDark),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: checked
                                        ? fg.withValues(alpha: 0.45)
                                        : AppColors.dividerColor(isDark),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  ),
                                  onTap: () {
                                    setDialogState(() {
                                      if (checked) {
                                        selectedPeerIds.remove(doc.id);
                                      } else {
                                        selectedPeerIds.add(doc.id);
                                      }
                                    });
                                  },
                                  leading: CircleAvatar(
                                    radius: 19,
                                    backgroundColor: AppColors.surfaceCard(
                                      isDark,
                                    ),
                                    backgroundImage:
                                        profilePic.isNotEmpty &&
                                            profilePic.startsWith('http')
                                        ? ResizeImage(
                                            CachedNetworkImageProvider(
                                              profilePic,
                                            ),
                                            width: 120,
                                            height: 120,
                                          )
                                        : null,
                                    child: profilePic.isEmpty
                                        ? Text(
                                            initials,
                                            style: TextStyle(
                                              color: fg,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          )
                                        : null,
                                  ),
                                  title: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: fg,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: username.isNotEmpty
                                      ? Text(
                                          '@$username',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: muted,
                                            fontSize: 12,
                                          ),
                                        )
                                      : null,
                                  trailing: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: checked ? fg : Colors.transparent,
                                      border: Border.all(
                                        color: checked
                                            ? fg
                                            : muted.withValues(alpha: 0.45),
                                        width: 1.6,
                                      ),
                                    ),
                                    child: checked
                                        ? Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: inverseFg,
                                          )
                                        : null,
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: savingDialog
                            ? null
                            : () => Navigator.of(dialogCtx).pop(),
                        child: Text('Cancel', style: TextStyle(color: muted)),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: savingDialog
                            ? null
                            : () async {
                                String targetLabel = label;
                                if (isCustom) {
                                  final newName = normalizeChatLabel(
                                    nameController.text,
                                  );
                                  if (newName.isEmpty) {
                                    setDialogState(
                                      () => renameError = 'Enter a label name',
                                    );
                                    return;
                                  }
                                  targetLabel = newName;
                                }

                                setDialogState(() {
                                  savingDialog = true;
                                  renameError = null;
                                });

                                try {
                                  if (isCustom &&
                                      targetLabel.toLowerCase() !=
                                          label.toLowerCase()) {
                                    await widget.repository.renameCustomLabel(
                                      currentUserId: widget.currentUserId,
                                      oldLabel: label,
                                      newLabel: targetLabel,
                                    );
                                  } else if (isCustom && targetLabel != label) {
                                    await widget.repository.renameCustomLabel(
                                      currentUserId: widget.currentUserId,
                                      oldLabel: label,
                                      newLabel: targetLabel,
                                    );
                                  }
                                  await widget.repository.setLabelMembers(
                                    currentUserId: widget.currentUserId,
                                    label: targetLabel,
                                    memberIds: selectedPeerIds,
                                  );
                                  if (dialogCtx.mounted) {
                                    Navigator.of(dialogCtx).pop();
                                  }
                                  if (mounted) {
                                    showCustomSnackBar(
                                      context,
                                      'Updated "$targetLabel" label',
                                      type: SnackBarType.success,
                                    );
                                  }
                                } catch (e) {
                                  setDialogState(() {
                                    savingDialog = false;
                                    renameError = e.toString().replaceFirst(
                                      'Invalid argument(s): ',
                                      '',
                                    );
                                  });
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: fg,
                          foregroundColor: inverseFg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: savingDialog
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: inverseFg,
                                ),
                              )
                            : const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    nameController.dispose();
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
          border: Border.all(color: AppColors.modalBorder(isDark), width: 1.25),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SafeArea(
          top: false,
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _userStream,
            builder: (context, snapshot) {
              final data = snapshot.data?.data();
              final availableLabels = collectAvailableLabels(data)
                  .where(
                    (l) =>
                        l.toLowerCase() != 'groups' &&
                        l.toLowerCase() != 'group',
                  )
                  .toList();
              final assignedLabels = parseUserLabels(
                data,
                widget.peerId,
              ).map((l) => l.toLowerCase()).toSet();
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
                      huge.HugeIcon(
                        icon: huge.HugeIcons.strokeRoundedTag01,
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
                          onEdit: () => _handleEditLabel(
                            label,
                            !defaultLower.contains(label.toLowerCase()),
                            data,
                          ),
                          onDelete:
                              label.toLowerCase() == 'favorites' ||
                                  label.toLowerCase() == 'groups' ||
                                  label.toLowerCase() == 'group'
                              ? null
                              : () => _handleDeleteCustomLabel(label),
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
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _LabelSelectionChip({
    required this.label,
    required this.isSelected,
    required this.isCustom,
    required this.isDark,
    required this.onTap,
    this.onEdit,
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
        : (isDark ? AppColors.interactiveContainer : const Color(0xFFE4E4E7));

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
              huge.HugeIcon(
                icon: hugeIconForChatLabel(label),
                size: 15,
                color: fgColor,
                strokeWidth: isSelected ? 2.1 : 1.8,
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
              if (onEdit != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: onEdit,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedEdit02,
                      size: 13,
                      color: fgColor.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ],
              if (onDelete != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: onDelete,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: huge.HugeIcon(
                      icon: huge.HugeIcons.strokeRoundedDelete02,
                      size: 13,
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
