import 'package:flutter/material.dart';
import '../../../../core/core/app_colors.dart';

class MessageCard extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isAmharic;
  final VoidCallback onTap;
  final VoidCallback onForward;
  final VoidCallback onIgnore;

  const MessageCard({
    super.key,
    required this.message,
    required this.isAmharic,
    required this.onTap,
    required this.onForward,
    required this.onIgnore,
  });

  bool get _isPending => message['status'] == 'pending';

  @override
  Widget build(BuildContext context) {
    if (_isPending) return _buildPendingCard();
    return _buildNormalCard();
  }

  // ── Normal card ─────────────────────────────────────────────────────────────
  Widget _buildNormalCard() {
    final String status = message['status'] as String;
    final String customerName = message['customerName'] as String;
    final double amount = message['amount'] as double;
    final String bank = message['bank'] as String;
    final String time = message['time'] as String;
    final String employeeName = message['employeeName'] as String;

    final bool isForwarded = status == 'forwarded';

    final String statusLabel = isForwarded
        ? (isAmharic ? 'ለ $employeeName' : employeeName)
        : (isAmharic ? 'አልተላለፈም' : 'Not forwarded');

    final Color statusColor = isForwarded ? AppColors.blue : AppColors.error;

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.greyLight),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Avatar ────────────────────────────────────────────────────
              CircleAvatar(
                radius: 21,
                backgroundColor: AppColors.blue.withValues(alpha: 0.1),
                child: Text(
                  customerName.isNotEmpty ? customerName[0].toUpperCase() : '?',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.blue,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // ── Middle: name + status label ───────────────────────────────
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
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(
                          isForwarded
                              ? Icons.check_circle_outline_rounded
                              : Icons.cancel_outlined,
                          size: 12,
                          color: statusColor,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 12,
                              color: statusColor,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Status chip
                    _StatusChip(status: status, isAmharic: isAmharic),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // ── Right: amount + time + bank badge ─────────────────────────
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${amount.toStringAsFixed(0)} ${isAmharic ? 'ብር' : 'ETB'}',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    time,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.greyDark,
                    ),
                  ),
                  const SizedBox(height: 5),
                  _BankBadge(bank: bank),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Pending card — same layout as normal card ──────────────────────────────
  Widget _buildPendingCard() {
    final String customerName = message['customerName'] as String;
    final double amount = message['amount'] as double;
    final String bank = message['bank'] as String;
    final String time = message['time'] as String;

    return Material(
      color: AppColors.pending.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.pending.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Avatar ────────────────────────────────────────────────────
              CircleAvatar(
                radius: 21,
                backgroundColor: AppColors.pending.withValues(alpha: 0.15),
                child: Text(
                  customerName.isNotEmpty ? customerName[0].toUpperCase() : '?',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.pending,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // ── Middle: name + sub-label + chip ───────────────────────────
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
                    const SizedBox(height: 3),
                    // sub-label — pending ሲሆን "ይጠባበቃል" ይበላል
                    Row(
                      children: [
                        const Icon(
                          Icons.hourglass_top_rounded,
                          size: 12,
                          color: AppColors.pending,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isAmharic ? 'ይጠባበቃል' : 'Waiting',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.pending,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // ✅ Same status chip as normal card
                    _StatusChip(status: 'pending', isAmharic: isAmharic),
                  ],
                ),
              ),
              const SizedBox(width: 10),

              // ── Right: amount + time + bank badge ─────────────────────────
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${amount.toStringAsFixed(0)} ${isAmharic ? 'ብር' : 'ETB'}',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.black,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    time,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.greyDark,
                    ),
                  ),
                  const SizedBox(height: 5),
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

// ── Bank badge ──────────────────────────────────────────────────────────────
class _BankBadge extends StatelessWidget {
  final String bank;
  const _BankBadge({required this.bank});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.2)),
      ),
      child: Text(
        bank,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: AppColors.blue,
        ),
      ),
    );
  }
}

// ── Status chip ──────────────────────────────────────────────────────────────
class _StatusChip extends StatelessWidget {
  final String status;
  final bool isAmharic;
  const _StatusChip({required this.status, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    final bool isForwarded = status == 'forwarded';
    final bool isIgnored = status == 'ignored';
    final bool isPending = status == 'pending';

    final Color bg = isForwarded
        ? AppColors.blue.withValues(alpha: 0.1)
        : isIgnored
        ? AppColors.greyLight
        : isPending
        ? AppColors.pending.withValues(alpha: 0.12)
        : AppColors.error.withValues(alpha: 0.1);

    final Color fg = isForwarded
        ? AppColors.blue
        : isIgnored
        ? AppColors.greyDark
        : isPending
        ? AppColors.pending
        : AppColors.error;

    final String label = isForwarded
        ? (isAmharic ? '✔ ተላልፏል' : '✔ Forwarded')
        : isIgnored
        ? (isAmharic ? '— ተሰርዟል' : '— Ignored')
        : isPending
        ? (isAmharic ? '⏳ ይጠባበቃል' : '⏳ Pending')
        : (isAmharic ? '✖ አልተላለፈም' : '✖ Not forwarded');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }
}

// ── Public StatusBadge (used by detail sheet) ────────────────────────────────
class StatusBadge extends StatelessWidget {
  final String status;
  final bool isAmharic;

  const StatusBadge({super.key, required this.status, required this.isAmharic});

  @override
  Widget build(BuildContext context) {
    final bool isForwarded = status == 'forwarded';
    final bool isIgnored = status == 'ignored';

    final Color bg = isForwarded
        ? AppColors.blue.withValues(alpha: 0.1)
        : isIgnored
        ? AppColors.greyLight
        : AppColors.error.withValues(alpha: 0.1);

    final Color fg = isForwarded
        ? AppColors.blue
        : isIgnored
        ? AppColors.greyDark
        : AppColors.error;

    final String label = isForwarded
        ? (isAmharic ? 'ተላልፏል' : 'Forwarded')
        : isIgnored
        ? (isAmharic ? 'ችላ ተብሏል' : 'Ignored')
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
