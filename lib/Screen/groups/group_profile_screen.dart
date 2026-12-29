import 'package:cuqter/models/group_model.dart';
import 'package:cuqter/services/group_service.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/group_widgets.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:intl/intl.dart';

/// Displays group metadata (initials avatar, name, description, creation date,
/// member count) and the resolved member list sorted with **admins first**,
/// then alphabetically, with **Admin / Member** role badges and `(You)` marker.
class GroupProfileScreen extends StatefulWidget {
  final String groupId;
  final GroupModel? initialGroup;
  final GroupService? groupService;

  const GroupProfileScreen({
    super.key,
    required this.groupId,
    this.initialGroup,
    this.groupService,
  });

  @override
  State<GroupProfileScreen> createState() => _GroupProfileScreenState();
}

class _GroupProfileScreenState extends State<GroupProfileScreen> {
  late final GroupService _groupService;
  GroupModel? _group;
  List<GroupMember> _members = const [];
  bool _isLoadingGroup = true;
  bool _isLoadingMembers = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _groupService = widget.groupService ?? GroupService();
    _group = widget.initialGroup;
    _isLoadingGroup = _group == null;
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final fetchedGroup =
          await _groupService.getGroupDetails(widget.groupId) ?? _group;
      if (!mounted) return;

      if (fetchedGroup == null) {
        setState(() {
          _error = 'This group no longer exists.';
          _isLoadingGroup = false;
          _isLoadingMembers = false;
        });
        return;
      }

      setState(() {
        _group = fetchedGroup;
        _isLoadingGroup = false;
      });

      final members = await _groupService.getGroupMembers(fetchedGroup);
      if (!mounted) return;
      setState(() {
        _members = members;
        _isLoadingMembers = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load group details.';
        _isLoadingGroup = false;
        _isLoadingMembers = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.primaryBg(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final elevatedBg = AppColors.elevatedSurface(isDark);
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final divider = AppColors.dividerColor(isDark);
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    final group = _group;
    final count = group?.memberCount ?? 0;
    final memberLabel = count == 1 ? '1 member' : '$count members';
    final createdText = group?.createdAt != null
        ? 'Created ${DateFormat('MMM d, y').format(group!.createdAt!)}'
        : null;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: huge.HugeIcon(
            icon: huge.HugeIcons.strokeRoundedArrowLeft01,
            color: fg,
            size: context.dp(22),
            strokeWidth: 1.9,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Group Info',
          style: TextStyle(
            color: fg,
            fontSize: context.sp(17),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: _isLoadingGroup
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(context.dp(24)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: context.sp(14)),
                    ),
                    SizedBox(height: context.dp(12)),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _error = null;
                          _isLoadingGroup = _group == null;
                          _isLoadingMembers = true;
                        });
                        _loadData();
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    context.dp(14),
                    context.dp(8),
                    context.dp(14),
                    context.dp(28),
                  ),
                  children: [
                    // Header card
                    Container(
                      padding: EdgeInsets.all(context.dp(20)),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(context.dp(20)),
                        border: Border.all(color: divider),
                      ),
                      child: Column(
                        children: [
                          GroupAvatar(
                            name: group!.name,
                            avatarColor: group.avatarColor,
                            size: context.dp(86),
                            showBorder: true,
                          ),
                          SizedBox(height: context.dp(14)),
                          Text(
                            group.name,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: fg,
                              fontSize: context.sp(21),
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          SizedBox(height: context.dp(6)),
                          Text(
                            createdText != null
                                ? '$memberLabel · $createdText'
                                : memberLabel,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: muted,
                              fontSize: context.sp(12.5),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (group.description.trim().isNotEmpty) ...[
                            SizedBox(height: context.dp(14)),
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.all(context.dp(12)),
                              decoration: BoxDecoration(
                                color: elevatedBg,
                                borderRadius: BorderRadius.circular(
                                  context.dp(14),
                                ),
                                border: Border.all(color: divider),
                              ),
                              child: Text(
                                group.description.trim(),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: fg.withValues(alpha: 0.88),
                                  fontSize: context.sp(13.5),
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    SizedBox(height: context.dp(20)),

                    // Members section label
                    Padding(
                      padding: EdgeInsets.only(
                        left: context.dp(4),
                        bottom: context.dp(8),
                      ),
                      child: Text(
                        'MEMBERS · $count',
                        style: TextStyle(
                          color: muted,
                          fontSize: context.sp(11),
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),

                    // Members list / skeleton
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(context.dp(18)),
                        border: Border.all(color: divider),
                      ),
                      child: _isLoadingMembers
                          ? Column(
                              children: List.generate(
                                count.clamp(1, 5),
                                (index) => Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.dp(14),
                                    vertical: context.dp(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: context.dp(40),
                                        height: context.dp(40),
                                        decoration: BoxDecoration(
                                          color: elevatedBg,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      SizedBox(width: context.dp(12)),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              width: context.dp(120),
                                              height: context.dp(12),
                                              decoration: BoxDecoration(
                                                color: elevatedBg,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                            ),
                                            SizedBox(height: context.dp(6)),
                                            Container(
                                              width: context.dp(80),
                                              height: context.dp(10),
                                              decoration: BoxDecoration(
                                                color: elevatedBg,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : Column(
                              children: [
                                for (int i = 0; i < _members.length; i++) ...[
                                  MemberTile(
                                    member: _members[i],
                                    isCurrentUser:
                                        _members[i].uid == currentUid,
                                  ),
                                  if (i < _members.length - 1)
                                    Divider(
                                      height: 1,
                                      indent: context.dp(68),
                                      color: divider,
                                    ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
