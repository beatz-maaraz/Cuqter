import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cuqter/utils/colors.dart';
import 'package:cuqter/utils/responsive.dart';

class ReportProblemPage extends StatefulWidget {
  const ReportProblemPage({super.key});

  @override
  State<ReportProblemPage> createState() => _ReportProblemPageState();
}

class _ReportProblemPageState extends State<ReportProblemPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  String _selectedReportCategory = 'Bug Report';
  bool _isSubmitting = false;

  final List<String> _reportCategories = [
    'Bug Report',
    'Feature Request',
    'Interface Layout Issue',
    'Account & Privacy Issue',
    'General Feedback',
  ];

  @override
  void initState() {
    super.initState();
    // Prefill user email automatically for support form
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && user.email != null) {
      _emailController.text = user.email!;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submitReport() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      // 1. Log report to Firestore for database records
      final user = FirebaseAuth.instance.currentUser;
      await FirebaseFirestore.instance.collection('support_reports').add({
        'category': _selectedReportCategory,
        'email': _emailController.text.trim(),
        'description': _descController.text.trim(),
        'userId': user?.uid,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error logging report to Firestore: $e');
    }

    // 2. Launch email client directed to user email inbox
    try {
      final Uri emailLaunchUri = Uri(
        scheme: 'mailto',
        path: 'smahendran6317@gmail.com',
        query: _encodeQueryParameters({
          'subject': 'Cuqter Support: $_selectedReportCategory',
          'body':
              'User Email: ${_emailController.text.trim()}\n\nDescription:\n${_descController.text.trim()}',
        }),
      );

      if (await canLaunchUrl(emailLaunchUri)) {
        await launchUrl(emailLaunchUri);
      }
    } catch (e) {
      debugPrint('Error launching email client: $e');
    }

    if (mounted) {
      setState(() {
        _isSubmitting = false;
      });

      _descController.clear();
      _showSuccessDialog();
    }
  }

  String _encodeQueryParameters(Map<String, String> params) {
    return params.entries
        .map(
          (e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
        )
        .join('&');
  }

  void _showSuccessDialog() {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.modalScrim(isDark),
      builder: (context) => Dialog(
        backgroundColor: AppColors.modalSurface(isDark),
        insetPadding: EdgeInsets.symmetric(
          horizontal: context.dp(20),
          vertical: context.dp(24),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.dp(22)),
          side: BorderSide(color: AppColors.modalBorder(isDark)),
        ),
        child: ConstrainedBox(
          constraints: Responsive.dialogConstraints(context, maxWidth: 380),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(context.dp(20)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(context.dp(12)),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle_rounded,
                    color: Colors.green,
                    size: context.dp(38),
                  ),
                ),
                SizedBox(height: context.dp(16)),
                Text(
                  'Report Submitted!',
                  style: TextStyle(
                    fontSize: context.sp(18),
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: context.dp(8)),
                Text(
                  'Thank you for helping us improve Cuqter! Our development team has received your feedback and will review it shortly.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: context.sp(13),
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                    height: 1.4,
                  ),
                ),
                SizedBox(height: context.dp(20)),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      padding: EdgeInsets.symmetric(vertical: context.dp(12)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.dp(24)),
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context); // Close dialog
                    },
                    child: const Text(
                      'Close',
                      style: TextStyle(fontWeight: FontWeight.bold),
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

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'Report a Problem',
          style: TextStyle(
            fontSize: context.sp(18),
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
      ),
      body: _isSubmitting
          ? _buildSubmittingState(colorScheme)
          : SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: context.dp(14),
                vertical: context.dp(14),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionLabel('SELECT CATEGORY'),
                        SizedBox(height: context.dp(8)),
                        _buildDropdownField(colorScheme),
                        SizedBox(height: context.dp(16)),
                        _buildSectionLabel('YOUR EMAIL'),
                        SizedBox(height: context.dp(8)),
                        _buildEmailField(colorScheme),
                        SizedBox(height: context.dp(16)),
                        _buildSectionLabel('PROBLEM DETAILS & FEEDBACK'),
                        SizedBox(height: context.dp(8)),
                        _buildDetailsField(colorScheme),
                        SizedBox(height: context.dp(22)),
                        _buildSubmitButton(colorScheme),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildSectionLabel(String label) {
    final colorScheme = Theme.of(context).colorScheme;
    return Text(
      label,
      style: TextStyle(
        fontSize: context.sp(11),
        fontWeight: FontWeight.w900,
        letterSpacing: 1.1,
        color: colorScheme.onSurface.withValues(alpha: 0.45),
      ),
    );
  }

  Widget _buildDropdownField(ColorScheme colorScheme) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: context.dp(14)),
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.06),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _selectedReportCategory,
          icon: Icon(
            Icons.arrow_drop_down,
            color: colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          decoration: const InputDecoration(border: InputBorder.none),
          items: _reportCategories.map((String value) {
            return DropdownMenuItem<String>(
              value: value,
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: context.sp(14),
                ),
              ),
            );
          }).toList(),
          onChanged: (newValue) {
            setState(() {
              _selectedReportCategory = newValue!;
            });
          },
        ),
      ),
    );
  }

  Widget _buildEmailField(ColorScheme colorScheme) {
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      style: TextStyle(fontSize: context.sp(14)),
      decoration: InputDecoration(
        hintText: 'Enter your email address',
        hintStyle: TextStyle(
          fontSize: context.sp(13),
          color: colorScheme.onSurface.withValues(alpha: 0.4),
        ),
        filled: true,
        fillColor: colorScheme.onSurface.withValues(alpha: 0.04),
        contentPadding: EdgeInsets.symmetric(
          horizontal: context.dp(14),
          vertical: context.dp(12),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(context.dp(16)),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(context.dp(16)),
          borderSide: BorderSide(
            color: colorScheme.onSurface.withValues(alpha: 0.06),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(context.dp(16)),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please provide your email address';
        }
        if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
          return 'Please provide a valid email address';
        }
        return null;
      },
    );
  }

  Widget _buildDetailsField(ColorScheme colorScheme) {
    return TextFormField(
      controller: _descController,
      keyboardType: TextInputType.multiline,
      maxLines: 7,
      minLines: 4,
      style: TextStyle(fontSize: context.sp(14)),
      decoration: InputDecoration(
        hintText:
            'Explain the issue in detail (e.g. how it happened, steps to reproduce, or feedback on what to change)...',
        hintStyle: TextStyle(
          fontSize: context.sp(13),
          color: colorScheme.onSurface.withValues(alpha: 0.4),
        ),
        filled: true,
        fillColor: colorScheme.onSurface.withValues(alpha: 0.04),
        contentPadding: EdgeInsets.all(context.dp(14)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(context.dp(16)),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(context.dp(16)),
          borderSide: BorderSide(
            color: colorScheme.onSurface.withValues(alpha: 0.06),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(context.dp(16)),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please explain the issue or provide feedback';
        }
        if (value.trim().length < 10) {
          return 'Please describe the problem with more details (minimum 10 characters)';
        }
        return null;
      },
    );
  }

  Widget _buildSubmitButton(ColorScheme colorScheme) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          padding: EdgeInsets.symmetric(vertical: context.dp(14)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.dp(24)),
          ),
          elevation: 2,
        ),
        onPressed: _submitReport,
        child: Text(
          'Submit Report',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: context.sp(14),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmittingState(ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.dp(24)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            SizedBox(height: context.dp(18)),
            Text(
              'Sending Report...',
              style: TextStyle(
                fontSize: context.sp(17),
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: context.dp(6)),
            Text(
              'Uploading report details securely to our support queue',
              style: TextStyle(
                color: colorScheme.onSurface.withValues(alpha: 0.5),
                fontSize: context.sp(13),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
