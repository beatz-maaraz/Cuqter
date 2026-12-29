import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/utils/chat_labels.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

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

  String? get _currentUid => _auth.currentUser?.uid;

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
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

    final controller = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String? errorText;

    final created = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.modalSurface(isDark),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: AppColors.modalBorder(isDark)),
          ),
          title: Text(
            'Create label',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.textMain(isDark),
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 24,
            textInputAction: TextInputAction.done,
            style: TextStyle(color: AppColors.textMain(isDark)),
            decoration: InputDecoration(
              hintText: 'Label name (e.g. College, VIP)',
              hintStyle: TextStyle(color: AppColors.textMuted(isDark)),
              errorText: errorText,
              filled: true,
              fillColor: AppColors.elevatedSurface(isDark),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.dividerColor(isDark)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.dividerColor(isDark)),
              ),
            ),
            onSubmitted: (_) async {
              final text = normalizeChatLabel(controller.text);
              if (text.isEmpty) {
                setDialogState(() => errorText = 'Enter a label name');
                return;
              }
              Navigator.of(dialogContext).pop(text);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: AppColors.textMuted(isDark)),
              ),
            ),
            FilledButton(
              onPressed: () {
                final text = normalizeChatLabel(controller.text);
                if (text.isEmpty) {
                  setDialogState(() => errorText = 'Enter a label name');
                  return;
                }
                Navigator.of(dialogContext).pop(text);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    controller.dispose();
    if (created == null || !mounted) return;

    try {
      final resolved = await _repository.createCustomLabel(
        currentUserId: uid,
        rawLabel: created,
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

  Future<void> _deleteLabel(String label) async {
    final uid = _currentUid;
    if (uid == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.modalSurface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        title: Text(
          'Delete label?',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(isDark),
          ),
        ),
        content: Text(
          'Remove "$label" from all chats? Your chats and messages will not be deleted.',
          style: TextStyle(color: AppColors.textMuted(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(color: AppColors.textMuted(isDark)),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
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

  Future<void> _onReorder(List<String> current, int oldIndex, int newIndex) async {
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
          IconButton(
            tooltip: 'Create label',
            icon: Icon(
              Icons.add_rounded,
              color: AppColors.textMain(isDark),
              size: context.dp(24),
            ),
            onPressed: _showCreateLabelDialog,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateLabelDialog,
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        icon: const Icon(Icons.add_rounded),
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
                              onReorder: (oldIndex, newIndex) =>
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
                                final count =
                                    chatCounts[label.toLowerCase()] ?? 0;

                                return Container(
                                  key: ValueKey('label_${label.toLowerCase()}'),
                                  margin: EdgeInsets.only(bottom: context.dp(8)),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceCard(isDark),
                                    borderRadius: BorderRadius.circular(
                                      context.dp(14),
                                    ),
                                    border: Border.all(
                                      color: AppColors.dividerColor(isDark),
                                      width: 1.1,
                                    ),
                                  ),
                                  child: ListTile(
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
                                        color: AppColors.elevatedSurface(isDark),
                                        borderRadius: BorderRadius.circular(
                                          context.dp(10),
                                        ),
                                        border: Border.all(
                                          color: AppColors.dividerColor(isDark),
                                        ),
                                      ),
                                      child: Icon(
                                        iconForChatLabel(label, selected: true),
                                        size: context.dp(18),
                                        color: colorScheme.primary,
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
                                      count == 1
                                          ? '1 chat'
                                          : '$count chats'
                                                '${isDefault ? ' • Default' : ''}',
                                      style: TextStyle(
                                        fontSize: context.sp(12),
                                        color: AppColors.textMuted(isDark),
                                      ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (!isDefault)
                                          IconButton(
                                            tooltip: 'Delete $label',
                                            icon: Icon(
                                              Icons.delete_outline_rounded,
                                              size: context.dp(20),
                                              color: AppColors.textMuted(isDark),
                                            ),
                                            onPressed: () =>
                                                _deleteLabel(label),
                                          ),
                                        ReorderableDragStartListener(
                                          index: index,
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: context.dp(8),
                                              vertical: context.dp(8),
                                            ),
                                            child: Icon(
                                              Icons.drag_handle_rounded,
                                              size: context.dp(22),
                                              color: AppColors.textMuted(isDark),
                                            ),
                                          ),
                                        ),
                                      ],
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
