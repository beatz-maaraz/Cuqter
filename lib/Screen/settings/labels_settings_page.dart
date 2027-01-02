import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/utils/chat_labels.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/cuqter_confirm_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:hugeicons/hugeicons.dart' as huge;

/// Settings page for viewing, creating, deleting, and drag-reordering chat
/// labels (similar to WhatsApp's Lists/Labels manager).
class LabelsSettingsPage extends StatefulWidget {
  const LabelsSettingsPage({super.key});

  @override
  State<LabelsSettingsPage> createState() => _LabelsSettingsPageState();
}

class _LabelsSettingsPageState extends State<LabelsSettingsPage> {
  final ChatLabelRepository _repository = ChatLabelRepository();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  List<String>? _localOrder;
  bool _savingOrder = false;
  int _groupsCount = 0;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _groupsSub;

  String? get _currentUid => _auth.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    final uid = _currentUid;
    if (uid != null) {
      _groupsSub = FirebaseFirestore.instance
          .collection('groups')
          .where('memberIds', arrayContains: uid)
          .snapshots()
          .listen((snap) {
            if (!mounted) return;
            final nextCount = snap.docs.length;
            if (nextCount != _groupsCount) {
              setState(() => _groupsCount = nextCount);
            }
          });
    }
  }

  @override
  void dispose() {
    _groupsSub?.cancel();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Map<String, int> _countChatsByLabel(Map<String, dynamic>? userData) {
    final counts = <String, int>{};
    final labelsMap = parseChatLabelsMap(userData);
    final favorites = parseFavoriteContacts(userData).toSet();

    for (final entry in labelsMap.entries) {
      final hasFav = entry.value.any((l) => l.toLowerCase() == 'favorites');
      for (final label in entry.value) {
        final key = label.toLowerCase();
        counts[key] = (counts[key] ?? 0) + 1;
      }
      if (favorites.contains(entry.key) && !hasFav) {
        counts['favorites'] = (counts['favorites'] ?? 0) + 1;
      }
    }

    for (final peerId in favorites) {
      if (!labelsMap.containsKey(peerId)) {
        counts['favorites'] = (counts['favorites'] ?? 0) + 1;
      }
    }
    return counts;
  }

  bool _isDefaultLabel(String label) {
    final lower = label.toLowerCase();
    return kDefaultChatLabels.any((preset) => preset.toLowerCase() == lower);
  }

  Future<void> _showCreateLabelDialog() async {
    final uid = _currentUid;
    if (uid == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final created = await showDialog<({String name, String iconKey})>(
      context: context,
      builder: (_) => _CreateLabelDialog(isDark: isDark),
    );

    if (created == null || !mounted) return;

    try {
      final resolved = await _repository.createCustomLabel(
        currentUserId: uid,
        rawLabel: created.name,
        iconKey: created.iconKey,
      );
      if (!mounted) return;
      setState(() => _localOrder = null);
      HapticFeedback.lightImpact();
      _showMessage('Label "$resolved" created');
    } catch (e) {
      if (!mounted) return;
      _showMessage('Could not create label: $e');
    }
  }

  Future<void> _showEditLabelDialog(
    String label,
    bool isDefault,
    Map<String, dynamic>? userData,
  ) async {
    final uid = _currentUid;
    if (uid == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    final nameController = TextEditingController(text: label);
    final labelsMap = parseChatLabelsMap(userData);
    final targetLower = label.toLowerCase();

    final selectedPeerIds = <String>{
      for (final entry in labelsMap.entries)
        if (entry.value.any((l) => l.toLowerCase() == targetLower)) entry.key,
    };
    if (targetLower == 'favorites') {
      selectedPeerIds.addAll(parseFavoriteContacts(userData));
    }

    final friendIds = ((userData?['contacts'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toSet();

    List<QueryDocumentSnapshot<Map<String, dynamic>>> allUsers = const [];
    try {
      if (friendIds.isNotEmpty) {
        final snap = await FirebaseFirestore.instance.collection('users').get();
        allUsers = snap.docs
            .where((doc) => doc.id != uid && friendIds.contains(doc.id))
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
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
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
                        icon: huge.HugeIcons.strokeRoundedPencilEdit01,
                        size: 19,
                        color: fg,
                        strokeWidth: 1.9,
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
                  if (!isDefault) ...[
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
                        fillColor: AppColors.elevatedSurface(isDark),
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
                                        ? Center(
                                            child: huge.HugeIcon(
                                              icon: huge
                                                  .HugeIcons
                                                  .strokeRoundedTick02,
                                              size: 13,
                                              color: inverseFg,
                                              strokeWidth: 2.4,
                                            ),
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
                        onPressed: saving
                            ? null
                            : () => Navigator.of(dialogContext).pop(),
                        child: Text('Cancel', style: TextStyle(color: muted)),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                String targetLabel = label;
                                if (!isDefault) {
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
                                  saving = true;
                                  renameError = null;
                                });

                                try {
                                  if (!isDefault && targetLabel != label) {
                                    await _repository.renameCustomLabel(
                                      currentUserId: uid,
                                      oldLabel: label,
                                      newLabel: targetLabel,
                                    );
                                  }
                                  await _repository.setLabelMembers(
                                    currentUserId: uid,
                                    label: targetLabel,
                                    memberIds: selectedPeerIds,
                                  );
                                  if (dialogContext.mounted) {
                                    Navigator.of(dialogContext).pop();
                                  }
                                  if (!mounted) return;
                                  setState(() => _localOrder = null);
                                  HapticFeedback.lightImpact();
                                  _showMessage('Label "$targetLabel" updated');
                                } catch (e) {
                                  setDialogState(() {
                                    saving = false;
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
                        child: saving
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

  Future<void> _deleteLabel(
    String label, {
    int chatCount = 0,
    IconData? labelIcon,
  }) async {
    final uid = _currentUid;
    if (uid == null) return;

    final chatLabel = chatCount == 1 ? '1 chat' : '$chatCount chats';
    final confirmed = await CuqterConfirmDialog.show(
      context: context,
      title: 'Delete label?',
      badgeLabel: '$label • $chatLabel',
      badgeIcon: labelIcon ?? Icons.label_outline_rounded,
      message:
          'Remove "$label" from all chats? This will detach the label from your chats. Your actual chats and messages will not be deleted.',
      confirmLabel: 'Delete',
      confirmIcon: Icons.delete_outline_rounded,
      icon: Icons.delete_outline_rounded,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;

    try {
      await _repository.deleteCustomLabel(currentUserId: uid, label: label);
      if (!mounted) return;
      setState(() => _localOrder = null);
      HapticFeedback.lightImpact();
      _showMessage('Label "$label" deleted');
    } catch (e) {
      if (!mounted) return;
      _showMessage('Could not delete label: $e');
    }
  }

  Future<void> _onReorder(
    List<String> current,
    int oldIndex,
    int newIndex,
  ) async {
    final uid = _currentUid;
    if (uid == null) return;

    final updated = List<String>.from(current);
    if (newIndex > oldIndex) newIndex -= 1;
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);

    HapticFeedback.selectionClick();
    setState(() {
      _localOrder = updated;
      _savingOrder = true;
    });

    try {
      await _repository.saveLabelOrder(currentUserId: uid, order: updated);
      if (!mounted) return;
      setState(() => _savingOrder = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _localOrder = null;
        _savingOrder = false;
      });
      _showMessage('Could not save label order: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;
    final uid = _currentUid;

    return Scaffold(
      backgroundColor: AppColors.primaryBg(isDark),
      appBar: AppBar(
        title: Text(
          'Labels',
          style: TextStyle(
            fontSize: context.sp(19),
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(isDark),
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        iconTheme: IconThemeData(
          size: context.dp(20),
          color: AppColors.textMain(isDark),
        ),
        actions: [
          if (_savingOrder)
            Padding(
              padding: EdgeInsets.only(right: context.dp(14)),
              child: Center(
                child: SizedBox(
                  width: context.dp(16),
                  height: context.dp(16),
                  child: const CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateLabelDialog,
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        icon: huge.HugeIcon(
          icon: huge.HugeIcons.strokeRoundedAdd01,
          size: 20,
          color: colorScheme.onPrimary,
          strokeWidth: 2,
        ),
        label: const Text(
          'New label',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        top: false,
        child: uid == null
            ? Center(
                child: Text(
                  'Sign in to manage your labels.',
                  style: TextStyle(color: AppColors.textMuted(isDark)),
                ),
              )
            : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final userData = snapshot.data?.data();
                  final serverLabels = collectAvailableLabels(userData);
                  final labels = _localOrder ?? serverLabels;
                  final chatCounts = _countChatsByLabel(userData);

                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              context.dp(18),
                              context.dp(8),
                              context.dp(18),
                              context.dp(12),
                            ),
                            child: Text(
                              'Drag the handle to reorder how labels appear as filter chips on your Chats screen.',
                              style: TextStyle(
                                fontSize: context.sp(12.5),
                                height: 1.35,
                                color: AppColors.textMuted(isDark),
                              ),
                            ),
                          ),
                          Expanded(
                            child: ReorderableListView.builder(
                              buildDefaultDragHandles: false,
                              padding: EdgeInsets.fromLTRB(
                                context.dp(14),
                                0,
                                context.dp(14),
                                context.dp(88),
                              ),
                              itemCount: labels.length,
                              onReorderItem: (oldIndex, newIndex) =>
                                  _onReorder(labels, oldIndex, newIndex),
                              proxyDecorator: (child, index, animation) {
                                return Material(
                                  color: Colors.transparent,
                                  elevation: 6,
                                  borderRadius: BorderRadius.circular(
                                    context.dp(14),
                                  ),
                                  child: child,
                                );
                              },
                              itemBuilder: (context, index) {
                                final label = labels[index];
                                final isDefault = _isDefaultLabel(label);
                                final isGroupsLabel =
                                    label.toLowerCase() == 'groups' ||
                                    label.toLowerCase() == 'group';
                                final count = isGroupsLabel
                                    ? _groupsCount
                                    : (chatCounts[label.toLowerCase()] ?? 0);
                                final countText = isGroupsLabel
                                    ? (count == 1 ? '1 group' : '$count groups')
                                    : (count == 1 ? '1 chat' : '$count chats');

                                return Padding(
                                  key: ValueKey('label_${label.toLowerCase()}'),
                                  padding: EdgeInsets.only(
                                    bottom: context.dp(8),
                                  ),
                                  child: Material(
                                    color: AppColors.surfaceCard(isDark),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        context.dp(14),
                                      ),
                                      side: BorderSide(
                                        color: AppColors.dividerColor(isDark),
                                        width: 1.1,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: ListTile(
                                      onTap: isGroupsLabel
                                          ? null
                                          : () => _showEditLabelDialog(
                                              label,
                                              isDefault,
                                              userData,
                                            ),
                                      contentPadding: EdgeInsets.only(
                                        left: context.dp(12),
                                        right: context.dp(8),
                                        top: context.dp(2),
                                        bottom: context.dp(2),
                                      ),
                                      leading: Container(
                                        width: context.dp(36),
                                        height: context.dp(36),
                                        decoration: BoxDecoration(
                                          color: AppColors.elevatedSurface(
                                            isDark,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            context.dp(10),
                                          ),
                                          border: Border.all(
                                            color: AppColors.dividerColor(
                                              isDark,
                                            ),
                                          ),
                                        ),
                                        child: Center(
                                          child: huge.HugeIcon(
                                            icon: hugeIconForChatLabel(
                                              label,
                                              customIcons: parseLabelIcons(
                                                userData,
                                              ),
                                            ),
                                            size: context.dp(18),
                                            color: colorScheme.primary,
                                            strokeWidth: 1.9,
                                          ),
                                        ),
                                      ),
                                      title: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: context.sp(14.5),
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textMain(isDark),
                                        ),
                                      ),
                                      subtitle: Text(
                                        '$countText${isDefault ? ' • Default' : ''}',
                                        style: TextStyle(
                                          fontSize: context.sp(12),
                                          color: AppColors.textMuted(isDark),
                                        ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (!isGroupsLabel)
                                            IconButton(
                                              tooltip: 'Edit $label',
                                              icon: huge.HugeIcon(
                                                icon: huge
                                                    .HugeIcons
                                                    .strokeRoundedPencilEdit01,
                                                size: context.dp(19),
                                                color: AppColors.textMuted(
                                                  isDark,
                                                ),
                                              ),
                                              onPressed: () =>
                                                  _showEditLabelDialog(
                                                    label,
                                                    isDefault,
                                                    userData,
                                                  ),
                                            ),
                                          if (label.toLowerCase() !=
                                                  'favorites' &&
                                              label.toLowerCase() != 'groups' &&
                                              label.toLowerCase() != 'group')
                                            IconButton(
                                              tooltip: 'Delete $label',
                                              icon: huge.HugeIcon(
                                                icon: huge
                                                    .HugeIcons
                                                    .strokeRoundedDelete02,
                                                size: context.dp(20),
                                                color: AppColors.textMuted(
                                                  isDark,
                                                ),
                                              ),
                                              onPressed: () => _deleteLabel(
                                                label,
                                                chatCount: count,
                                              ),
                                            ),
                                          ReorderableDragStartListener(
                                            index: index,
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: context.dp(8),
                                                vertical: context.dp(8),
                                              ),
                                              child: huge.HugeIcon(
                                                icon: huge
                                                    .HugeIcons
                                                    .strokeRoundedMenu02,
                                                size: context.dp(20),
                                                color: AppColors.textMuted(
                                                  isDark,
                                                ),
                                              ),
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
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Keyboard-safe "Create label" dialog with an inline icon picker and
/// live filter-chip preview pill.
class _CreateLabelDialog extends StatefulWidget {
  final bool isDark;

  const _CreateLabelDialog({required this.isDark});

  @override
  State<_CreateLabelDialog> createState() => _CreateLabelDialogState();
}

class _CreateLabelDialogState extends State<_CreateLabelDialog> {
  final TextEditingController _controller = TextEditingController();
  String _selectedIconKey = 'label';
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openIconPicker() async {
    final isDark = widget.isDark;
    final fg = AppColors.textMain(isDark);
    final divider = AppColors.dividerColor(isDark);

    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.modalSurface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.dp(24)),
        ),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            context.dp(18),
            context.dp(12),
            context.dp(18),
            context.dp(22),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: context.dp(36),
                height: 4,
                decoration: BoxDecoration(
                  color: divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              SizedBox(height: context.dp(14)),
              Text(
                'Choose icon',
                style: TextStyle(
                  fontSize: context.sp(15),
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              SizedBox(height: context.dp(16)),
              GridView.builder(
                shrinkWrap: true,
                physics: const ClampingScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  mainAxisSpacing: context.dp(10),
                  crossAxisSpacing: context.dp(10),
                  childAspectRatio: 1,
                ),
                itemCount: kChatLabelIconOptions.length,
                itemBuilder: (_, index) {
                  final option = kChatLabelIconOptions[index];
                  final isSelected = option.key == _selectedIconKey;
                  final tileRadius = BorderRadius.circular(context.dp(16));
                  final bgColor = isSelected
                      ? (isDark ? Colors.white : Colors.black)
                      : AppColors.elevatedSurface(isDark);
                  final borderColor = isSelected
                      ? (isDark ? Colors.white : Colors.black)
                      : divider.withValues(alpha: isDark ? 0.75 : 0.9);
                  final iconColor = isSelected
                      ? (isDark ? Colors.black : Colors.white)
                      : fg;

                  return Tooltip(
                    message: option.label,
                    child: Material(
                      color: bgColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: tileRadius,
                        side: BorderSide(color: borderColor, width: 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        customBorder: RoundedRectangleBorder(
                          borderRadius: tileRadius,
                        ),
                        onTap: () => Navigator.of(sheetCtx).pop(option.key),
                        child: Center(
                          child: huge.HugeIcon(
                            icon: hugeIconForLabelKey(option.key),
                            size: context.dp(22),
                            color: iconColor,
                            strokeWidth: isSelected ? 2.1 : 1.8,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );

    if (picked != null && mounted) {
      setState(() => _selectedIconKey = picked);
    }
  }

  void _submit() {
    final text = normalizeChatLabel(_controller.text);
    if (text.isEmpty) {
      setState(() => _errorText = 'Enter a label name');
      return;
    }
    Navigator.of(context).pop((name: text, iconKey: _selectedIconKey));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final elevated = AppColors.elevatedSurface(isDark);

    return AlertDialog(
      backgroundColor: AppColors.modalSurface(isDark),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.modalBorder(isDark)),
      ),
      title: Text(
        'Create label',
        style: TextStyle(fontWeight: FontWeight.bold, color: fg),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(12),
                vertical: context.dp(10),
              ),
              decoration: BoxDecoration(
                color: elevated.withValues(alpha: isDark ? 0.65 : 0.9),
                borderRadius: BorderRadius.circular(context.dp(14)),
                border: Border.all(color: divider),
              ),
              child: Row(
                children: [
                  Container(
                    width: context.dp(40),
                    height: context.dp(40),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(context.dp(12)),
                    ),
                    child: Center(
                      child: huge.HugeIcon(
                        icon: hugeIconForLabelKey(_selectedIconKey),
                        color: fg,
                        size: context.dp(22),
                        strokeWidth: 1.9,
                      ),
                    ),
                  ),
                  SizedBox(width: context.dp(12)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller,
                          builder: (context, value, _) {
                            final previewText = normalizeChatLabel(value.text);
                            final label = previewText.isEmpty
                                ? 'VIP'
                                : previewText;
                            return Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(10),
                                vertical: context.dp(3),
                              ),
                              decoration: BoxDecoration(
                                color: previewText.isEmpty
                                    ? (isDark
                                          ? Colors.white.withValues(alpha: 0.1)
                                          : Colors.black.withValues(
                                              alpha: 0.08,
                                            ))
                                    : (isDark ? Colors.white : Colors.black),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  huge.HugeIcon(
                                    icon: hugeIconForLabelKey(_selectedIconKey),
                                    size: context.dp(12),
                                    color: previewText.isEmpty
                                        ? muted
                                        : (isDark
                                              ? Colors.black
                                              : Colors.white),
                                    strokeWidth: 2,
                                  ),
                                  SizedBox(width: context.dp(4)),
                                  Flexible(
                                    child: Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: context.sp(11.5),
                                        fontWeight: FontWeight.w700,
                                        color: previewText.isEmpty
                                            ? muted
                                            : (isDark
                                                  ? Colors.black
                                                  : Colors.white),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        SizedBox(height: context.dp(4)),
                        Text(
                          'Groups chats as filter chips on your Chats tab',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: context.sp(11),
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: context.dp(12)),
            Container(
              height: 1,
              color: divider.withValues(alpha: isDark ? 0.55 : 0.8),
            ),
            SizedBox(height: context.dp(12)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: 'Choose icon',
                  child: Material(
                    color: elevated,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _openIconPicker,
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: divider),
                        ),
                        child: Center(
                          child: huge.HugeIcon(
                            icon: hugeIconForLabelKey(_selectedIconKey),
                            color: fg,
                            size: 22,
                            strokeWidth: 1.9,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    maxLength: 24,
                    textInputAction: TextInputAction.done,
                    style: TextStyle(color: fg),
                    onChanged: (_) {
                      if (_errorText != null) {
                        setState(() => _errorText = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Label name (e.g. College, VIP)',
                      hintStyle: TextStyle(color: muted),
                      errorText: _errorText,
                      filled: true,
                      fillColor: elevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: divider),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: divider),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: fg, width: 1.4),
                      ),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: muted)),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: isDark ? Colors.white : Colors.black,
            foregroundColor: isDark ? Colors.black : Colors.white,
          ),
          onPressed: _submit,
          child: const Text('Create'),
        ),
      ],
    );
  }
}
