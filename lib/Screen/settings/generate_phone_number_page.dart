import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/custom_snackbar.dart';
import 'package:cuqter/utils/responsive.dart';
import 'package:cuqter/widgets/compact_switch.dart';
import 'package:cuqter/widgets/cuqter_confirm_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Page accessible only from Security Settings allowing users to generate,
/// copy, toggle profile visibility, and remove a virtual phone number.
class GeneratePhoneNumberPage extends StatefulWidget {
  const GeneratePhoneNumberPage({super.key});

  @override
  State<GeneratePhoneNumberPage> createState() =>
      _GeneratePhoneNumberPageState();
}

class _GeneratePhoneNumberPageState extends State<GeneratePhoneNumberPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Random _random = Random.secure();

  String? _virtualNumber;
  bool _showNumber = false;
  bool _isLoading = true;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _loadVirtualNumber();
  }

  Future<void> _loadVirtualNumber() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid != null) {
        final doc = await _firestore.collection('users').doc(uid).get();
        final data = doc.data();
        if (data != null) {
          final rawNumber = (data['virtualPhoneNumber'] ?? '').toString().trim();
          _virtualNumber = rawNumber.isNotEmpty ? rawNumber : null;
          _showNumber = data['showVirtualNumber'] == true;
        }
      }
    } catch (e) {
      debugPrint('Error loading virtual phone number: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _createFormattedVirtualNumber() {
    final middle = _random.nextInt(900) + 100; // 100..999
    final last = _random.nextInt(9000) + 1000; // 1000..9999
    return '+1 (555) $middle-$last';
  }

  Future<void> _generateNumber() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || _isBusy) return;

    final number = _createFormattedVirtualNumber();
    setState(() => _isBusy = true);
    try {
      await _firestore.collection('users').doc(uid).update({
        'virtualPhoneNumber': number,
        'showVirtualNumber': _showNumber,
      });
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _virtualNumber = number;
        _isBusy = false;
      });
      showCustomSnackBar(
        context,
        'Virtual phone number generated',
        type: SnackBarType.success,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      showCustomSnackBar(
        context,
        'Could not generate number. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _copyNumber() async {
    final number = _virtualNumber;
    if (number == null || number.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: number));
    if (!mounted) return;
    HapticFeedback.selectionClick();
    showCustomSnackBar(
      context,
      'Number copied to clipboard',
      type: SnackBarType.info,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _toggleShowNumber(bool value) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final previous = _showNumber;
    setState(() => _showNumber = value);
    HapticFeedback.selectionClick();
    try {
      await _firestore.collection('users').doc(uid).update({
        'showVirtualNumber': value,
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _showNumber = previous);
      showCustomSnackBar(
        context,
        'Could not update visibility setting.',
        isError: true,
      );
    }
  }

  Future<void> _confirmRemoveNumber() async {
    final number = _virtualNumber;
    if (number == null || number.isEmpty || _isBusy) return;

    final confirmed = await CuqterConfirmDialog.show(
      context: context,
      title: 'Remove Number?',
      badgeLabel: number,
      badgeIcon: Icons.phone_outlined,
      message:
          'Delete this virtual number from your account? It will no longer appear on your profile.',
      confirmLabel: 'Remove',
      confirmIcon: Icons.delete_outline_rounded,
      icon: Icons.delete_outline_rounded,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;

    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    setState(() => _isBusy = true);
    try {
      await _firestore.collection('users').doc(uid).update({
        'virtualPhoneNumber': FieldValue.delete(),
        'showVirtualNumber': false,
      });
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _virtualNumber = null;
        _showNumber = false;
        _isBusy = false;
      });
      showCustomSnackBar(
        context,
        'Virtual number removed',
        type: SnackBarType.info,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      showCustomSnackBar(
        context,
        'Could not remove number. Please try again.',
        isError: true,
      );
    }
  }

  Widget _buildSectionLabel(String text, bool isDark) {
    return Padding(
      padding: EdgeInsets.only(left: context.dp(4), bottom: context.dp(8)),
      child: Text(
        text,
        style: TextStyle(
          fontSize: context.sp(11.5),
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: AppColors.textMuted(isDark),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = AppColors.textMain(isDark);
    final muted = AppColors.textMuted(isDark);
    final cardBg = AppColors.surfaceCard(isDark);
    final divider = AppColors.dividerColor(isDark);
    final elevated = AppColors.elevatedSurface(isDark);

    return Scaffold(
      backgroundColor: AppColors.primaryBg(isDark),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: fg, size: context.dp(20)),
        title: Text(
          'Generate Phone Number',
          style: TextStyle(
            fontSize: context.sp(19),
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.dp(16),
                      vertical: context.dp(10),
                    ),
                    children: [
                      // Section 1: PHONE NUMBER GENERATION
                      _buildSectionLabel('PHONE NUMBER GENERATION', isDark),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(20),
                          vertical: context.dp(26),
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(context.dp(18)),
                          border: Border.all(color: divider, width: 1.1),
                        ),
                        child: _virtualNumber != null
                            ? Column(
                                children: [
                                  Text(
                                    'Your Virtual Number',
                                    style: TextStyle(
                                      fontSize: context.sp(13.5),
                                      color: muted,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(10)),
                                  SelectableText(
                                    _virtualNumber!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: context.sp(26),
                                      fontWeight: FontWeight.w800,
                                      color: fg,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(16)),
                                  OutlinedButton.icon(
                                    onPressed: _copyNumber,
                                    icon: Icon(
                                      Icons.copy_rounded,
                                      size: context.dp(16),
                                    ),
                                    label: Text(
                                      'Copy',
                                      style: TextStyle(
                                        fontSize: context.sp(13.5),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: fg,
                                      side: BorderSide(color: divider),
                                      padding: EdgeInsets.symmetric(
                                        horizontal: context.dp(18),
                                        vertical: context.dp(9),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          context.dp(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: context.dp(18)),
                                  Divider(height: 1, color: divider),
                                ],
                              )
                            : Column(
                                children: [
                                  Container(
                                    width: context.dp(52),
                                    height: context.dp(52),
                                    decoration: BoxDecoration(
                                      color: elevated,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: divider),
                                    ),
                                    child: Icon(
                                      Icons.phone_outlined,
                                      color: fg,
                                      size: context.dp(24),
                                    ),
                                  ),
                                  SizedBox(height: context.dp(12)),
                                  Text(
                                    'No virtual number yet',
                                    style: TextStyle(
                                      fontSize: context.sp(16),
                                      fontWeight: FontWeight.w700,
                                      color: fg,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(6)),
                                  Text(
                                    'Generate a private virtual number to display on your profile without sharing your real phone number.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: context.sp(12.5),
                                      color: muted,
                                      height: 1.4,
                                    ),
                                  ),
                                  SizedBox(height: context.dp(18)),
                                  FilledButton.icon(
                                    onPressed: _isBusy ? null : _generateNumber,
                                    icon: _isBusy
                                        ? SizedBox(
                                            width: context.dp(16),
                                            height: context.dp(16),
                                            child:
                                                const CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Icon(
                                            Icons.auto_awesome_rounded,
                                            size: context.dp(18),
                                          ),
                                    label: const Text('Generate Number'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor:
                                          isDark ? Colors.white : Colors.black,
                                      foregroundColor:
                                          isDark ? Colors.black : Colors.white,
                                      padding: EdgeInsets.symmetric(
                                        horizontal: context.dp(22),
                                        vertical: context.dp(12),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          context.dp(12),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),

                      SizedBox(height: context.dp(22)),

                      // Section 2: PRIVACY & VISIBILITY
                      _buildSectionLabel('PRIVACY & VISIBILITY', isDark),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(context.dp(16)),
                          border: Border.all(color: divider, width: 1.1),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(context.dp(16)),
                            onTap: _virtualNumber == null
                                ? null
                                : () => _toggleShowNumber(!_showNumber),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.dp(16),
                                vertical: context.dp(14),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Show Number',
                                          style: TextStyle(
                                            fontSize: context.sp(15),
                                            fontWeight: FontWeight.w700,
                                            color: fg,
                                          ),
                                        ),
                                        SizedBox(height: context.dp(3)),
                                        Text(
                                          'Show this generated number on your profile',
                                          style: TextStyle(
                                            fontSize: context.sp(12.5),
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(width: context.dp(10)),
                                  CompactSwitch(
                                    value: _showNumber,
                                    onChanged: _virtualNumber == null
                                        ? (_) {}
                                        : _toggleShowNumber,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      if (_virtualNumber != null) ...[
                        SizedBox(height: context.dp(22)),

                        // Section 3: REMOVE NUMBER
                        _buildSectionLabel('REMOVE NUMBER', isDark),
                        Container(
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(context.dp(16)),
                            border: Border.all(color: divider, width: 1.1),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                context.dp(16),
                              ),
                              onTap: _confirmRemoveNumber,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.dp(16),
                                  vertical: context.dp(14),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: context.dp(40),
                                      height: context.dp(40),
                                      decoration: BoxDecoration(
                                        color: elevated,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: divider),
                                      ),
                                      child: Icon(
                                        Icons.delete_outline_rounded,
                                        color: fg,
                                        size: context.dp(20),
                                      ),
                                    ),
                                    SizedBox(width: context.dp(14)),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Remove Number',
                                            style: TextStyle(
                                              fontSize: context.sp(15),
                                              fontWeight: FontWeight.w700,
                                              color: fg,
                                            ),
                                          ),
                                          SizedBox(height: context.dp(2)),
                                          Text(
                                            'Delete this virtual number',
                                            style: TextStyle(
                                              fontSize: context.sp(12.5),
                                              color: muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: muted,
                                      size: context.dp(22),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
