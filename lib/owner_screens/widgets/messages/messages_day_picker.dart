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

/// Bottom sheet listing the days. Returns the picked day, or null.
Future<DateTime?> showHistoryDayPicker(
  BuildContext context, {
  required bool isAmharic,
  required int allowedDays,
  required int premiumDays,
  DateTime? selected,
}) {
  final now = DateTime.now();
  final options = historyDayOptions(
    now,
    allowedDays: allowedDays,
    premiumDays: premiumDays,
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
