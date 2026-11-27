import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';
import '../../../../services/owner_local_ledger_service.dart';

/// Elapsed time since the message arrived: "52 ደቂቃ" (no extra words).
String? elapsedLabel(Map<String, dynamic> m, bool isAmharic) {
  final dynamic dt = m['dateTime'];
  if (dt is! DateTime) return null;
  final int mins = DateTime.now().difference(dt).inMinutes;
  if (mins < 1) return isAmharic ? 'አሁን' : 'just now';
  if (mins < 60) return isAmharic ? '$mins ደቂቃ' : '$mins min';
  if (mins < 1440) {
    final int h = mins ~/ 60;
    return isAmharic ? '$h ሰዓት' : '$h h';
  }
  final int d = mins ~/ 1440;
  return isAmharic ? '$d ቀን' : '$d d';
}

/// §7t (owner E3): "ከ5 ደቂቃ በፊት" — only for a payment still in progress
/// (looking for a request / offered to an employee), never for old ones.
String? agoLabel(Map<String, dynamic> m, bool isAmharic) {
  final state = m['ownerState'];
  if (state != 'checking' && state != 'sent') return null;
  final dynamic dt = m['dateTime'];
  if (dt is! DateTime) return null;
  final int mins = DateTime.now().difference(dt).inMinutes;
  if (mins < 1) return isAmharic ? 'አሁን' : 'just now';
  if (mins < 60) return isAmharic ? 'ከ$mins ደቂቃ በፊት' : '$mins min ago';
  final int h = mins ~/ 60;
  return isAmharic ? 'ከ$h ሰዓት በፊት' : '$h h ago';
}

String formatAmountEtb(double amount) =>
    amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2);

class MessageCard extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isAmharic;
  final VoidCallback onTap;
  final VoidCallback onForward;
  final VoidCallback onIgnore; // kept for callers; the card has no "ሰርዝ" any more
  /// §7u (owner 2026-11-04): [ዝለል] — shown only while the payment is still being
  /// checked and not offered to an employee (message['canSkip']). One tap.
  final VoidCallback? onSkip;
  final bool showCompactDate;

  const MessageCard({
    super.key,
    required this.message,
    required this.isAmharic,
    required this.onTap,
    required this.onForward,
    required this.onIgnore,
    this.onSkip,
    this.showCompactDate = false,
  });

  /// The real Task 6 state from the local ledger (empty = show no status line).
  String? get _stateLabel =>
      (isAmharic ? message['stateLabelAm'] : message['stateLabelEn']) as String?;

  String _dateTimeLabel(String time) {
    if (!showCompactDate) return time;
    final String date = ((isAmharic
            ? message['compactDateAm']
            : message['compactDateEn']) as String?)
        ?.trim() ?? '';
    if (date.isEmpty) return time;
    if (time.isEmpty) return date;
    return '$date · $time';
  }

  // One calm card for every state (owner 2026-11-04): only "confirmed" and
  // "needs review" get a soft chip; the rest is quiet grey text or nothing.
  @override
  Widget build(BuildContext context) {
    final String customerName = message['customerName'] as String;
    final double amount = message['amount'] as double;
    final String bank = message['bank'] as String;
    final String time = message['time'] as String;

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.greyLight),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        color: AppColors.black,
                      ),
                    ),
                    _statusArea(),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${formatAmountEtb(amount)} ${isAmharic ? 'ብር' : 'ETB'}',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _dateTimeLabel(time),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.greyMedium,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _BankBadge(bank: bank),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusArea() {
    final String? state = message['ownerState'] as String?;
    final String label = _stateLabel ?? '';
    if (state == null) {
      // Not from the owner ledger: the old chip by status.
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: _StatusChip(status: (message['status'] as String?) ?? '', isAmharic: isAmharic),
      );
    }
    // §8a: "checking" has no text any more, but its [ዝለል] button must stay.
    final bool canSkip = message['canSkip'] == true && onSkip != null;
    if (label.isEmpty && !canSkip) return const SizedBox.shrink(); // e.g. no employee connected

    if (state == 'confirmed') {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: _SoftChip(
          text: label,
          fg: AppColors.blue.withValues(alpha: 0.78),
          bg: AppColors.blue.withValues(alpha: 0.06),
        ),
      );
    }
    if (state == 'review') {
      // Soft, not alarming: the payment itself is fine, the owner just should look.
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: _SoftChip(
          text: label,
          fg: AppColors.pending.withValues(alpha: 0.9),
          bg: AppColors.pending.withValues(alpha: 0.08),
        ),
      );
    }

    // checking / sent / noRequest: quiet grey text; [ዝለል] is a real button.
    final String? ago = agoLabel(message, isAmharic);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              label.isEmpty ? '' : (ago == null ? label : '$label · $ago'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.3,
                color: AppColors.greyDark,
              ),
            ),
          ),
          if (canSkip) ...[
            const SizedBox(width: 8),
            _SkipButton(
              key: ValueKey('owner_skip_${message['id']}'),
              isAmharic: isAmharic,
              onTap: onSkip!,
            ),
          ],
        ],
      ),
    );
  }
}

