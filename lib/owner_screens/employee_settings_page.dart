import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'widgets/employees/employee_list_card.dart';
import 'widgets/employees/employee_settings_extras.dart';

class EmployeeSettingsPage extends StatefulWidget {
  final bool isAmharic;
  final Map<String, dynamic> employee;
  final List<Map<String, dynamic>> allEmployees;
  final List<String> ownerEnabledBanks;
  final bool isPremiumUser;
  final VoidCallback? onGoToMessages;
  final VoidCallback onUpdated;
  final VoidCallback onRemoved;

  const EmployeeSettingsPage({
    super.key,
    required this.isAmharic,
    required this.employee,
    required this.allEmployees,
    required this.ownerEnabledBanks,
    required this.isPremiumUser,
    required this.onUpdated,
    required this.onRemoved,
    this.onGoToMessages,
  });

  @override
  State<EmployeeSettingsPage> createState() => _EmployeeSettingsPageState();
}

class _EmployeeSettingsPageState extends State<EmployeeSettingsPage> {
  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);

  // locked banks: key=English name (stored), amharic display name
  static const Map<String, String> _lockedBanksAmharic = {
    'Dashen Bank': 'ዳሽን ባንክ',
    'Awash Bank': 'አዋሽ ባንክ',
    'Abyssinia Bank': 'አቢሲኒያ ባንክ',
  };

  // (role suggestions kept as reference for future use)

  // Form controllers
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _roleController;

  // Focus nodes
  final FocusNode _roleFocus = FocusNode();

  // UI state
  bool _phoneError = false;
  bool _nameError = false;

  // Work hours
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  // Bank state
  late Set<String> _allowedBanks;

  bool get isAmharic => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    _allowedBanks = Set<String>.from(widget.employee['allowedBanks'] ?? []);

    _nameController = TextEditingController(
      text: widget.employee['name'] ?? '',
    );

    // Pre-fill phone: stored 9-digit → display as 09xxxxxxxx
    final rawPhone = widget.employee['phone']?.toString() ?? '';
    _phoneController = TextEditingController(
      text: rawPhone.length == 9 ? '0$rawPhone' : rawPhone,
    );

    _roleController = TextEditingController(
      text: widget.employee['role'] ?? '',
    );

    // Pre-fill work hours
    final startH = widget.employee['workStartHour'];
    final startM = widget.employee['workStartMinute'];
    final endH = widget.employee['workEndHour'];
    final endM = widget.employee['workEndMinute'];
    if (startH != null && startM != null) {
      _startTime = TimeOfDay(hour: startH, minute: startM);
    }
    if (endH != null && endM != null) {
      _endTime = TimeOfDay(hour: endH, minute: endM);
    }

    // no listener needed — unfocus handled by GestureDetector
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _roleController.dispose();
    _roleFocus.dispose();
    super.dispose();
  }

  // ─── Phone Validation ─────────────────────────────────────────────────────────
  (bool, String?) _validatePhone(String input) {
    final digits = input.trim();
    if (digits.isEmpty) return (true, null);
    if (digits.startsWith('09') || digits.startsWith('07')) {
      if (digits.length == 10) return (true, digits.substring(1));
      return (false, null);
    } else if (digits.startsWith('9') || digits.startsWith('7')) {
      if (digits.length == 9) return (true, digits);
      return (false, null);
    }
    return (false, null);
  }

  // ─── Save ─────────────────────────────────────────────────────────────────────
  void _onSave() {
    bool hasError = false;

    if (_nameController.text.trim().isEmpty) {
      setState(() => _nameError = true);
      hasError = true;
    } else {
      setState(() => _nameError = false);
    }

    final (phoneValid, storedPhone) = _validatePhone(_phoneController.text);
    if (!phoneValid) {
      setState(() => _phoneError = true);
      hasError = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAmharic
                ? 'ትክክለኛ ስልክ ቁጥር ያስገቡ'
                : 'Please enter a valid phone number',
          ),
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFFDC2626),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
    } else {
      setState(() => _phoneError = false);
    }

    if (hasError) return;

    widget.employee['name'] = _nameController.text.trim();
    widget.employee['phone'] = storedPhone;
    widget.employee['role'] = _roleController.text.trim().isEmpty
        ? null
        : _roleController.text.trim();
    widget.employee['allowedBanks'] = _allowedBanks.toList();
    if (_startTime != null) {
      widget.employee['workStartHour'] = _startTime!.hour;
      widget.employee['workStartMinute'] = _startTime!.minute;
    }
    if (_endTime != null) {
      widget.employee['workEndHour'] = _endTime!.hour;
      widget.employee['workEndMinute'] = _endTime!.minute;
    }

    widget.onUpdated();
    Navigator.pop(context);
  }

  // ─── Bank helpers ─────────────────────────────────────────────────────────────
  void _toggleBank(String bank, bool value) {
    setState(() {
      if (value) {
        _allowedBanks.add(bank);
      } else {
        _allowedBanks.remove(bank);
      }
    });
  }

  void _showLockedBankInfo() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isAmharic ? 'Premium ላይ ይገኛል' : 'Available on Premium'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _onTogglePause(bool value) {
    setState(() => widget.employee['isPaused'] = value);
    widget.onUpdated();
  }

  void _onRemovePressed() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isAmharic ? 'ሰራተኛውን ማስወገድ ይፈልጋሉ?' : 'Remove this employee?',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          isAmharic
              ? 'ይህ ግንኙነት ይቋረጣል፣ ወደፊት መልሰው ማገናኘት ይችላሉ።'
              : 'This connection will be removed. You can reconnect later.',
          style: const TextStyle(fontSize: 13.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isAmharic ? 'አይ' : 'Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              widget.onRemoved();
              Navigator.pop(context);
            },
            child: Text(
              isAmharic ? 'አስወግድ' : 'Remove',
              style: const TextStyle(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── UI Helpers ───────────────────────────────────────────────────────────────

  InputDecoration _fieldDecoration({
    required String label,
    Widget? suffixIcon,
    bool hasError = false,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        fontSize: 12.5,
        color: hasError ? const Color(0xFFDC2626) : Colors.grey.shade600,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      suffixIcon: suffixIcon,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: hasError ? const Color(0xFFDC2626) : const Color(0xFFE5E7EB),
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: hasError ? const Color(0xFFDC2626) : primaryColor,
          width: 1.8,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.8),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.8),
      ),
    );
  }

  Widget _sectionLabel(String text, {IconData? icon}) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: primaryColor),
          const SizedBox(width: 6),
        ],
        Text(
          text,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFF111827),
          ),
        ),
      ],
    ),
  );

  Widget _bankCheckboxRow(String bankKey, bool checked, {bool locked = false}) {
    // Display name: if amharic and locked, show amharic name; else use key as-is
    final displayName = (isAmharic && locked)
        ? (_lockedBanksAmharic[bankKey] ?? bankKey)
        : bankKey;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: locked ? const Color(0xFFF9FAFB) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              displayName,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: locked ? Colors.grey.shade400 : Colors.black87,
              ),
            ),
          ),
          if (locked)
            GestureDetector(
              onTap: _showLockedBankInfo,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock, size: 14, color: primaryColor),
                  const SizedBox(width: 4),
                  Text(
                    isAmharic ? 'ፕሪሚየም' : 'Premium',
                    style: const TextStyle(
                      fontSize: 11,
                      color: primaryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            )
          else
            Checkbox(
              value: checked,
              activeColor: primaryColor,
              onChanged: (v) => _toggleBank(bankKey, v ?? false),
            ),
        ],
      ),
    );
  }

  // ─── Time Picker ─────────────────────────────────────────────────────────────
  Future<void> _pickTime(bool isStart) async {
    final initial = isStart
        ? (_startTime ?? const TimeOfDay(hour: 8, minute: 0))
        : (_endTime ?? const TimeOfDay(hour: 17, minute: 0));

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: primaryColor,
            onPrimary: Colors.white,
            surface: Colors.white,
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

  Widget _timePickerButton({required bool isStart, required String label}) {
    final t = isStart ? _startTime : _endTime;
    final hasValue = t != null;

    return Expanded(
      child: GestureDetector(
        onTap: () => _pickTime(isStart),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5E7EB), width: 1.2),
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
                color: hasValue ? primaryColor : Colors.grey.shade400,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.grey.shade500,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      _formatTime(t),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: hasValue
                            ? const Color(0xFF111827)
                            : Colors.grey.shade400,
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

  // ─── Role TextField (free text only) ────────────────────────────────────────
  Widget _buildRoleField() {
    return TextField(
      controller: _roleController,
      focusNode: _roleFocus,
      textCapitalization: TextCapitalization.sentences,
      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      decoration: _fieldDecoration(
        label: isAmharic ? 'የስራ ድርሻ (አማራጭ)' : 'Role (optional)',
      ),
    );
  }

  // ─── Registration Form ────────────────────────────────────────────────────────
  Widget _buildRegistrationForm() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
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
          // Row 1 — Full Name
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            onChanged: (_) {
              if (_nameError) setState(() => _nameError = false);
            },
            decoration: _fieldDecoration(
              label: isAmharic ? 'የሰራተኛው ሙሉ ስም' : 'Full Name',
              hasError: _nameError,
            ),
          ),
          const SizedBox(height: 12),

          // Row 2 — Role (left) + Phone (right)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _buildRoleField()),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  onChanged: (_) {
                    if (_phoneError) setState(() => _phoneError = false);
                  },
                  decoration: _fieldDecoration(
                    label: isAmharic ? 'ስልክ ቁጥር' : 'Phone',
                    hasError: _phoneError,
                    suffixIcon: _phoneError
                        ? const Icon(
                            Icons.error_outline,
                            color: Color(0xFFDC2626),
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
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _timePickerButton(
                isStart: true,
                label: isAmharic ? 'የመግቢያ ሰዓት' : 'Start',
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: Colors.grey.shade400,
              ),
              const SizedBox(width: 10),
              _timePickerButton(
                isStart: false,
                label: isAmharic ? 'የመውጫ ሰዓት' : 'End',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final connection = employeeConnectionStatus(widget.employee, isAmharic);
    final String name =
        widget.employee['name'] ?? (isAmharic ? 'ስም በመጠበቅ ላይ' : 'Name pending');
    final int todayCount = widget.employee['todayMessageCount'] ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        backgroundColor: primaryColor,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: switch (connection.kind) {
                      EmployeeConnectionKind.accepted => successColor,
                      EmployeeConnectionKind.pending => const Color(0xFFF59E0B),
                      EmployeeConnectionKind.unknown => Colors.grey.shade300,
                    },
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    connection.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _onSave,
            child: Text(
              isAmharic ? 'አስቀምጥ' : 'Save',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () => _roleFocus.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildRegistrationForm(),
              const SizedBox(height: 18),

              _sectionLabel(
                isAmharic
                    ? 'የክፍያው መልዕክት የሚተላለፍባቸው ባንኮች'
                    : 'Payment Message Sources',
                icon: Icons.account_balance_rounded,
              ),
              ...widget.ownerEnabledBanks.map(
                (bank) => _bankCheckboxRow(bank, _allowedBanks.contains(bank)),
              ),
              ..._lockedBanksAmharic.keys.map(
                (bankKey) => _bankCheckboxRow(
                  bankKey,
                  _allowedBanks.contains(bankKey),
                  locked: !widget.isPremiumUser,
                ),
              ),
              const SizedBox(height: 18),

              _sectionLabel(
                isAmharic ? 'የሰራተኛው እንቅስቃሴ' : 'Employee Activity',
                icon: Icons.bar_chart_rounded,
              ),
              EmployeeActivityCard(
                isAmharic: isAmharic,
                todayCount: todayCount,
                onViewDetails: () {
                  Navigator.pop(context);
                  widget.onGoToMessages?.call();
                },
              ),
              const SizedBox(height: 18),

              PauseEmployeeSwitch(
                isAmharic: isAmharic,
                isPaused: widget.employee['isPaused'] == true,
                onChanged: _onTogglePause,
              ),
              const SizedBox(height: 18),

              DangerZoneCard(isAmharic: isAmharic, onRemove: _onRemovePressed),
            ],
          ),
        ),
      ),
    );
  }
}
