import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/core/app_colors.dart';
import 'connection_change_text.dart' show slowInternetText;
import 'employee_field_limits.dart';
import 'invite_flow.dart';

export 'invite_flow.dart' show InviteOutcome, InviteKind;

/// Upper bound for the Save spinner. The invite flow keeps its own server
/// timeouts (shop lookup 8 s, then the 25 s invite budget in
/// FirebaseService), which normally answer first with their own message;
/// this only guarantees the spinner ends if no answer ever arrives. It is
/// longer than those so a slow but still running check is not cut short.
const Duration kInviteSubmitTimeout = Duration(seconds: 45);

class AddEmployeePage extends StatefulWidget {
  final bool isAmharic;

  /// Sends the invitation. The page waits on it (loading on Save), shows a
  /// failure in place so the owner can fix and retry, and closes with the
  /// [InviteOutcome] only when it was sent (or was already waiting).
  /// The map holds `name`, `phone` and, only when typed, `role`.
  final Future<InviteOutcome> Function(Map<String, dynamic> employeeData)
  onSubmit;

  const AddEmployeePage({
    super.key,
    required this.isAmharic,
    required this.onSubmit,
  });

  @override
  State<AddEmployeePage> createState() => _AddEmployeePageState();
}

class _AddEmployeePageState extends State<AddEmployeePage> {
  // Controllers
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _roleController;
  final FocusNode _roleFocus = FocusNode();

  // Validation state
  bool _nameError = false;
  bool _phoneError = false;

  // Sending state: Save shows a spinner, the form is locked, and a refusal
  // is shown at the top of the form (Save sits in the AppBar).
  bool _submitting = false;
  String? _submitError;
  final ScrollController _scroll = ScrollController();

  bool get isAmharic => widget.isAmharic;

  bool get _nameTooLong => !employeeLabelFits(
    _nameController.text.trim(),
    kEmployeeNameMaxLength,
  );
  bool get _roleTooLong => !employeeLabelFits(
    _roleController.text.trim(),
    kEmployeeRoleMaxLength,
  );

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _phoneController = TextEditingController();
    _roleController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _roleController.dispose();
    _roleFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ─── Phone validation ─────────────────────────────────────────────────────────
  // Same check as the dashboard (owner 2026-11-07): 09…, 9… and +2519…
  // are one number; anything else is refused before sending.
  (bool, String?) _validatePhone(String input) {
    final phone = normalizeInvitePhone(input);
    return phone == null ? (false, null) : (true, phone);
  }

  // ─── Save ─────────────────────────────────────────────────────────────────────
  Future<void> _onSave() async {
    if (_submitting) return;
    bool hasError = false;

    // Name
    if (_nameController.text.trim().isEmpty) {
      setState(() => _nameError = true);
      hasError = true;
    } else {
      setState(() => _nameError = false);
    }

    // Over the limit: shown on the field, nothing is sent or cut.
    if (_nameTooLong || _roleTooLong) {
      setState(() {});
      hasError = true;
    }

    // Phone — ግዴታ
    final (phoneValid, storedPhone) = _validatePhone(_phoneController.text);
    if (!phoneValid) {
      setState(() => _phoneError = true);
      hasError = true;
      final bool isEmpty = _phoneController.text.trim().isEmpty;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isEmpty
                  ? (isAmharic ? 'ስልክ ቁጥር ያስፈልጋል' : 'Phone number is required')
                  : (isAmharic
                        ? 'ትክክለኛ ስልክ ቁጥር ያስገቡ'
                        : 'Please enter a valid phone number'),
              style: const TextStyle(color: AppColors.white),
            ),
            duration: const Duration(seconds: 2),
            backgroundColor: AppColors.black,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
    } else {
      setState(() => _phoneError = false);
    }


    if (hasError) return;

