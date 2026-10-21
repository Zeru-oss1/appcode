import 'dart:async';

import 'package:flutter/material.dart';

import '../core/core/app_colors.dart';
import '../models/entitlements.dart';
import '../services/app_session.dart';
import '../services/entitlements_service.dart';
import '../services/firebase_service.dart';
import '../services/input_validator.dart';
import '../services/payment_limit_exceeded_sheet.dart';
import 'widgets/employees/employee_list_card.dart';
import 'widgets/employees/add_employee_page.dart';
import 'employee_settings_page.dart';
import 'payment_premium_page.dart';

class ManageEmployeesPage extends StatefulWidget {
  final bool isAmharic;
  final String businessName;
  final List<Map<String, dynamic>> employees; // shared from owner_main_screen
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;

  const ManageEmployeesPage({
    super.key,
    required this.isAmharic,
    required this.businessName,
    required this.employees,
    this.onGoToPremium,
    this.onGoToMessages,
  });

  @override
  State<ManageEmployeesPage> createState() => _ManageEmployeesPageState();
}

class _ManageEmployeesPageState extends State<ManageEmployeesPage> {
  // ── EntitlementsService (PREMIUM_SPEC §1, §3, §9 P7/P8) ───
  // Never hardcode 1 / 2 / 4 in widgets: read maxEmployees from Entitlements.
  // Free = 1 employee (D9), Premium = 2 employees (D10), Grandfather on downgrade (D25).
  final _entitlementsService = EntitlementsService();
  StreamSubscription<Entitlements>? _entitlementsSub;
  Entitlements _entitlements = Entitlements.free;
  bool _isPremiumUser = false;

  final List<String> _ownerEnabledBanks = ['ቴሌብር', 'CBE'];

