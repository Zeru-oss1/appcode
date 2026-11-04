import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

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

String formatAmountEtb(double amount) =>
    amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2);

class MessageCard extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isAmharic;
  final VoidCallback onTap;
  final VoidCallback onForward;
  final VoidCallback onIgnore; // ✅ ሰርዝ ሲነካ → ignored ይሆናል
  final bool showCompactDate;

  const MessageCard({
    super.key,
    required this.message,
    required this.isAmharic,
    required this.onTap,
    required this.onForward,
    required this.onIgnore,
    this.showCompactDate = false,
  });

  bool get _isPending => message['status'] == 'pending';

  /// Part C (D5b): the real Task 6 state from the local ledger, if present.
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

  @override
  Widget build(BuildContext context) {
    if (_isPending) return _buildPendingCard(context);
    return _buildNormalCard();
  }

  // ─────────────────────────────────────────────────────────────
  // Normal card  (forwarded / ignored)
  // ─────────────────────────────────────────────────────────────
  Widget _buildNormalCard() {
    final String status = message['status'] as String;
    final String customerName = message['customerName'] as String;
    final double amount = message['amount'] as double;
    final String bank = message['bank'] as String;
    final String time = message['time'] as String;
    final String employeeName = (message['employeeName'] as String?) ?? '';

    final bool isForwarded = status == 'forwarded';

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
              // ── Left: info ───────────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Customer name
                    Text(
                      customerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(height: 5),
                    // Forwarded-to / not-forwarded label
                    if (isForwarded && employeeName.isNotEmpty)
                      Row(
                        children: [
                          const Icon(
                            Icons.person_outline_rounded,
                            size: 12,
                            color: AppColors.greyDark,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isAmharic
                                ? 'ለ $employeeName ተልኳል'
                                : 'Sent to $employeeName',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.greyDark,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    // Status chip
                    _StatusChip(
                      status: status,
                      isAmharic: isAmharic,
                      label: _stateLabel,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // ── Right: amount + time + bank ──────────────────────────────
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

  // ─────────────────────────────────────────────────────────────
  // Pending card  — chip + "ሰርዝ" button
  // ─────────────────────────────────────────────────────────────
  Widget _buildPendingCard(BuildContext context) {
    final String customerName = message['customerName'] as String;
    final double amount = message['amount'] as double;
    final String bank = message['bank'] as String;
    final String time = message['time'] as String;

    return Material(
      color: AppColors.pending.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.pending.withValues(alpha: 0.30),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Left: info ───────────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Customer name
                    Text(
                      customerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        color: AppColors.black,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // ✅ Pending chip: "looking for a request" or "for your review"
                    _StatusChip(
                      status: 'pending',
                      isAmharic: isAmharic,
                      label: _stateLabel,
                    ),
                    // Part C: the old "recorded on server" line is gone (no upload).
                    if (elapsedLabel(message, isAmharic) != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${isAmharic ? 'ከገባ' : 'Received'} ${elapsedLabel(message, isAmharic)!}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.greyDark,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    // ✅ "ሰርዝ" button — ሲነካ ignored ይሆናል
                    GestureDetector(
                      onTap: onIgnore,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.greyBackground,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.greyLight),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.close_rounded,
                              size: 13,
                              color: AppColors.greyDark,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isAmharic ? 'ሰርዝ' : 'Dismiss',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.greyDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // ── Right: amount + time + bank ──────────────────────────────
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
          Icon(icon, size: 11, color: fg),
          const SizedBox(width: 4),
          Text(
            shown,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: fg,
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
