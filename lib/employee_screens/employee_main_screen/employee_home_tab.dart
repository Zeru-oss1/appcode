import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/core/app_colors.dart';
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
  final VoidCallback? onNavigateToHistory; // Added

  const EmployeeHomeTab({
    super.key,
    required this.employeeName,
    required this.employeePhone,
    required this.isAmharic,
    this.onNavigateToHistory, // Added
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

  final _transactionService = SharedTransactionService();

  @override
  void initState() {
    super.initState();
    _transactionService.seedDemoData(widget.employeeName, widget.employeePhone);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _ticker?.cancel();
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

  // ================== Payment Input ==================

  void _submitPayment() {
    final amount = double.tryParse(_amountController.text.trim());

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            widget.isAmharic
                ? 'እባክዎ ትክክለኛ የክፍያ መጠን ያስገቡ'
                : 'Please enter a valid amount',
          ),
        ),
      );
      return;
    }

    _queueCounter += 1;
    final payment = PendingPayment(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      amount: amount,
      note: _noteController.text.trim(),
      queueNumber: _queueCounter,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(_pendingTimeout),
      // TODO(Firebase): cashierId ን ከ Firebase Auth UID ጋር ተካ
      cashierId: widget.employeePhone,
      cashierName: widget.employeeName,
    );

    setState(() => _pendingQueue.add(payment));
    // ማስታወሻ: ወረፋው ከባዶ ወደ 1 ሲቀየር AnimatedList በዚህ frame ገና ስላልተሰራ
    // insertItem ውጤት ላይኖረው ይችላል - ችግር የለውም፣ ካርዱ በቀጥታ ይታያል።
    _pendingListKey.currentState?.insertItem(
      _pendingQueue.length - 1,
      duration: const Duration(milliseconds: 300),
    );

    _amountController.clear();
    _noteController.clear();
    FocusScope.of(context).unfocus();
  }

  // ================== Pending Queue ==================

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
          // ⚠️ DEMO/TEST ONLY: Firebase ገና ስላልገባ ካርዱን በረዥም ንክኪ ለሙከራ ማረጋገጥ ያስችላል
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

    // ተደጋጋሚ SnackBar እንዳይተኛኝ (queue እንዳይፈጠር) አስቀድሞ ያለውን አጥፍቶ አዲሱን በአጭር ጊዜ ያሳያል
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

  /// ክፍያ ሲረጋገጥ የሚጠራ ማዕከላዊ ዘዴ።
  /// TODO(Firebase): initState() ውስጥ Firestore snapshot listener ጨምር፦
  /// status: "confirmed" ሲደርስ ይህንኑ _confirmPayment() ጥራ።
  void _confirmPayment(
    int index, {
    required String senderName,
    required String bankTag,
  }) {
    if (index < 0 || index >= _pendingQueue.length) return;
    final payment = _pendingQueue[index];
    if (payment.status == PendingPaymentStatus.confirmed) return;

    setState(() => payment.status = PendingPaymentStatus.confirmed);

    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final currentIndex = _pendingQueue.indexWhere((p) => p.id == payment.id);
      if (currentIndex == -1) return;

      setState(() {
        _pendingQueue.removeAt(currentIndex);
        _transactionService.addTransaction(
          CompletedTransaction(
            id: payment.id,
            senderName: senderName,
            refNumber:
                'REF-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
            bankTag: bankTag,
            amount: payment.amount,
            time: DateTime.now(),
            cashierId: payment.cashierId,
            cashierName: payment.cashierName,
          ),
        );
      });

      _pendingListKey.currentState?.removeItem(
        currentIndex,
        (context, animation) => _buildPendingCardAnimated(payment, animation),
        duration: const Duration(milliseconds: 300),
      );
    });
  }

  // ================== Helpers ==================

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

  // Convert CompletedTransaction → TransactionModel for detail sheet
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
            PaymentInputSection(
              amountController: _amountController,
              noteController: _noteController,
              onSubmit: _submitPayment,
              isAmharic: widget.isAmharic,
            ),

            // Pending Queue - ወረፋ ላይ ካርድ ካለ ብቻ ቦታ ይይዛል፣ ባዶ ከሆነ ቦታ አይይዝም
            // (ወደታች ያለው "የተጠናቀቁ ክፍያዎች" ወዲያውኑ Input ስር ይጣበቃል)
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
