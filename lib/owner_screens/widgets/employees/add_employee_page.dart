import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/core/app_colors.dart';
import 'invite_flow.dart';

export 'invite_flow.dart' show InviteOutcome, InviteKind;

// ─── Locked banks map (English key → Amharic display) ─────────────────────────
const Map<String, String> _lockedBanksAmharic = {
  'Awash Bank': 'አዋሽ ባንክ',
  'Abyssinia Bank': 'አቢሲኒያ ባንክ',
};

class AddEmployeePage extends StatefulWidget {
  final bool isAmharic;
  final List<String> ownerEnabledBanks;

  /// Sends the invitation. The page waits on it (loading on Save), shows a
  /// failure in place so the owner can fix and retry, and closes with the
  /// [InviteOutcome] only when it was sent (or was already waiting).
  final Future<InviteOutcome> Function(Map<String, dynamic> employeeData)
  onSubmit;

  const AddEmployeePage({
    super.key,
    required this.isAmharic,
    required this.ownerEnabledBanks,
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
  bool _bankError = false; // ቢያንስ አንድ ባንክ ግዴታ

  // Sending state: Save shows a spinner, the form is locked, and a refusal
  // is shown at the top of the form (Save sits in the AppBar).
  bool _submitting = false;
  String? _submitError;
  final ScrollController _scroll = ScrollController();

  // Work hours
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  // Bank state
  late Set<String> _allowedBanks;

  bool get isAmharic => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _phoneController = TextEditingController();
    _roleController = TextEditingController();
    _allowedBanks = {};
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

    // Banks — ቢያንስ አንድ ቲክ ግዴታ
    if (_allowedBanks.isEmpty) {
      setState(() => _bankError = true);
      hasError = true;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              isAmharic ? 'ቢያንስ አንድ ባንክ ይምረጡ' : 'Please select at least one bank',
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
      setState(() => _bankError = false);
    }

    if (hasError) return;

    final data = <String, dynamic>{
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'name': _nameController.text.trim(),
      'phone': storedPhone,
      'role': _roleController.text.trim().isEmpty
          ? null
          : _roleController.text.trim(),
      'allowedBanks': _allowedBanks.toList(),
      'isPending': true,
      'isOnline': false,
      'isPaused': false,
      'permissionType': 'manual',
      'threshold': null,
      'todayMessageCount': 0,
    };
    if (_startTime != null) {
      data['workStartHour'] = _startTime!.hour;
      data['workStartMinute'] = _startTime!.minute;
    }
    if (_endTime != null) {
      data['workEndHour'] = _endTime!.hour;
      data['workEndMinute'] = _endTime!.minute;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    InviteOutcome outcome;
    try {
      outcome = await widget.onSubmit(data);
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

  // ─── Bank helpers ─────────────────────────────────────────────────────────────
  void _toggleBank(String bank, bool value) {
    setState(() {
      if (value) {
        _allowedBanks.add(bank);
        _bankError = false; // bank ሲቲክ ቀይ border ይጠፋ
      } else {
        _allowedBanks.remove(bank);
      }
    });
  }

  void _showLockedBankInfo() {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            isAmharic ? 'Premium ላይ ይገኛል' : 'Available on Premium',
            style: const TextStyle(color: AppColors.white),
          ),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  // ─── Time picker ─────────────────────────────────────────────────────────────
  Future<void> _pickTime(bool isStart) async {
    final initial = isStart
        ? (_startTime ?? const TimeOfDay(hour: 8, minute: 0))
        : (_endTime ?? const TimeOfDay(hour: 17, minute: 0));

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppColors.blue,
            onPrimary: AppColors.white,
            surface: AppColors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  String _formatTime(TimeOfDay? t) {
    if (t == null) return '--:--';
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  // ─── Field decoration ─────────────────────────────────────────────────────────
  InputDecoration _fieldDeco({
    required String label,
    Widget? suffix,
    bool hasError = false,
  }) {
    return InputDecoration(
      labelText: label,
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

  // ─── Time picker button ───────────────────────────────────────────────────────
  Widget _timeBtn({required bool isStart, required String label}) {
    final t = isStart ? _startTime : _endTime;
    final hasValue = t != null;
    return Expanded(
      child: GestureDetector(
        onTap: () => _pickTime(isStart),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.greyLight, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(
                Icons.access_time_rounded,
                size: 18,
                color: hasValue ? AppColors.blue : AppColors.greyMedium,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.greyMedium,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      _formatTime(t),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: hasValue
                            ? AppColors.black
                            : AppColors.greyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Section label ────────────────────────────────────────────────────────────
  Widget _sectionLabel(String text, {IconData? icon}) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: AppColors.blue),
          const SizedBox(width: 6),
        ],
        Text(
          text,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
            color: AppColors.black,
          ),
        ),
      ],
    ),
  );

  // ─── Bank row ─────────────────────────────────────────────────────────────────
  Widget _bankRow(String bankKey, bool checked, {bool locked = false}) {
    final displayName = (isAmharic && locked)
        ? (_lockedBanksAmharic[bankKey] ?? bankKey)
        : bankKey;

    // ቀይ border — ቢያንስ አንድ ባንክ ካልተመረጠ + ባዶ ዝርዝር ሲሆን
    final bool showBankError = _bankError && !locked && !checked;
    final Color borderColor = showBankError
        ? AppColors.error.withValues(alpha: 0.5)
        : AppColors.greyLight;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: locked ? AppColors.greyBackground : AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              displayName,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: locked ? AppColors.greyMedium : AppColors.black,
              ),
            ),
          ),
          if (locked)
            GestureDetector(
              onTap: _showLockedBankInfo,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock, size: 14, color: AppColors.blue),
                  const SizedBox(width: 4),
                  Text(
                    isAmharic ? 'ፕሪሚየም' : 'Premium',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.blue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            )
          else
            Checkbox(
              value: checked,
              activeColor: AppColors.blue,
              onChanged: (v) => _toggleBank(bankKey, v ?? false),
            ),
        ],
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
          // Row 1 — Full name
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
            onChanged: (_) {
              if (_nameError) setState(() => _nameError = false);
            },
            decoration: _fieldDeco(
              label: isAmharic ? 'የሰራተኛው ሙሉ ስም' : 'Full Name',
              hasError: _nameError,
            ),
          ),
          const SizedBox(height: 12),

          // Row 2 — Role + Phone
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _roleController,
                  focusNode: _roleFocus,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.black,
                  ),
                  decoration: _fieldDeco(
                    label: isAmharic ? 'የስራ ድርሻ (አማራጭ)' : 'Role (optional)',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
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
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Row 3 — Work hours
          Text(
            isAmharic ? 'የስራ ሰዓት' : 'Work Hours',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.greyDark,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _timeBtn(isStart: true, label: isAmharic ? 'የመግቢያ ሰዓት' : 'Start'),
              const SizedBox(width: 10),
              Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: AppColors.greyMedium,
              ),
              const SizedBox(width: 10),
              _timeBtn(isStart: false, label: isAmharic ? 'የመውጫ ሰዓት' : 'End'),
            ],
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

                // Banks section
                _sectionLabel(
                  isAmharic
                      ? 'የክፍያው መልዕክት የሚተላለፍባቸው ባንኮች'
                      : 'Payment Message Sources',
                  icon: Icons.account_balance_rounded,
                ),
                if (_bankError) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      isAmharic
                          ? 'ቢያንስ አንድ ባንክ ይምረጡ'
                          : 'Select at least one bank',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.error,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
                ...widget.ownerEnabledBanks.map(
                  (bank) => _bankRow(bank, _allowedBanks.contains(bank)),
                ),
                ..._lockedBanksAmharic.keys.map(
                  (k) => _bankRow(k, false, locked: true),
                ),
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
