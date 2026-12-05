import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/app_session.dart';
import 'widgets/employees/connection_change_text.dart';
import 'widgets/employees/employee_field_limits.dart';
import 'widgets/employees/employee_list_card.dart';

/// Edit page for an accepted employee: the owner's name and role labels,
/// plus the invitation phone number (read-only). Pause and remove live in
/// the ⋮ menu of the employee card.
class EmployeeSettingsPage extends StatefulWidget {
  final bool isAmharic;
  final Map<String, dynamic> employee;
  final VoidCallback? onUpdated;

  /// Tests only (widget tests have no Firebase): replaces the server save.
  /// Null uses the server transaction.
  @visibleForTesting
  final Future<void> Function(EmployeeLabelChanges changes)? saveOverride;

  const EmployeeSettingsPage({
    super.key,
    required this.isAmharic,
    required this.employee,
    this.onUpdated,
    this.saveOverride,
  });

  @override
  State<EmployeeSettingsPage> createState() => _EmployeeSettingsPageState();
}

class _EmployeeSettingsPageState extends State<EmployeeSettingsPage> {
  static const Color primaryColor = Color(0xFF0052CC);
  static const Color successColor = Color(0xFF16A34A);

  // Form controllers
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _roleController;

  // Focus nodes
  final FocusNode _roleFocus = FocusNode();

  // UI state
  bool _saving = false;
  bool _nameError = false;

  /// Bumped per Save and on its timeout: only the current try may report.
  int _saveAttempt = 0;

  bool get isAmharic => widget.isAmharic;

  // The stored values, exactly: an older value over the limit is shown whole
  // and is only checked if the owner changes it.
  String get _initialName => (widget.employee['name'] as String? ?? '').trim();

  String get _initialRole => (widget.employee['role'] as String? ?? '').trim();

