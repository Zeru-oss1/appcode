import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../core/core/app_colors.dart';
import '../models/entitlements.dart';
import '../services/app_session.dart';
import '../services/entitlements_service.dart';
import '../services/firebase_service.dart';
import '../services/payment_limit_exceeded_sheet.dart';
import 'widgets/employees/connection_change_text.dart';
import 'widgets/employees/employee_list_card.dart';
import 'widgets/employees/add_employee_page.dart';
import 'widgets/employees/invite_flow.dart';
import 'employee_settings_page.dart';
import 'payment_premium_page.dart';

class ManageEmployeesPage extends StatefulWidget {
  final bool isAmharic;
  final String businessName;
  final List<Map<String, dynamic>> employees; // shared from owner_main_screen

  /// O66: true until the owner's connections listener delivered server data.
  final bool isLoading;

  /// O66: the list could not be confirmed (offline / listener error).
  final bool loadFailed;
  final VoidCallback? onRetryLoad;
  final VoidCallback? onGoToPremium;
  final VoidCallback? onGoToMessages;

  /// Tests only (widget tests have no Firebase): replace the server calls.
  /// Null uses [FirebaseService].
  @visibleForTesting
  final Future<ConnectionChange> Function(
    String connectionId,
    bool paused, {
    required String shopId,
  })? setPausedOverride;
  @visibleForTesting
  final Future<ConnectionChange> Function(String connectionId)? removeOverride;
  @visibleForTesting
  final Future<ConnectionChange> Function(String connectionId)? cancelOverride;