/// §7v (owner phone test 2026-11-04): the underlined grey "ዝለል" was easy to miss.
class _SkipButton extends StatelessWidget {
  final bool isAmharic;
  final VoidCallback onTap;
  const _SkipButton({super.key, required this.isAmharic, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.blue.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.blue.withValues(alpha: 0.55)),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.skip_next_rounded, size: 16, color: AppColors.blue),
              const SizedBox(width: 3),
              Text(
                isAmharic ? 'አቋርጥ' : 'Stop', // §8a (owner): was "ዝለል"
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.blue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Ids whose skip is still running: a second tap does nothing.
final Set<String> _skipping = <String>{};

/// §7v: [ዝለል] with feedback. One tap (owner 7u); the result is always told —
/// the native side refuses when the payment was offered meanwhile.
Future<void> skipPaymentWithFeedback(
  BuildContext context,
  String id,
  bool isAmharic,
) async {
  if (id.isEmpty || !_skipping.add(id)) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final outcome = await OwnerLocalLedgerService.skipPayment(id);
    // O104 (owner 2026-11-27): the time check's two new answers. The review text
    // is the app's existing label (never the inner reason).
    if (outcome == OwnerSkipOutcome.review ||
        outcome == OwnerSkipOutcome.needsNetwork) {
      final review = outcome == OwnerSkipOutcome.review;
      messenger
        ?..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.black,
            content: Text(
              review
                  ? (isAmharic ? '⚠️ ግምገማ የሚፈልግ' : '⚠️ Needs review')
                  : (isAmharic
                      ? 'ማረጋገጥ አልተቻለም። እባክዎ ኢንተርኔት ይፈትሹ።'
                      : 'Could not verify. Please check your internet.'),
            ),
          ),
        );
      return;
    }
    final ok = outcome == OwnerSkipOutcome.skipped;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: ok ? AppColors.greyDark : AppColors.pending,
          content: Text(
            ok
                ? (isAmharic
                    ? 'ተቋርጧል፤ ለሰራተኛ አይላክም። በዛሬው ገቢ ውስጥ ይቆጠራል።'
                    : 'Stopped: it will not go to an employee. It stays in today\'s income.')
                : (isAmharic
                    ? 'ማቋረጥ አልተቻለም፤ ክፍያው ለሰራተኛ ቀርቦ ሊሆን ይችላል።'
                    : 'Could not stop: the payment may already be offered to an employee.'),
          ),
        ),
      );
  } finally {
    _skipping.remove(id);
  }
}

/// A soft, regular-weight chip (no bold, very light fill) for the two states that matter.
class _SoftChip extends StatelessWidget {
  final String text;
  final Color fg;
  final Color bg;
  const _SoftChip({required this.text, required this.fg, required this.bg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: fg),
      ),
    );
  }
}

// ── Bank badge ────────────────────────────────────────────────────────────────
class _BankBadge extends StatelessWidget {
  final String bank;
  const _BankBadge({required this.bank});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.greyBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.greyLight),
      ),
      child: Text(
        bank,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: AppColors.greyDark,
        ),
      ),
    );
  }
}

// ── Status chip ───────────────────────────────────────────────────────────────
class _StatusChip extends StatelessWidget {
  final String status;
  final bool isAmharic;
  final String? label; // part C: Task 6 state label; null → the default below
  const _StatusChip({required this.status, required this.isAmharic, this.label});

  @override
  Widget build(BuildContext context) {
    final bool isForwarded = status == 'forwarded';
    final bool isPending = status == 'pending';
    final bool isIgnored = status == 'ignored';

    final Color bg;
    final Color fg;
    final String defaultLabel;
    final IconData icon;

    if (isForwarded) {
      bg = AppColors.blue.withValues(alpha: 0.10);
      fg = AppColors.blue;
      defaultLabel = isAmharic ? 'ተላልፏል' : 'Forwarded';
      icon = Icons.check_circle_outline_rounded;
    } else if (isPending) {
      bg = AppColors.pending.withValues(alpha: 0.12);
      fg = AppColors.pending;
      defaultLabel = isAmharic ? 'በመጠባበቅ ላይ' : 'Pending';
      icon = Icons.hourglass_top_rounded;
    } else if (isIgnored) {
      bg = AppColors.greyLight;
      fg = AppColors.greyDark;
      defaultLabel = isAmharic ? 'ተሰርዟል' : 'Dismissed';
      icon = Icons.remove_circle_outline_rounded;
    } else if (status == 'expired') {
      bg = AppColors.greyBackground;
      fg = AppColors.greyMedium;
      defaultLabel = isAmharic ? 'ጊዜው አልፎበታል' : 'Expired';
      icon = Icons.timer_off_outlined;
    } else {
      // Part C: no request took it — the owner's own income, not an error.
      bg = AppColors.greyLight;
      fg = AppColors.greyDark;
      defaultLabel = isAmharic ? 'ጥያቄ አልነበረም' : 'No request';
      icon = Icons.inbox_outlined;
    }
    final String shown = (label != null && label!.isNotEmpty) ? label! : defaultLabel;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // §7t: the owner labels carry their own sign (✅ ⏳ 🔍 ⚠️ 📥).
          if (label == null || label!.isEmpty) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              shown,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Public StatusBadge (used by detail sheet) ─────────────────────────────────
class StatusBadge extends StatelessWidget {
  final String status;
  final bool isAmharic;

  const StatusBadge({super.key, required this.status, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    final bool isForwarded = status == 'forwarded';
    final bool isIgnored = status == 'ignored';
    final bool isExpired = status == 'expired';

    final Color bg = isForwarded
        ? AppColors.blue.withValues(alpha: 0.1)
        : isIgnored
        ? AppColors.greyLight
        : isExpired
        ? AppColors.greyBackground
        : AppColors.error.withValues(alpha: 0.1);

    final Color fg = isForwarded
        ? AppColors.blue
        : isIgnored
        ? AppColors.greyDark
        : isExpired
        ? AppColors.greyMedium
        : AppColors.error;

    final String label = isForwarded
        ? (isAmharic ? 'ተላልፏል' : 'Forwarded')
        : isIgnored
        ? (isAmharic ? 'ተሰርዟል' : 'Dismissed')
        : isExpired
        ? (isAmharic ? 'ጊዜው አልፎበታል' : 'Expired')
        : (isAmharic ? 'በመጠባበቅ ላይ' : 'Pending');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}