  EmployeeLabelChanges get _changes => EmployeeLabelChanges.compare(
    storedName: _initialName,
    storedRole: _initialRole,
    newName: _nameController.text,
    newRole: _roleController.text,
  );

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _initialName);

    // The verified invitation phone is display-only.
    final rawPhone = widget.employee['phone']?.toString() ?? '';
    _phoneController = TextEditingController(
      text: rawPhone.length == 9 ? '0$rawPhone' : rawPhone,
    );

    _roleController = TextEditingController(text: _initialRole);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _roleController.dispose();
    _roleFocus.dispose();
    super.dispose();
  }

  Future<void> _onSave() async {
    if (_saving) return;
    final changes = _changes;
    setState(() => _nameError = changes.nameEmpty);
    if (changes.nameEmpty) return;
    // A changed field over its limit is shown on the field; nothing is cut.
    if (!changes.isValid) return;

    // Nothing changed: nothing to write, nothing to report as saved.
    if (!changes.hasChanges) {
      Navigator.of(context).pop();
      return;
    }

    // Spinner on Save, Save and Back disabled until the server answered —
    // at most kEmployeeActionTimeout, so a lost answer never spins forever.
    final attempt = ++_saveAttempt;
    setState(() => _saving = true);
    var timedOut = false;
    try {
      await (widget.saveOverride ?? _saveOnServer)(changes)
          .timeout(kEmployeeActionTimeout);
    } on TimeoutException {
      debugPrint('[EmployeeSettings] save timed out');
      timedOut = true;
      // A late answer of this try must not close the page or show a message;
      // the write may still land (a retry writes the same labels again).
      if (attempt == _saveAttempt) _saveAttempt++;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (timedOut) _showSaveError(slowInternetText(isAmharic));
  }

  void _showSaveError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _saveOnServer(EmployeeLabelChanges changes) async {
    final attempt = _saveAttempt;
    bool current() => mounted && attempt == _saveAttempt;
    final id = widget.employee['connectionId'];
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final businessId = AppSession.businessId;
    final employeeUid = widget.employee['id'];
    final generation = AppSession.scopeGeneration;
    bool sameSession() => AppSession.role == 'owner' &&
        AppSession.scopeGeneration == generation &&
        AppSession.businessId == businessId &&
        AppSession.authUid == uid &&
        FirebaseAuth.instance.currentUser?.uid == uid;
    // Only the label(s) that changed. An emptied role is removed, never
    // stored empty.
    final updates = changes.toUpdates(clearMarker: FieldValue.delete());
    try {
      if (id is! String || id.isEmpty || uid == null || businessId.isEmpty ||
          employeeUid is! String || employeeUid.isEmpty || !sameSession()) {
        throw StateError('No active owner connection');
      }
      final db = FirebaseFirestore.instance;
      final connection = db.collection('connections').doc(id);
      // A transaction requires the server. Do not report a queued offline
      // write as saved or write to an invitation removed while editing.
      await db.runTransaction<void>((transaction) async {
        final data = (await transaction.get(connection)).data();
        if (!sameSession() || data == null || data['status'] != 'accepted' ||
            data['ownerUid'] != uid || data['ownerBusinessId'] != businessId ||
            data['employeeUid'] != employeeUid) {
          throw StateError('Employee connection changed');
        }
        transaction.update(connection, updates);
      });
      if (!current() || !sameSession() || ModalRoute.of(context)?.isCurrent != true) return;
      widget.onUpdated?.call();
      // The owner's existing connections listener refreshes the list.
      Navigator.of(context).pop();
    } on FirebaseException catch (e) {
      debugPrint('[EmployeeSettings] save failed: FirebaseException(${e.code})');
      if (!current() || !sameSession()) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
        content: Text(
          e.code == 'permission-denied'
              ? (isAmharic
                  ? 'ለውጡ አልተፈቀደም። የሱቁን ዕቅድና የFirestore ሕጎችን ያረጋግጡ።'
                  : 'Save was denied. Check the shop plan and Firestore rules.')
              // Offline / server not reached in time.
              : e.code == 'unavailable' || e.code == 'deadline-exceeded'
              ? slowInternetText(isAmharic)
              : (isAmharic
                  ? 'ለውጡ አልተቀመጠም። ኢንተርኔትና የሠራተኛውን ግንኙነት ያረጋግጡ።'
                  : 'Could not save. Check the internet and the employee connection.'),
        ),
      ));
    } catch (e) {
      debugPrint('[EmployeeSettings] save failed: ${e.runtimeType}');
      if (!current() || !sameSession()) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
        content: Text(isAmharic
            ? 'ለውጡ አልተቀመጠም። ኢንተርኔትና የሠራተኛውን ግንኙነት ያረጋግጡ።'
            : 'Could not save. Check the internet and the employee connection.'),
      ));
    }
  }

  // ─── UI Helpers ───────────────────────────────────────────────────────────────

  InputDecoration _fieldDecoration({
    required String label,
    Widget? suffixIcon,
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
          // Full name (required)
          TextField(
            key: const ValueKey('employee-edit-name'),
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            onChanged: (_) => setState(() => _nameError = false),
            decoration: _fieldDecoration(
              label: isAmharic ? 'የሰራተኛው ሙሉ ስም' : 'Full Name',
              hasError: _nameError || _changes.nameTooLong,
              errorText: _changes.nameTooLong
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
            key: const ValueKey('employee-edit-role'),
            controller: _roleController,
            focusNode: _roleFocus,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            onChanged: (_) => setState(() {}),
            decoration: _fieldDecoration(
              label: isAmharic ? 'የስራ ድርሻ (አማራጭ)' : 'Role (optional)',
              hasError: _changes.roleTooLong,
              errorText: _changes.roleTooLong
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

          // Phone: the verified invitation number, not editable.
          TextField(
            key: const ValueKey('employee-edit-phone'),
            controller: _phoneController,
            enabled: false,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
            decoration: _fieldDecoration(
              label: isAmharic ? 'ስልክ ቁጥር' : 'Phone',
              suffixIcon: Icon(
                Icons.lock_outline_rounded,
                size: 18,
                color: Colors.grey.shade500,
              ),
            ).copyWith(
              fillColor: const Color(0xFFF3F4F6),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: Color(0xFFE5E7EB),
                  width: 1.2,
                ),
              ),
              helperText: isAmharic
                  ? 'ስልክ ቁጥር መቀየር አይቻልም'
                  : 'The phone number cannot be changed',
              helperMaxLines: 2,
            ),
          ),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final connection = employeeConnectionStatus(widget.employee, isAmharic);
    final String title = _initialName.isNotEmpty
        ? _initialName
        : (isAmharic ? 'ስም በመጠበቅ ላይ' : 'Name pending');

    // Keep the page open while saving: Back waits for the server's answer,
    // so the result is shown here and Save cannot run twice.
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: primaryColor,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          leading: IconButton(
            key: const ValueKey('employee-edit-back'),
            icon: const Icon(Icons.arrow_back),
            onPressed: _saving ? null : () => Navigator.pop(context),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
              key: const ValueKey('employee-edit-save'),
              onPressed: _saving ? null : _onSave,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_saving) ...[
                    const SizedBox(
                      key: ValueKey('employee-edit-saving'),
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    _saving
                        ? (isAmharic ? 'በማስቀመጥ ላይ…' : 'Saving…')
                        : (isAmharic ? 'አስቀምጥ' : 'Save'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        body: GestureDetector(
          onTap: () => _roleFocus.unfocus(),
          behavior: HitTestBehavior.translucent,
          // The form is locked while saving, like the add-employee page.
          child: AbsorbPointer(
            absorbing: _saving,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: _buildRegistrationForm(),
            ),
          ),
        ),
      ),
    );
  }
}