  const ManageEmployeesPage({
    super.key,
    required this.isAmharic,
    required this.businessName,
    required this.employees,
    this.isLoading = false,
    this.loadFailed = false,
    this.onRetryLoad,
    this.onGoToPremium,
    this.onGoToMessages,
    this.setPausedOverride,
    this.removeOverride,
    this.cancelOverride,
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
  int _ownerGeneration = -1;
  String _ownerUid = '';
  bool get _sameOwner => _ownerGeneration == AppSession.scopeGeneration &&
      _ownerUid.isNotEmpty && _ownerUid == AppSession.authUid &&
      AppSession.role == 'owner';
  Entitlements get _entitlements =>
      _sameOwner ? AppSession.ownerPlanView.plan : Entitlements.free;
  bool get _isPremiumUser => _entitlements.isPremium;
  bool get _checkingPlan => !_sameOwner || AppSession.ownerPlanChecking;
  bool _checkingInvitePlan = false;

  List<Map<String, dynamic>> get _employees => widget.employees;
  // One invitation at a time. Static: switching tabs re-creates this page
  // while an invitation may still be running.
  static final ValueNotifier<bool> _inviteInFlight = ValueNotifier(false);
  bool get _inviting => _inviteInFlight.value;
  void _onInviteInFlightChanged() {
    if (mounted) setState(() {});
  }
  int get _employeeLimit => _entitlements.maxEmployees;
  bool get isAmharic => widget.isAmharic;

  @override
  void initState() {
    super.initState();
    _inviteInFlight.addListener(_onInviteInFlightChanged);
    _ownerGeneration = AppSession.scopeGeneration;
    _ownerUid = AppSession.authUid;
    _entitlementsSub = _entitlementsService.stream.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _inviteInFlight.removeListener(_onInviteInFlightChanged);
    _entitlementsSub?.cancel();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    if (widget.loadFailed) widget.onRetryLoad?.call();
    await Future.delayed(const Duration(seconds: 1));
    if (mounted) setState(() {});
  }

  // ── Add employee ─────────────────────────────────────────────────────────────
  Future<void> _onAddEmployeePressed() async {
    // O66: a count from an unloaded list could wrongly allow or block.
    if (widget.isLoading || widget.loadFailed || _inviting ||
        !_sameOwner || _checkingInvitePlan) return;
    final shop = AppSession.businessId;
    // Spinner on the Add button while the plan is checked (no silent wait).
    setState(() => _checkingInvitePlan = true);
    late final bool ready;
    try {
      AppSession.ensureOwnerPlanListening();
      ready = await _entitlementsService.ensureReady(shop);
    } finally {
      _checkingInvitePlan = false;
      if (mounted) setState(() {});
    }
    if (!mounted || !_sameOwner || shop != AppSession.businessId) return;
    if (!ready) {
      _showInviteSnack(AppSession.ownerPlanCheckingLabel(isAmharic));
      return;
    }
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

    var pageOpen = true;
    final result = await Navigator.push<InviteOutcome>(
      context,
      MaterialPageRoute(
        builder: (_) => AddEmployeePage(
          isAmharic: isAmharic,
          // O63: the invitation must be written to Firestore. The row appears
          // through the owner's connections listener, not by a local add.
          onSubmit: (data) async {
            final outcome = await _sendInvitation(data);
            // The owner left the page while it was sending: tell him here.
            if (!pageOpen) _showInviteOutcome(outcome);
            return outcome;
          },
        ),
      ),
    );
    pageOpen = false;
    if (result != null) _showInviteOutcome(result);
  }

  void _showInviteOutcome(InviteOutcome outcome) {
    switch (outcome.kind) {
      case InviteKind.sent:
        _showInviteSnack(inviteSentText(isAmharic), color: AppColors.success);
      case InviteKind.alreadyPending:
        _showInviteSnack(
          inviteAlreadyPendingText(isAmharic),
          color: AppColors.pending,
        );
      case InviteKind.failed:
        _showInviteSnack(outcome.message);
    }
  }

  // The card already asked "are you sure?" — one confirmation only. Every
  // action arrives with the connection id the owner chose; the row is looked
  // up by that id, never by position.
  /// One server change at a time per connection (double tap). A connection
  /// in this set shows a spinner on its card and its ⋮ menu is disabled.
  final Set<String> _changing = {};

  /// Marks [id] busy before its server change starts. false when the id is
  /// empty or a change for it is already running.
  bool _startChange(String id) {
    if (id.isEmpty || !mounted || _changing.contains(id)) return false;
    setState(() => _changing.add(id));
    return true;
  }

  /// The server answered (or failed / timed out): the row is usable again.
  void _endChange(String id) {
    _changing.remove(id);
    if (mounted) setState(() {});
  }

  Map<String, dynamic>? _employeeById(String connectionId) {
    for (final e in _employees) {
      if ((e['connectionId'] as String? ?? '').trim() == connectionId) return e;
    }
    return null;
  }

  /// Pause ([paused] true) or resume (false) — the value the owner saw, not a
  /// toggle. The row changes only when the connections listener delivers the
  /// server's new value.
  Future<void> _setPaused(String connectionId, bool paused) async {
    final id = connectionId.trim();
    if (!_startChange(id)) return;
    var outcome = ConnectionChange.notSaved;
    try {
      final employee = _employeeById(id);
      outcome = employee == null
          ? ConnectionChange.stateChanged
          : await (widget.setPausedOverride ??
                FirebaseService.setEmployeePaused)(
              id,
              paused,
              shopId: (employee['ownerBusinessId'] as String? ?? '').trim(),
            ).timeout(kEmployeeActionTimeout);
    } on TimeoutException {
      // No answer in time: the write may still land, so not "failed".
      debugPrint('[ManageEmployees] pause timed out');
      outcome = ConnectionChange.unknown;
    } catch (e) {
      debugPrint('[ManageEmployees] pause failed: ${e.runtimeType}');
    } finally {
      _endChange(id);
    }
    if (!mounted) return;
    if (outcome == ConnectionChange.unknown) {
      _showPauseUnconfirmed(id, paused);
      return;
    }
    if (outcome == ConnectionChange.notSaved && await _isOffline()) {
      _showInviteSnack(slowInternetText(isAmharic), color: AppColors.error);
      return;
    }
    _showChangeResult(
      paused ? EmployeeRowAction.pause : EmployeeRowAction.resume,
      outcome,
    );
  }

  /// Outcome unknown (slow / no internet): the change may still apply. Retry
  /// sends the same explicit value for the same connection.
  void _showPauseUnconfirmed(String id, bool paused) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.pending,
          duration: const Duration(seconds: 8),
          content: Text(
            pauseUnconfirmedText(isAmharic),
            style: const TextStyle(color: AppColors.white),
          ),
          action: SnackBarAction(
            key: const ValueKey('employee-pause-retry'),
            label: retryActionLabel(isAmharic),
            textColor: AppColors.white,
            onPressed: () => _retrySetPaused(id, paused),
          ),
        ),
      );
  }

  /// Runs the pause / resume again only while the row still differs from
  /// [paused]: the earlier try may have landed meanwhile (the listener then
  /// already shows it), and a row that is gone or no longer accepted is left
  /// alone.
  void _retrySetPaused(String id, bool paused) {
    if (!mounted) return;
    final employee = _employeeById(id);
    if (employee == null) return;
    if (employeeConnectionStatus(employee, isAmharic).kind !=
        EmployeeConnectionKind.accepted) {
      return;
    }
    // Same reading as the card's Pause / Resume item.
    if ((employee['isPaused'] == true) == paused) return;
    _setPaused(id, paused);
  }

  void _showChangeResult(EmployeeRowAction action, ConnectionChange outcome) {
    _showInviteSnack(
      connectionChangeText(action, outcome, isAmharic: isAmharic),
      color: switch (outcome) {
        ConnectionChange.saved => AppColors.success,
        ConnectionChange.notSaved => AppColors.error,
        _ => AppColors.pending,
      },
    );
  }

  void _showInviteSnack(String message, {Color color = AppColors.black}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: color,
          content: Text(message, style: const TextStyle(color: AppColors.white)),
        ),
      );
  }

  /// O63: this page used to add the employee to the on-screen list only —
  /// no invitation was ever created, so the employee never received anything.
  Future<InviteOutcome> _sendInvitation(Map<String, dynamic> data) async {
    if (_inviting) {
      return InviteOutcome.failed(
        isAmharic
            ? 'ቀዳሚው ግብዣ ገና በመላክ ላይ ነው። እባክዎ ትንሽ ይጠብቁ።'
            : 'The previous invitation is still being sent. Please wait.',
      );
    }
    _inviteInFlight.value = true;
    try {
      return await _sendInvitationNow(data);
    } catch (e) {
      debugPrint('[ManageEmployees] invitation failed: ${e.runtimeType}');
      return InviteOutcome.failed(_t('ስህተት ተፈጥሯል፣ እባክዎ እንደገና ይሞክሩ', 'An error occurred, please try again'));
    } finally {
      _inviteInFlight.value = false;
    }
  }

  String _t(String am, String en) => isAmharic ? am : en;

  Future<InviteOutcome> _sendInvitationNow(Map<String, dynamic> data) async {
    try {
      // Owner 2026-11-07: the same flow and answers as OwnerDashboardPage.
      return await sendEmployeeInvitation(
        isAmharic: isAmharic,
        rawPhone: (data['phone'] as String? ?? ''),
        ownerName: AppSession.fullName,
        shopName: AppSession.businessName.trim().isNotEmpty
            ? AppSession.businessName.trim()
            : widget.businessName,
        // The shop already exists here. O69: read-only — creating one could
        // split the shop in two when the cached id is empty.
        resolveBusinessId: (uid, _) =>
            FirebaseService.findOwnerBusinessIdOnServer(uid),
        employeeDisplayName: data['name'] as String?,
        role: data['role'] as String?,
      );
    } on RoleLockException {
      return InviteOutcome.failed(
        isAmharic
            ? 'ስህተት ተፈጥሯል፣ እባክዎ እንደገና ይሞክሩ'
            : 'An error occurred, please try again',
      );
    }
  }

  Future<bool> _isOffline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.every((r) => r == ConnectivityResult.none);
    } catch (e) {
      debugPrint('[ManageEmployees] connectivity check failed: ${e.runtimeType}');
      return false;
    }
  }

  /// O60: removal/cancel must reach Firestore; before this it only changed
  /// the on-screen list and the employee stayed connected. Cancel runs only
  /// on a pending invitation, remove only on an accepted employee — the
  /// server re-checks that inside its transaction.
  Future<void> _cancelRequest(String connectionId) =>
      _changeOnServer(connectionId, EmployeeRowAction.cancel);

  Future<void> _removeEmployee(String connectionId) =>
      _changeOnServer(connectionId, EmployeeRowAction.remove);

  Future<void> _changeOnServer(
    String connectionId,
    EmployeeRowAction action,
  ) async {
    final id = connectionId.trim();
    // Owner 2026-11-08: one server change at a time per row (double tap).
    if (!_startChange(id)) return;
    try {
      await _changeOnServerOnce(id, action);
    } finally {
      _endChange(id);
    }
  }

  Future<void> _changeOnServerOnce(
    String connectionId,
    EmployeeRowAction action,
  ) async {
    final isPending = action == EmployeeRowAction.cancel;
    // Progress until the server answers; success only after it confirmed.
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 30),
          content: Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.white,
                ),
              ),
              const SizedBox(width: 12),
              Text(isAmharic ? 'በማስወገድ ላይ…' : 'Removing…'),
            ],
          ),
        ),
      );
    var outcome = ConnectionChange.notSaved;
    var timedOut = false;
    try {
      outcome = await (isPending
          ? (widget.cancelOverride ??
                FirebaseService.cancelConnectionRequest)(connectionId)
          : (widget.removeOverride ??
                FirebaseService.removeEmployeeConnection)(connectionId))
          .timeout(kEmployeeActionTimeout);
    } on TimeoutException {
      debugPrint('[ManageEmployees] change timed out');
      timedOut = true;
    } catch (e) {
      debugPrint('[ManageEmployees] change failed: ${e.runtimeType}');
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    // No answer in time (ours or the server call's own timeout): slow or no
    // internet. A retry is safe — the server treats "already done" as saved.
    if (timedOut || outcome == ConnectionChange.unknown) {
      _showInviteSnack(slowInternetText(isAmharic), color: AppColors.error);
      return;
    }
    if (outcome == ConnectionChange.saved) {
      setState(
        () => _employees.removeWhere(
          (e) => (e['connectionId'] as String? ?? '').trim() == connectionId,
        ),
      );
    }
    if (outcome != ConnectionChange.notSaved) {
      _showChangeResult(action, outcome);
      return;
    }
    _showInviteSnack(
      await _isOffline()
          ? slowInternetText(isAmharic)
          : (isAmharic
                ? 'ማስወገድ አልተቻለም። ኢንተርኔቱ ደካማ ነው፤ እንደገና ይሞክሩ።'
                : 'Could not remove. Weak internet; try again.'),
    );
  }

  void _openManagePage(Map<String, dynamic> employee) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EmployeeSettingsPage(
          isAmharic: isAmharic,
          employee: employee,
          onUpdated: () {
            if (mounted) setState(() {});
          },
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
                  _checkingPlan
                      ? AppSession.ownerPlanCheckingLabel(isAmharic)
                      : _isPremiumUser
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
          if (!_checkingPlan && !_isPremiumUser)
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
            if (_inviting || _checkingInvitePlan)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.white,
                ),
              )
            else
              Icon(
                premiumLimitReached
                    ? Icons.lock_outline_rounded
                    : Icons.add_rounded,
                color: premiumLimitReached
                    ? AppColors.greyDark
                    : AppColors.white,
                size: 20,
              ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _inviting
                    ? (isAmharic ? 'ግብዣ በመላክ ላይ…' : 'Sending invitation…')
                    : _checkingInvitePlan
                    ? AppSession.ownerPlanCheckingLabel(isAmharic)
                    : (isAmharic ? 'ሰራተኛ ጨምር' : 'Add Employee'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: premiumLimitReached
                      ? AppColors.greyDark
                      : AppColors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Loading state (O66) ──────────────────────────────────────────────────────
  Widget _buildLoadingState() {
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
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.blue,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isAmharic ? 'ሰራተኞችን በመጫን ላይ…' : 'Loading employees…',
            style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadFailedState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.greyLight),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            color: AppColors.greyDark,
            size: 28,
          ),
          const SizedBox(height: 10),
          Text(
            isAmharic
                ? 'ሰራተኞችን መጫን አልተቻለም። ኢንተርኔት አረጋግጠው ወደታች ይጎትቱ።'
                : 'Could not load employees. Check the internet and pull down to retry.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
          ),
        ],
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
              if (widget.loadFailed && _employees.isEmpty)
                _buildLoadFailedState()
              else if (widget.isLoading && _employees.isEmpty)
                _buildLoadingState()
              else if (_employees.isEmpty)
                _buildEmptyState()
              else
                ...List.generate(_employees.length, (i) {
                  final emp = _employees[i];
                  return EmployeeListCard(
                    isAmharic: isAmharic,
                    employee: emp,
                    index: i + 1,
                    busy: _changing.contains(
                      (emp['connectionId'] as String? ?? '').trim(),
                    ),
                    onManage: () => _openManagePage(emp),
                    onCancel: _cancelRequest,
                    onRemove: _removeEmployee,
                    onSetPaused: _setPaused,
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
