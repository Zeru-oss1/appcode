import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
import '../../owner_screens/payment_premium_page.dart';
import '../../services/input_validator.dart';
import '../../services/payment_limit_exceeded_sheet.dart';
import '../history/transaction_model.dart';
import '../history/transaction_detail_sheet.dart';
import '../shared_transaction_service.dart';
import 'pending_payment.dart';
import 'completed_transaction.dart';
import 'employee_payment_card.dart';
import 'payment_input_section.dart';
import 'pending_payment_card.dart';

/// PayBirr - Employee Home Tab
class EmployeeHomeTab extends StatefulWidget {
  final String employeeName;
  final String employeePhone;
  final bool isAmharic;
  final VoidCallback? onNavigateToHistory;

  const EmployeeHomeTab({
    super.key,
    required this.employeeName,
    required this.employeePhone,
    required this.isAmharic,
    this.onNavigateToHistory,
  });

  @override
  State<EmployeeHomeTab> createState() => _EmployeeHomeTabState();
}

class _EmployeeHomeTabState extends State<EmployeeHomeTab> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  final GlobalKey<AnimatedListState> _pendingListKey =
      GlobalKey<AnimatedListState>();
  final List<PendingPayment> _pendingQueue = [];
  int _queueCounter = 0;
  static const Duration _pendingTimeout = Duration(minutes: 5);
  Timer? _ticker;

  // Limit stream subscription — UI ዝናብ ለ count changes
  StreamSubscription<int>? _countSub;
  StreamSubscription<bool>? _premiumSub;

  final _transactionService = SharedTransactionService();

  @override
  void initState() {
    super.initState();
    _transactionService.seedDemoData(widget.employeeName, widget.employeePhone);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());

    // Limit/Premium ሲቀየር UI ዳግም ይሳሉ (streak badge ያዘምናል)
    _countSub = _transactionService.paymentCountStream.listen((_) {
      if (mounted) setState(() {});
    });
    _premiumSub = _transactionService.isPremiumStream.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _countSub?.cancel();
    _premiumSub?.cancel();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;
    setState(() {
      for (final p in _pendingQueue) {
        if (p.status == PendingPaymentStatus.waiting && p.isExpired) {
          p.status = PendingPaymentStatus.expired;
        }
      }
    });
  }

  Future<void> _onRefresh() async {
    await Future.delayed(const Duration(seconds: 1));
    if (mounted) setState(() {});
  }

  // ══════════════════════════════════════════════════════════════
  // Premium upgrade helper — ከ sheet ውስጥ ጠርቶ ፔጅ ይከፍታል
  // ══════════════════════════════════════════════════════════════
  void _openPremiumFlow() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaymentPremiumPage(
          isAmharic: widget.isAmharic,
          onFinished: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════
  // Payment Input submit
  // ══════════════════════════════════════════════════════════════
  void _submitPayment() {
    final amountStr = _amountController.text.trim();

    // Parse amount
    final amount = InputValidator.parseAmount(amountStr);

    if (amount == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
          content: Text(
            widget.isAmharic
                ? 'እባክዎ ትክክለኛ ቁጥር ያስገቡ'
                : 'Please enter a valid number',
          ),
        ),
      );
      return;
    }

    // Validate amount using InputValidator
    if (!InputValidator.isValidAmount(amount)) {
      String errorMsg;
      if (amount <= 0) {
        errorMsg = widget.isAmharic
            ? 'የክፍያ መጠን ከ 0 በላይ መሆን አለበት'
            : 'Amount must be greater than 0';
      } else if (amount > 100000) {
        errorMsg = widget.isAmharic
            ? 'የክፍያ መጠን ከ 100,000 ብር በላይ ሊሆን አይችልም'
            : 'Amount cannot exceed 100,000 ETB';
      } else {
        errorMsg = widget.isAmharic
            ? 'እባክዎ ትክክለኛ የክፍያ መጠን ያስገቡ'
            : 'Please enter a valid amount';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.error,
          content: Text(errorMsg),
        ),
      );
      return;
    }

    // Sanitize note (XSS prevention)
    final rawNote = _noteController.text.trim();
    final note = InputValidator.sanitizeText(rawNote);

    // ── Hard block — limit ሙሉ ────────────────────────────────
    if (_transactionService.isLimitReached) {
      showPaymentLimitExceededSheet(
        context: context,
        isAmharic: widget.isAmharic,
        usedCount: _transactionService.usedCount,
        limitCount: _transactionService.currentLimit,
        isPremium: _transactionService.isPremium,
        onSeePlans: _openPremiumFlow,
        isHardBlock: true,
      );
      return;
    }

    // ── Soft warning — ከ 3 ቀሪ ሲቀር አስጠንቅቃ (ክፍያ ግን ይሄዳል) ──
    if (_transactionService.isLimitWarning) {
      showPaymentLimitExceededSheet(
        context: context,
        isAmharic: widget.isAmharic,
        usedCount: _transactionService.usedCount,
        limitCount: _transactionService.currentLimit,
        isPremium: _transactionService.isPremium,
        onSeePlans: _openPremiumFlow,
        isHardBlock: false,
      );
      // Soft warning ላይ ክፍያ ይቀጥላል — return የለም
    }

    // ── ወረፋ ላይ ጨምር ──────────────────────────────────────────
    _queueCounter += 1;
    final payment = PendingPayment(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      amount: amount,
      note: note, // Sanitized note
      queueNumber: _queueCounter,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(_pendingTimeout),
      // TODO(Firebase): cashierId ን ከ Firebase Auth UID ጋር ተካ
      cashierId: widget.employeePhone,
      cashierName: widget.employeeName,
    );

    setState(() => _pendingQueue.add(payment));
    _pendingListKey.currentState?.insertItem(
      _pendingQueue.length - 1,
      duration: const Duration(milliseconds: 300),
    );

    _amountController.clear();
    _noteController.clear();
    FocusScope.of(context).unfocus();
  }

  // ══════════════════════════════════════════════════════════════
  // Pending Queue helpers
  // ══════════════════════════════════════════════════════════════
  Widget _buildPendingCardAnimated(
    PendingPayment payment,
    Animation<double> animation,
  ) {
    return SizeTransition(
      sizeFactor: animation,
      axis: Axis.horizontal,
      child: FadeTransition(
        opacity: animation,
        child: PendingPaymentCard(
          payment: payment,
          isAmharic: widget.isAmharic,
          onCancel: () {},
        ),
      ),
    );
  }

  Widget _pendingItemBuilder(
    BuildContext context,
    int index,
    Animation<double> animation,
  ) {
    final payment = _pendingQueue[index];
    return SizeTransition(
      sizeFactor: animation,
      axis: Axis.horizontal,
      child: FadeTransition(
        opacity: animation,
        child: PendingPaymentCard(
          payment: payment,
          isAmharic: widget.isAmharic,
          onCancel: () => _cancelPending(index),
          // ⚠️ DEMO/TEST ONLY: Firebase ገና ስላልገባ ካርዱን በረዥም ንክኪ ለሙከራ
          onDemoConfirm: () => _confirmPayment(
            index,
            senderName: payment.note.trim().isNotEmpty
                ? payment.note.trim()
                : (widget.isAmharic ? 'ደንበኛ' : 'Customer'),
            bankTag: 'ቴሌብር',
          ),
        ),
      ),
    );
  }

  void _cancelPending(int index) {
    final removed = _pendingQueue[index];
    setState(() => _pendingQueue.removeAt(index));
    _pendingListKey.currentState?.removeItem(
      index,
      (context, animation) => _buildPendingCardAnimated(removed, animation),
      duration: const Duration(milliseconds: 250),
    );

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        content: Text(widget.isAmharic ? 'ከወረፋ ተወግዷል' : 'Removed from queue'),
        action: SnackBarAction(
          label: widget.isAmharic ? 'መልስ' : 'Undo',
          onPressed: () {
            setState(() => _pendingQueue.insert(index, removed));
            _pendingListKey.currentState?.insertItem(
              index,
              duration: const Duration(milliseconds: 250),
            );
          },
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════
  /// ክፍያ ሲረጋገጥ — limit check ካለፈ Firestore ይጽፋል
  /// TODO(Firebase): Firestore snapshot listener ሲጨመር
  /// status: "confirmed" ሲደርስ ይህንኑ ጥራ
  // ══════════════════════════════════════════════════════════════
  Future<void> _confirmPayment(
    int index, {
    required String senderName,
    required String bankTag,
  }) async {
    if (index < 0 || index >= _pendingQueue.length) return;
    final payment = _pendingQueue[index];
    if (payment.status == PendingPaymentStatus.confirmed) return;

    // ── Limit re-check — ክፍያ ለማረጋገጥ ሲሞከር limit ደርሷል ──────
    if (_transactionService.isLimitReached) {
      showPaymentLimitExceededSheet(
        context: context,
        isAmharic: widget.isAmharic,
        usedCount: _transactionService.usedCount,
        limitCount: _transactionService.currentLimit,
        isPremium: _transactionService.isPremium,
        onSeePlans: _openPremiumFlow,
        isHardBlock: true,
      );
      return;
    }

    setState(() => payment.status = PendingPaymentStatus.confirmed);

    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;

    final currentIndex = _pendingQueue.indexWhere((p) => p.id == payment.id);
    if (currentIndex == -1) return;

    final transaction = CompletedTransaction(
      id: payment.id,
      senderName: senderName,
      refNumber:
          'REF-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      bankTag: bankTag,
      amount: payment.amount,
      time: DateTime.now(),
      cashierId: payment.cashierId,
      cashierName: payment.cashierName,
    );

    // ── addTransaction — limit check + Firestore write ─────────
    // ownerUid: TODO(Firebase) — Firebase Auth UID ሲያዝ ሙሌ
    final result = await _transactionService.addTransaction(
      transaction,
      ownerUid: null, // null = demo mode, Firestore skip
    );

    if (!mounted) return;

    if (result == TransactionAddResult.limitReached) {
      // ሁኔታ: confirm እና add መካከል limit ሞላ (edge case)
      setState(() => payment.status = PendingPaymentStatus.waiting);
      showPaymentLimitExceededSheet(
        context: context,
        isAmharic: widget.isAmharic,
        usedCount: _transactionService.usedCount,
        limitCount: _transactionService.currentLimit,
        isPremium: _transactionService.isPremium,
        onSeePlans: _openPremiumFlow,
        isHardBlock: true,
      );
      return;
    }

    // ── ስኬት — ከ pending ወረፋ አስወግድ ──────────────────────────
    setState(() => _pendingQueue.removeAt(currentIndex));
    _pendingListKey.currentState?.removeItem(
      currentIndex,
      (context, animation) => _buildPendingCardAnimated(payment, animation),
      duration: const Duration(milliseconds: 300),
    );

    // UI ዝናብ (count badge ይዘምናል)
    setState(() {});
  }

  // ══════════════════════════════════════════════════════════════
  // Helpers
  // ══════════════════════════════════════════════════════════════
  String _formatTime(DateTime dt) {
    final minute = dt.minute.toString().padLeft(2, '0');
    final isAM = dt.hour < 12;
    int hour12 = dt.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final period = widget.isAmharic
        ? (isAM ? 'ጠዋት' : 'ከሰዓት')
        : (isAM ? 'AM' : 'PM');
    return '$hour12:$minute $period';
  }

  TransactionModel _toTransactionModel(CompletedTransaction t) {
    Bank bank;
    if (t.bankTag.toLowerCase().contains('tele') ||
        t.bankTag.contains('ቴሌብር')) {
      bank = Bank.telebirr;
    } else if (t.bankTag.toLowerCase().contains('cbe') ||
        t.bankTag.contains('ሲቢኢ')) {
      bank = Bank.cbe;
    } else {
      bank = Bank.telebirr;
    }

    TransactionStatus status;
    if (t.status == 'success') {
      status = TransactionStatus.success;
    } else if (t.status == 'pending') {
      status = TransactionStatus.expired;
    } else {
      status = TransactionStatus.failed;
    }

    return TransactionModel(
      id: t.id,
      senderName: t.senderName,
      senderPhone: '+251 91 234 5678',
      amount: t.amount,
      dateTime: t.time,
      refNumber: t.refNumber,
      bank: bank,
      status: status,
      cashierName: t.cashierName,
    );
  }

  Widget _sectionTitle(String text, {Widget? trailing, double fontSize = 15}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: AppColors.black,
            letterSpacing: -0.2,
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  // ── Limit banner — ከ PaymentInputSection በላይ ──────────────────
  Widget _buildLimitBanner() {
    final used = _transactionService.usedCount;
    final limit = _transactionService.currentLimit;
    final remaining = _transactionService.remainingSlots;
    final isReached = _transactionService.isLimitReached;
    final isWarning = _transactionService.isLimitWarning;

    // Limit ሩቅ ከሆነ banner አያሳይ
    if (!isReached && !isWarning) return const SizedBox.shrink();

    final Color bannerColor = isReached
        ? const Color(0xFFFEE2E2)
        : const Color(0xFFFEF3C7);
    final Color textColor = isReached
        ? const Color(0xFF991B1B)
        : const Color(0xFF92400E);
    final Color borderColor = isReached
        ? const Color(0xFFFCA5A5)
        : const Color(0xFFFCD34D);
    final IconData iconData = isReached
        ? Icons.block_rounded
        : Icons.warning_amber_rounded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => showPaymentLimitExceededSheet(
          context: context,
          isAmharic: widget.isAmharic,
          usedCount: used,
          limitCount: limit,
          isPremium: _transactionService.isPremium,
          onSeePlans: _openPremiumFlow,
          isHardBlock: isReached,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: bannerColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            children: [
              Icon(iconData, color: textColor, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isReached
                      ? (widget.isAmharic
                            ? 'የቀን ታሪክዎ ሞልቷል ($used/$limit) — ተጨማሪ ቀናት ለማግኘት ያሳድጉ'
                            : 'Storage full ($used/$limit) — upgrade for more capacity')
                      : (widget.isAmharic
                            ? '$remaining ክፍያ ብቻ ይቀራል ($used/$limit) — ተጨማሪ ለማግኘት ያሳድጉ'
                            : '$remaining payments left ($used/$limit) — upgrade for more'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: textColor.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════
  // Build
  // ══════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppColors.blue,
      backgroundColor: AppColors.white,
      onRefresh: _onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Limit Banner (warning/block) ─────────────────────
            _buildLimitBanner(),

            // ── Payment Input ─────────────────────────────────────
            PaymentInputSection(
              amountController: _amountController,
              noteController: _noteController,
              onSubmit: _submitPayment,
              isAmharic: widget.isAmharic,
            ),

            // ── Pending Queue ─────────────────────────────────────
            AnimatedSize(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: _pendingQueue.isEmpty
                  ? const SizedBox.shrink()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 22),
                        _sectionTitle(
                          widget.isAmharic ? 'በመጠባበቅ ላይ' : 'Pending Queue',
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.blue,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${_pendingQueue.length}',
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 178,
                          child: AnimatedList(
                            key: _pendingListKey,
                            scrollDirection: Axis.horizontal,
                            initialItemCount: _pendingQueue.length,
                            itemBuilder: _pendingItemBuilder,
                          ),
                        ),
                      ],
                    ),
            ),

            // ── Completed Transactions ────────────────────────────
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _sectionTitle(
                  widget.isAmharic ? 'የተጠናቀቁ ክፍያዎች' : 'Completed Transactions',
                  fontSize: 13,
                ),
                GestureDetector(
                  onTap: () => widget.onNavigateToHistory?.call(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.blue.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.blue.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.isAmharic ? 'ሁሉንም ይመልከቱ' : 'View All',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.blue,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 14,
                          color: AppColors.blue,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_transactionService.successTransactions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Center(
                  child: Text(
                    widget.isAmharic
                        ? 'ገና ምንም ክፍያ አልተጠናቀቀም'
                        : 'No completed payments yet',
                    style: const TextStyle(
                      color: AppColors.greyMedium,
                      fontSize: 12,
                    ),
                  ),
                ),
              )
            else
              ..._transactionService.successTransactions
                  .take(5)
                  .map(
                    (t) => EmployeePaymentCard(
                      senderName: t.senderName,
                      refNumber: t.refNumber,
                      amount: t.amount,
                      time: _formatTime(t.time),
                      bankType: t.bankTag,
                      isAmharic: widget.isAmharic,
                      onTap: () => TransactionDetailSheet.show(
                        context,
                        _toTransactionModel(t),
                        widget.isAmharic,
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}
