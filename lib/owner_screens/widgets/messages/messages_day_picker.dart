import 'package:flutter/material.dart';
import 'package:paybirr/core/core/app_colors.dart';
import 'package:paybirr/services/ethiopian_date_formatter.dart';

/// Task 10 Step 2: one day the owner can pick on the Messages page.
/// [locked] = outside the plan's history days (shown with a lock, not pickable).
class HistoryDayOption {
  final DateTime day; // device-local midnight
  final bool locked;
  const HistoryDayOption(this.day, {required this.locked});
}

/// Days from today backwards. [allowedDays] and [premiumDays] come from
/// `Entitlements.retentionDays` (Rule 13 — never hardcoded here). Days beyond
/// [allowedDays] up to [premiumDays] are listed as locked; nothing older.
List<HistoryDayOption> historyDayOptions(
  DateTime now, {
  required int allowedDays,
  required int premiumDays,
}) {
  final int allowed = allowedDays < 1 ? 1 : allowedDays;
  final int shown = premiumDays > allowed ? premiumDays : allowed;
  return [
    for (int i = 0; i < shown; i++)
      HistoryDayOption(
        DateTime(now.year, now.month, now.day - i),
        locked: i >= allowed,
      ),
  ];
}

/// "ዛሬ" / "ትናንት" / Ethiopian date ("ጥቅምት 30፣ 2019 ዓ.ም."), or in English
/// "Today" / "Yesterday" / "Tikimt 30, 2019 E.C." — Ethiopian calendar always,
/// month names from [EthiopianDateFormatter] (unchanged).
String historyDayLabel(DateTime day, DateTime now, {required bool isAmharic}) {
  final d = DateTime(day.year, day.month, day.day);
  final today = DateTime(now.year, now.month, now.day);
  if (d == today) return isAmharic ? 'ዛሬ' : 'Today';
  if (d == DateTime(today.year, today.month, today.day - 1)) {
    return isAmharic ? 'ትናንት' : 'Yesterday';
  }
  return EthiopianDateFormatter.full(d, isAmharic: isAmharic);
}

/// Short form for the chip and the income card title ("ጥቅምት 30" / "Tikimt 30").
String historyDayShortLabel(
  DateTime day,
  DateTime now, {
  required bool isAmharic,
}) {
  final d = DateTime(day.year, day.month, day.day);
  final today = DateTime(now.year, now.month, now.day);
  if (d == today) return isAmharic ? 'ዛሬ' : 'Today';
  if (d == DateTime(today.year, today.month, today.day - 1)) {
    return isAmharic ? 'ትናንት' : 'Yesterday';
  }
  return EthiopianDateFormatter.compact(d, isAmharic: isAmharic);
}

/// Time left until the next device-local midnight (owner 2026-11-13: the page
/// re-reads then so "ዛሬ/ትናንት" move on). Calendar math, so a 23/25-hour day or
/// a changed timezone is handled; never less than one second.
Duration untilNextLocalMidnight(DateTime now) {
  final next = DateTime(now.year, now.month, now.day + 1);
  final d = next.difference(now);
  return d < const Duration(seconds: 1) ? const Duration(seconds: 1) : d;
}

/// Retention R2 (owner 2026-11-24, D-R4): the line at the top of the day list —
/// "የ{n} ቀን ክፍያዎች" / "{n} days of payments". [days] comes from
/// `Entitlements.retentionDays` (Rule 13 — never a number written here).
String historyRetentionNotice(int days, {required bool isAmharic}) {
  final int n = days < 1 ? 1 : days;
  if (isAmharic) return 'የ$n ቀን ክፍያዎች';
  return n == 1 ? '1 day of payments' : '$n days of payments';
}

/// Retention R2: «አሳድግ» is offered only to a shop whose plan keeps fewer days
/// than Premium, and only when the page gave a way to open the upgrade flow
/// (it gives none while the plan is still being checked).
bool historyUpgradeOffered({
  required int allowedDays,
  required int premiumDays,
  required bool hasUpgradeAction,
}) => hasUpgradeAction && allowedDays < premiumDays;

// Same dark gold as the «ያሳድጉ» pill in the owner Home header
// (today_payments_page.dart `_darkGold`), so both upgrade buttons look alike.
const Color _upgradePillColor = Color(0xFF8A5906);

/// Bottom sheet listing the days. Returns the picked day, or null.
/// Retention R2: the first line says how many days the plan keeps; [onUpgrade]
/// (null = no button) is called after the sheet closed when «አሳድግ» is tapped.
Future<DateTime?> showHistoryDayPicker(
  BuildContext context, {
  required bool isAmharic,
  required int allowedDays,
  required int premiumDays,
  DateTime? selected,
  VoidCallback? onUpgrade,
}) {
  final now = DateTime.now();
  final options = historyDayOptions(
    now,
    allowedDays: allowedDays,
    premiumDays: premiumDays,
  );
  final VoidCallback? upgrade = onUpgrade;
  final bool offerUpgrade = historyUpgradeOffered(
    allowedDays: allowedDays,
    premiumDays: premiumDays,
    hasUpgradeAction: upgrade != null,
  );
  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: AppColors.white,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
          ),
          child: ListView(
            key: const ValueKey('messages_day_picker'),
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  isAmharic ? 'ቀን ይምረጡ' : 'Pick a day',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.black,
                  ),
                ),
              ),
              // Retention R2: how many days this plan keeps + «አሳድግ».
              Padding(
                key: const ValueKey('messages_day_picker_retention_notice'),
                padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 16,
                      color: AppColors.greyMedium,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        historyRetentionNotice(
                          allowedDays,
                          isAmharic: isAmharic,
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.black,
                        ),
                      ),
                    ),
                    if (offerUpgrade)
                      Material(
                        color: _upgradePillColor,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          key: const ValueKey('messages_day_picker_upgrade'),
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            // Close the list first, then open the upgrade flow.
                            Navigator.of(sheetContext).pop();
                            upgrade?.call();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: AppColors.white,
                                  size: 13,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isAmharic ? 'አሳድግ' : 'Upgrade',
                                  style: const TextStyle(
                                    color: AppColors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (final o in options)
                ListTile(
                  dense: true,
                  enabled: true,
                  leading: Icon(
                    o.locked
                        ? Icons.lock_rounded
                        : Icons.calendar_today_rounded,
                    size: 18,
                    color: o.locked ? AppColors.greyMedium : AppColors.blue,
                  ),
                  title: Text(
                    historyDayLabel(o.day, now, isAmharic: isAmharic),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          selected != null &&
                              DateTime(
                                    selected.year,
                                    selected.month,
                                    selected.day,
                                  ) ==
                                  o.day
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: o.locked ? AppColors.greyMedium : AppColors.black,
                    ),
                  ),
                  trailing: o.locked
                      ? Text(
                          'Premium',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.greyMedium,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : null,
                  onTap: () {
                    if (o.locked) {
                      // Review 2026-11-13: close the sheet first so the
                      // message is not hidden behind it.
                      Navigator.of(sheetContext).pop();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isAmharic
                                ? 'የ$premiumDays ቀን ታሪክ ለማየት የፕሪሚየም ተጠቃሚ ይሁኑ'
                                : 'Upgrade to Premium to see $premiumDays days of history',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }
                    Navigator.of(sheetContext).pop(o.day);
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}
