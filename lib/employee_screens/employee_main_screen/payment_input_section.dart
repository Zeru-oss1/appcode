import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/core/app_colors.dart';

/// PayBirr - Payment Input Section (Amount, Note, Bank, "⏳ ክፍያ ጠብቅ" Button)
class PaymentInputSection extends StatelessWidget {
  final TextEditingController amountController;
  final TextEditingController noteController;
  final VoidCallback onSubmit;

  /// Task 6: banks the shop accepts (from entitlements). The employee must
  /// pick one each time — nothing is pre-selected (owner decision 2026-10-21).
  final List<String> banks;
  final String? selectedBank;
  final ValueChanged<String>? onBankSelected;

  /// O95 (owner 2026-11-20): the banks shown in the ONE row, in this order.
  /// Empty = only [banks]. A bank here that is neither in [banks] nor in
  /// [lockedBanks] looks like a normal choice but a tap does nothing (owner
  /// 2026-11-20: a shown bank the owner phone cannot read yet; none today).
  final List<String> rowBanks;

  /// O95: banks the shop's plan does not allow — same look plus a small grey
  /// lock; a tap only says "contact the owner", never selects.
  final List<String> lockedBanks;

  /// O163: banks allowed by the shop's plan but turned OFF by the owner —
  /// shown as closed/disabled; a tap tells the employee to contact the owner,
  /// never selects.
  final List<String> disabledBanks;

  /// O134 (owner 2026-11-21): the shop's plan is not known yet (no server
  /// answer, nothing remembered) — these banks show a small hourglass instead
  /// of the lock; a tap says "checking", never "contact the owner".
  final List<String> checkingBanks;

  /// O67: request is being saved on the server — show progress, block taps.
  final bool isSubmitting;

  /// Step 7: the owner paused this employee — the notice shows and the form
  /// (amount, note, banks, send) is closed.
  final bool paused;
  final bool isAmharic;

  const PaymentInputSection({
    super.key,
    required this.amountController,
    required this.noteController,
    required this.onSubmit,
    this.isSubmitting = false,
    this.paused = false,
    required this.isAmharic,
    this.banks = const <String>[],
    this.selectedBank,
    this.onBankSelected,
    this.rowBanks = const <String>[],
    this.lockedBanks = const <String>[],
    this.disabledBanks = const <String>[],
    this.checkingBanks = const <String>[],
  });

  /// O95 (owner 2026-11-20): the employee's bank row, always this order.
  static const List<String> bankRow = <String>['telebirr', 'cbe', 'boa', 'awash'];

  /// O95: row banks the shop's plan does not allow ([allowed] =
  /// `Entitlements.allowedBanks`). Free → boa, awash; Premium → none.
  static List<String> lockedBanksFor(List<String> allowed) =>
      bankRow.where((bank) => !allowed.contains(bank)).toList();

  /// O163: row banks allowed by the plan but turned OFF by the owner.
  static List<String> disabledBanksFor(
    List<String> planAllowed,
    List<String> disabled,
  ) => bankRow
      .where((bank) => planAllowed.contains(bank) && disabled.contains(bank))
      .toList();

  /// O163: what a tap on an owner-disabled bank says.
  static String disabledBankMessage(bool isAmharic) => isAmharic
      ? 'ይህ ባንክ አልተፈቀደልዎትም፤ እባክዎ ባለቤቱን ያነጋግሩ።'
      : 'This bank is not enabled. Please contact the owner.';

  /// O95 (owner's words): what a tap on a locked bank says.
  static String lockedBankMessage(String bank, bool isAmharic) {
    switch (bank) {
      case 'boa':
        return isAmharic
            ? 'አቢሲኒያ ባንክን ለማጣራት እባክዎ ባለቤቱን ያነጋግሩ።'
            : 'To check Bank of Abyssinia payments, please contact the owner.';
      case 'awash':
        return isAmharic
            ? 'አዋሽ ባንክን ለማጣራት እባክዎ ባለቤቱን ያነጋግሩ።'
            : 'To check Awash Bank payments, please contact the owner.';
      default:
        final label = bankLabel(bank, isAmharic);
        return isAmharic
            ? '$label ለማጣራት እባክዎ ባለቤቱን ያነጋግሩ።'
            : 'To check $label payments, please contact the owner.';
    }
  }

  /// O134: what a tap on a bank says while the plan is still being checked.
  static String checkingBankMessage(bool isAmharic) => isAmharic
      ? 'የሱቁ ፕላን እየተረጋገጠ ነው… ትንሽ ቆይተው እንደገና ይንኩ።'
      : "Checking the shop's plan… tap again in a moment.";

  static const double _chipGap = 8;
  static const double _chipHeight = 38;
  static const double _chipPadding = 6; // each side
  static const double _lockSize = 13;
  static const double _lockGap = 3;
  static const double _maxFont = 13;
  static const double _minFont = 9;
  static const FontWeight _chipWeight = FontWeight.w600;