    final role = _roleController.text.trim();
    final data = <String, dynamic>{
      'name': _nameController.text.trim(),
      'phone': storedPhone,
      if (role.isNotEmpty) 'role': role,
    };

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    InviteOutcome outcome;
    try {
      outcome = await widget.onSubmit(data).timeout(kInviteSubmitTimeout);
    } on TimeoutException {
      // No answer in time: stop the spinner and ask to check the internet.
      // A send still running is not repeated (one invitation at a time) and
      // a retry is safe (an invitation that landed is found again).
      debugPrint('[AddEmployeePage] submit timed out');
      if (!mounted) return;
      setState(() => _submitting = false);
      if (ModalRoute.of(context)?.isCurrent != true) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              slowInternetText(isAmharic),
              style: const TextStyle(color: AppColors.white),
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      return;
    } catch (e) {
      debugPrint('[AddEmployeePage] submit failed: ${e.runtimeType}');
      outcome = InviteOutcome.failed(
        isAmharic
            ? 'ስህተት ተፈጥሯል፣ እባክዎ እንደገና ይሞክሩ'
            : 'An error occurred, please try again',
      );
    }
    // Back pressed while sending: the employees page reports the result.
    // While Back animates the page is still mounted but no longer current;
    // popping then would close the employees page instead.
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (outcome.sent) {
      Navigator.of(context).pop(outcome);
      return;
    }
    setState(() {
      _submitting = false;
      _submitError = outcome.message;
      if (outcome.aboutPhone) _phoneError = true;
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _buildSubmitError() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, size: 18, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _submitError!,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                color: AppColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Field decoration ─────────────────────────────────────────────────────────
  InputDecoration _fieldDeco({
    required String label,
    Widget? suffix,
    bool hasError = false,
    String? errorText,
    String? counterText,
  }) {
    return InputDecoration(
      labelText: label,
      errorText: errorText,
      errorMaxLines: 2,
      counterText: counterText,
      labelStyle: TextStyle(
        fontSize: 12.5,
        color: hasError ? AppColors.error : AppColors.greyDark,
      ),
      filled: true,
      fillColor: AppColors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      suffixIcon: suffix,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: hasError ? AppColors.error : AppColors.greyLight,
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: hasError ? AppColors.error : AppColors.blue,
          width: 1.8,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.error, width: 1.8),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.error, width: 1.8),
      ),
    );
  }

  // ─── Registration form card ───────────────────────────────────────────────────
  Widget _buildForm() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Full name (required)
          // Over the limit is an error, never a silent cut (same length rule
          // as the service: employeeLabelLength).
          TextField(
            key: const ValueKey('employee-add-name'),
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
            onChanged: (_) => setState(() => _nameError = false),
            decoration: _fieldDeco(
              label: isAmharic ? 'የሰራተኛው ሙሉ ስም' : 'Full Name',
              hasError: _nameError || _nameTooLong,
              errorText: _nameTooLong
                  ? (isAmharic
                        ? 'ስሙ ከ$kEmployeeNameMaxLength ፊደል መብለጥ የለበትም'
                        : 'Name must be $kEmployeeNameMaxLength characters or fewer')
                  : null,
              counterText: employeeLabelCounterText(
                _nameController.text.trim(),
                kEmployeeNameMaxLength,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Role (optional)
          TextField(
            key: const ValueKey('employee-add-role'),
            controller: _roleController,
            focusNode: _roleFocus,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
            onChanged: (_) => setState(() {}),
            decoration: _fieldDeco(
              label: isAmharic ? 'የስራ ድርሻ (አማራጭ)' : 'Role (optional)',
              hasError: _roleTooLong,
              errorText: _roleTooLong
                  ? (isAmharic
                        ? 'ድርሻው ከ$kEmployeeRoleMaxLength ፊደል መብለጥ የለበትም'
                        : 'Role must be $kEmployeeRoleMaxLength characters or fewer')
                  : null,
              counterText: employeeLabelCounterText(
                _roleController.text.trim(),
                kEmployeeRoleMaxLength,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Phone (required)
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+]')),
              LengthLimitingTextInputFormatter(13),
            ],
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
            onChanged: (_) {
              if (_phoneError || _submitError != null) {
                setState(() {
                  _phoneError = false;
                  _submitError = null;
                });
              }
            },
            decoration: _fieldDeco(
              label: isAmharic ? 'ስልክ ቁጥር' : 'Phone',
              hasError: _phoneError,
              suffix: _phoneError
                  ? const Icon(
                      Icons.error_outline,
                      color: AppColors.error,
                      size: 18,
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.greyBackground,
      appBar: AppBar(
        backgroundColor: AppColors.blue,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.white),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context), // discard
        ),
        title: Text(
          isAmharic ? 'አዲስ ሰራተኛ' : 'Add Employee',
          style: const TextStyle(
            color: AppColors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _submitting ? null : _onSave,
              style: TextButton.styleFrom(
                backgroundColor: AppColors.white.withValues(alpha: 0.18),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  : Text(
                      isAmharic ? 'አስቀምጥ' : 'Save',
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () => _roleFocus.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: AbsorbPointer(
          absorbing: _submitting,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_submitError != null) _buildSubmitError(),
                // Form card
                _buildForm(),
                const SizedBox(height: 18),

                // Pending info text — always visible
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.pending.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.pending.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: AppColors.pending,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isAmharic
                              ? 'ሰራተኛው PayBirr ከፍቶ ጥያቄውን እስኪቀበል ግንኙነቱ በመጠባበቅ ላይ ይሆናል።'
                              : 'The connection will be pending until the employee accepts via PayBirr.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.pending,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
