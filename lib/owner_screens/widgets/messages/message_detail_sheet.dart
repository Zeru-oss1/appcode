import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/core/app_colors.dart';
import 'message_card.dart' show elapsedLabel, agoLabel;

class MessageDetailSheet extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isAmharic;

  const MessageDetailSheet({
    super.key,
    required this.message,
    required this.isAmharic,
  });

  /// O95: the owner's ledger labels Awash rows 'Awash' (OwnerLocalLedgerService).
  bool get isAwash => message['bank'] == 'Awash';

  /// O95 (owner 2026-11-20): BOA ('Abyssinia' in the ledger) prints no payer
  /// account either — its receipt number takes the account place.
  bool get isBoa => message['bank'] == 'Abyssinia';

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.greyLight,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 18),

          Text(
            isAmharic ? 'የክፍያ መልዕክት ዝርዝር' : 'Payment Message Detail',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17,
              color: AppColors.black,
            ),
          ),
          const SizedBox(height: 16),

          _row(isAmharic ? 'ባንክ' : 'Bank', (message['bank'] as String?) ?? ''),
          _row(
            isAmharic ? 'የገንዘብ መጠን' : 'Amount',
            '${((message['amount'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2)} ${isAmharic ? 'ብር' : 'ETB'}',
          ),
          _row(isAmharic ? 'የላከው ደንበኛ' : 'Sender', (message['customerName'] as String?) ?? ''),
          // O95 (owner 2026-11-20): Awash keeps its Txn ID like a masked account
          // ("****1937", the employee's code) — shown as "Txn ID". BOA prints no
          // payer account: its receipt number takes the account place (not repeated).
          // Telebirr and CBE are unchanged.
          if (isAwash)
            _row(
              'Txn ID',
              _nonEmpty(message['customerAccount']) ?? (isAmharic ? 'አልተጠቀሰም' : 'N/A'),
            )
          else if (isBoa)
            _row(
              isAmharic ? 'የደረሰኝ ቁጥር' : 'Receipt no.',
              _nonEmpty(message['referenceNumber']) ?? (isAmharic ? 'አልተጠቀሰም' : 'N/A'),
            )
          else
            _row(
              isAmharic ? 'አካውንት' : 'Account',
              _nonEmpty(message['customerAccount']) ??
                  _nonEmpty(message['customerPhone']) ??
                  (isAmharic ? 'አልተጠቀሰም' : 'Not specified'),
            ),
          if (message['personalIncome'] != true)
            _row(
              isAmharic ? 'የተቀበለ ሰራተኛ' : 'Received by',
              _nonEmpty(message['employeeName']) ?? _employeeFallback(),
            ),
          _row(isAmharic ? 'ሁኔታ' : 'Status', _statusText()),
          _row(
            isAmharic ? 'ሰዓት' : 'Time',
            '${message['time'] ?? ''} • ${isAmharic ? (message['dateLabelAm'] ?? message['dateLabel'] ?? 'ዛሬ') : (message['dateLabelEn'] ?? message['dateLabel'] ?? 'Today')}',
          ),
          if (!isBoa)
            _row(
              // O95: Awash's reference is its receipt-link code, not the Txn ID.
              isAwash
                  ? (isAmharic ? 'የደረሰኝ ቁጥር' : 'Receipt no.')
                  : (isAmharic ? 'የግብይት ቁጥር' : 'Reference'),
              _nonEmpty(message['referenceNumber']) ?? (isAmharic ? 'አልተጠቀሰም' : 'N/A'),
            ),
          const SizedBox(height: 10),

          // Raw SMS (only when we have it)
          if (_nonEmpty(message['rawSms']) != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.greyBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.greyLight),
            ),
            child: Text(
              (message['rawSms'] as String?) ?? '',
              style: const TextStyle(fontSize: 12.5, color: AppColors.greyDark),
            ),
          ),
          const SizedBox(height: 18),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(
                        text: _nonEmpty(message['rawSms']) ??
                            _nonEmpty(message['referenceNumber']) ??
                            '',
                      ),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isAmharic ? 'ተቀድቷል' : 'Copied'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(isAmharic ? 'ገልብጥ' : 'Copy'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.blue,
                    side: const BorderSide(color: AppColors.blue),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    // TODO: ወደፊት 'share_plus' ፓኬጅ ተጨምሮ እውነተኛ ማጋሪያ ይተገበራል
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isAmharic
                              ? 'ይህ ባህሪ በቅርቡ ይመጣል'
                              : 'This feature is coming soon',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.share_rounded, size: 16),
                  label: Text(isAmharic ? 'አጋራ' : 'Share'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.blue,
                    foregroundColor: AppColors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Employee empty is fine when nobody asked: pending -> waiting; after the
  // window -> no request. §7t: confirmed / offered without a known name.
  String _employeeFallback() {
    switch (message['ownerState']) {
      case 'confirmed':
        return isAmharic ? 'ሰራተኛ' : 'Employee';
      case 'sent':
      case 'review':
      case 'noRequest':
        return '—';
    }
    switch (message['status']) {
      case 'pending':
        return isAmharic ? 'በመጠባበቅ ላይ' : 'Waiting';
      case 'notforwarded':
        return isAmharic ? 'ጥያቄ የለም' : 'No request';
      default:
        return '';
    }
  }

  String _statusText() {
    // Part C (D5b): the real Task 6 state from the local ledger, when present.
    Object? state =
        isAmharic ? message['stateLabelAm'] : message['stateLabelEn'];
    // §8a: only this sheet names the review reason (daily limit / reached the
    // employee); the card keeps the short "needs review".
    if (message['ownerState'] == 'review') {
      final Object? detail =
          isAmharic ? message['reviewDetailAm'] : message['reviewDetailEn'];
      if (detail is String && detail.isNotEmpty) state = detail;
    }
    // Empty label (no employee connected): plain "income recorded".
    if (message['ownerState'] != null &&
        (state is! String || state.isEmpty) &&
        message['status'] != 'ignored') {
      return isAmharic ? 'ገቢ ተመዝግቧል' : 'Income recorded';
    }
    if (state is String && state.isNotEmpty && message['status'] != 'ignored') {
      // §7t (owner E3): "ከX ደቂቃ በፊት" only while still in progress.
      final String? el = agoLabel(message, isAmharic);
      return el == null ? state : '$state · $el';
    }
    switch (message['status']) {
      case 'forwarded':
        return isAmharic ? 'መልዕክቱ ተጋርቷል' : 'Message shared';
      case 'ignored':
        return isAmharic ? 'ተሰርዟል' : 'Dismissed';
      case 'notforwarded':
        return isAmharic ? 'አልተላለፈም' : 'Not forwarded';
      case 'expired':
        return isAmharic ? 'ጊዜው አልፎበታል' : 'Expired';
      default:
        final String? el = elapsedLabel(message, isAmharic);
        final String base = isAmharic ? 'በመጠባበቅ ላይ' : 'Pending';
        return el == null ? base : '$base · $el';
    }
  }

  static String? _nonEmpty(dynamic v) {
    if (v is! String) return null;
    final s = v.trim();
    return s.isEmpty ? null : s;
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.greyDark),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