  /// O95 (owner 2026-11-20): ONE font size for every chip in the row — the
  /// largest (≤ 13) at which the longest label (Amharic "ንግድ ባንክ (CBE)")
  /// still fits its equal share of [maxWidth]. Pure; used by the row and tests.
  static double sharedChipFontSize({
    required List<String> row,
    required Set<String> locked,
    required bool isAmharic,
    required double maxWidth,
    TextScaler textScaler = TextScaler.noScaling,
    TextStyle? baseStyle,
  }) {
    if (row.isEmpty || !maxWidth.isFinite || maxWidth <= 0) return _maxFont;
    final double share = (maxWidth - _chipGap * (row.length - 1)) / row.length;
    double font = _maxFont;
    for (final bank in row) {
      final double room =
          share - 2 * _chipPadding - (locked.contains(bank) ? _lockSize + _lockGap : 0);
      if (room <= 0) return _minFont;
      final painter = TextPainter(
        text: TextSpan(
          text: bankLabel(bank, isAmharic),
          style: (baseStyle ?? const TextStyle())
              .copyWith(fontSize: _maxFont, fontWeight: _chipWeight),
        ),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final double width = painter.width;
      painter.dispose();
      if (width > room) {
        font = (font < _maxFont * room / width) ? font : _maxFont * room / width;
      }
    }
    return font.clamp(_minFont, _maxFont).toDouble();
  }

  static String bankLabel(String bank, bool isAmharic) {
    switch (bank) {
      case 'telebirr':
        return isAmharic ? 'ቴሌብር' : 'telebirr';
      case 'cbe':
        return isAmharic ? 'ንግድ ባንክ (CBE)' : 'CBE';
      case 'awash':
        return isAmharic ? 'አዋሽ' : 'Awash';
      case 'dashen':
        return isAmharic ? 'ዳሽን' : 'Dashen';
      case 'boa':
        return isAmharic ? 'አቢሲኒያ' : 'BoA';
      default:
        return bank;
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = _buildCard(context);
    if (!paused) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EmployeePausedNotice(isAmharic: isAmharic),
        const SizedBox(height: 12),
        card,
      ],
    );
  }

