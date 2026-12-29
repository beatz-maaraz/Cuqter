import 'package:cuqter/Screen/groups/group_chat_screen.dart';
import 'package:cuqter/models/group_model.dart';
import 'package:cuqter/services/group_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/group_widgets.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;

/// Two-step group creation flow with zero cloud storage logic:
/// - **Step 1:** Search & multi-select app users with removable chip bar.
/// - **Step 2:** Group name, optional description, color swatch picker with
///   live initials preview, and compact member preview list.
class CreateGroupScreen extends StatefulWidget {
  final GroupService? groupService;

  const CreateGroupScreen({super.key, this.groupService});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  late final GroupService _groupService;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  int _step = 0; // 0 = select members, 1 = group details
  bool _isLoadingUsers = true;
  bool _isCreating = false;
  String? _loadError;
  String? _validationError;

  List<GroupMember> _allUsers = const [];
  final Set<String> _selectedIds = {};
  String _searchQuery = '';
  String _selectedColor = kGroupAvatarColors.first;

  @override
  void initState() {
    super.initState();
    _groupService = widget.groupService ?? GroupService();
    _loadUsers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() {
      _isLoadingUsers = true;
      _loadError = null;
    });
    try {
      final users = await _groupService.fetchSelectableUsers();
      if (!mounted) return;
      setState(() {
        _allUsers = users;
        _isLoadingUsers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Could not load users. Please try again.';
        _isLoadingUsers = false;
      });
    }
  }

  List<GroupMember> get _filteredUsers {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _allUsers;
    return _allUsers.where((u) {
      return u.displayName.toLowerCase().contains(q) ||
          u.username.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q);
    }).toList();
  }

  List<GroupMember> get _selectedMembers =>
      _allUsers.where((u) => _selectedIds.contains(u.uid)).toList();

  void _toggleMember(String uid) {
    setState(() {
      if (_selectedIds.contains(uid)) {
        _selectedIds.remove(uid);
      } else {
        _selectedIds.add(uid);
      }
      if (_selectedIds.isNotEmpty) {
        _validationError = null;
      }
    });
  }

  void _goToDetailsStep() {
    if (_selectedIds.isEmpty) {
      setState(() {
        _validationError = 'Select at least 1 other member to continue.';
      });
      return;
    }
    setState(() {
      _validationError = null;
      _step = 1;
    });
  }

  Future<void> _submitCreateGroup() async {
    if (_isCreating) return;
    final trimmedName = _nameController.text.trim();
    if (trimmedName.isEmpty) {
      setState(() {
        _validationError = 'Please enter a group name.';
      });
      return;
    }

    setState(() {
      _isCreating = true;
      _validationError = null;
    });

    try {
      final created = await _groupService.createGroup(
        name: trimmedName,
        description: _descController.text.trim(),
        avatarColor: _selectedColor,
        selectedMemberIds: _selectedIds.toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => GroupChatScreen(
            groupId: created.id,
            initialGroup: created,
            groupService: _groupService,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showCustomSnackBar(
        context,
        'Failed to create group. Please try again.',
        isError: true,
      );
      setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final inverseFg = isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return PopScope(
      canPop: _step == 0 && !_isCreating,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == 1 && !_isCreating) {
          setState(() {
            _validationError = null;
            _step = 0;
          });
        }
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedArrowLeft01,
              color: fg,
              size: context.dp(22),
              strokeWidth: 1.9,
            ),
            onPressed: _isCreating
                ? null
                : () {
                    if (_step == 1) {
                      setState(() {
                        _validationError = null;
                        _step = 0;
                      });
                    } else {
                      Navigator.of(context).pop();
                    }
                  },
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _step == 0 ? 'New Group' : 'Group Details',
                style: TextStyle(
                  color: fg,
                  fontSize: context.sp(17),
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                _step == 0
                    ? '${_selectedIds.length} selected'
                    : '${_selectedIds.length + 1} members total',
                style: TextStyle(
                  color: muted,
                  fontSize: context.sp(11.5),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _step == 0
              ? _buildSelectMembersStep(
                  isDark: isDark,
                  fg: fg,
                  muted: muted,
                  divider: divider,
                )
              : _buildDetailsStep(
                  isDark: isDark,
                  fg: fg,
                  muted: muted,
                  divider: divider,
                ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              context.dp(14),
              context.dp(8),
              context.dp(14),
              context.dp(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_validationError != null) ...[
                  Padding(
                    padding: EdgeInsets.only(bottom: context.dp(8)),
                    child: Text(
                      _validationError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.errorFailed,
                        fontSize: context.sp(12.5),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                SizedBox(
                  height: context.dp(46),
                  child: FilledButton(
                    onPressed: _isCreating
                        ? null
                        : (_step == 0 ? _goToDetailsStep : _submitCreateGroup),
                    style: FilledButton.styleFrom(
                      backgroundColor: fg,
                      foregroundColor: inverseFg,
                      disabledBackgroundColor: fg.withValues(alpha: 0.4),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(14)),
                      ),
                    ),
                    child: _isCreating
                        ? SizedBox(
                            width: context.dp(18),
                            height: context.dp(18),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: inverseFg,
                            ),
                          )
                        : Text(
                            _step == 0 ? 'Next' : 'Create Group',
                            style: TextStyle(
                              fontSize: context.sp(14.5),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectMembersStep({
    required bool isDark,
    required Color fg,
    required Color muted,
    required Color divider,
  }) {
    final cardBg = AppColors.surfaceCard(isDark);
    final selected = _selectedMembers;
    final filtered = _filteredUsers;

    return Column(
      key: const ValueKey('step_members'),
      children: [
        // Search bar
        Padding(
          padding: EdgeInsets.fromLTRB(
            context.dp(14),
            context.dp(6),
            context.dp(14),
            context.dp(8),
          ),
          child: Container(
            height: context.dp(42),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(context.dp(14)),
              border: Border.all(color: divider),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v),
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(color: fg, fontSize: context.sp(14)),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Search users...',
                hintStyle: TextStyle(color: muted, fontSize: context.sp(14)),
                prefixIcon: Padding(
                  padding: EdgeInsets.symmetric(horizontal: context.dp(12)),
                  child: huge.HugeIcon(
                    icon: huge.HugeIcons.strokeRoundedSearch01,
                    color: muted,
                    size: context.dp(18),
                  ),
                ),
                prefixIconConstraints: BoxConstraints(
                  minWidth: context.dp(40),
                  minHeight: context.dp(40),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: huge.HugeIcon(
                          icon: huge.HugeIcons.strokeRoundedCancel01,
                          color: muted,
                          size: context.dp(16),
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
        ),

        // Selected members horizontal chip bar
        if (selected.isNotEmpty) ...[
          SizedBox(
            height: context.dp(44),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: context.dp(14)),
              itemCount: selected.length,
              separatorBuilder: (_, _) => SizedBox(width: context.dp(8)),
              itemBuilder: (context, index) {
                final member = selected[index];
                final colorHex =
                    kGroupAvatarColors[member.uid.hashCode.abs() %
                        kGroupAvatarColors.length];
                return Chip(
                  avatar: GroupAvatar(
                    name: member.displayName,
                    avatarColor: colorHex,
                    size: context.dp(24),
                  ),
                  label: Text(
                    member.displayName,
                    style: TextStyle(
                      color: fg,
                      fontSize: context.sp(12.5),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: cardBg,
                  side: BorderSide(color: divider),
                  deleteIcon: Icon(
                    Icons.close_rounded,
                    size: context.dp(15),
                    color: muted,
                  ),
                  onDeleted: () => _toggleMember(member.uid),
                );
              },
            ),
          ),
          SizedBox(height: context.dp(6)),
          Divider(height: 1, color: divider),
        ],

        // User list
        Expanded(
          child: _isLoadingUsers
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _loadError!,
                        style: TextStyle(
                          color: muted,
                          fontSize: context.sp(13),
                        ),
                      ),
                      SizedBox(height: context.dp(10)),
                      TextButton(
                        onPressed: _loadUsers,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : filtered.isEmpty
              ? Center(
                  child: Text(
                    _searchQuery.isEmpty
                        ? 'No other users found.'
                        : 'No matching users.',
                    style: TextStyle(color: muted, fontSize: context.sp(13.5)),
                  ),
                )
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final user = filtered[index];
                    final isSelected = _selectedIds.contains(user.uid);
                    return MemberTile(
                      member: user,
                      showRoleBadge: false,
                      onTap: () => _toggleMember(user.uid),
                      trailing: Checkbox(
                        value: isSelected,
                        onChanged: (_) => _toggleMember(user.uid),
                        activeColor: fg,
                        checkColor: isDark
                            ? AppColors.darkBackground
                            : AppColors.lightBackground,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDetailsStep({
    required bool isDark,
    required Color fg,
    required Color muted,
    required Color divider,
  }) {
    final cardBg = AppColors.surfaceCard(isDark);
    final selected = _selectedMembers;
    final previewName = _nameController.text.trim().isEmpty
        ? 'Group'
        : _nameController.text.trim();

    return ListView(
      key: const ValueKey('step_details'),
      padding: EdgeInsets.fromLTRB(
        context.dp(16),
        context.dp(12),
        context.dp(16),
        context.dp(24),
      ),
      children: [
        // Live initials avatar preview
        Center(
          child: GroupAvatar(
            name: previewName,
            avatarColor: _selectedColor,
            size: context.dp(82),
            showBorder: true,
          ),
        ),
        SizedBox(height: context.dp(14)),

        // Local color swatch picker
        Center(
          child: Wrap(
            spacing: context.dp(10),
            runSpacing: context.dp(10),
            alignment: WrapAlignment.center,
            children: kGroupAvatarColors.map((hex) {
              final color = parseGroupAvatarColor(hex);
              final isSelected = _selectedColor == hex;
              return GestureDetector(
                onTap: () => setState(() => _selectedColor = hex),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: context.dp(32),
                  height: context.dp(32),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? fg : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 16,
                        )
                      : null,
                ),
              );
            }).toList(),
          ),
        ),
        SizedBox(height: context.dp(22)),

        // Group Name input
        TextField(
          controller: _nameController,
          maxLength: 50,
          onChanged: (_) => setState(() {
            if (_validationError != null) _validationError = null;
          }),
          style: TextStyle(color: fg, fontSize: context.sp(15)),
          decoration: InputDecoration(
            labelText: 'Group Name *',
            hintText: 'e.g. Weekend Plans',
            filled: true,
            fillColor: cardBg,
            labelStyle: TextStyle(color: muted),
            hintStyle: TextStyle(color: muted.withValues(alpha: 0.7)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: fg, width: 1.4),
            ),
          ),
        ),
        SizedBox(height: context.dp(12)),

        // Group Description input
        TextField(
          controller: _descController,
          maxLength: 150,
          maxLines: 3,
          minLines: 2,
          style: TextStyle(color: fg, fontSize: context.sp(14)),
          decoration: InputDecoration(
            labelText: 'Description (optional)',
            hintText: 'Add a short topic or note for the group',
            filled: true,
            fillColor: cardBg,
            labelStyle: TextStyle(color: muted),
            hintStyle: TextStyle(color: muted.withValues(alpha: 0.7)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: divider),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(context.dp(14)),
              borderSide: BorderSide(color: fg, width: 1.4),
            ),
          ),
        ),
        SizedBox(height: context.dp(18)),

        // Compact selected members preview
        Text(
          'MEMBERS (${selected.length + 1})',
          style: TextStyle(
            color: muted,
            fontSize: context.sp(11),
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
        SizedBox(height: context.dp(8)),
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(context.dp(16)),
            border: Border.all(color: divider),
          ),
          child: Column(
            children: [
              for (int i = 0; i < selected.length; i++) ...[
                MemberTile(member: selected[i], showRoleBadge: false),
                if (i < selected.length - 1)
                  Divider(height: 1, indent: context.dp(68), color: divider),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