  List<Map<String, dynamic>> get _employees => widget.employees;
  int get _employeeLimit => _entitlements.maxEmployees;
  bool get isAmharic => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    if (AppSession.businessId.isNotEmpty) {
      _entitlementsService.init(AppSession.businessId);
    }
    _entitlements = _entitlementsService.current;
    _isPremiumUser = _entitlements.isPremium;
    _entitlementsSub = _entitlementsService.stream.listen((ent) {
      if (mounted) {
        setState(() {
          _entitlements = ent;
          _isPremiumUser = ent.isPremium;
        });
      }
    });
  }

  @override
  void dispose() {
    _entitlementsSub?.cancel();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    await Future.delayed(const Duration(seconds: 1));
    setState(() {});
  }

  // ── Add employee ─────────────────────────────────────────────────────────────
  void _onAddEmployeePressed() {
    // Premium stays blocked at capacity; Free can open the employee upgrade sheet.
    if (_employees.length >= _employeeLimit) {
      if (_isPremiumUser) return;
      showPaymentLimitExceededSheet(
        context: context,
        isAmharic: isAmharic,
        usedCount: _employees.length,
        limitCount: _employeeLimit,
        isPremium: _isPremiumUser,
        isEmployeeLimit: true,
        onSeePlans: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PaymentPremiumPage(
              isAmharic: isAmharic,
              onFinished: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        isHardBlock: true,
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddEmployeePage(
          isAmharic: isAmharic,
          ownerEnabledBanks: _ownerEnabledBanks,
          // O63: the invitation must be written to Firestore. The row appears
          // through the owner's connections listener, not by a local add.
          onSave: (data) => unawaited(_sendInvitation(data)),
        ),
      ),
    );
  }

  void _cancelOrRemoveEmployee(Map<String, dynamic> employee) {
    final bool isPending = employee['isPending'] == true;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isPending
              ? (isAmharic ? 'ጥያቄውን መሰረዝ ይፈልጋሉ?' : 'Cancel this request?')
              : (isAmharic ? 'ሰራተኛውን ማስወገድ ይፈልጋሉ?' : 'Remove this employee?'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Text(
          isAmharic
              ? 'ይህ ግንኙነት ይቋረጣል፣ ወደፊት መልሰው ማገናኘት ይችላሉ።'
              : 'This connection will be removed. You can reconnect later.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.5,
            color: AppColors.greyDark,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              isAmharic ? 'አይ' : 'Cancel',
              style: const TextStyle(color: AppColors.greyDark),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _removeOnServer(employee);
            },
            child: Text(
              isAmharic ? 'አስወግድ' : 'Remove',
              style: const TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showInviteSnack(String message, {Color color = AppColors.error}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: color,
        content: Text(message),
      ),
    );
  }

  /// O63: this page used to add the employee to the on-screen list only —
  /// no invitation was ever created, so the employee never received anything.
  Future<void> _sendInvitation(Map<String, dynamic> data) async {
    final user = FirebaseService.currentUser;
    final nineDigits = (data['phone'] as String? ?? '').trim();
    if (user == null) {
      _showInviteSnack(isAmharic ? 'እባክዎ እንደገና ይግቡ' : 'Please login again');
      return;
    }
    if (!InputValidator.isValidEthiopianPhone(nineDigits)) {
      _showInviteSnack(
        isAmharic ? 'ትክክለኛ ስልክ ቁጥር ያስገቡ' : 'Please enter a valid phone number',
      );
      return;
    }
    final ownerPhone = await FirebaseService.getOwnerPhone(user.uid);
    if (ownerPhone == null || ownerPhone.isEmpty) {
      _showInviteSnack(
        isAmharic ? 'የስልክ ቁጥር አልተገኘም' : 'Phone number not found',
      );
      return;
    }
    final shopName = InputValidator.sanitizeBusinessName(
      AppSession.businessName.trim().isNotEmpty
          ? AppSession.businessName.trim()
          : widget.businessName,
    );
    // The invitation needs this owner's real shop id. Resolve it from
    // Firestore (same call the onboarding flow uses) instead of trusting the
    // locally cached value, which can be empty or left over from another account.
    try {
      final businessId = await FirebaseService.createOwnerBusiness(
        ownerUid: user.uid,
        businessName: shopName,
        ownerPhoneNumber: ownerPhone,
      );
      AppSession.businessId = businessId;
      await AppSession.save();
    } catch (e) {
      debugPrint('[ManageEmployees] business resolve failed: ${e.runtimeType}');
      _showInviteSnack(
        isAmharic
            ? 'ንግድዎን ማግኘት አልተቻለም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ።'
            : 'Could not find your business. Check the internet and try again.',
      );
      return;
    }
    final result = await FirebaseService.createConnectionRequest(
      ownerUid: user.uid,
      ownerName: AppSession.fullName,
      ownerBusinessName: shopName,
      ownerPhoneNumber: ownerPhone,
      employeePhoneNumber: InputValidator.formatPhoneInternational(nineDigits),
    );
    switch (result) {
      case null:
        _showInviteSnack(
          isAmharic
              ? 'ስህተት ተፈጥሯል፣ እባክዎ እንደገና ይሞክሩ'
              : 'An error occurred, please try again',
        );
      case 'ALREADY_CONNECTED':
        _showInviteSnack(
          isAmharic
              ? 'ይህ ሰራተኛ ከሌላ ባለቤት ጋር ተገናኝቷል'
              : 'This employee is already connected to another owner',
        );
      case 'PENDING_FROM_OTHER':
        _showInviteSnack(
          isAmharic
              ? 'ይህ ሰራተኛ ከሌላ ባለቤት ጥያቄ አለው'
              : 'This employee has a pending request from another owner',
        );
      case 'SELF_CONNECTION':
        _showInviteSnack(
          isAmharic
              ? 'የራስዎን ስልክ ቁጥር መጠቀም አይችሉም'
              : 'You cannot invite your own phone number',
        );
      default:
        _showInviteSnack(
          isAmharic
              ? 'ጥያቄዎ ተልኳል፣ ሰራተኛዎ እስኪቀበል ይጠብቁ'
              : 'Request sent, waiting for employee to accept',
          color: AppColors.success,
        );
    }
  }

  /// O60: removal/cancel must reach Firestore; before this it only changed
  /// the on-screen list and the employee stayed connected.
  Future<void> _removeOnServer(Map<String, dynamic> employee) async {
    final connectionId = (employee['connectionId'] as String? ?? '').trim();
    final isPending = employee['isPending'] == true;
    final ok =
        connectionId.isNotEmpty &&
        (isPending
            ? await FirebaseService.cancelConnectionRequest(connectionId)
            : await FirebaseService.removeEmployeeConnection(connectionId));
    if (!mounted) return;
    if (ok) {
      setState(() => _employees.remove(employee));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.error,
        content: Text(
          isAmharic
              ? 'ማስወገድ አልተቻለም። ኢንተርኔት አረጋግጠው እንደገና ይሞክሩ።'
              : 'Could not remove. Check the internet and try again.',
        ),
      ),
    );
  }

  void _openManagePage(Map<String, dynamic> employee) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EmployeeSettingsPage(
          isAmharic: isAmharic,
          employee: employee,
          allEmployees: _employees,
          ownerEnabledBanks: _ownerEnabledBanks,
          isPremiumUser: _isPremiumUser,
          onGoToMessages: widget.onGoToMessages,
          onUpdated: () => setState(() {}),
          onRemoved: () => _removeOnServer(employee),
        ),
      ),
    );
  }

  // ─── Business Summary Card ────────────────────────────────────────────────────
  Widget _buildSummaryCard() {
    final int count = _employees.length;
    final double progress = (count / _employeeLimit).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.greyLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Left: store icon + info ───────────────────────────────────────
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.storefront_rounded,
              color: AppColors.blue,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.businessName,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      '$count / $_employeeLimit',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.blue,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: AppColors.greyLight,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            progress >= 1.0 ? AppColors.error : AppColors.blue,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  _isPremiumUser
                      ? (isAmharic
                            ? 'ፕሪሚየም — እስከ $_employeeLimit ሰራተኞች መጨመር ይችላሉ።'
                            : 'Premium — you can add up to $_employeeLimit employees.')
                      : (isAmharic
                            ? 'ነፃ ተጠቃሚ $_employeeLimit ሰራተኛ ብቻ ማስገባት ይችላል።'
                            : 'Free plan allows up to $_employeeLimit employee.'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.greyDark,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // ── Right: upgrade button ─────────────────────────────────────────
          if (!_isPremiumUser)
            GestureDetector(
              onTap: () => widget.onGoToPremium?.call(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.premium, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: AppColors.premium,
                      size: 14,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isAmharic ? 'ያሳድጉ' : 'Upgrade',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.premium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Section header ───────────────────────────────────────────────────────────
  Widget _buildSectionHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            isAmharic ? 'የእኔ ሰራተኞች' : 'My Employees',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.black,
            ),
          ),
        ),
        // total count badge only
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.blue.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '${_employees.length}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppColors.blue,
            ),
          ),
        ),
      ],
    );
  }

  // ─── Add button ───────────────────────────────────────────────────────────────
  Widget _buildAddButton() {
    final bool premiumLimitReached =
        _isPremiumUser && _employees.length >= _employeeLimit;

    return GestureDetector(
      onTap: premiumLimitReached ? null : _onAddEmployeePressed,
      child: Container(
        width: double.infinity,
        height: 48,
        decoration: BoxDecoration(
          color: premiumLimitReached ? AppColors.greyLight : AppColors.blue,
          borderRadius: BorderRadius.circular(16),
          boxShadow: premiumLimitReached
              ? null
              : [
                  BoxShadow(
                    color: AppColors.blue.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              premiumLimitReached ? Icons.lock_outline_rounded : Icons.add_rounded,
              color: premiumLimitReached ? AppColors.greyDark : AppColors.white,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              isAmharic ? 'ሰራተኛ ጨምር' : 'Add Employee',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: premiumLimitReached ? AppColors.greyDark : AppColors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Empty state ──────────────────────────────────────────────────────────────
  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.greyLight),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.group_outlined,
              color: AppColors.blue,
              size: 28,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isAmharic ? 'ገና ምንም ሰራተኛ አልተጨመረም' : 'No employees added yet',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isAmharic
                ? 'ከታች ያለውን ቁልፍ ተጭነው ሰራተኛ ይጨምሩ'
                : 'Tap the button below to add your first employee',
            style: const TextStyle(fontSize: 12, color: AppColors.greyDark),
          ),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.greyBackground,
      child: RefreshIndicator(
        color: AppColors.blue,
        backgroundColor: AppColors.white,
        onRefresh: _onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Business summary card ─────────────────────────────────
              _buildSummaryCard(),
              const SizedBox(height: 20),

              // ── 2. Section header ────────────────────────────────────────
              _buildSectionHeader(),
              const SizedBox(height: 12),

              // ── 3. Employee cards or empty state ─────────────────────────
              if (_employees.isEmpty)
                _buildEmptyState()
              else
                ...List.generate(_employees.length, (i) {
                  final emp = _employees[i];
                  return EmployeeListCard(
                    isAmharic: isAmharic,
                    employee: emp,
                    index: i + 1,
                    onManage: () => _openManagePage(emp),
                    onCancelOrRemove: () => _cancelOrRemoveEmployee(emp),
                  );
                }),

              const SizedBox(height: 14),

              // ── 4. Add employee button ───────────────────────────────────
              _buildAddButton(),
            ],
          ),
        ),
      ),
    );
  }
}