  Widget _buildCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.greyLight, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: amountController,
            enabled: !paused,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.black,
              letterSpacing: -0.5,
            ),
            decoration: InputDecoration(
              hintText: isAmharic ? '0.00 ብር' : '0.00 ETB',
              hintStyle: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.greyLight,
                letterSpacing: -0.5,
              ),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          Divider(height: 24, color: AppColors.greyLight),
          TextField(
            controller: noteController,
            enabled: !paused,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.black,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              // Task 6 §3j: the note is for the owner only; matching never reads it.
              hintText: isAmharic
                  ? 'ማስታወሻ ለባለቤቱ (አማራጭ) — ጫማ'
                  : 'Note for the owner (optional) — shoes',
              hintStyle: const TextStyle(
                fontSize: 13,
                color: AppColors.greyMedium,
                fontWeight: FontWeight.w400,
              ),
              prefixIcon: const Icon(
                Icons.edit_note_rounded,
                color: AppColors.greyMedium,
              ),
              border: InputBorder.none,
              isDense: true,
            ),
          ),
          if (banks.isNotEmpty || rowBanks.isNotEmpty) ...[
            Divider(height: 24, color: AppColors.greyLight),
            Text(
              isAmharic
                  ? 'ደንበኛው የሚከፍልበት ባንክ *'
                  : 'Bank the customer pays with *',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.greyMedium,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            _buildBankRow(context),
          ],
          const SizedBox(height: 12),
          Text(
            isAmharic
                ? 'ደንበኛው ከመክፈሉ በፊት ጥያቄውን ይላኩ።'
                : 'Send the request before the customer pays.',
            style: const TextStyle(fontSize: 12, color: AppColors.greyMedium),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: isSubmitting || paused ? null : onSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                foregroundColor: AppColors.white,
                disabledBackgroundColor: paused
                    ? AppColors.greyMedium
                    : AppColors.blue.withValues(alpha: 0.75),
                disabledForegroundColor: AppColors.white,
                elevation: 0,
                shadowColor: AppColors.blue.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isSubmitting)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  else
                    const Text('⏳', style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  Text(
                    isSubmitting
                        ? (isAmharic ? 'በመላክ ላይ…' : 'Sending…')
                        : (isAmharic ? 'ክፍያ ጠብቅ' : 'Wait for Payment'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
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

  /// O95 (owner 2026-11-20): all banks in ONE row (never wraps), equal width,
  /// one shared font size; a locked bank differs only by a small grey lock.
  Widget _buildBankRow(BuildContext context) {
    final List<String> row = rowBanks.isNotEmpty ? rowBanks : banks;
    final Set<String> locked = lockedBanks.toSet();
    // O163: plan lock wins over owner-disabled; checking applies only to neither.
    final Set<String> disabled = disabledBanks.toSet().difference(locked);
    // O134: a bank is either locked or checking, never both (lock wins).
    final Set<String> checking = checkingBanks
        .toSet()
        .difference(locked)
        .difference(disabled);
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final double font = sharedChipFontSize(
          row: row,
          // Same icon room for lock, disabled, and hourglass.
          locked: locked.union(disabled).union(checking),
          isAmharic: isAmharic,
          maxWidth: constraints.maxWidth,
          textScaler: scaler,
          baseStyle: DefaultTextStyle.of(context).style,
        );
        return Row(
          children: [
            for (int i = 0; i < row.length; i++) ...[
              if (i > 0) const SizedBox(width: _chipGap),
              Expanded(
                child: _bankChip(
                  context,
                  row[i],
                  locked.contains(row[i]),
                  font,
                  disabled: disabled.contains(row[i]),
                  checking: checking.contains(row[i]),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _bankChip(
    BuildContext context,
    String bank,
    bool locked,
    double font, {
    bool disabled = false,
    bool checking = false,
  }) {
    final bool selectable =
        !locked && !disabled && !checking && banks.contains(bank);
    final bool selected = selectable && selectedBank == bank;
    final bool enabled = !isSubmitting && !paused && onBankSelected != null;
    final Color textColor = selected
        ? AppColors.blue
        : (disabled
              ? AppColors.greyMedium
              : (enabled ? AppColors.black : AppColors.greyMedium));
    VoidCallback? onTap;
    if (paused) {
      onTap = null;
    } else if (locked) {
      onTap = () => _showLockedMessage(context, bank);
    } else if (disabled) {
      onTap = () => _showDisabledMessage(context);
    } else if (checking) {
      onTap = () => _showCheckingMessage(context);
    } else if (selectable && enabled) {
      onTap = () => onBankSelected!(bank);
    }
    // Owner 2026-11-20: a shown bank the owner phone cannot read yet (none since
    // Awash's sender was added) — no lock, but a tap does nothing (onTap null).
    return Semantics(
      button: true,
      selected: selected,
      label: (locked || disabled)
          ? '${bankLabel(bank, isAmharic)} 🔒'
          : (checking ? '${bankLabel(bank, isAmharic)} …' : null),
      child: Material(
        color: selected
            ? AppColors.blue.withValues(alpha: 0.15)
            : (disabled ? AppColors.greyBackground : AppColors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: selected ? AppColors.blue.withValues(alpha: 0.6) : AppColors.greyLight,
            width: 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: _chipHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _chipPadding),
              child: Center(
                // Last resort only (font size already shared): never overflow.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (locked || disabled || checking) ...[
                        Icon(
                          (locked || disabled)
                              ? Icons.lock_outline_rounded
                              : Icons.hourglass_top_rounded,
                          size: _lockSize,
                          color: AppColors.greyMedium,
                        ),
                        const SizedBox(width: _lockGap),
                      ],
                      Text(
                        bankLabel(bank, isAmharic),
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: font,
                          fontWeight: _chipWeight,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showDisabledMessage(BuildContext context) {
    try {
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text(disabledBankMessage(isAmharic)),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('[PaymentInputSection] disabled bank message failed: ${e.runtimeType}');
    }
  }

  void _showCheckingMessage(BuildContext context) {
    try {
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text(checkingBankMessage(isAmharic)),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('[PaymentInputSection] checking message failed: ${e.runtimeType}');
    }
  }

  void _showLockedMessage(BuildContext context, String bank) {
    try {
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text(lockedBankMessage(bank, isAmharic)),
          backgroundColor: AppColors.black,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('[PaymentInputSection] locked bank message failed: ${e.runtimeType}');
    }
  }
}

/// Step 7: shown on the employee home while the owner has paused him. Same
/// look as the "today's limit used up" banner; owner-approved wording.
class EmployeePausedNotice extends StatelessWidget {
  final bool isAmharic;

  const EmployeePausedNotice({super.key, required this.isAmharic});

  static String message(bool isAmharic) => isAmharic
      ? 'አገልግሎትዎ ለጊዜው ቆሟል። እባክዎ ባለቤቱን ያነጋግሩ።'
      : 'Your service is paused. Please contact the owner.';

  @override
  Widget build(BuildContext context) {
    const textColor = Color(0xFF991B1B);
    return Container(
      key: const ValueKey('employee-paused-notice'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFCA5A5), width: 1),
      ),
      child: Row(
        children: [
          const Icon(Icons.block_rounded, color: textColor, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message(isAmharic),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
